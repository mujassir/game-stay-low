import AVFoundation
import Foundation
import os
import UIKit

/// Someone in a relay room's voice chat: their game id and the SFU session with their mic.
struct VoicePeer: Codable, Equatable, Hashable {
    let member: String
    let session: String
}

/// When voice should connect: once per stay in a room, and again after a problem.
struct VoicePlan: Equatable {
    struct Room: Equatable {
        let code: String
        let member: String
    }

    private(set) var room: Room?
    private(set) var failures = 0
    static let maxFailures = 8

    /// In a room with someone else. True: connect now. Joining the same room again after
    /// leaving it counts as new.
    mutating func join(_ room: Room) -> Bool {
        guard self.room != room else { return false }
        self.room = room
        failures = 0
        return true
    }

    mutating func leave() {
        room = nil
        failures = 0
    }

    mutating func connected() {
        failures = 0
    }

    /// Seconds until the next try (1, 2, 4… up to 15), nil to give up.
    mutating func failed() -> TimeInterval? {
        guard room != nil else { return nil }
        failures += 1
        guard failures <= Self.maxFailures else { return nil }
        return min(15, pow(2, Double(failures - 1)))
    }
}

/// Voice chat for an online game (#63), through Cloudflare Realtime: one WebRTC connection
/// to the SFU sends our microphone and receives everyone else's. The relay makes the SFU
/// calls and checks that only players in the room talk and listen; the room tells everyone
/// who is in voice (`peersChanged`). On by default once a team forms online; the mic
/// button in play mutes. Music ducks while someone talks. WebRTC and the audio session are
/// `VoiceEngine`'s, off the main thread.
@MainActor
final class VoiceChat: ObservableObject {
    static let shared = VoiceChat()
    private static let log = Logger(subsystem: "com.mujassir.staylow", category: "voice")

    enum State: Equatable {
        case off
        /// Connecting, or about to try again after a problem.
        case connecting
        case on
        /// Couldn't connect after several tries.
        case failed
    }

    @Published private(set) var state: State = .off
    /// Our microphone muted (still hearing the others).
    @Published private(set) var isMuted = false
    /// Game ids of everyone in voice, us included.
    @Published private(set) var inVoice: Set<String> = []
    /// Players this phone doesn't want to hear.
    @Published private(set) var silenced: Set<String> = []
    /// No microphone permission: we only listen.
    @Published private(set) var micDenied = false
    /// Someone else is talking now (music ducks).
    @Published private(set) var someoneTalking = false

    private var levelTimer: Timer?
    private var lastHeardTalk: TimeInterval = 0
    /// Speech is well above this (0…1 audio level); room noise below.
    private static let talkLevel = 0.02
    /// Keeps the music down between words.
    private static let talkHold: TimeInterval = 0.9

    private var plan = VoicePlan()
    private var engine: VoiceEngine?
    /// The last engine giving the audio back; the next one waits for it.
    private var closing: Task<Void, Never>?
    private var reconnect: Task<Void, Never>?
    private var session: String?
    /// Everyone in voice, from the room.
    private var peers: [VoicePeer] = []
    /// Publisher session → our receiving mid.
    private var receiving: [String: String] = [:]
    /// Publisher session → times asked without getting their track. A teammate who has
    /// only just published isn't ready at the SFU yet: we ask again shortly.
    private var attempts: [String: Int] = [:]
    private var retry: Task<Void, Never>?
    private var isSyncing = false
    private var needsSync = false

    var isActive: Bool { state == .on || state == .connecting }

