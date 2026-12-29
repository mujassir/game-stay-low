import XCTest
@testable import Stay_Low

/// Several phones in one test, playing online through a room in memory that follows the relay's
/// rules (Server/relay/src/room.ts). Every phone runs the app's real match engine and matchmaker.
/// Time stands still until `advance`.
@MainActor
final class MatchLab {
    final class Phone {
        let name: String
        let profile: String
        fileprivate(set) var match: NearbyMatch!
        /// Asked with +, as (player ID, code).
        var invited: [(id: String, code: String)] = []
        var takenBack: [String] = []
        var shared: [String] = []
        var gems = 0
        var ladderMatches: [LadderMatch] = []
        /// Safe landings on special bars, as the last match recorded them.
        var landings: [BarKind: Int] = [:]
        /// Career title and season tier this phone joins with; nil is an older version.
        var ladder: MatchBars.Player? = MatchBars.Player(career: 0, season: 0)
        var inviteError: Error?
        /// Why the relay turns this phone away: "noProfile", "suspended".
        var refusal: String?
        /// Never gets through to the relay.
        var isOffline = false
        /// Player IDs this phone blocked.
        var blocked: Set<String> = []
        /// Messages that reached this phone, newest last.
        var heard: [NetMsg] = []

        /// A version from before the relay copied balls to the other guests.
        var isOlder = false

        init(name: String, profile: String) {
            self.name = name
            self.profile = profile
        }
    }

    final class Relay: RelayClient {
        weak var lab: MatchLab?
        let phone: Phone
        var peer: String?
        var isIn = false
        /// No signal: nothing gets in or out, and nobody is told.
        var isSilent = false
        /// Messages arrive in order, as over the real connection: a late one holds up the rest.
        var lastArrival: TimeInterval = 0

        init(lab: MatchLab?, phone: Phone, code: String, role: Role, member: String) {
            self.lab = lab
            self.phone = phone
            super.init(code: code, role: role, member: member)
        }

        override func connect() { lab?.later { [weak lab] in lab?.enter(self) } }

        override func send(_ line: String, to peer: String? = nil) {
            guard isIn, !isSilent else { return }
            lab?.pass(line, from: self, to: peer)
        }

        override func kick(_ peer: String) {
            lab?.later { [weak lab] in
                guard self.isIn, let lab, let guest = lab.guests(self.code).first(where: { $0.peer == peer }) else { return }
                lab.turnOut(guest)
            }
        }

        override func close() {
            super.close()
            lab?.later { [weak lab] in lab?.gone(self) }
        }

        fileprivate func tell(_ event: Event) {
            guard !isSilent else { return }
            onEvent?(event)
        }

        fileprivate func ended(_ reason: String?) {
            isIn = false
            let handler = onEvent
            onEvent = nil
            handler?(.closed(reason: reason))
        }
    }

    private(set) var phones: [Phone] = []
    private(set) var clock: TimeInterval = 1_000
    /// How long each message takes, for performance tests.
    var delay: () -> TimeInterval = { 0 }
    var courseSeed: UInt64 = 1
    private(set) var messages = 0
    /// Messages the phones sent into the relay, which is what the server is billed for.
    private(set) var sent = 0
    private(set) var bytes = 0

    private var queue: [(at: TimeInterval, order: Int, action: () -> Void)] = []
    private var timers: [(at: TimeInterval, action: @MainActor () -> Void)] = []
    private var order = 0
    private var hosts: [String: Relay] = [:]
    private var guestsByCode: [String: [Relay]] = [:]
    private var peers = 0
    private static let ids = Array("ABCDEFGHJKMNPQRSTUVWXYZ23456789")

