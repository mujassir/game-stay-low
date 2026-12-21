import AVFoundation
import Foundation
import os
import WebRTC

/// Someone in a relay room's voice chat: their game id and the SFU session with their mic.
struct VoicePeer: Codable, Equatable, Hashable {
    let member: String
    let session: String
}

/// Voice chat for an online game (#63), through Cloudflare Realtime: one WebRTC connection
/// to the SFU sends our microphone and receives everyone else's. The relay makes the SFU
/// calls and checks that only players in the room talk and listen; the room tells everyone
/// who is in voice (`peersChanged`). On by default once a team forms online; the mic
/// button in play mutes. Music ducks while someone talks.
@MainActor
final class VoiceChat: NSObject, ObservableObject {
    static let shared = VoiceChat()
    private static let log = Logger(subsystem: "com.mujassir.staylow", category: "voice")

    enum State: Equatable {
        case off
        case connecting
        case on
        /// Couldn't start or lost the connection: shown once, then off.
        case failed(String)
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

    private var code: String?
    private var member: String?
    private var factory: RTCPeerConnectionFactory?
    private var connection: RTCPeerConnection?
    private var mic: RTCAudioTrack?
    private var session: String?
    /// Everyone in voice, from the room.
    private var peers: [VoicePeer] = []
    /// Publisher session → our receiving mid.
    private var receiving: [String: String] = [:]
    /// Publisher session → times asked without getting their track. A teammate who has
    /// only just published isn't ready at the SFU yet: we ask again shortly.
    private var attempts: [String: Int] = [:]
    private var retry: Task<Void, Never>?
    private static let maxAttempts = 12
    private var isSyncing = false
    private var needsSync = false
    private var gathered: CheckedContinuation<Void, Never>?

    private static let iceServers = ["stun:stun.cloudflare.com:3478"]

    var isActive: Bool { state == .on || state == .connecting }

    // MARK: - Turning it on and off

    /// Join the voice chat of relay room `code` as game player `member`.
    func start(code: String, member: String) {
        guard !isActive else { return }
        self.code = code
        self.member = member
        state = .connecting
        Task { await connect() }
    }

    /// Leave voice: tells the room, closes the connection.
    func stop() {
        guard isActive || connection != nil else {
            if case .failed = state { state = .off }
            return
        }
        if let code, session != nil {
            let request = post(code: code, action: "leave", body: [:])
            Task { _ = try? await request() }
        }
        tearDown()
        state = .off
    }

    /// The relay room closed or changed: voice ends with it (the room drops us anyway).
    func roomClosed() {
        tearDown()
        if state != .off { state = .off }
        peers = []
        inVoice = []
    }

    func setMuted(_ muted: Bool) {
        guard !micDenied else { return }
        isMuted = muted
        mic?.isEnabled = !muted
    }

    /// Stop (or start again) hearing one player, on this phone only.
    func setSilenced(_ member: String, _ silenced: Bool) {
        if silenced { self.silenced.insert(member) } else { self.silenced.remove(member) }
        applySilenced()
    }

    /// The voice volume from Settings, for everyone we hear.
    func applyVolume() {
        for transceiver in connection?.transceivers ?? [] {
            (transceiver.receiver.track as? RTCAudioTrack)?.source.volume = AppSettings.shared.voiceVolume
        }
    }

    // MARK: - From the room

    func peersChanged(_ peers: [VoicePeer]) {
        self.peers = peers
        inVoice = Set(peers.map(\.member))
        guard state == .on else { return }
        // Gone from voice: drop them from what we hear (their track ends at the SFU).
        let live = Set(peers.map(\.session))
        for gone in receiving.keys where !live.contains(gone) {
            receiving[gone] = nil
        }
        Task { await sync() }
    }

    // MARK: - WebRTC

