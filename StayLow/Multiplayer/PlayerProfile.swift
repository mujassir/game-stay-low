import Foundation
import UIKit

/// This player's Stay Low profile and friends (#71), kept by the relay: no Game Center. The
/// profile outlives the App Attest key: a secret in the Keychain gets it back after a
/// reinstall.
@MainActor
final class PlayerProfile: ObservableObject {
    /// Whoever plays now: another player gets another one (`PhonePlayers`).
    static var shared = PlayerProfile()

    // Kept from the start: an answer that comes after someone else took over is still theirs.
    private let identity = PlayerIdentity.shared
    private let notices = Notices.shared
    private let defaults = UserDefaults.player

    struct Me: Codable, Equatable {
        /// The public, unique player ID, without the dash.
        let id: String
        /// As others see it.
        let name: String
        /// Others can find us by name. The ID always finds us.
        let findable: Bool
        /// The name we sent isn't allowed; the relay kept `name`.
        var nameRefused: Bool?
        var avatar: String?
    }

    enum Relation: String, Codable {
        case none
        case friends
        /// We asked them.
        case sent
        /// They asked us.
        case received
    }

    struct Friend: Decodable, Equatable, Identifiable {
        let id: String
        let name: String
        let avatar: String?
        /// Ours for them; only we see it.
        let nickname: String?
        let pinned: Bool
        let state: Relation
        /// Has the game open now. Nil from an older relay.
        var online: Bool?
        /// A `TeamState`, for `team`. Nil: in no online team.
        var game: String?

        var team: TeamState? { game.flatMap(TeamState.init) }
        var shownName: String { nickname ?? name }
        var invitee: NearbyMatch.WaitingFriend { .init(id: id, name: shownName, publicName: name, avatar: avatar) }
    }

    struct Found: Decodable, Equatable, Identifiable {
        let id: String
        let name: String
        let avatar: String?
        let relation: Relation
    }

    /// Someone we shared an online room with in the last 30 days.
    struct Recent: Decodable, Equatable, Identifiable {
        let id: String
        let name: String
        let avatar: String?
        let relation: Relation
        /// Milliseconds since 1970.
        let played: Double
        var online: Bool?
        var game: String?

        var team: TeamState? { game.flatMap(TeamState.init) }
        var date: Date { Date(timeIntervalSince1970: played / 1000) }
        var invitee: NearbyMatch.WaitingFriend { .init(id: id, name: name, publicName: name, avatar: avatar) }
    }

    struct Blocked: Decodable, Equatable, Identifiable {
        let id: String
        let name: String
        let avatar: String?
    }

    /// A friend, or someone from a recent game, asks us into their online game.
    struct GameInvite: Decodable, Equatable, Identifiable {
        let id: String
        /// Our nickname for them, if any.
        let name: String
        let avatar: String?
        let code: String
        var friend: Bool?
    }

    /// One we asked into a game, and how they stand: an `InviteStatus`.
    struct SentInvite: Decodable, Equatable {
        let id: String
        let code: String
        let status: String
    }

    /// The online team someone is in: a place is free, a match is on with a place in the next one,
    /// or full.
    enum TeamState: String {
        case open, playing, full
    }

    /// What a player is doing now, on their profile. Nil when the relay doesn't say.
    nonisolated static func status(online: Bool?, team: TeamState?) -> String? {
        guard let online else { return nil }
        guard online else { return "Offline" }
        switch team {
        case .playing: return "In a match"
        case .open, .full: return "In a team"
        case nil: return "Online"
        }
    }

    /// Someone asks to join our team.
    struct JoinAsk: Decodable, Equatable, Identifiable {
        let id: String
        /// Our nickname for them, if any.
        let name: String
        let publicName: String
        let avatar: String?
        let friend: Bool

        var invitee: NearbyMatch.WaitingFriend { .init(id: id, name: name, publicName: publicName, avatar: avatar) }
    }

    /// How the one whose team we asked to join stands, as the relay says it.
    struct Asked: Decodable, Equatable {
        let id: String
        let status: String
    }

    /// Whose team we asked to join.
    struct Asking: Equatable {
        let id: String
        let name: String
        /// Not at the relay yet.
        var isSending = true
        /// The relay has listed it: once gone from there, it's over.
        var isListed = false
        /// Their match is on: they're asked after it.
        var waitsForMatch = false
    }

