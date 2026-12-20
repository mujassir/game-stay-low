import os
import Foundation
import GameKit
import Network
import UIKit

/// Play Nearby (#39): every phone on the page shows itself and lists the others over
/// Wi‑Fi, a Personal Hotspot or peer-to-peer. One player starts a game and picks the mode;
/// the others join it. It starts once everyone nearby has joined, or when the host taps
/// Start (#50).
///
/// Guests connect only to the host, which passes their news on. Each phone runs its own
/// ball on the same seeded course; only small messages go between them, so lag can make
/// a ghost jitter but never decides a result.
@MainActor
final class NearbyMatch: ObservableObject {
    static let shared = NearbyMatch()
    static let serviceType = "_staylow._tcp"

    enum Phase: Equatable {
        case idle
        /// The games and players nearby.
        case discovering
        /// Started a game: picking the mode before opening it.
        case setup
        /// Hosting an open game, waiting for players.
        case hostLobby
        case joining(name: String)
        /// Joined someone's game, waiting for it to start.
        case guestLobby
        /// In a run, or out and waiting for the others to finish.
        case playing
        case results
    }

    enum Problem: Equatable {
        case permissionDenied
        case versionMismatch
        case connectionLost
        case hostLeft
        case refused(String)
        case failed(String)
    }

    /// Another phone with Play Nearby open, and what it's doing.
    struct NearbyPlayer: Identifiable, Equatable {
        enum Status: Equatable {
            case free
            /// Stay Low open on another screen: can be asked, isn't waited for.
            case away
            case settingUp
            case hosting(mode: MatchMode, count: Int)
            case inGame(hostID: String)
            case playing
        }

        let id: String
        let name: String
        let status: Status
        let endpoint: NWEndpoint
    }

    /// An open game nearby.
    struct NearbyGame: Identifiable, Equatable {
        let id: String
        let hostName: String
        let mode: MatchMode
        let playerNames: [String]
        let isFull: Bool
        let endpoint: NWEndpoint
    }

    /// Another player in the match.
    struct Opponent: Identifiable, Equatable {
        let id: String
        let name: String
        /// Place in the game, host first: picks the ball colour.
        let colorIndex: Int
        var score = 0
        var level = 1
        /// Race Sprints: rings or bars so far.
        var progress = 0
        var alive = true
        var result: MatchRunResult?
        /// Left or lost the connection.
        var gone = false
        var wantsRematch = false
        /// Tag Team: 0 or 1.
        var team = 0
        /// Tag Team: down, waiting for their partner.
        var rescue: Rescue?
    }

    /// Tag Team: a player who is down and the rings that bring them back.
    struct Rescue: Equatable {
        let need: Int
        /// The rescuer's ring count when it started.
        let startRings: Int
        /// Rings collected toward it so far (the downed phone's count).
        var got = 0

        var fraction: Double { need > 0 ? min(1, Double(got) / Double(need)) : 0 }
    }

    /// Someone asked this phone to join their game.
    struct Invite: Equatable {
        let hostID: String
        let hostName: String
        let mode: MatchMode
    }

    /// Host: where an Ask to Join stands.
    enum InviteState: Equatable {
        case asked
        case declined
        case noAnswer
    }

    @Published private(set) var phase: Phase = .idle {
        didSet { if phase != oldValue { refreshAdvertisement() } }
    }
    @Published var problem: Problem?
    @Published private(set) var players: [NearbyPlayer] = []
    /// The Wi‑Fi or hotspot this phone is on; names the game. Nil when iOS won't say.
    @Published private(set) var networkName: String?
    @Published private(set) var isHost = false
    @Published private(set) var mode: MatchMode = .survive
    /// Who's in the game, host first, this phone included.
    @Published private(set) var members: [MatchPlayer] = [] {
        didSet { if members != oldValue { refreshAdvertisement() } }
    }
    /// No word from a phone for a moment.
    @Published private(set) var reconnecting = false

    @Published private(set) var opponents: [Opponent] = []
    @Published private(set) var myResult: MatchRunResult?
    /// Team members who tapped Ready (the captain doesn't need to).
    @Published private(set) var readyIDs: Set<String> = []
    /// Tag Team: this phone's player is down, waiting for the partner.
    @Published private(set) var myRescue: Rescue?
    /// Tag Team: the run so far when this player went down.
    private var downResult: MatchRunResult?
    private var rescueTimer: Timer?
    /// Tag Team: rescues this player has had; each costs more.
    private var rescuesUsed = 0
    /// Tag Team: rescues on this player's team this match (either partner brought back).
    @Published private(set) var teamRescues = 0
    /// Tag Team: gems for the team score (in `gemsWon` too).
    @Published private(set) var teamGemsWon = 0
    /// Tag Team: revives this player made as the rescuer, and the gems they earned
    /// (given right away; in `gemsWon` too).
    private var rescuesMade = 0
    @Published private(set) var rescueGemsWon = 0
    /// This player's rings (Tag Team) or race progress, from the last ball report.
    @Published private(set) var myProgress = 0
    @Published private(set) var outcome: MatchOutcome?
    @Published private(set) var place = 1
    @Published private(set) var gemsWon = 0
    /// Bars this player cleared in the run (win gems need `MatchRules.winGemMinBars`).
    private var myBars = 0
    /// Won, but cleared too few bars for the win gems.
    @Published private(set) var winGemsMissed = false
    @Published private(set) var meWantsRematch = false
    /// The host left a game of three or more: it can't be finished.
    @Published private(set) var cancelled = false
    /// An Ask to Join waiting for Join or Cancel.
    @Published private(set) var pendingInvite: Invite?
    /// Host: players asked to join, by id.
    @Published private(set) var invites: [String: InviteState] = [:]
    /// Team member: nearby players we asked the captain to invite.
    @Published private(set) var askedCaptain: Set<String> = []
    /// Out of the run, watching the others with the panel tucked away.
    @Published private(set) var watching = false
    /// Out of the run, on Play Nearby while the match goes on underneath.
    @Published private(set) var lobbyOpen = false

    @Published var playerName: String {
        didSet { UserDefaults.standard.set(playerName, forKey: Self.nameKey) }
    }

    var isInMatch: Bool { phase == .playing || phase == .results }

    weak var session: GameSession?

    private static let nameKey = "nearby.playerName"
    /// Opened Play Nearby before, so Local Network was already asked about.
    private static let usedKey = "nearby.used"
    private static let startDelay: TimeInterval = 3
    private static let ballInterval: TimeInterval = 1.0 / 15
    /// DNS-SD "policy denied": the Local Network permission is off.
    private static let policyDenied: Int32 = -65570

    /// One connection: to the host (guest), or to one guest (host). Nearby phones use a
    /// network connection; Game Center friends a player in the Game Center match.
    @MainActor
    /// Which way each player is connected, for testing: `log stream --predicate 'subsystem == "StayLow"'`.
    private static let log = Logger(subsystem: "StayLow", category: "match")

    private static func route(_ link: Link) -> String {
        if link.relay != nil { return "relay (internet)" }
        return link.onlinePlayer != nil ? "Game Center (internet)" : "nearby (Wi-Fi / hotspot / peer-to-peer)"
    }

    private final class Link {
        let connection: NWConnection?
        let onlinePlayer: GKPlayer?
        /// Over the relay (#62): this phone's room socket.
        let relay: RelayClient?
        /// Captain over the relay: the guest's id in the room. Nil on a guest's link to the captain.
        let relayPeer: String?
        /// Online: joined from the captain's invite, so Ready straight away.
        var autoReady = false
        var buffer = Data()
        var lastHeard: TimeInterval
        var lastPingSent: TimeInterval = 0
        var bestRTT: TimeInterval?
        /// The player on the other end, once they said hello.
        var peerID: String?
        /// Host: opened to ask this player to join.
        var invitedID: String?
        /// We opened it (to join or ask), rather than took it in.
        let outgoing: Bool

        init(_ connection: NWConnection, outgoing: Bool) {
            self.connection = connection
            onlinePlayer = nil
            relay = nil
            relayPeer = nil
            self.outgoing = outgoing
            lastHeard = ProcessInfo.processInfo.systemUptime
        }