    private func connect() async {
        // Without the mic we still listen: the others are heard straight away.
        micDenied = !(await AVAudioApplication.requestRecordPermission())
        if micDenied { isMuted = true }
        guard state == .connecting, let code, let member else { return }
        configureAudio()
        RTCInitializeSSL()
        let factory = RTCPeerConnectionFactory()
        let config = RTCConfiguration()
        config.iceServers = [RTCIceServer(urlStrings: Self.iceServers)]
        config.sdpSemantics = .unifiedPlan
        config.bundlePolicy = .maxBundle
        let constraints = RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil)
        guard let connection = factory.peerConnection(with: config, constraints: constraints, delegate: self) else {
            fail("Voice chat couldn't start.")
            return
        }
        let mic = factory.audioTrack(with: factory.audioSource(with: constraints), trackId: "mic")
        mic.isEnabled = !isMuted
        let sendOnly = RTCRtpTransceiverInit()
        sendOnly.direction = .sendOnly
        guard let transceiver = connection.addTransceiver(with: mic, init: sendOnly) else {
            fail("Voice chat couldn't start.")
            return
        }
        self.factory = factory
        self.connection = connection
        self.mic = mic

        do {
            let offer = try await connection.makeOffer()
            try await connection.applyLocal(offer)
            await waitForCandidates()
            guard self.connection === connection, let local = connection.localDescription else { return }
            let reply = try await post(code: code, action: "publish", body: [
                "offer": local.sdp, "mid": transceiver.mid, "member": member
            ])()
            guard self.connection === connection,
                  let session = reply["session"] as? String, let answer = reply["answer"] as? String
            else { throw VoiceError.server }
            try await connection.applyRemote(RTCSessionDescription(type: .answer, sdp: answer))
            self.session = session
            state = .on
            startLevelTimer()
            Self.log.notice("Voice: on in \(code, privacy: .public)")
            await sync()
        } catch {
            guard self.connection === connection else { return }
            Self.log.error("Voice: couldn't start: \(error.localizedDescription, privacy: .public)")
            fail((error as? VoiceError)?.message ?? "Voice chat couldn't connect.")
        }
    }

    /// Hear everyone in voice we don't hear yet. One SDP exchange at a time.
    private func sync() async {
        guard !isSyncing else {
            needsSync = true
            return
        }
        isSyncing = true
        defer { isSyncing = false }
        repeat {
            needsSync = false
            guard state == .on, let code, let session, let connection else { return }
            let wanted = peers.map(\.session).filter {
                $0 != session && receiving[$0] == nil && attempts[$0, default: 0] < Self.maxAttempts
            }
            guard !wanted.isEmpty else { return }
            do {
                let reply = try await post(code: code, action: "subscribe", body: [
                    "session": session, "publishers": wanted
                ])()
                guard self.connection === connection else { return }
                for track in reply["tracks"] as? [[String: String]] ?? [] {
                    if let publisher = track["session"], let mid = track["mid"] {
                        receiving[publisher] = mid
                        attempts[publisher] = nil
                    }
                }
                let missing = wanted.filter { receiving[$0] == nil }
                if !missing.isEmpty {
                    for publisher in missing { attempts[publisher, default: 0] += 1 }
                    Self.log.notice("Voice: \(missing.count) not ready yet, asking again")
                    scheduleRetry()
                }
                if let offer = reply["offer"] as? String {
                    try await connection.applyRemote(RTCSessionDescription(type: .offer, sdp: offer))
                    let answer = try await connection.makeAnswer()
                    try await connection.applyLocal(answer)
                    await waitForCandidates()
                    guard self.connection === connection, let local = connection.localDescription else { return }
                    _ = try await post(code: code, action: "answer", body: [
                        "session": session, "answer": local.sdp
                    ])()
                }
                applySilenced()
            } catch {
                Self.log.error("Voice: couldn't hear others: \(error.localizedDescription, privacy: .public)")
                for publisher in wanted { attempts[publisher, default: 0] += 1 }
                scheduleRetry()
                return
            }
        } while needsSync
    }