    func phone(_ name: String) -> Phone {
        // Player IDs like the relay's: eight letters and digits.
        let digits = Self.ids[phones.count % Self.ids.count]
        let phone = Phone(name: name, profile: "7KQ4M2X\(digits)")
        let suite = "lab-\(UUID().uuidString)"
        var services = NearbyMatch.Services()
        services.makeRelay = { [weak self] in Relay(lab: self, phone: phone, code: $0, role: $1, member: $2) }
        services.now = { [weak self] in self?.clock ?? 0 }
        services.after = { [weak self] delay, action in
            guard let self else { return }
            self.timers.append((self.clock + delay, action))
        }
        services.sendInvite = { id, code in
            if let error = phone.inviteError { throw error }
            phone.invited.append((id, code))
        }
        services.takeBackInvite = { phone.takenBack.append($0) }
        services.share = { phone.shared.append($0) }
        services.seed = { [weak self] in self?.courseSeed ?? 1 }
        services.giveGems = { phone.gems += $0 }
        services.recordMatch = { match, landings in
            phone.ladderMatches.append(match)
            phone.landings = landings
        }
        services.ladder = { phone.ladder }
        services.defaults = UserDefaults(suiteName: suite)!
        services.usesVoice = false
        services.searchesNearby = false
        services.name = name
        phone.match = NearbyMatch(services: services)
        UserDefaults.standard.removePersistentDomain(forName: suite)
        phones.append(phone)
        return phone
    }

    // MARK: - Time and delivery

    fileprivate func later(to target: Relay? = nil, _ action: @escaping () -> Void) {
        order += 1
        let arrival = max(clock + delay(), target?.lastArrival ?? 0)
        target?.lastArrival = arrival
        queue.append((arrival, order, action))
    }

    /// Delivers everything on its way (up to now, with a delay set).
    func settle() {
        while let next = queue.indices.min(by: { (queue[$0].at, queue[$0].order) < (queue[$1].at, queue[$1].order) }),
              queue[next].at <= clock {
            queue.remove(at: next).action()
        }
    }

    /// Also lets invites, which are async, go out.
    func settleAsync() async {
        for _ in 0..<6 {
            settle()
            for _ in 0..<4 { await Task.yield() }
        }
        settle()
    }

    func advance(_ seconds: TimeInterval, step: TimeInterval = 0.25) {
        let end = clock + seconds
        while clock < end - 0.0001 {
            clock = min(end, clock + step)
            settle()
            let due = timers.filter { $0.at <= clock }
            timers.removeAll { $0.at <= clock }
            due.forEach { $0.action() }
            phones.forEach { $0.match.beat() }
            settle()
        }
    }

    // MARK: - The room, as in room.ts

    fileprivate func guests(_ code: String) -> [Relay] { guestsByCode[code] ?? [] }

    func relay(of phone: Phone) -> Relay? {
        (Array(hosts.values) + guestsByCode.values.flatMap { $0 }).last { $0.phone === phone && $0.isIn }
    }

    /// The phone loses its connection without a word.
    func goSilent(_ phone: Phone) { relay(of: phone)?.isSilent = true }

    /// The phone's connection breaks and both ends know.
    func cut(_ phone: Phone) {
        guard let relay = relay(of: phone) else { return }
        gone(relay)
        relay.ended(nil)
        settle()
    }

    private func enter(_ relay: Relay) {
        guard relay.onEvent != nil else { return }
        if relay.phone.isOffline {
            relay.ended("Couldn't reach the Stay Low server. Check your internet connection.")
            return
        }
        func refuse(_ error: String) {
            relay.tell(.refused(error))
            relay.ended(nil)
        }
        if let refusal = relay.phone.refusal { return refuse(refusal) }
        if relay.role == .host {
            if let old = hosts[relay.code] {
                guard old.phone === relay.phone else { return refuse("taken") }
                guests(relay.code).forEach(turnOut)
                old.isIn = false
            }
            hosts[relay.code] = relay
            relay.isIn = true
            relay.tell(.hosting)
            return
        }
        guard let host = hosts[relay.code] else { return refuse("notFound") }
        let others = guests(relay.code)
        guard others.count < 3 else { return refuse("full") }
        let apart = ([host] + others).contains {
            $0.phone.blocked.contains(relay.phone.profile) || relay.phone.blocked.contains($0.phone.profile)
        }
        guard !apart else { return refuse("unavailable") }
        peers += 1
        relay.peer = "g\(peers)"
        relay.isIn = true
        guestsByCode[relay.code, default: []].append(relay)
        relay.tell(.welcome(peer: relay.peer!))
        host.tell(.join(peer: relay.peer!, copies: !host.phone.isOlder && !relay.phone.isOlder))
        let everyone = [host] + guests(relay.code)
        let ids = Dictionary(everyone.map { ($0.member, $0.phone.profile) }) { $1 }
        everyone.forEach { $0.tell(.players(ids)) }
    }