        init(online player: GKPlayer) {
            connection = nil
            onlinePlayer = player
            relay = nil
            relayPeer = nil
            outgoing = false
            lastHeard = ProcessInfo.processInfo.systemUptime
        }

        init(relay: RelayClient, peer: String?) {
            connection = nil
            onlinePlayer = nil
            self.relay = relay
            relayPeer = peer
            outgoing = peer == nil
            lastHeard = ProcessInfo.processInfo.systemUptime
        }

        func isOnline(_ player: GKPlayer) -> Bool {
            onlinePlayer?.gamePlayerID == player.gamePlayerID
        }
    }

    private var listener: NWListener?
    private var browser: NWBrowser?
    private var links: [Link] = []
    /// Online with Game Center friends: the match connecting us.
    private var onlineMatch: GKMatch?
    /// Online guest: the host's id until its lobby names it.
    private static let onlineHostPrefix = "gc:"
    /// Over the relay: this phone's socket to the room, as captain or guest (#62).
    private var relay: RelayClient?
    /// Relay guest: the captain's id until its lobby names it.
    private static let relayHostID = "relay:captain"
    /// Captain: the room code is new (not our own link reopened), so a code someone else
    /// holds can be swapped for another.
    private var relayCodeIsFresh = false
    /// Captain: the code friends enter to join (shared on WhatsApp and the like).
    @Published private(set) var hostCode: String? {
        didSet { if let hostCode { rememberOwnCode(hostCode) } }
    }
    /// Join with Code: the code this phone is looking for.
    @Published private(set) var joinCode: String?
    private(set) var hostID = ""
    /// The connection an Ask to Join came in on; Join answers on it.
    private var inviteLink: Link?
    private static let inviteTimeout: TimeInterval = 30
    private var lastBallSent: TimeInterval = 0
    /// The app is on its menus: show this phone to hosts nearby so they can Ask to Join.
    private var presenceWanted = false
    private var heartbeat: Timer?
    private var backgroundedAt: Date?
    /// iOS stopped local networking (often while in the background): start it again on return.
    private var needsNetworkRestart = false
    private let networkLookup = NetworkName()
    /// Tells this phone apart in the nearby list, so it never lists itself.
    let myID = String(UUID().uuidString.prefix(8))