    /// Again in a moment, a little later each time (0.5 s up to 3 s).
    private func scheduleRetry() {
        guard retry == nil else { return }
        let tries = attempts.values.max() ?? 1
        let delay = min(3.0, 0.5 * Double(tries))
        retry = Task { @MainActor in
            try? await Task.sleep(for: .seconds(delay))
            self.retry = nil
            guard !Task.isCancelled else { return }
            await self.sync()
        }
    }

    private func applySilenced() {
        guard let connection else { return }
        let bySession = Dictionary(peers.map { ($0.session, $0.member) }, uniquingKeysWith: { a, _ in a })
        for (publisher, mid) in receiving {
            guard let transceiver = connection.transceivers.first(where: { $0.mid == mid }) else { continue }
            let member = bySession[publisher]
            transceiver.receiver.track?.isEnabled = member.map { !silenced.contains($0) } ?? true
        }
        applyVolume()
    }

    /// Candidates gathered (or a second and a half gone): the SFU gets them in the SDP.
    private func waitForCandidates() async {
        guard connection?.iceGatheringState != .complete else { return }
        await withCheckedContinuation { continuation in
            gathered = continuation
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(1500))
                self.candidatesDone()
            }
        }
    }

    private func candidatesDone() {
        gathered?.resume()
        gathered = nil
    }

    private func fail(_ message: String) {
        tearDown()
        state = .failed(message)
    }

    private func tearDown() {
        candidatesDone()
        levelTimer?.invalidate()
        levelTimer = nil
        if someoneTalking {
            someoneTalking = false
            SoundManager.shared.setDucked(false)
        }
        connection?.close()
        connection = nil
        mic = nil
        factory = nil
        session = nil
        receiving = [:]
        attempts = [:]
        retry?.cancel()
        retry = nil
        restoreAudio()
    }

    // MARK: - Who's talking

    private func startLevelTimer() {
        levelTimer?.invalidate()
        levelTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.readLevels() }
        }
    }

    /// Incoming audio levels from WebRTC's stats: anyone we hear above room noise.
    private func readLevels() {
        guard let connection, !receiving.isEmpty else {
            updateTalking(loud: false)
            return
        }
        let silencedMids = silencedMids()
        // Levels are read after our voice volume is applied.
        let volume = AppSettings.shared.voiceVolume
        guard volume > 0 else {
            updateTalking(loud: false)
            return
        }
        let talkLevel = Self.talkLevel * volume
        connection.statistics { [weak self] report in
            var loud = false
            for stat in report.statistics.values where stat.type == "inbound-rtp" {
                guard (stat.values["kind"] as? String) == "audio",
                      let level = (stat.values["audioLevel"] as? NSNumber)?.doubleValue,
                      !silencedMids.contains(stat.values["mid"] as? String ?? "")
                else { continue }
                if level > talkLevel { loud = true }
            }
            Task { @MainActor in self?.updateTalking(loud: loud) }
        }
    }

    private func silencedMids() -> Set<String> {
        let silencedSessions = Set(peers.filter { silenced.contains($0.member) }.map(\.session))
        return Set(receiving.filter { silencedSessions.contains($0.key) }.map(\.value))
    }

    private func updateTalking(loud: Bool) {
        let now = ProcessInfo.processInfo.systemUptime
        if loud { lastHeardTalk = now }
        let talking = now - lastHeardTalk < Self.talkHold
        guard talking != someoneTalking else { return }
        someoneTalking = talking
        SoundManager.shared.setDucked(talking)
    }

    // MARK: - Audio session

    /// Voice wants the mic and echo cancellation; game sounds keep playing alongside.
    private func configureAudio() {
        let config = RTCAudioSessionConfiguration.webRTC()
        config.category = AVAudioSession.Category.playAndRecord.rawValue
        config.mode = AVAudioSession.Mode.voiceChat.rawValue
        config.categoryOptions = [.defaultToSpeaker, .allowBluetoothHFP, .mixWithOthers]
        RTCAudioSessionConfiguration.setWebRTC(config)
        let session = RTCAudioSession.sharedInstance()
        session.lockForConfiguration()
        try? session.setConfiguration(config, active: true)
        session.unlockForConfiguration()
    }

    /// Back to the game's own setting (SoundManager): ambient, mixed with other audio.
    private func restoreAudio() {
        let session = RTCAudioSession.sharedInstance()
        session.lockForConfiguration()
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)
        session.unlockForConfiguration()
    }

    // MARK: - Relay calls

    enum VoiceError: Error {
        case server
        case refused(String)

        var message: String {
            switch self {
            case .server: return "Voice chat couldn't connect."
            case let .refused(reason): return reason
            }
        }
    }

    /// POST /v1/rooms/<code>/voice/<action> with our token; once more with a new token on 401.
    private func post(code: String, action: String, body: [String: Any]) -> () async throws -> [String: Any] {
        let url = RelayConfig.baseURL.appending(path: "v1/rooms/\(code)/voice/\(action)")
        let payload = (try? JSONSerialization.data(withJSONObject: body)) ?? Data("{}".utf8)
        return {
            for attempt in 0..<2 {
                let token = try await PlayerIdentity.shared.token()
                var request = URLRequest(url: url, timeoutInterval: 15)
                request.httpMethod = "POST"
                request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.httpBody = payload
                let (data, response) = try await URLSession.shared.data(for: request)
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
                if status == 401, attempt == 0 {
                    PlayerIdentity.shared.tokenRejected()
                    continue
                }
                if status == 503 { throw VoiceError.refused("Voice chat isn't available yet.") }
                guard status == 200 else { throw VoiceError.server }
                return json
            }
            throw VoiceError.server
        }
    }
}