    /// Someone asks to be friends.
    struct FriendRequest: Decodable, Equatable, Identifiable {
        let id: String
        let name: String
        let avatar: String?
    }

    enum ReportReason: String, CaseIterable, Identifiable {
        case name, voice, cheating, other

        var id: String { rawValue }

        var title: String {
            switch self {
            case .name: return "Offensive name"
            case .voice: return "Abusive voice chat"
            case .cheating: return "Cheating"
            case .other: return "Something else"
            }
        }

        /// An SF Symbol, for its row.
        var symbol: String {
            switch self {
            case .name: return "person.text.rectangle"
            case .voice: return "mic.fill"
            case .cheating: return "exclamationmark.triangle.fill"
            case .other: return "ellipsis"
            }
        }
    }

    @Published private(set) var me: Me?
    /// Friends and requests both ways, pinned first, then by name.
    @Published private(set) var people: [Friend] = []
    @Published private(set) var friendsLoaded = false
    /// Newest first. Friends too; never blocked players.
    @Published private(set) var recent: [Recent] = []
    @Published private(set) var blocked: [Blocked] = []
    /// From the last few minutes, newest first, without the answered ones.
    @Published private(set) var gameInvites: [GameInvite] = []
    /// Friend requests to ask about now, newest first: not answered, nor put off with Later.
    @Published private(set) var newRequests: [FriendRequest] = []
    /// Who wants to join our team, first come first, without the answered ones.
    @Published private(set) var joinAsks: [JoinAsk] = []
    /// Answered here, while the relay still lists them.
    private var answeredAsks: Set<String> = []
    /// We asked to join this player's team. Their yes is an invite, taken without asking us again.
    @Published private(set) var asking: Asking?
    /// Why that came to nothing.
    @Published var askNote: String?
    /// Answered or put off here, while the relay still lists them. Later lasts until the
    /// app is next opened; the request stays on the Friends page.
    private var quietRequests: Set<String> = []
    /// Codes answered here: the relay may still list them for a moment.
    private var answeredCodes: Set<String> = []
    /// This relay doesn't know invites yet: don't keep asking.
    private var invitesUnknown = false
    /// The server asks for fewer looks for invites, until tomorrow.
    private(set) var invitesSlow = false
    /// Invites and friend requests come by themselves now (`InviteLine`).
    @Published private(set) var invitesLive = false
    private let inviteLine = InviteLine()
    /// How often the line said something: an answer asked for before that is older news.
    private var saidOnLine = 0
    /// The player agreed to have a profile, on this install or an earlier one. Nothing is
    /// sent before that.
    @Published private(set) var hasAgreed: Bool
    /// The player deleted their profile here, or logged out of it: don't make another until they ask.
    @Published private(set) var isDeleted = UserDefaults.player.bool(forKey: PlayerProfile.deletedKey)
    @Published var problem: String?

    /// Online play and friends wait for `make`.
    var needsProfile: Bool { isDeleted || !hasAgreed }

    /// Home's welcome card was answered or closed: it doesn't come by itself again.
    @Published private(set) var isWelcomed = UserDefaults.player.bool(forKey: PlayerProfile.welcomedKey)
    /// The name they said yes to on the card, until the relay has it.
    @Published private(set) var wantedName = UserDefaults.player.string(forKey: PlayerProfile.wantedKey)
    private var isMakingWanted = false
    /// Made on the card, and nothing to do with other players yet: no live line, and a look for
    /// invites only now and then. Over for good with `wake`.
    @Published private(set) var isQuiet = UserDefaults.player.bool(forKey: PlayerProfile.quietKey)
    private var lastQuietLook: Date?

    /// Shown to the player instead of their avatar. Never leaves the phone.
    var photo: UIImage? { ownPhoto?.image }
    @Published private(set) var ownPhoto = OwnPhoto.read(from: .player)

    func setPhoto(_ photo: OwnPhoto?) {
        guard photo?.image !== ownPhoto?.image else { return }
        ownPhoto = photo
        OwnPhoto.write(photo, to: defaults)
        if let photo, photo.isGoogle { setGooglePhoto(photo.image) }
    }