    private init() {
        playerName = UserDefaults.standard.string(forKey: Self.nameKey) ?? ""
        let center = NotificationCenter.default
        center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.backgroundedAt = Date() }
        }
        center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.returnedToForeground() }
        }
    }

    /// The name other players see.
    var displayName: String {
        let trimmed = playerName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return String(trimmed.prefix(24)) }
        let alias = GameCenterManager.shared.localPlayerAlias
        return alias.isEmpty ? "Player" : String(alias.prefix(24))
    }

    /// Open games nearby, with who has joined each.
    var games: [NearbyGame] {
        players.compactMap { host in
            guard case let .hosting(mode, count) = host.status else { return nil }
            let joined = players.filter { $0.status == .inGame(hostID: host.id) }.map(\.name)
            return NearbyGame(
                id: host.id,
                hostName: host.name,
                mode: mode,
                playerNames: [host.name] + joined,
                isFull: max(count, 1 + joined.count) >= MatchRules.maxPlayers,
                endpoint: host.endpoint
            )
        }
    }

    /// Host: Start Game, once someone has joined. Games never start by themselves.
    var canStart: Bool {
        guard isHost, phase == .hostLobby, everyoneReady else { return false }
        if let needed = mode.requiredPlayers { return members.count == needed }
        return members.count >= 2
    }

    /// Every team member tapped Ready.
    var everyoneReady: Bool {
        members.dropFirst().allSatisfy { readyIDs.contains($0.id) }
    }

    /// Team members still to tap Ready.
    var notReady: [MatchPlayer] {
        members.dropFirst().filter { !readyIDs.contains($0.id) }
    }

    /// Tag Team: this player's place in the game decides the team.
    var myIndex: Int {
        members.firstIndex { $0.id == myID } ?? 0
    }

    var myTeam: Int { MatchRules.team(ofIndex: myIndex, mode: mode) }

    /// Tag Team: the other player on this team.
    var partner: Opponent? {
        guard mode.isTeam else { return nil }
        return opponents.first { $0.team == myTeam }
    }

    /// Tag Team: the partner is playing (not down, out or gone).
    var partnerInRun: Bool {
        guard let partner else { return false }
        return partner.alive && partner.rescue == nil && !partner.gone
    }

    /// Tag Team: both partners are playing, so points count ×1.2.
    var bothInBonus: Bool {
        mode.isTeam && phase == .playing && myResult == nil && myRescue == nil && partnerInRun
    }

    /// Tag Team: tells the game whether points get the both-in bonus.
    private func refreshTeamBonus() {
        session?.scene?.setTeamBonus(mode.isTeam && phase == .playing && partnerInRun)
    }

    /// The host's name, for guests.
    var hostName: String {
        members.first?.name ?? ""
    }

    // MARK: - Finding players

    /// Play Nearby opened: show this phone to others and list everyone nearby.
    /// Asks for Location first (for the Wi‑Fi name), then Local Network, so the two
    /// prompts don't stack.
    func startDiscovery() {
        guard phase == .idle else { return }
        UserDefaults.standard.set(true, forKey: Self.usedKey)
        closeAll()
        resetGame()
        phase = .discovering
        networkLookup.fetch { [weak self] name in
            guard let self, self.phase == .discovering else { return }
            self.networkName = name
            self.startListener()
            self.startBrowser()
        }
    }

    /// Back out of Play Nearby.
    func stopDiscovery() {
        declineInvite()
        if !links.isEmpty {
            broadcast(.left(myID))
        }
        closeAll()
        resetGame()
        phase = .idle
        updatePresence()
    }

    /// Exit from a match: out of it and off Play Nearby, back to Home.
    func exitToHome() {
        let wasInMatch = isInMatch
        leave()
        stopDiscovery()
        // Back to Home even if the match was already gone (Exit must always work).
        if !wasInMatch {
            session?.requestMenu()
        }
    }

    /// On the menus (not in a run): stay visible so a host can Ask to Join.
    func setPresence(_ wanted: Bool) {
        guard wanted != presenceWanted else { return }
        presenceWanted = wanted
        updatePresence()
    }

    private func updatePresence() {
        guard phase == .idle else { return }
        // Earlier builds didn't keep usedKey; a saved Play Nearby name means it was opened.
        let used = UserDefaults.standard.bool(forKey: Self.usedKey)
            || UserDefaults.standard.object(forKey: Self.nameKey) != nil
        let should = presenceWanted && used && problem != .permissionDenied
        if should, listener == nil {
            startListener()
        } else if !should, listener != nil {
            declineInvite()
            closeAll()
        }
    }

    private func startListener() {
        do {
            let listener = try NWListener(using: Self.parameters())
            listener.service = advertisedService()
            listener.stateUpdateHandler = { [weak self] state in
                MainActor.assumeIsolated { self?.listenerChanged(state) }
            }
            listener.newConnectionHandler = { [weak self] connection in
                MainActor.assumeIsolated { self?.accept(connection) }
            }
            listener.start(queue: .main)
            self.listener = listener
        } catch {
            problem = .failed("Couldn't start Multiplayer.")
            closeAll()
            phase = .idle
        }
    }

    private func startBrowser() {
        let browser = NWBrowser(
            for: .bonjourWithTXTRecord(type: Self.serviceType, domain: nil),
            using: Self.parameters()
        )
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            MainActor.assumeIsolated { self?.updatePlayers(results) }
        }
        browser.stateUpdateHandler = { [weak self] state in
            MainActor.assumeIsolated { self?.browserChanged(state) }
        }
        browser.start(queue: .main)
        self.browser = browser
    }

    /// Our name, id and what we're doing, so others see games and who's in them.
    private func advertisedService() -> NWListener.Service {
        var txt = ["id": myID]
        switch phase {
        case .setup:
            txt["s"] = "setup"
        case .hostLobby:
            txt["s"] = "open"
            txt["m"] = mode.rawValue
            txt["n"] = "\(members.count)"
        case .joining, .guestLobby:
            txt["s"] = "in"
            txt["h"] = hostID
        case .playing, .results:
            txt["s"] = "play"
        case .idle:
            txt["s"] = "home"
        case .discovering:
            break
        }
        return NWListener.Service(name: displayName, type: Self.serviceType, domain: nil, txtRecord: NWTXTRecord(txt))
    }

    /// The name or game changed: update what nearby phones see.
    func refreshAdvertisement() {
        listener?.service = advertisedService()
    }

    // MARK: - Games

    /// Host a Game: pick the mode, then open it.
    func startGame() {
        if isInMatch {
            guard canStartNewGame else { return }
            leave()
        }
        guard phase == .discovering else { return }
        declineInvite()
        problem = nil
        mode = .survive
        phase = .setup
    }

    /// Back from picking the mode, before opening the game.
    func cancelSetup() {
        guard phase == .setup else { return }
        phase = .discovering
    }

    /// The captain picks the game; team members see it change.
    func setMode(_ mode: MatchMode) {
        guard phase == .setup || canPickGame else { return }
        self.mode = mode
        if phase == .hostLobby || phase == .results {
            broadcast(lobbyMessage)
        }
    }

    /// The captain, before the game or once a match is over (never mid-match).
    var canPickGame: Bool {
        isHost && (phase == .hostLobby || phase == .results)
    }

    private var lobbyMessage: NetMsg {
        .lobby(mode: mode, players: members, ready: members.map(\.id).filter { readyIDs.contains($0) })
    }

    var isReady: Bool { readyIDs.contains(myID) }

    /// Team member: Ready, or not.
    func toggleReady() {
        guard !isHost, phase == .guestLobby else { return }
        let ready = !isReady
        if ready { readyIDs.insert(myID) } else { readyIDs.remove(myID) }
        broadcast(.ready(from: myID, isReady: ready))
        Haptics.ui()
    }

    /// The + on a player: the first to add someone becomes captain of a new team
    /// (Classic picked), then asks them to join.
    func add(_ player: NearbyPlayer) {
        if isInMatch {
            guard canStartNewGame else { return }
            leave()
        }
        if phase == .discovering {
            declineInvite()
            problem = nil
            mode = .survive
            isHost = true
            hostID = myID
            readyIDs = []
            members = [MatchPlayer(id: myID, name: displayName)]
            phase = .hostLobby
            startHeartbeat()
        }
        invite(player)
    }

    /// Ready: the game shows up nearby for others to join.
    func openGame() {
        guard phase == .setup else { return }
        isHost = true
        hostID = myID
        members = [MatchPlayer(id: myID, name: displayName)]
        phase = .hostLobby
        startHeartbeat()
    }

    /// Join an open game nearby.
    func join(_ game: NearbyGame) {
        if isInMatch {
            guard canStartNewGame else { return }
            leave()
        }
        guard phase == .discovering, !game.isFull else { return }
        declineInvite()
        problem = nil
        isHost = false
        hostID = game.id
        members = []
        phase = .joining(name: game.hostName)
        let link = Link(NWConnection(to: game.endpoint, using: Self.parameters()), outgoing: true)
        links = [link]
        open(link)
        startHeartbeat()
    }

    /// Host: start with whoever has joined.
    func startNow() {
        guard canStart else { return }
        beginMatch(with: members)
    }

    /// Host: Ask to Join, sent straight to that phone.
    func invite(_ player: NearbyPlayer) {
        guard isHost, phase == .hostLobby, members.count < MatchRules.maxPlayers,
              invites[player.id] != .asked,
              !members.contains(where: { $0.id == player.id })
        else { return }
        let link = Link(NWConnection(to: player.endpoint, using: Self.parameters()), outgoing: true)
        link.invitedID = player.id
        links.append(link)
        invites[player.id] = .asked
        open(link)
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.inviteTimeout) { [weak self, weak link] in
            guard let self, let link, link.peerID == nil, self.links.contains(where: { $0 === link }) else { return }
            self.drop(link)
            self.invites[player.id] = .noAnswer
        }
    }

    /// Team member: the captain asks this nearby player to join (only the captain can).
    func askCaptainToAdd(_ player: NearbyPlayer) {
        guard !isHost, phase == .guestLobby, members.count < MatchRules.maxPlayers,
              !members.contains(where: { $0.id == player.id }),
              !askedCaptain.contains(player.id)
        else { return }
        broadcast(.addPlayer(from: myID, playerID: player.id))
        askedCaptain.insert(player.id)
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.inviteTimeout) { [weak self] in
            self?.askedCaptain.remove(player.id)
        }
    }

    /// Join, on an Ask to Join (from Play Nearby or any menu).
    func acceptInvite() {
        guard let invite = pendingInvite, let link = inviteLink,
              phase == .discovering || phase == .idle
        else { return }
        UserDefaults.standard.set(true, forKey: Self.usedKey)
        if browser == nil {
            // Asked from Home: Play Nearby's list, for after the match.
            startBrowser()
        }
        pendingInvite = nil
        inviteLink = nil
        problem = nil
        isHost = false
        hostID = invite.hostID
        members = []
        phase = .joining(name: invite.hostName)
        link.peerID = hostID
        link.lastHeard = ProcessInfo.processInfo.systemUptime
        send(.hello(id: myID, name: displayName, appVersion: WhatsNew.appVersion, protocolVersion: NetMsg.protocolVersion), on: link)
        send(.ping(ProcessInfo.processInfo.systemUptime), on: link)
        startHeartbeat()
    }

    /// Cancel, on an Ask to Join (or doing something else instead).
    func declineInvite() {
        guard pendingInvite != nil || inviteLink != nil else { return }
        pendingInvite = nil
        if let link = inviteLink {
            inviteLink = nil
            send(.decline, on: link)
            links.removeAll { $0 === link }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                link.connection?.cancel()
            }
        }
    }

    /// Out of the run: hide the panel and watch the others.
    func watch() {
        guard isInMatch else { return }
        watching = phase == .playing
        lobbyOpen = false
    }

    /// Out of the run: Play Nearby, with the match still going. With the captain gone the
    /// team is over: leave it and go to the Multiplayer list instead.
    func openLobby() {
        guard isInMatch else { return }
        if captainLeft {
            leave()
            listRequested += 1
            return
        }
        lobbyOpen = true
        watching = false
    }

    /// Team member: the captain left (or the match was called off), so the team can't play on.
    var captainLeft: Bool {
        guard !isHost else { return false }
        return cancelled || opponents.first { $0.id == hostID }?.gone == true
    }

    /// The menus should open the Multiplayer list.
    @Published private(set) var listRequested = 0

    /// From the lobby back to the match: watching, or its results.
    func showMatch() {
        lobbyOpen = false
        watching = phase == .playing
    }

    /// The panel again, from watching.
    func stopWatching() {
        watching = false
    }

    /// Still playing, apart from this phone.
    var playersStillIn: [Opponent] {
        opponents.filter { $0.result == nil && !$0.gone }
    }

    /// Leaving for another game is fine, except for a host whose guests can't finish
    /// without them (three or more players).
    var canStartNewGame: Bool {
        guard isInMatch, isHost, phase == .playing else { return true }
        return opponents.count < 2 || playersStillIn.isEmpty
    }

    /// Leave the game or match, back to the games nearby.
    func leave() {
        watching = false
        lobbyOpen = false
        let wasInMatch = isInMatch
        declineInvite()
        broadcast(.left(myID))
        closeLinks()
        resetGame()
        phase = listener != nil ? .discovering : .idle
        if wasInMatch {
            session?.requestMenu()
        }
    }

    /// Rematch from the results, or Ready in the lobby: out of the run while the
    /// others finish counts too.
    func requestRematch() {
        guard phase == .results || (phase == .playing && myResult != nil && myRescue == nil),
              canRematch, !meWantsRematch
        else { return }
        meWantsRematch = true
        broadcast(.rematch(from: myID))
        startRematchIfReady()
    }

    /// Back in the lobby after a match: everyone staying has tapped Ready.
    var everyoneWantsRematch: Bool {
        opponents.filter { !$0.gone }.allSatisfy(\.wantsRematch)
    }

    /// Someone is left to play, and the host is still here.
    var canRematch: Bool {
        guard !cancelled, opponents.contains(where: { !$0.gone }) else { return false }
        if let needed = mode.requiredPlayers, opponents.filter({ !$0.gone }).count + 1 < needed {
            return false
        }
        return isHost || opponents.first { $0.id == hostID }?.gone == false
    }

    private func startRematchIfReady() {
        guard isHost, phase == .results, meWantsRematch else { return }
        let staying = opponents.filter { !$0.gone }
        guard !staying.isEmpty, staying.allSatisfy(\.wantsRematch) else { return }
        let ids = Set(staying.map(\.id)).union([myID])
        beginMatch(with: members.filter { ids.contains($0.id) })
    }

    private func beginMatch(with players: [MatchPlayer]) {
        let seed = Course.newSeed()
        members = players
        broadcast(.start(seed: seed, mode: mode, startInMs: Int(Self.startDelay * 1000), players: players))
        startMatch(seed: seed, countdown: Self.startDelay)
    }

    private func startMatch(seed: UInt64, countdown: TimeInterval) {
        for link in links where link.peerID != nil {
            Self.log.notice("Match starting: \(link.peerID ?? "?", privacy: .public) via \(Self.route(link), privacy: .public)")
        }
        opponents = members.enumerated().compactMap { index, player in
            player.id == myID ? nil : Opponent(
                id: player.id,
                name: player.name,
                colorIndex: index,
                team: MatchRules.team(ofIndex: index, mode: mode)
            )
        }
        myResult = nil
        readyIDs = []
        myRescue = nil
        downResult = nil
        rescueTimer?.invalidate()
        rescueTimer = nil
        rescuesUsed = 0
        askedCaptain = []
        teamRescues = 0
        teamGemsWon = 0
        rescuesMade = 0
        rescueGemsWon = 0
        myProgress = 0
        outcome = nil
        place = 1
        gemsWon = 0
        myBars = 0
        winGemsMissed = false
        meWantsRematch = false
        cancelled = false
        watching = false
        lobbyOpen = false
        phase = .playing
        session?.scene?.prepareGhosts(opponents.map { ($0.id, $0.colorIndex) })
        session?.requestMatch(seed: seed, mode: mode, countdown: countdown)
        refreshTeamBonus()
    }

    // MARK: - From the game

    /// The ball, about 15 times a second while the run is on.
    func localBall(x: CGFloat, y: CGFloat, bar: Int?, score: Int, level: Int, progress: Int, elapsed: TimeInterval,
                   screenX: CGFloat, screenY: CGFloat) {
        guard phase == .playing, myResult == nil else { return }
        if progress != myProgress { myProgress = progress }
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastBallSent >= Self.ballInterval else { return }
        lastBallSent = now
        broadcast(.ball(from: myID, t: elapsed, x: Float(x), y: Float(y), bar: bar, score: score, level: level,
                        progress: progress, sx: Float(screenX), sy: Float(screenY)))
    }

    /// A full Burst: an attack on the leading player still in.
    func localBurst() {
        guard phase == .playing, myResult == nil else { return }
        let rivals = opponents.filter { $0.alive && !$0.gone && (!mode.isTeam || $0.team != myTeam) }
        guard let target = rivals.max(by: { $0.score < $1.score }) else { return }
        let attack = MatchAttack.allCases.randomElement() ?? .speedSpike
        let message = NetMsg.attack(from: myID, to: target.id, attack: attack)
        if isHost {
            if let link = links.first(where: { $0.peerID == target.id }) {
                send(message, on: link)
            }
        } else {
            // The host passes it on.
            broadcast(message)
        }
        session?.scene?.noteAttackSent(attack, to: opponents.count > 1 ? target.name : nil)
    }

    /// Tag Team: picked up a magnet or slowdown; the partner gets it too, at half the time.
    func localAssist(_ assist: MatchAssist, seconds: TimeInterval) {
        guard mode.isTeam, phase == .playing, myResult == nil, myRescue == nil,
              let partner, partnerInRun
        else { return }
        let message = NetMsg.assist(from: myID, to: partner.id, assist: assist, seconds: seconds * MatchAssist.share)
        if isHost {
            if let link = links.first(where: { $0.peerID == partner.id }) {
                send(message, on: link)
            }
        } else {
            // The host passes it on.
            broadcast(message)
        }
    }

    /// Tag Team: this player died. With a partner still playing they're down and can be
    /// rescued; otherwise the run is over. Returns true when down.
    func localDown(_ result: MatchRunResult) -> Bool {
        guard phase == .playing, myResult == nil, myRescue == nil, mode.isTeam,
              let partner, partner.alive, partner.rescue == nil, !partner.gone
        else { return false }
        let need = MatchRules.rescueCost(after: rescuesUsed)
        downResult = result
        myRescue = Rescue(need: need, startRings: partner.progress)
        // No deadline: down until the heart is full, or the partner is down too.
        broadcast(.down(from: myID, need: need, deadline: 0))
        return true
    }

    /// The downed phone decides: enough rings from the partner since going down.
    private func checkRescue() {
        guard var rescue = myRescue, let partner else { return }
        let got = max(0, min(rescue.need, partner.progress - rescue.startRings))
        if got != rescue.got {
            rescue.got = got
            myRescue = rescue
            broadcast(.rescueProgress(from: myID, got: got))
        }
        if got >= rescue.need {
            rescueTimer?.invalidate()
            rescueTimer = nil
            myRescue = nil
            downResult = nil
            rescuesUsed += 1
            teamRescues += 1
            broadcast(.revived(from: myID))
            session?.scene?.reviveInMatch()
        } else if !partner.alive || partner.gone || partner.rescue != nil {
            // No one left to collect rings (down at the same time counts too): out.
            rescueFailed()
        }
    }

    /// The partner went down too, or is out: this player is out.
    private func rescueFailed() {
        guard myRescue != nil else { return }
        rescueTimer?.invalidate()
        rescueTimer = nil
        myRescue = nil
        session?.scene?.endDownedRun()
    }

    /// This phone's run is over: died, Sprint time up, or forfeit.
    func localRunEnded(_ result: MatchRunResult, bars: Int) {
        guard phase == .playing, myResult == nil else { return }
        myBars = bars
        myRescue = nil
        rescueTimer?.invalidate()
        rescueTimer = nil
        myResult = result
        broadcast(.died(from: myID, result: result))
        decideIfDone()
    }

    private func decideIfDone() {
        endIfLastStanding()
        guard outcome == nil, !cancelled, let me = myResult else { return }
        let others = opponents.compactMap(\.result)
        guard others.count == opponents.count else { return }
        let result: MatchOutcome
        if mode.isTeam {
            let mine = [me] + opponents.filter { $0.team == myTeam }.compactMap(\.result)
            let theirs = opponents.filter { $0.team != myTeam }.compactMap(\.result)
            // Two players together: no other team to beat, just how long you lasted.
            result = mode == .tagDuo ? .draw : MatchRules.teamOutcome(us: mine, them: theirs)
            place = result == .lose ? 2 : 1
            teamGemsWon = MatchRules.teamGems(teamScore: mine.map(\.score).reduce(0, +))
        } else {
            result = MatchRules.outcome(mode: mode, me: me, others: others)
            place = MatchRules.place(mode: mode, of: me, among: others)
        }
        outcome = result
        let winGems = result == .win ? MatchRules.winnerGems(bars: myBars) : 0
        winGemsMissed = result == .win && winGems == 0
        let earned = winGems + teamGemsWon
        if earned > 0 {
            LocalLeaderboard.shared.recordGems(earned)
        }
        // Rescue gems were given as they came.
        gemsWon = earned + rescueGemsWon
        phase = .results
        // The results come up, unless they're looking at the lobby.
        watching = false
        session?.scene?.stopSpectating()
        Haptics.ui()
    }

    /// Survive: everyone else is out, so the one still playing wins now
    /// instead of playing on alone.
    /// Every game but Tag Team for two: once everyone else is out (in 2 v 2, the other team),
    /// the match ends and the last one in wins.
    private func endIfLastStanding() {
        guard phase == .playing, myResult == nil, myRescue == nil, !cancelled,
              mode != .tagDuo, !opponents.isEmpty
        else { return }
        let rivals = mode.isTeam ? opponents.filter { $0.team != myTeam } : opponents
        guard !rivals.isEmpty, rivals.allSatisfy({ $0.result != nil }) else { return }
        // A race someone already won ends on its own (endMatchRace).
        guard !rivals.contains(where: { $0.result?.finished == true }) else { return }
        session?.scene?.endMatchLastStanding()
    }

    // MARK: - Messages

    /// A message from another phone. The host first passes a guest's news on.
    private func receive(_ message: NetMsg, from link: Link) {
        if isHost {
            switch message {
            case .ball, .died, .rematch, .down, .rescueProgress, .revived:
                for other in links where other !== link && other.peerID != nil {
                    send(message, on: other)
                }
            case let .attack(_, to, _) where to != myID:
                if let target = links.first(where: { $0.peerID == to }) {
                    send(message, on: target)
                }
                return
            case let .assist(_, to, _, _) where to != myID:
                if let target = links.first(where: { $0.peerID == to }) {
                    send(message, on: target)
                }
                return
            default:
                break
            }
        }
        handle(message, from: link)
    }

    private func handle(_ message: NetMsg, from link: Link) {
        switch message {
        case let .hello(id, name, _, version):
            guard isHost else { return }
            Self.log.notice("Captain: hello from \(name, privacy: .public) via \(Self.route(link), privacy: .public)")
            if version != NetMsg.protocolVersion {
                refuse(link, "That phone has a different version of Stay Low.")
            } else if phase != .hostLobby {
                refuse(link, "That game has already started.")
            } else if members.count >= MatchRules.maxPlayers {
                refuse(link, "That game is full.")
            } else {
                // Joined from the captain's Ask to Join: Ready straight away.
                let invited = link.invitedID == id || link.autoReady
                link.peerID = id
                link.invitedID = nil
                invites[id] = nil
                members.append(MatchPlayer(id: id, name: String(name.prefix(24))))
                if invited {
                    readyIDs.insert(id)
                }
                broadcast(lobbyMessage)
            }
        case let .addPlayer(_, playerID):
            // A team member found someone nearby: the captain asks them.
            guard isHost, phase == .hostLobby,
                  let player = players.first(where: { $0.id == playerID })
            else { return }
            invite(player)
        case let .ready(from, isReady):
            guard isHost, phase == .hostLobby, members.contains(where: { $0.id == from }) else { return }
            if isReady { readyIDs.insert(from) } else { readyIDs.remove(from) }
            broadcast(lobbyMessage)
        case .invite where link.onlinePlayer != nil || link.relay != nil:
            // Online: the captain introducing itself; we already said hello.
            break
        case let .invite(hostID, hostName, mode):
            // Only while looking at games or on the menus, one at a time.
            guard !isHost, phase == .discovering || phase == .idle, pendingInvite == nil else {
                drop(link)
                return
            }
            inviteLink = link
            pendingInvite = Invite(hostID: hostID, hostName: String(hostName.prefix(24)), mode: mode)
            Haptics.ui()
        case .decline:
            guard isHost, let id = link.invitedID else { return }
            invites[id] = .declined
            drop(link)
        case let .refused(reason):
            problem = reason.contains("version") ? .versionMismatch : .refused(reason)
            closeLinks()
            resetGame()
            phase = listener != nil ? .discovering : .idle
        case let .lobby(mode, players, ready):
            guard !isHost else { return }
            if phase.isJoining {
                Self.log.notice("Joined \(players.first?.name ?? "?", privacy: .public)'s team via \(Self.route(link), privacy: .public)")
            }
            if hostID.hasPrefix(Self.onlineHostPrefix) || hostID == Self.relayHostID, let host = players.first {
                // Online: now we know the captain's id.
                hostID = host.id
                link.peerID = host.id
            }
            self.mode = mode
            members = players
            readyIDs = Set(ready)
            askedCaptain.subtract(players.map(\.id))
            if phase.isJoining {
                phase = .guestLobby
            }
        case let .start(seed, mode, startInMs, players):
            guard !isHost else { return }
            self.mode = mode
            members = players
            // The host counts from when it sent this; we got it about half a round trip later.
            let countdown = max(0.5, Double(startInMs) / 1000 - (link.bestRTT ?? 0) / 2)
            startMatch(seed: seed, countdown: countdown)
        case let .ball(from, _, x, y, bar, score, level, progress, sx, sy):
            guard phase == .playing else { return }
            update(from) { opponent in
                opponent.score = score
                opponent.level = level
                opponent.progress = progress
            }
            if let opponent = opponents.first(where: { $0.id == from }), opponent.alive, opponent.rescue == nil {
                session?.scene?.receiveGhost(id: from, x: CGFloat(x), y: CGFloat(y), bar: bar,
                                             screen: sx.flatMap { sx in sy.map { CGPoint(x: CGFloat(sx), y: CGFloat($0)) } })
            }
            if from == partner?.id {
                checkRescue()
            }
        case let .died(from, result):
            guard phase == .playing else { return }
            update(from) { opponent in
                guard opponent.result == nil else { return }
                opponent.result = result
                opponent.score = result.score
                opponent.progress = result.progress
                opponent.alive = false
                opponent.rescue = nil
            }
            session?.scene?.hideGhost(id: from)
            if from == partner?.id {
                checkRescue()
                refreshTeamBonus()
            }
            if result.finished, myResult == nil {
                // Someone reached the target first: this run is over too.
                session?.scene?.endMatchRace()
            }
            decideIfDone()
        case let .down(from, need, _):
            guard phase == .playing else { return }
            update(from) { opponent in
                opponent.rescue = Rescue(need: need, startRings: self.myProgress)
            }
            session?.scene?.hideGhost(id: from)
            if from == partner?.id {
                refreshTeamBonus()
                if myRescue != nil {
                    // Both down at once: the team is out.
                    checkRescue()
                } else if myResult == nil {
                    session?.scene?.notePartnerDown()
                }
            }
        case let .rescueProgress(from, got):
            guard phase == .playing else { return }
            update(from) { $0.rescue?.got = got }
        case let .revived(from):
            guard phase == .playing else { return }
            update(from) { $0.rescue = nil }
            if from == partner?.id {
                // Our partner is back: a rescue for the team, made with our rings.
                teamRescues += 1
                rescuesMade += 1
                let gems = MatchRules.rescueGems(forRescue: rescuesMade)
                rescueGemsWon += gems
                LocalLeaderboard.shared.recordGems(gems)
                refreshTeamBonus()
                if myResult == nil, myRescue == nil {
                    session?.scene?.notePartnerRescued(gems: gems)
                }
            }
        case let .assist(from, to, assist, seconds):
            guard to == myID, phase == .playing, myResult == nil, myRescue == nil else { return }
            let name = opponents.first { $0.id == from }?.name
            session?.scene?.receiveAssist(assist, seconds: min(seconds, 10), from: name)
        case let .attack(_, to, attack):
            guard to == myID, phase == .playing, myResult == nil else { return }
            session?.scene?.receiveAttack(attack)
        case let .rematch(from):
            update(from) { $0.wantsRematch = true }
            startRematchIfReady()
        case let .left(id):
            playerGone(id)
        case let .ping(t):
            send(.pong(t), on: link)
        case let .pong(t):
            let rtt = ProcessInfo.processInfo.systemUptime - t
            link.bestRTT = min(link.bestRTT ?? rtt, rtt)
        }
    }

    private func update(_ id: String, _ change: (inout Opponent) -> Void) {
        guard let index = opponents.firstIndex(where: { $0.id == id }) else { return }
        change(&opponents[index])
    }

    /// Says why, then hangs up a moment later so the reason gets there.
    private func refuse(_ link: Link, _ reason: String) {
        send(.refused(reason), on: link)
        links.removeAll { $0 === link }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            link.connection?.cancel()
        }
    }

    /// A player left or went quiet for too long.
    private func playerGone(_ id: String) {
        if !isHost, id == hostID {
            hostGone()
            return
        }
        if isHost {
            if let link = links.first(where: { $0.peerID == id }) {
                drop(link)
            }
            broadcast(.left(id))
        }
        switch phase {
        case .hostLobby, .guestLobby:
            members.removeAll { $0.id == id }; readyIDs.remove(id)
            if isHost {
                broadcast(lobbyMessage)
            }
        case .playing:
            markGone(id)
            decideIfDone()
        case .results:
            update(id) { $0.gone = true }
            startRematchIfReady()
        default:
            break
        }
    }

    private func markGone(_ id: String) {
        update(id) { opponent in
            opponent.gone = true
            opponent.alive = false
            opponent.rescue = nil
            if opponent.result == nil {
                // Away too long or left mid-match: they lose.
                opponent.result = MatchRunResult(score: opponent.score, elapsed: 0, atBottom: false, forfeit: true)
            }
        }
        session?.scene?.hideGhost(id: id)
        if id == partner?.id {
            checkRescue()
            refreshTeamBonus()
        }
    }

    /// Guest: the host left or the connection is gone.
    private func hostGone() {
        closeLinks()
        switch phase {
        case .playing:
            if opponents.count == 1 {
                markGone(hostID)
                decideIfDone()
            } else {
                // The others can't be heard without the host: the match can't count.
                cancelled = true
                for opponent in opponents {
                    update(opponent.id) {
                        $0.gone = true
                        $0.alive = false
                    }
                    session?.scene?.hideGhost(id: opponent.id)
                }
            }
        case .results:
            for opponent in opponents {
                update(opponent.id) { $0.gone = true }
            }
        default:
            problem = .hostLeft
            resetGame()
            phase = listener != nil ? .discovering : .idle
        }
    }

    private func returnedToForeground() {
        restartNetworking()
        defer {
            backgroundedAt = nil
            // Don't count our own time away as the others going quiet.
            let now = ProcessInfo.processInfo.systemUptime
            for link in links {
                link.lastHeard = now
            }
        }
        guard let backgroundedAt, phase == .playing, myResult == nil else { return }
        if Date().timeIntervalSince(backgroundedAt) > MatchRules.forfeitAfter {
            session?.scene?.forfeitMatch()
        }
    }

    // MARK: - Online (Game Center)

    /// Invite Game Center friends: from the list, or as captain before anyone joined online.
    var canInviteOnline: Bool {
        if isInMatch { return canStartNewGame }
        return phase == .discovering || phase == .idle
            || (isHost && phase == .hostLobby && (onlineMatch == nil || hostCode != nil))
    }

    /// Someone on the team joined over the local network (Wi‑Fi, hotspot, peer-to-peer):
    /// the team stays nearby, so no internet invites.
    var hasNearbyMembers: Bool {
        links.contains { link in
            guard link.connection != nil, let id = link.peerID else { return false }
            return members.contains { $0.id == id }
        }
    }

    /// Invite Game Center friends: this phone becomes captain, as with the + on a player.
    /// With a code, friends who enter it join too.
    func beginOnlineHosting(code: String? = nil) -> Bool {
        if isInMatch {
            guard canStartNewGame else { return false }
            leave()
        }
        if isHost, phase == .hostLobby {
            guard onlineMatch == nil, hostCode == nil else { return false }
            hostCode = code
            return true
        }
        guard phase == .discovering || phase == .idle else { return false }
        declineInvite()
        problem = nil
        mode = .survive
        isHost = true
        hostID = myID
        readyIDs = []
        members = [MatchPlayer(id: myID, name: displayName)]
        hostCode = code
        phase = .hostLobby
        startHeartbeat()
        return true
    }

    /// An invite link (WhatsApp and the like): Multiplayer shows a Join card for it.
    struct LinkInvite: Equatable {
        let code: String
        /// The captain's name, when the link has it.
        let from: String?
    }

    @Published private(set) var linkInvite: LinkInvite?
    /// A link was just opened: the menus should switch to Multiplayer.
    @Published private(set) var linkOpened = 0

    func openInviteLink(_ url: URL) {
        guard let invite = OnlineMatchmaker.invite(in: url) else { return }
        if isOwnCode(invite.code) {
            // Our own link: back to our game as captain, same code (joining it would
            // leave our own game and search forever).
            linkInvite = nil
            ownLinkCode = invite.code
        } else {
            ownLinkCode = nil
            linkInvite = LinkInvite(code: invite.code, from: invite.from)
        }
        linkOpened += 1
    }

    /// Captain: the relay gave our code to another game; this one replaces it.
    func replaceHostCode(_ code: String) {
        guard isHost, phase == .hostLobby, hostCode != nil else { return }
        hostCode = code
    }

    /// Our own invite link was opened: Multiplayer opens our game with this code.
    @Published private(set) var ownLinkCode: String?

    /// On Multiplayer after our own link: captain again with its code.
    func openOwnLinkedGame() {
        guard let code = ownLinkCode else { return }
        ownLinkCode = nil
        OnlineMatchmaker.shared.hostAgain(code)
    }

    /// Our own link, but this phone is busy in another game.
    func ownLinkBusy() {
        problem = .refused("You're in another game. Leave it, then open your invite link again.")
    }

    /// Codes this phone shared as captain (the last few, kept across launches).
    private static let ownCodesKey = "multiplayer.ownCodes"
    private static let ownCodesLimit = 20

    func isOwnCode(_ code: String) -> Bool {
        code == hostCode || (UserDefaults.standard.stringArray(forKey: Self.ownCodesKey) ?? []).contains(code)
    }

    private func rememberOwnCode(_ code: String) {
        var codes = UserDefaults.standard.stringArray(forKey: Self.ownCodesKey) ?? []
        guard !codes.contains(code) else { return }
        codes.append(code)
        UserDefaults.standard.set(Array(codes.suffix(Self.ownCodesLimit)), forKey: Self.ownCodesKey)
    }

    /// Join on the link's card: straight into that captain's room; Ready once in.
    func joinLinkedGame() {
        guard let invite = linkInvite else { return }
        linkInvite = nil
        startDiscovery()
        OnlineMatchmaker.shared.join(code: invite.code, hostName: invite.from)
    }

    func dismissLinkInvite() {
        linkInvite = nil
    }

    /// Join with Code: connecting to the captain's room.
    func beginCodeJoin(_ code: String, hostName: String? = nil) -> Bool {
        if isInMatch {
            guard canStartNewGame else { return false }
            leave()
        } else if isHost || phase == .guestLobby || phase.isJoining {
            leave()
        }
        guard phase == .discovering || phase == .idle else { return false }
        declineInvite()
        problem = nil
        isHost = false
        hostID = Self.relayHostID
        members = []
        readyIDs = []
        joinCode = code
        phase = .joining(name: hostName ?? "game \(OnlineMatchmaker.formatted(code))")
        openRelay(code: code, role: .guest)
        return true
    }

    func codeJoinFailed(reason: String) {
        guard joinCode != nil, phase.isJoining else { return }
        closeLinks()
        resetGame()
        problem = .refused(reason)
        phase = listener != nil ? .discovering : .idle
    }

    // MARK: - Relay (#62)

    /// Captain with a code: opens the room for it on the relay. `fresh`: a new code, which
    /// can be swapped if someone else holds it; else our own link reopened.
    func openRelayRoom(code: String, fresh: Bool) {
        guard isHost, phase == .hostLobby, hostCode == code else { return }
        relayCodeIsFresh = fresh
        openRelay(code: code, role: .host)
    }

    /// The captain's room is open: friends with the code can join.
    @Published private(set) var relayHosting = false

    private func openRelay(code: String, role: RelayClient.Role) {
        relay?.close()
        relayHosting = false
        let client = RelayClient(code: code, role: role)
        client.onEvent = { [weak self, weak client] event in
            guard let self, let client, client === self.relay else { return }
            self.relayEvent(event, from: client)
        }
        relay = client
        if role == .guest {
            links = [Link(relay: client, peer: nil)]
        }
        startHeartbeat()
        Self.log.notice("Relay: opening \(code, privacy: .public) as \(role.rawValue, privacy: .public)")
        client.connect()
    }

    private func relayEvent(_ event: RelayClient.Event, from client: RelayClient) {
        switch event {
        case .hosting:
            relayHosting = true
            OnlineMatchmaker.shared.roomOpened(client.code)
        case let .join(peer):
            guard isHost else { return }
            // Joined with our code or link: Ready once they say hello.
            let link = Link(relay: client, peer: peer)
            link.autoReady = true
            links.append(link)
        case let .left(peer):
            if let link = links.first(where: { $0.relay === client && $0.relayPeer == peer }) {
                linkLost(link)
            }
        case let .welcome(peer):
            guard !isHost, let link = links.first(where: { $0.relay === client }) else { return }
            Self.log.notice("Relay: in room as \(peer, privacy: .public)")
            link.peerID = hostID
            sayHello(on: link)
        case let .line(peer, text):
            let link = isHost
                ? links.first { $0.relay === client && $0.relayPeer == peer }
                : links.first { $0.relay === client }
            guard let link else { return }
            link.lastHeard = ProcessInfo.processInfo.systemUptime
            link.buffer.append(Data(text.utf8))
            link.buffer.append(0x0A)
            drainBuffer(of: link)
        case .hostLeft:
            if let link = links.first(where: { $0.relay === client }) {
                linkLost(link)
            }
        case let .refused(error):
            relayRefused(error, code: client.code)
        case let .closed(reason):
            relayClosed(client, reason: reason)
        }
    }

    private func relayRefused(_ error: String, code: String) {
        if isHost {
            relay?.close()
            relay = nil
            if error == "taken", relayCodeIsFresh {
                // Someone else's game has this code: take another.
                OnlineMatchmaker.shared.codeTaken(code)
            } else {
                problem = .refused("That code is in use by another game. Share a new invite link.")
                hostCode = nil
            }
            return
        }
        let shown = OnlineMatchmaker.formatted(code)
        switch error {
        case "notFound":
            codeJoinFailed(reason: "No game with code \(shown) is waiting. Check the code, and that your friend still has their game open.")
        case "full":
            codeJoinFailed(reason: "Game \(shown) is full.")
        default:
            codeJoinFailed(reason: "Couldn't join game \(shown).")
        }
    }

    private func relayClosed(_ client: RelayClient, reason: String?) {
        relay = nil
        relayHosting = false
        let lost = links.filter { $0.relay === client }
        if isHost {
            for link in lost {
                linkLost(link)
            }
            if let reason, phase == .hostLobby, hostCode == client.code {
                // Never got the room (offline, or the server said no).
                problem = .failed(reason)
                hostCode = nil
            } else if phase == .hostLobby, hostCode == client.code {
                // Dropped while waiting: open the room again so the code keeps working.
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                    guard let self, self.relay == nil, self.isHost, self.phase == .hostLobby, self.hostCode == client.code else { return }
                    self.openRelay(code: client.code, role: .host)
                }
            }
            return
        }
        if let reason, phase.isJoining {
            codeJoinFailed(reason: reason)
            return
        }
        for link in lost {
            linkLost(link)
        }
    }

    /// Closed the invite screen without a match: back to the list if no one joined.
    func onlineCancelled() {
        guard isHost, phase == .hostLobby, members.count == 1, links.isEmpty else { return }
        closeLinks()
        resetGame()
        phase = listener != nil ? .discovering : .idle
    }

    /// Game Center connected the match. `host` is the captain for a guest; nil when it's us.
    func onlineMatchFound(_ match: GKMatch, host: GKPlayer?) {
        if let host {
            if isInMatch {
                guard canStartNewGame else {
                    match.disconnect()
                    return
                }
                leave()
            } else if isHost || phase.isJoining || phase == .guestLobby {
                leave()
            }
            declineInvite()
            problem = nil
            isHost = false
            hostID = Self.onlineHostPrefix + host.gamePlayerID
            members = []
            readyIDs = []
            onlineMatch = match
            let link = Link(online: host)
            link.peerID = hostID
            links = [link]
            phase = .joining(name: host.displayName)
            startHeartbeat()
            if match.players.contains(where: { link.isOnline($0) }) {
                sayHello(on: link)
            }
        } else {
            guard isHost, phase == .hostLobby, onlineMatch == nil else {
                match.disconnect()
                return
            }
            onlineMatch = match
            for player in match.players {
                addOnline(player)
            }
        }
    }

    func onlinePlayer(_ player: GKPlayer, connected: Bool, in match: GKMatch) {
        guard match === onlineMatch else { return }
        if connected {
            if isHost {
                addOnline(player)
            } else if let link = links.first(where: { $0.isOnline(player) }), phase.isJoining {
                sayHello(on: link)
            }
        } else if let link = links.first(where: { $0.isOnline(player) }) {
            linkLost(link)
        }
    }

    func onlineReceived(_ data: Data, from player: GKPlayer, in match: GKMatch) {
        // Guests hear only the captain, as on the local network.
        guard match === onlineMatch, let link = links.first(where: { $0.isOnline(player) }) else { return }
        link.lastHeard = ProcessInfo.processInfo.systemUptime
        link.buffer.append(data)
        drainBuffer(of: link)
    }

    /// Host: a friend who accepted; their hello adds them to the team.
    private func addOnline(_ player: GKPlayer) {
        guard phase == .hostLobby, !links.contains(where: { $0.isOnline(player) }) else { return }
        let link = Link(online: player)
        link.autoReady = true
        links.append(link)
        // Code joiners wait to hear which player is the captain.
        send(.invite(hostID: myID, hostName: displayName, mode: mode), on: link)
    }

    private func sayHello(on link: Link) {
        link.lastHeard = ProcessInfo.processInfo.systemUptime
        send(.hello(id: myID, name: displayName, appVersion: WhatsNew.appVersion, protocolVersion: NetMsg.protocolVersion), on: link)
        // A first round trip before the start, for the countdown.
        send(.ping(ProcessInfo.processInfo.systemUptime), on: link)
    }

    // MARK: - Network

    private static func parameters() -> NWParameters {
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        let parameters = NWParameters(tls: nil, tcp: tcp)
        // Works with no router or hotspot, phone to phone.
        parameters.includePeerToPeer = true
        return parameters
    }

    private func listenerChanged(_ state: NWListener.State) {
        switch state {
        case let .waiting(error), let .failed(error):
            if Self.isPermissionDenied(error) {
                problem = .permissionDenied
            } else if case .failed = state {
                guard !networkStoppedForNow() else { return }
                problem = .failed("Couldn't start Multiplayer.")
            } else {
                return
            }
            closeAll()
            phase = .idle
        default:
            break
        }
    }

    /// The listener or browser failed. In the background, or with a game on (lobby, match or
    /// results), that's iOS pausing local networking: keep the game and its connections, and
    /// start looking again on return. Returns true when handled that way.
    private func networkStoppedForNow() -> Bool {
        let away = backgroundedAt != nil || UIApplication.shared.applicationState == .background
        guard away || (phase != .discovering && phase != .idle) else { return false }
        listener?.cancel()
        listener = nil
        browser?.cancel()
        browser = nil
        players = []
        needsNetworkRestart = true
        if !away {
            restartNetworking()
        }
        return true
    }

    /// Back from the background (or after a hiccup): listen and look for players again.
    private func restartNetworking() {
        guard needsNetworkRestart else { return }
        needsNetworkRestart = false
        if phase == .idle {
            updatePresence()
            return
        }
        if listener == nil {
            startListener()
        }
        if browser == nil {
            startBrowser()
        }
    }

    private func browserChanged(_ state: NWBrowser.State) {
        switch state {
        case let .waiting(error), let .failed(error):
            if Self.isPermissionDenied(error) {
                problem = .permissionDenied
            } else if case .failed = state {
                guard !networkStoppedForNow() else { return }
                problem = .failed("Couldn't look for nearby players.")
            } else {
                return
            }
            closeAll()
            phase = .idle
        default:
            break
        }
    }

    private static func isPermissionDenied(_ error: NWError) -> Bool {
        if case let .dns(code) = error, code == policyDenied {
            return true
        }
        return false
    }

    private func updatePlayers(_ results: Set<NWBrowser.Result>) {
        players = results.compactMap { result in
            guard case let .service(name, _, _, _) = result.endpoint,
                  case let .bonjour(txt) = result.metadata,
                  let id = txt["id"],
                  // Our own advertisement.
                  id != myID
            else { return nil }
            let status: NearbyPlayer.Status
            switch txt["s"] {
            case "setup":
                status = .settingUp
            case "open":
                status = .hosting(
                    mode: txt["m"].flatMap(MatchMode.init(rawValue:)) ?? .survive,
                    count: txt["n"].flatMap(Int.init) ?? 1
                )
            case "in":
                status = .inGame(hostID: txt["h"] ?? "")
            case "play":
                status = .playing
            case "home":
                status = .away
            default:
                status = .free
            }
            return NearbyPlayer(id: id, name: name, status: status, endpoint: result.endpoint)
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        // Someone backed out: the rest may all be in now.
    }

    private func accept(_ connection: NWConnection) {
        // An open game takes players (hello decides the rest); a phone looking at
        // games takes an Ask to Join.
        let openGame = isHost && phase == .hostLobby
        let askable = !isHost && (phase == .discovering || phase == .idle) && pendingInvite == nil
        guard openGame || askable else {
            connection.cancel()
            return
        }
        let link = Link(connection, outgoing: false)
        links.append(link)
        open(link)
    }

    private func open(_ link: Link) {
        guard let connection = link.connection else { return }
        connection.stateUpdateHandler = { [weak self, weak link] state in
            MainActor.assumeIsolated {
                guard let self, let link else { return }
                self.connectionChanged(link, state)
            }
        }
        connection.start(queue: .main)
        read(link)
    }

    private func connectionChanged(_ link: Link, _ state: NWConnection.State) {
        guard links.contains(where: { $0 === link }) else { return }
        switch state {
        case .ready:
            link.lastHeard = ProcessInfo.processInfo.systemUptime
            if isHost, link.invitedID != nil {
                send(.invite(hostID: myID, hostName: displayName, mode: mode), on: link)
            } else if !isHost, link.outgoing, phase.isJoining {
                link.peerID = hostID
                send(.hello(id: myID, name: displayName, appVersion: WhatsNew.appVersion, protocolVersion: NetMsg.protocolVersion), on: link)
                // A first round trip before the start, for the countdown.
                send(.ping(ProcessInfo.processInfo.systemUptime), on: link)
            }
        case let .waiting(error):
            if Self.isPermissionDenied(error) {
                problem = .permissionDenied
                closeAll()
                phase = .idle
            }
        case .failed:
            linkLost(link)
        default:
            break
        }
    }

    private func linkLost(_ link: Link) {
        guard links.contains(where: { $0 === link }) else { return }
        if link === inviteLink {
            // The host gave up or left before we answered.
            inviteLink = nil
            pendingInvite = nil
            drop(link)
            return
        }
        if isHost, link.peerID == nil, let id = link.invitedID {
            // Busy, gone or said no by leaving.
            if invites[id] == .asked {
                invites[id] = .noAnswer
            }
            drop(link)
            return
        }
        if let id = link.peerID {
            playerGone(id)
        } else if !isHost {
            // Never reached the host.
            drop(link)
            problem = .connectionLost
            resetGame()
            phase = listener != nil ? .discovering : .idle
        } else {
            drop(link)
        }
    }

    private func read(_ link: Link) {
        link.connection?.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self, weak link] data, _, isComplete, error in
            MainActor.assumeIsolated {
                guard let self, let link, self.links.contains(where: { $0 === link }) else { return }
                if let data, !data.isEmpty {
                    link.buffer.append(data)
                    self.drainBuffer(of: link)
                }
                // drainBuffer may have dropped the link (left, refused).
                guard self.links.contains(where: { $0 === link }) else { return }
                if isComplete || error != nil {
                    self.linkLost(link)
                    return
                }
                self.read(link)
            }
        }
    }

    private func drainBuffer(of link: Link) {
        while let newline = link.buffer.firstIndex(of: 0x0A) {
            let line = Data(link.buffer[link.buffer.startIndex..<newline])
            link.buffer.removeSubrange(link.buffer.startIndex...newline)
            link.lastHeard = ProcessInfo.processInfo.systemUptime
            if let message = try? NetMsg.decode(line: line) {
                receive(message, from: link)
            }
            if !links.contains(where: { $0 === link }) { return }
        }
    }

    private func send(_ message: NetMsg, on link: Link) {
        guard let data = try? message.encodedLine() else { return }
        if let connection = link.connection {
            connection.send(content: data, completion: .contentProcessed { _ in })
        } else if let relay = link.relay {
            relay.send(String(decoding: data.dropLast(), as: UTF8.self), to: link.relayPeer)
        } else if let player = link.onlinePlayer, let onlineMatch {
            // Ball updates come 15 a second: a lost one is replaced by the next.
            var mode = GKMatch.SendDataMode.reliable
            if case .ball = message { mode = .unreliable }
            try? onlineMatch.send(data, to: [player], dataMode: mode)
        }
    }

    /// To every player we're connected to (just the host, for a guest).
    private func broadcast(_ message: NetMsg) {
        for link in links where !isHost || link.peerID != nil {
            send(message, on: link)
        }
    }

    private func drop(_ link: Link) {
        links.removeAll { $0 === link }
        link.connection?.cancel()
    }

    private func startHeartbeat() {
        heartbeat?.invalidate()
        heartbeat = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.beat() }
        }
    }

    private func beat() {
        // Away in the background: our timer didn't run, so the silence isn't theirs.
        guard UIApplication.shared.applicationState != .background else { return }
        let now = ProcessInfo.processInfo.systemUptime
        var late = false
        // Captain online: Game Center can hand over a match before a player's connection is
        // up, so the captain's introduction can be lost. Say it again until they say hello.
        if isHost, phase == .hostLobby {
            for link in links where link.onlinePlayer != nil && link.peerID == nil {
                if now - link.lastPingSent >= 1 {
                    link.lastPingSent = now
                    send(.invite(hostID: myID, hostName: displayName, mode: mode), on: link)
                }
            }
        }
        for link in links where link.peerID != nil {
            if now - link.lastPingSent >= 1 {
                link.lastPingSent = now
                send(.ping(now), on: link)
            }
            let silence = now - link.lastHeard
            late = late || silence > MatchRules.reconnectingAfter
            if silence > MatchRules.forfeitAfter {
                linkLost(link)
            }
        }
        reconnecting = late
    }

    private func closeLinks() {
        heartbeat?.invalidate()
        heartbeat = nil
        for link in links {
            link.connection?.cancel()
        }
        links = []
        onlineMatch?.delegate = nil
        onlineMatch?.disconnect()
        onlineMatch = nil
        relay?.close()
        relay = nil
        relayHosting = false
        inviteLink = nil
        pendingInvite = nil
        reconnecting = false
    }

    private func closeAll() {
        closeLinks()
        listener?.cancel()
        listener = nil
        browser?.cancel()
        browser = nil
        players = []
    }

    /// Out of any game (the last results stay until the next match).
    private func resetGame() {
        isHost = false
        hostID = ""
        members = []
        readyIDs = []
        invites = [:]
        meWantsRematch = false
        hostCode = nil
        joinCode = nil
    }
}

private extension NearbyMatch.Phase {
    var isJoining: Bool {
        if case .joining = self { return true }
        return false
    }
}