extension VoiceChat: RTCPeerConnectionDelegate {
    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCIceGatheringState) {
        guard newState == .complete else { return }
        Task { @MainActor in self.candidatesDone() }
    }

    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCPeerConnectionState) {
        guard newState == .failed else { return }
        Task { @MainActor in
            guard self.connection === peerConnection else { return }
            Self.log.error("Voice: connection failed")
            self.fail("Voice chat lost its connection.")
        }
    }

    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didChange stateChanged: RTCSignalingState) {}
    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didAdd stream: RTCMediaStream) {}
    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didRemove stream: RTCMediaStream) {}
    nonisolated func peerConnectionShouldNegotiate(_ peerConnection: RTCPeerConnection) {}
    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCIceConnectionState) {}
    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didGenerate candidate: RTCIceCandidate) {}
    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didRemove candidates: [RTCIceCandidate]) {}
    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didOpen dataChannel: RTCDataChannel) {}
    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didStartReceivingOn transceiver: RTCRtpTransceiver) {
        Task { @MainActor in self.applySilenced() }
    }
}

/// The completion-handler calls, awaited.
private extension RTCPeerConnection {
    static let constraints = RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil)

    func makeOffer() async throws -> RTCSessionDescription {
        try await withCheckedThrowingContinuation { continuation in
            offer(for: Self.constraints) { sdp, error in
                if let sdp { continuation.resume(returning: sdp) } else { continuation.resume(throwing: error ?? VoiceChat.VoiceError.server) }
            }
        }
    }

    func makeAnswer() async throws -> RTCSessionDescription {
        try await withCheckedThrowingContinuation { continuation in
            answer(for: Self.constraints) { sdp, error in
                if let sdp { continuation.resume(returning: sdp) } else { continuation.resume(throwing: error ?? VoiceChat.VoiceError.server) }
            }
        }
    }

    func applyLocal(_ sdp: RTCSessionDescription) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            setLocalDescription(sdp) { error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            }
        }
    }

    func applyRemote(_ sdp: RTCSessionDescription) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            setRemoteDescription(sdp) { error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            }
        }
    }
}