    /// Their Google account's, for the list of accounts. Also when they show another one.
    @Published private(set) var googlePhoto = OwnPhoto.readGoogle(from: .player)

    private func setGooglePhoto(_ image: UIImage?) {
        googlePhoto = image
        OwnPhoto.writeGoogle(image, to: defaults)
    }

    /// From signing in with Google; nil when the account is taken off. It never replaces one they picked.
    func takeGooglePhoto(_ image: UIImage?) {
        setGooglePhoto(image)
        if let image, ownPhoto == nil { setPhoto(OwnPhoto(image: image, isGoogle: true)) }
    }

    /// Online first, then as in `people`.
    var friends: [Friend] { Self.onlineFirst(people.filter { $0.state == .friends }) { $0.online == true } }
    var received: [Friend] { people.filter { $0.state == .received } }
    var sent: [Friend] { people.filter { $0.state == .sent } }

    /// Recent players who aren't friends: those have their own list. Online first, then newest.
    var recentStrangers: [Recent] {
        Self.onlineFirst(Self.strangers(in: recent, people: friendsLoaded ? people : nil)) { $0.online == true }
    }

    /// Players to play with now on top; otherwise the order stays.
    static func onlineFirst<Player>(_ players: [Player], isOnline: (Player) -> Bool) -> [Player] {
        players.filter(isOnline) + players.filter { !isOnline($0) }
    }

    /// The friends list knows better than the older answer that came with `recent`.
    static func strangers(in recent: [Recent], people: [Friend]?) -> [Recent] {
        recent.filter { player in
            let relation = people.map { $0.first { $0.id == player.id }?.state ?? .none } ?? player.relation
            return relation != .friends
        }
    }

    /// How things stand with a player, as far as the friends list knows.
    func relation(with id: String) -> Relation {
        people.first { $0.id == id }?.state ?? .none
    }

    private static let deletedKey = "profile.deleted"
    private static let welcomedKey = "profile.welcomed"
    private static let wantedKey = "profile.wantedName"
    private static let quietKey = "profile.quiet"
    static let savedKey = "profile.me"
    private var secretAccount: String { PlayerPlace.account(Keychain.secret, of: identity.owner) }

    init() {
        // Shown at once, also offline; the relay's answer replaces it.
        let saved = UserDefaults.player.data(forKey: Self.savedKey).flatMap { try? JSONDecoder().decode(Me.self, from: $0) }
        me = saved
        hasAgreed = saved != nil || Keychain.read(PlayerPlace.account(Keychain.secret, of: PlayerPlace.playing)) != nil
    }

    // MARK: - ID

    private static let idCharacters = Set("ABCDEFGHJKMNPQRSTUVWXYZ23456789")

    /// Older players have 8 characters.
    private static let idLengths = [6, 8]

    /// Shown and shared as 7KQ-M2X, or 7KQ4-M2XP.
    static func formatted(_ id: String) -> String {
        idLengths.contains(id.count) ? "\(id.prefix(id.count / 2))-\(id.suffix(id.count / 2))" : id
    }

    /// As typed or pasted, dash and spaces dropped; nil when it can't be an ID.
    static func cleanID(_ text: String) -> String? {
        let id = text.uppercased().filter { $0 != "-" && !$0.isWhitespace }
        return idLengths.contains(id.count) && id.allSatisfy(idCharacters.contains) ? id : nil
    }

    // MARK: - Profile

    struct Changes: Encodable {
        let secret: String
        var name: String?
        var findable: Bool?
        /// Empty clears it.
        var avatar: String?
    }

    private struct Empty: Decodable {}

    /// Gets the profile, with the name used in multiplayer. Only once the player has made one.
    func load() async {
        guard !needsProfile else { return }
        await perform { try await self.fetchMe() }
    }

    private func fetchMe() async throws {
        // Installed again: only the relay knows their name.
        let knowsName = me != nil || NearbyMatch.shared.typedName != nil
        let mine = try await save(name: knowsName ? NearbyMatch.shared.displayName : nil)
        if !knowsName { useName(mine.name) }
    }

    /// The player said yes on the Make a Profile page. Throws for the page to show.
    func make(name: String, findable: Bool) async throws {
        try await make(name: name, findable: findable, quiet: false)
    }