    private init() {
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.becameActive() }
        }
    }

    // MARK: - Turning it on and off

    /// Join the voice chat of relay room `code` as game player `member`. Fine to call again
    /// while in it.
    func start(code: String, member: String) {
        guard plan.join(.init(code: code, member: member)) else { return }
        disconnect()
        connect()
    }

    /// The relay room closed or changed: voice ends with it (the room drops us anyway).
    func roomClosed() {
        plan.leave()
        disconnect()
        if state != .off { state = .off }
        peers = []
        if !inVoice.isEmpty { inVoice = [] }
    }

    func setMuted(_ muted: Bool) {
        guard !micDenied else { return }
        isMuted = muted
        let engine = engine
        Task { await engine?.setMuted(muted) }
    }

    /// Stop (or start again) hearing one player, on this phone only.
    func setSilenced(_ member: String, _ silenced: Bool) {
        if silenced { self.silenced.insert(member) } else { self.silenced.remove(member) }
        applyHearing()
    }

    /// The voice volume from Settings, for everyone we hear.
    func applyVolume() {
        applyHearing()
    }

    // MARK: - From the room

    func peersChanged(_ peers: [VoicePeer]) {
        self.peers = peers
        inVoice = Set(peers.map(\.member))
        // Gone from voice: drop them from what we hear (their track ends at the SFU).
        let live = Set(peers.map(\.session))
        receiving = receiving.filter { live.contains($0.key) }
        attempts = attempts.filter { live.contains($0.key) }
        Task { await sync() }
    }

    // MARK: - Connecting

    private func connect() {
        guard let room = plan.room else { return }
        state = .connecting
        // The mic can't start in the background (sharing the link in another app): on return.
        guard UIApplication.shared.applicationState != .background else { return }
        let engine = VoiceEngine()
        self.engine = engine
        Task { await connect(engine, to: room) }
    }

    private func connect(_ engine: VoiceEngine, to room: VoicePlan.Room) async {
        // Without the mic we still listen: the others are heard straight away.
        let allowed = await AVAudioApplication.requestRecordPermission()
        await closing?.value
        guard self.engine === engine else { return }
        if micDenied == allowed { micDenied = !allowed }
        if micDenied { isMuted = true }
        do {
            let (offer, mid) = try await engine.open(muted: isMuted) { [weak self] event in
                Task { @MainActor in self?.engineEvent(event, from: engine) }
            }
            SoundManager.shared.audioSessionChanged()
            guard self.engine === engine else { return await engine.close() }
            let reply = try await post(room.code, "publish", ["offer": offer, "mid": mid, "member": room.member])
            guard self.engine === engine else { return }
            guard let session = reply["session"] as? String, let answer = reply["answer"] as? String
            else { throw VoiceError.server(nil) }
            try await engine.accept(answer: answer)
            guard self.engine === engine else { return }
            self.session = session
            state = .on
            // Muted or silenced while connecting.
            await engine.setMuted(isMuted)
            startLevelTimer()
            Self.log.notice("Voice: on in \(room.code, privacy: .public)")
            await sync()
        } catch {
            guard self.engine === engine else { return }
            connectionProblem(error)
        }
    }

    private func engineEvent(_ event: VoiceEngine.Event, from engine: VoiceEngine) {
        guard self.engine === engine else { return }
        switch event {
        case .connected:
            Self.log.notice("Voice: connected")
            plan.connected()
        case .failed: connectionProblem(VoiceError.server(nil))
        case .receiving: applyHearing()
        }
    }

    /// Couldn't connect, or lost it: again in a moment, as long as we're in the room.
    private func connectionProblem(_ error: Error) {
        disconnect()
        if case VoiceError.unavailable = error {
            Self.log.notice("Voice: off on the relay")
            state = .failed
            return
        }
        guard let delay = plan.failed() else {
            Self.log.error("Voice: gave up: \(String(describing: error), privacy: .public)")
            state = .failed
            return
        }
        Self.log.error("Voice: problem, again in \(delay, privacy: .public)s: \(String(describing: error), privacy: .public)")
        state = .connecting
        reconnect = Task {
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self.reconnect = nil
            self.connect()
        }
    }

    /// Back in the app: iOS took the mic away, or voice waited for us.
    private func becameActive() {
        guard plan.room != nil else { return }
        if let engine {
            Task {
                await engine.activateAudio()
                SoundManager.shared.audioSessionChanged()
            }
        } else if reconnect == nil, state == .connecting {
            connect()
        }
    }

    private func disconnect() {
        reconnect?.cancel()
        reconnect = nil
        retry?.cancel()
        retry = nil
        levelTimer?.invalidate()
        levelTimer = nil
        if someoneTalking {
            someoneTalking = false
            SoundManager.shared.setDucked(false)
        }
        session = nil
        receiving = [:]
        attempts = [:]
        needsSync = false
        guard let engine else { return }
        self.engine = nil
        let earlier = closing
        closing = Task {
            await earlier?.value
            await engine.close()
            SoundManager.shared.audioSessionChanged()
        }
    }

    // MARK: - Hearing the others

    /// Hear everyone in voice we don't hear yet. One SDP exchange at a time.
    private func sync() async {
        guard !isSyncing else {
            needsSync = true
            return
        }
        isSyncing = true
        defer {
            isSyncing = false
            // Voice reconnected while the old exchange was finishing.
            if needsSync { Task { await self.sync() } }
        }
        repeat {
            needsSync = false
            guard state == .on, let code = plan.room?.code, let session, let engine else { return }
            let wanted = peers.map(\.session).filter { $0 != session && receiving[$0] == nil }
            guard !wanted.isEmpty else { return }
            var offered = false
            do {
                let reply = try await post(code, "subscribe", ["session": session, "publishers": wanted])
                guard self.engine === engine else { continue }
                for track in reply["tracks"] as? [[String: String]] ?? [] {
                    if let publisher = track["session"], let mid = track["mid"], peers.contains(where: { $0.session == publisher }) {
                        receiving[publisher] = mid
                        attempts[publisher] = nil
                    }
                }
                if let offer = reply["offer"] as? String {
                    offered = true
                    let answer = try await engine.answer(to: offer)
                    guard self.engine === engine else { continue }
                    _ = try await post(code, "answer", ["session": session, "answer": answer])
                    guard self.engine === engine else { continue }
                }
                let missing = wanted.filter { receiving[$0] == nil }
                if missing.isEmpty {
                    Self.log.notice("Voice: hearing \(self.receiving.count, privacy: .public)")
                } else {
                    Self.log.notice("Voice: \(missing.count) not ready yet, asking again")
                    askAgain(for: missing)
                }
                applyHearing()
            } catch {
                guard self.engine === engine else { continue }
                if offered {
                    // Half-way through an exchange: only a new connection sorts that out.
                    connectionProblem(error)
                } else if case VoiceError.server(403) = error {
                    // The room no longer has our session.
                    connectionProblem(error)
                } else {
                    Self.log.error("Voice: couldn't hear others: \(String(describing: error), privacy: .public)")
                    askAgain(for: wanted)
                }
                return
            }
        } while needsSync
    }

    /// Again in a moment, a little later each time (0.5 s up to 5 s), while they're in voice.
    private func askAgain(for publishers: [String]) {
        for publisher in publishers { attempts[publisher, default: 0] += 1 }
        guard retry == nil else { return }
        let delay = min(5.0, 0.5 * Double(attempts.values.max() ?? 1))
        retry = Task {
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self.retry = nil
            await self.sync()
        }
    }

    /// Who we hear, and how loud.
    private func applyHearing() {
        guard let engine else { return }
        let volume = AppSettings.shared.voiceVolume
        let silencedMids = silencedMids()
        Task { await engine.setHearing(volume: volume, silenced: silencedMids) }
    }

    private func silencedMids() -> Set<String> {
        let silencedSessions = Set(peers.filter { silenced.contains($0.member) }.map(\.session))
        return Set(receiving.filter { silencedSessions.contains($0.key) }.map(\.value))
    }

    // MARK: - Who's talking

    private func startLevelTimer() {
        levelTimer?.invalidate()
        levelTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.readLevels() }
        }
    }

    /// Anyone we hear above room noise. Levels are read after our voice volume is applied.
    private func readLevels() async {
        let volume = AppSettings.shared.voiceVolume
        guard let engine, !receiving.isEmpty, volume > 0 else {
            updateTalking(loud: false)
            return
        }
        let loudest = await engine.loudest(except: silencedMids())
        guard self.engine === engine else { return }
        updateTalking(loud: loudest > Self.talkLevel * volume)
    }

    private func updateTalking(loud: Bool) {
        let now = ProcessInfo.processInfo.systemUptime
        if loud { lastHeardTalk = now }
        let talking = now - lastHeardTalk < Self.talkHold
        guard talking != someoneTalking else { return }
        someoneTalking = talking
        SoundManager.shared.setDucked(talking)
    }

    // MARK: - Relay calls

    /// POST /v1/rooms/<code>/voice/<action> with our token; once more with a new token on 401.
    private func post(_ code: String, _ action: String, _ body: [String: Any]) async throws -> [String: Any] {
        var request = URLRequest(url: RelayConfig.baseURL.appending(path: "v1/rooms/\(code)/voice/\(action)"), timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        for attempt in 0..<2 {
            request.setValue("Bearer \(try await PlayerIdentity.shared.token())", forHTTPHeaderField: "Authorization")
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            switch status {
            case 200: return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
            case 401 where attempt == 0: PlayerIdentity.shared.tokenRejected()
            case 503: throw VoiceError.unavailable
            default: throw VoiceError.server(status)
            }
        }
        throw VoiceError.server(401)
    }
}