    fileprivate func turnOut(_ guest: Relay) {
        guestsByCode[guest.code]?.removeAll { $0 === guest }
        guard guest.isIn else { return }
        guest.tell(.hostLeft)
        guest.ended(nil)
    }

    fileprivate func gone(_ relay: Relay) {
        guard relay.isIn else { return }
        relay.isIn = false
        if relay.role == .host {
            guard hosts[relay.code] === relay else { return }
            hosts[relay.code] = nil
            guests(relay.code).forEach(turnOut)
        } else {
            guestsByCode[relay.code]?.removeAll { $0 === relay }
            hosts[relay.code]?.tell(.left(peer: relay.peer!))
        }
    }

    fileprivate func pass(_ line: String, from sender: Relay, to peer: String?) {
        sent += 1
        let host = hosts[sender.code]
        var targets = sender.role == .guest ? [host].compactMap { $0 }
            : guests(sender.code).filter { peer == nil || $0.peer == peer }
        if sender.role == .guest, let host, !host.phone.isOlder,
           let message = try? NetMsg.decode(line: Data(line.utf8)), message.isBall, message.sender == sender.member {
            targets += guests(sender.code).filter { $0 !== sender && !$0.phone.isOlder }
        }
        for target in targets {
            messages += 1
            bytes += line.utf8.count
            later(to: target) {
                guard target.isIn, !target.isSilent else { return }
                if let message = try? NetMsg.decode(line: Data(line.utf8)) { target.phone.heard.append(message) }
                target.tell(.line(peer: target.role == .host ? sender.peer : nil, line))
            }
        }
    }

    // MARK: - Shortcuts

    /// A game with these phones in its lobby; the first is the captain.
    @discardableResult
    func team(_ names: String...) -> [Phone] {
        let team = names.map(phone)
        team[0].match.matchmaker.createGame()
        settle()
        for guest in team.dropFirst() { join(guest, team[0]) }
        return team
    }

    func join(_ guest: Phone, _ captain: Phone) {
        guest.match.matchmaker.join(code: captain.match.hostCode ?? "")
        settle()
    }

    /// Everyone Ready, and the captain starts.
    func start(_ team: [Phone], _ mode: MatchMode = .survive) {
        team[0].match.setMode(mode)
        settle()
        for guest in team.dropFirst() where !guest.match.isReady { guest.match.toggleReady() }
        settle()
        team[0].match.startNow()
        settle()
    }

    /// This phone's run ends, as the game scene reports it. The last one in then ends too, as the
    /// scene does on `endMatchLastStanding`.
    func end(_ phone: Phone, score: Int, at elapsed: Double, bars: Int = 20, progress: Int = 0, finished: Bool = false) {
        phone.match.localRunEnded(.init(score: score, elapsed: elapsed, atBottom: true, progress: progress, finished: finished), bars: bars)
        settle()
    }

    func ball(_ phone: Phone, score: Int, progress: Int = 0) {
        clock += 0.1
        phone.match.localBall(x: 0.5, y: 0, bar: 3, score: score, level: 1, progress: progress, elapsed: clock, screenX: 0.5, screenY: 0.5)
        settle()
    }
}