    private func make(name: String, findable: Bool, quiet: Bool) async throws {
        // Before the server hears of it: a refused name would leave a profile called "Player".
        guard !PlayerName.isOffensive(name) else { throw PlayerIdentity.Failure.refused(Self.nameNotAllowed) }
        let made = try await save(name: name, findable: findable)
        setDeleted(false)
        setWanted(nil)
        setQuiet(quiet)
        hasAgreed = true
        keep(made)
        useName(made.name)
        problem = nil
        guard made.nameRefused != true else { throw PlayerIdentity.Failure.refused(Self.nameNotAllowed) }
    }

    static let nameNotAllowed = "That name isn't allowed. Pick another."

    // MARK: - The welcome card

    /// Home asks once, a new player and one from before the card alike. Not after Delete or Log Out.
    var wantsWelcome: Bool { needsProfile && !isDeleted && !isWelcomed }

    /// Closed without a profile: the player's bar on Home still makes one.
    func skipWelcome() { setWelcomed() }

    /// Let's Go on the card. False when the relay can't be reached: the name is theirs here already, and
    /// `settle` tries again. Throws for the card to show.
    func welcome(as name: String) async throws -> Bool {
        setWelcomed()
        setWanted(name)
        setQuiet(true)
        useName(name)
        // They link an account themselves, on the Account page.
        AccountLinks.stayUnlinked(in: defaults)
        return try await makeWanted()
    }

    /// On Home: what the relay should know or tell, and didn't yet. Quiet: the next time may work.
    func settle() async {
        if wantedName != nil {
            _ = try? await makeWanted()
        } else if me == nil, !needsProfile {
            try? await fetchMe()
        }
    }

    private func makeWanted() async throws -> Bool {
        guard let name = wantedName, !isMakingWanted else { return false }
        isMakingWanted = true
        defer { isMakingWanted = false }
        do {
            // Others find a new player by ID only, until the player says otherwise.
            try await make(name: name, findable: false, quiet: true)
            return true
        } catch let failure as PlayerIdentity.Failure where failure != .offline && failure != .server {
            // Trying again won't help.
            setWanted(nil)
            throw failure
        } catch {
            return false
        }
    }

    /// Multiplayer or Friends was opened, or someone wants something of them: from now on as everyone else.
    func wake() {
        if isQuiet { setQuiet(false) }
    }

    /// The look for invites on the menus and in a run. A quiet player's only now and then.
    func lookForInvites() async -> Bool {
        guard isQuiet else { return await checkInvites() }
        guard Self.isQuietLookDue(last: lastQuietLook, now: .now) else { return true }
        guard await checkInvites() else { return false }
        lastQuietLook = .now
        return true
    }

    nonisolated static func isQuietLookDue(last: Date?, now: Date) -> Bool {
        last.map { now.timeIntervalSince($0) >= 10 * 60 } ?? true
    }

    private func setWelcomed() {
        isWelcomed = true
        defaults.set(true, forKey: Self.welcomedKey)
    }

    private func setWanted(_ name: String?) {
        wantedName = name
        defaults.set(name, forKey: Self.wantedKey)
    }

    private func setQuiet(_ quiet: Bool) {
        isQuiet = quiet
        defaults.set(quiet, forKey: Self.quietKey)
    }

    /// The same name in games, nearby ones too.
    private func useName(_ name: String) {
        guard self === Self.shared else { return }
        NearbyMatch.shared.playerName = name
        NearbyMatch.shared.refreshAdvertisement()
    }

    /// The player edited their name on the Multiplayer page.
    func nameChanged() async {
        guard me != nil, me?.name != NearbyMatch.shared.displayName else { return }
        await load()
    }

    func delete() async {
        await perform {
            let _: Empty = try await identity.call("DELETE", "v1/profile")
            Keychain.delete(self.secretAccount)
            self.clear()
        }
    }

    /// The profile stays at the relay, but this phone is nobody to it any more. Throws for the page to show.
    func logOut() async throws {
        do {
            // While we can still say who we are: no notifications for them here.
            let _: Empty = try await identity.call("DELETE", "v1/push")
        } catch PlayerIdentity.Failure.refused, PlayerIdentity.Failure.rejected {
            // The relay doesn't take this player's calls: nothing to stop them leaving for.
        }
        forgetHere()
    }

    /// The part of logging out on this phone. The device's key goes too: the relay knows the profile by it.
    func forgetHere() {
        for name in Keychain.playerAccounts { Keychain.delete(PlayerPlace.account(name, of: identity.owner)) }
        clear()
    }

    private func clear() {
        setDeleted(true)
        hasAgreed = false
        setWanted(nil)
        setQuiet(false)
        keep(nil)
        people = []
        recent = []
        blocked = []
        gameInvites = []
        joinAsks = []
        asking = nil
        newRequests = []
        friendsLoaded = false
        notices.forgetPlayers()
    }

    /// From the edit page. Throws for the page to show. A name that isn't allowed stays as it was.
    func saveCard(name: String, avatar: String?, findable: Bool) async throws {
        let checked = try await save(name: name, findable: findable, avatar: avatar ?? "")
        guard checked.nameRefused != true else { throw PlayerIdentity.Failure.refused(Self.nameNotAllowed) }
        useName(checked.name)
        problem = nil
    }

    /// A linked account brought another profile to this phone, or joined two into one
    /// (`AccountLinks`): `me` is ours from now on, with its own friends.
    func moved(to me: Me) async {
        // Also for a player who had none, or deleted theirs.
        setDeleted(false)
        setWanted(nil)
        setQuiet(false)
        hasAgreed = true
        keep(me)
        useName(me.name)
        people = []
        recent = []
        blocked = []
        gameInvites = []
        joinAsks = []
        asking = nil
        newRequests = []
        friendsLoaded = false
        // The first list of friends only says who they are: nobody "accepted" anything.
        notices.forgetPlayers()
        // With our secret, so a reinstall gets this profile back and not the one we left.
        await perform { _ = try await self.save() }
        await loadAll()
    }

    @discardableResult
    private func save(name: String? = nil, findable: Bool? = nil, avatar: String? = nil) async throws -> Me {
        let changes = Changes(secret: Self.secret(of: identity.owner), name: name, findable: findable, avatar: avatar)
        let saved: Me = try await identity.call("POST", "v1/profile", body: changes)
        if !isDeleted { keep(saved) }
        return saved
    }

    private func keep(_ me: Me?) {
        // Gone, or someone else from now on: not their photo.
        if me == nil || (self.me != nil && self.me?.id != me?.id) {
            setPhoto(nil)
            setGooglePhoto(nil)
        }
        self.me = me
        defaults.set(me.flatMap { try? JSONEncoder().encode($0) }, forKey: Self.savedKey)
        GameNotifications.shared.syncWithRelay()
    }

    private func setDeleted(_ deleted: Bool) {
        isDeleted = deleted
        defaults.set(deleted, forKey: Self.deletedKey)
    }

    /// 32 random bytes, saved before the relay hears of them, so a lost answer loses nothing.
    static func secret(of owner: String) -> String {
        if let secret = keptSecret(of: owner) { return secret }
        let secret = newSecret()
        Keychain.write(secret, account: PlayerPlace.account(Keychain.secret, of: owner), movesToNewPhone: true)
        return secret
    }

    static func keptSecret(of owner: String) -> String? {
        Keychain.read(PlayerPlace.account(Keychain.secret, of: owner))
    }

    static func newSecret() -> String {
        let bytes = (0..<32).map { _ in UInt8.random(in: .min ... .max) }
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    // MARK: - Friends

    func loadFriends() async {
        guard me != nil, !isDeleted else { return }
        await perform { try await self.fetchFriends() }
    }

    private func fetchFriends() async throws {
        struct Reply: Decodable { let friends: [Friend] }
        let reply: Reply = try await identity.call("GET", "v1/friends")
        if people != reply.friends { people = reply.friends }
        if !people.isEmpty { wake() }
        if !friendsLoaded { friendsLoaded = true }
        if let me { notices.heard(friends: friends.map { ($0.id, $0.shownName, $0.avatar) }, of: me.id) }
    }

    /// Everything on the Friends page.
    func loadAll() async {
        guard me != nil, !isDeleted else { return }
        await perform { try await self.fetchAll() }
    }

    private func fetchAll() async throws {
        struct RecentReply: Decodable { let players: [Recent] }
        struct BlockedReply: Decodable { let players: [Blocked] }
        async let recentReply: RecentReply = identity.call("GET", "v1/recent")
        async let blockedReply: BlockedReply = identity.call("GET", "v1/blocks")
        try await fetchFriends()
        recent = try await recentReply.players
        blocked = try await blockedReply.players
    }

    /// Keeps the green dots right while a page with players is open. Quiet: a problem with this
    /// is no news. `recent`: that list too.
    func followOnline(recent withRecent: Bool = false) async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(15))
            guard !Task.isCancelled else { return }
            await refresh(recent: withRecent)
        }
    }

    /// How many friends are online, on Home: now, then each minute. Quiet, as `followOnline`.
    func followFriends() async {
        while !Task.isCancelled {
            await refresh(recent: false)
            try? await Task.sleep(for: .seconds(60))
        }
    }

    private func refresh(recent withRecent: Bool) async {
        struct RecentReply: Decodable { let players: [Recent] }
        // A quiet player has no friends to follow.
        guard me != nil, !needsProfile, !isQuiet else { return }
        try? await fetchFriends()
        if withRecent, let reply: RecentReply = try? await identity.call("GET", "v1/recent"), reply.players != recent {
            recent = reply.players
        }
    }

    /// Players with this ID, or whose name starts with it. Throws for the page to show.
    func search(_ query: String) async throws -> [Found] {
        struct Query: Encodable { let query: String }
        struct Reply: Decodable { let players: [Found] }
        let reply: Reply = try await identity.call("POST", "v1/players/search", body: Query(query: query))
        return reply.players
    }

    /// Sends a friend request, or accepts theirs. How things stand now, or nil on a problem.
    @discardableResult
    func add(_ id: String) async -> Relation? {
        struct Reply: Decodable { let state: Relation }
        var state: Relation?
        await perform {
            let reply: Reply = try await identity.call("POST", "v1/friends/\(id)")
            state = reply.state
            GameNotifications.shared.offer()
            // Their request, accepted here: nothing new to us when the list comes.
            if reply.state == .friends, let them = self.people.first(where: { $0.id == id }) {
                notices.accepted(id, name: them.shownName, avatar: them.avatar)
            }
            try await self.fetchFriends()
        }
        return state
    }

    /// Removes a friend, declines their request, or takes ours back.
    func remove(_ id: String) async {
        await perform {
            let _: Empty = try await identity.call("DELETE", "v1/friends/\(id)")
            self.people.removeAll { $0.id == id }
        }
    }

    // MARK: - Invites to a game

    /// Asks a friend into the room with this code. Throws for the lobby to say.
    func invite(_ id: String, code: String) async throws {
        let _: Empty = try await identity.call("POST", "v1/invites/\(id)", body: ["code": code])
        GameNotifications.shared.offer()
    }

    /// Our own invite to this friend.
    func takeBackInvite(_ id: String) {
        Task {
            let _: Empty? = try? await identity.call("DELETE", "v1/invites/\(id)/sent")
        }
    }

    /// What waits for an answer, from the relay's own words or its answer to ours.
    struct Waiting: Decodable {
        let invites: [GameInvite]
        let requests: [FriendRequest]
        /// Nil from an older relay.
        var sent: [SentInvite]?
        var asks: [JoinAsk]?
        var asked: [Asked]?
        /// Only when asked.
        let slow: Bool?
    }

    /// Hears of invites at once for as long as the task runs.
    func keepInviteLine() async {
        inviteLine.onChange = { [weak self] in self?.invitesLive = $0 }
        inviteLine.onText = { [weak self] text in
            guard let self, let waiting = try? JSONDecoder().decode(Waiting.self, from: Data(text.utf8)) else { return }
            self.saidOnLine += 1
            Task { await self.take(waiting) }
        }
        await inviteLine.run { self.me != nil && !self.needsProfile && !self.isQuiet }
    }

    /// The invites to show. One answered and gone from the relay is forgotten: asked into the same
    /// game again (taken off the team and added back, or a change of mind), it shows again.
    nonisolated static func unanswered(_ invites: [GameInvite], _ answered: inout Set<String>) -> [GameInvite] {
        answered.formIntersection(invites.map(\.code))
        return invites.filter { !answered.contains($0.code) }
    }

    private func take(_ waiting: Waiting) async {
        // Someone else plays by now.
        guard me != nil, !needsProfile, self === Self.shared else { return }
        if !waiting.invites.isEmpty || !waiting.requests.isEmpty { wake() }
        // Answered ones left `gameInvites` at once, so what's gone now ended by itself.
        for invite in Notices.missed(gameInvites, now: waiting.invites) {
            notices.add(.missedInvite(invite.id, name: invite.name, avatar: invite.avatar, at: .now))
        }
        let new = Self.unanswered(waiting.invites, &answeredCodes)
        if new != gameInvites { gameInvites = new }
        if let sent = waiting.sent { NearbyMatch.shared.heard(sent) }
        let asks = waiting.asks ?? []
        answeredAsks.formIntersection(asks.map(\.id))
        let newAsks = asks.filter { !answeredAsks.contains($0.id) }
        if newAsks != joinAsks { joinAsks = newAsks }
        if let before = asking {
            let (now, note) = Self.next(before, asked: waiting.asked ?? [], invited: new.contains { $0.id == before.id })
            if now != before { asking = now }
            if let note {
                askNote = note
                takeBackAsk(before.id)
                // Their button goes with what we just said.
                Task { await refresh(recent: true) }
            }
        }
        // Answered and gone: a new request from them asks again.
        quietRequests.formIntersection(waiting.requests.map(\.id))
        let requests = waiting.requests.filter { !quietRequests.contains($0.id) }
        if requests != newRequests {
            newRequests = requests
            // The count on Friends.
            await loadFriends()
        }
    }

    /// Quiet: the next look may work.
    /// False when there was nobody to ask or no answer.
    @discardableResult
    func checkInvites() async -> Bool {
        guard me != nil, !needsProfile, !invitesUnknown else { return false }
        let said = saidOnLine
        do {
            let reply: Waiting = try await identity.call("GET", "v1/invites")
            invitesSlow = reply.slow == true
            if said == saidOnLine { await take(reply) }
            return true
        } catch let failure as PlayerIdentity.Failure where failure.isUnknownRoute {
            invitesUnknown = true
        } catch {}
        return false
    }

    /// Where the player is, for how often to look for invites.
    enum InvitePlace {
        case multiplayer, menus, run
    }

    /// Until the next look. With the live line only now and then, in case it missed something and to
    /// show us online (the relay's 75 seconds allow two misses). Else quickest where players wait for each other. Slower everywhere once the
    /// server has had enough for today, or when it doesn't answer.
    nonisolated static func inviteWait(_ place: InvitePlace, answered: Bool, slow: Bool, live: Bool) -> Duration {
        if live, answered { return .seconds(30) }
        guard answered, !slow else { return .seconds(5) }
        switch place {
        case .multiplayer: return .seconds(1)
        case .menus: return .seconds(2)
        case .run: return .seconds(5)
        }
    }

    /// What the player is doing, for those whose invites wait here.
    enum OwnStatus: String {
        case free, playing, team
    }

    /// Tells those who invited us. Quiet: tried a few times, until the task is cancelled.
    func report(_ status: OwnStatus) async {
        for _ in 0..<3 where !Task.isCancelled {
            do {
                let _: Empty = try await identity.call("POST", "v1/invites", body: ["status": status.rawValue])
                return
            } catch let failure as PlayerIdentity.Failure where failure.isUnknownRoute {
                return
            } catch {
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }

    /// Yes or no: it goes away here at once, then on the relay, which tells the sender of a no.
    func answered(_ invite: GameInvite, declined: Bool) {
        answeredCodes.insert(invite.code)
        if asking?.id == invite.id { asking = nil }
        gameInvites.removeAll { $0.id == invite.id }
        Task {
            let _: Empty? = try? await identity.call("DELETE", "v1/invites/\(invite.id)", query: declined ? [.init(name: "declined", value: "1")] : [])
        }
    }

    // MARK: - Asking to join a team

    /// May we join their team? One at a time: asking another takes the last one back.
    func askToJoin(_ id: String, name: String) {
        askNote = nil
        asking = Asking(id: id, name: name)
        Task {
            do {
                let _: Empty = try await identity.call("POST", "v1/asks/\(id)")
                if asking?.id == id { asking?.isSending = false } else if asking == nil { takeBackAsk(id) }
            } catch {
                guard asking?.id == id else { return }
                asking = nil
                askNote = error.localizedDescription
                // Their team changed since the lists came.
                await refresh(recent: true)
            }
        }
    }

    /// Not any more: a change of mind, or another game.
    func stopAsking() {
        guard let asking else { return }
        self.asking = nil
        takeBackAsk(asking.id)
    }

    private func takeBackAsk(_ id: String) {
        Task {
            let _: Empty? = try? await identity.call("DELETE", "v1/asks/\(id)/sent")
        }
    }

    /// What we asked, after the relay's latest word, and what to tell the player when it's over.
    nonisolated static func next(_ asking: Asking, asked: [Asked], invited: Bool) -> (Asking?, note: String?) {
        // Their yes. Lists from before the relay had our ask say nothing about it.
        if invited || asking.isSending { return (asking, nil) }
        guard let status = asked.first(where: { $0.id == asking.id })?.status else {
            return asking.isListed ? (nil, "\(asking.name) didn't answer.") : (asking, nil)
        }
        switch status {
        case "declined": return (nil, "\(asking.name) said not now.")
        case "full": return (nil, "Their team is full now.")
        case "gone": return (nil, "\(asking.name) isn't in a team any more.")
        default:
            var now = asking
            now.isListed = true
            now.waitsForMatch = status == "playing"
            return (now, nil)
        }
    }

    /// Yes or no to someone who wants to join. After a yes comes our invite. True once the relay has it.
    func answer(_ ask: JoinAsk, yes: Bool) async -> Bool {
        answeredAsks.insert(ask.id)
        joinAsks.removeAll { $0.id == ask.id }
        do {
            let _: Empty = try await identity.call("DELETE", "v1/asks/\(ask.id)", query: [.init(name: "answer", value: yes ? "yes" : "no")])
            return true
        } catch {
            // It asks again.
            answeredAsks.remove(ask.id)
            return false
        }
    }

    /// Tells friends and recent players which team we're in, if any. Quiet: until the relay has it
    /// or the task is cancelled.
    func report(team: TeamState?) async {
        while !Task.isCancelled {
            do {
                let _: Empty = try await identity.call("POST", "v1/game", body: ["game": team?.rawValue ?? "none"])
                return
            } catch let failure as PlayerIdentity.Failure where failure.isUnknownRoute {
                return
            } catch {
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }

    /// Accept or Reject on the prompt. If that fails, it asks again.
    func answer(_ request: FriendRequest, accept: Bool) {
        putOff(request)
        Task {
            if accept { await add(request.id) } else { await remove(request.id) }
            if relation(with: request.id) == .received { quietRequests.remove(request.id) }
        }
    }

    /// Later on the prompt.
    func putOff(_ request: FriendRequest) {
        quietRequests.insert(request.id)
        newRequests.removeAll { $0.id == request.id }
    }

    /// An empty nickname goes back to their own name.
    func edit(_ id: String, nickname: String? = nil, pinned: Bool? = nil) async {
        struct Edit: Encodable {
            let nickname: String?
            let pinned: Bool?
        }
        await perform {
            let _: Empty = try await identity.call("PATCH", "v1/friends/\(id)", body: Edit(nickname: nickname, pinned: pinned))
            try await self.fetchFriends()
        }
    }

    /// They can't find us, ask to be friends or join our online games any more, and are off
    /// every list here. True once the relay has it.
    @discardableResult
    func block(_ id: String) async -> Bool {
        var done = false
        await perform {
            let _: Empty = try await identity.call("POST", "v1/blocks/\(id)")
            done = true
            notices.forget(player: id)
            try await self.fetchAll()
        }
        return done
    }

    func unblock(_ id: String) async {
        await perform {
            let _: Empty = try await identity.call("DELETE", "v1/blocks/\(id)")
            try await self.fetchAll()
        }
    }

    /// True once the relay has it.
    func report(_ id: String, for reason: ReportReason) async -> Bool {
        var sent = false
        await perform {
            let _: Empty = try await identity.call("POST", "v1/reports/\(id)", body: ["reason": reason.rawValue])
            sent = true
        }
        return sent
    }

    private func perform(_ work: () async throws -> Void) async {
        do {
            try await work()
            problem = nil
        } catch is CancellationError {
            // The page closed.
        } catch {
            problem = error.localizedDescription
        }
    }
}
