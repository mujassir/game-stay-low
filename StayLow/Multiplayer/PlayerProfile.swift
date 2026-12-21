import Foundation

/// This player's Stay Low profile and friends (#71), kept by the relay: no Game Center. The
/// profile outlives the App Attest key: a secret in the Keychain gets it back after a
/// reinstall.
@MainActor
final class PlayerProfile: ObservableObject {
    static let shared = PlayerProfile()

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
        var gender: Gender?
    }

    /// Optional. Only friends see it.
    enum Gender: String, Codable, CaseIterable, Identifiable {
        case male, female

        var id: String { rawValue }
        var title: String { self == .male ? "Male" : "Female" }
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
        let gender: Gender?
        /// Ours for them; only we see it.
        let nickname: String?
        let pinned: Bool
        let state: Relation

        var shownName: String { nickname ?? name }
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

        var date: Date { Date(timeIntervalSince1970: played / 1000) }
    }

    struct Blocked: Decodable, Equatable, Identifiable {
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
    }

    @Published private(set) var me: Me?
    /// Friends and requests both ways, pinned first, then by name.
    @Published private(set) var people: [Friend] = []
    @Published private(set) var friendsLoaded = false
    /// Newest first. Friends too; never blocked players.
    @Published private(set) var recent: [Recent] = []
    @Published private(set) var blocked: [Blocked] = []
    /// The player agreed to have a profile, on this install or an earlier one. Nothing is
    /// sent before that.
    @Published private(set) var hasAgreed: Bool
    /// The player deleted their profile here: don't make another until they ask.
    @Published private(set) var isDeleted = UserDefaults.standard.bool(forKey: PlayerProfile.deletedKey)
    @Published var problem: String?

    /// Online play and friends wait for `make`.
    var needsProfile: Bool { isDeleted || !hasAgreed }

    var friends: [Friend] { people.filter { $0.state == .friends } }
    var received: [Friend] { people.filter { $0.state == .received } }
    var sent: [Friend] { people.filter { $0.state == .sent } }

    private static let deletedKey = "profile.deleted"
    private static let savedKey = "profile.me"
    private static let secretAccount = "profileSecret"

    private init() {
        // Shown at once, also offline; the relay's answer replaces it.
        let saved = UserDefaults.standard.data(forKey: Self.savedKey).flatMap { try? JSONDecoder().decode(Me.self, from: $0) }
        me = saved
        hasAgreed = saved != nil || Keychain.read(Self.secretAccount) != nil
    }

    // MARK: - ID

    private static let idCharacters = Set("ABCDEFGHJKMNPQRSTUVWXYZ23456789")

    /// Shown and shared as 7KQ4-M2XP.
    static func formatted(_ id: String) -> String {
        id.count == 8 ? "\(id.prefix(4))-\(id.suffix(4))" : id
    }

    /// As typed or pasted, dash and spaces dropped; nil when it can't be an ID.
    static func cleanID(_ text: String) -> String? {
        let id = text.uppercased().filter { $0 != "-" && !$0.isWhitespace }
        return id.count == 8 && id.allSatisfy(idCharacters.contains) ? id : nil
    }

    // MARK: - Profile

    private struct Changes: Encodable {
        let secret: String
        var name: String?
        var findable: Bool?
        /// Empty clears it.
        var avatar: String?
        var gender: String?
    }

    private struct Empty: Decodable {}

    /// Gets the profile, with the name used in multiplayer. Only once the player has made one.
    func load() async {
        guard !needsProfile else { return }
        await perform { _ = try await self.save(name: NearbyMatch.shared.displayName) }
    }

    /// The player said yes on the Make a Profile page. Throws for the page to show.
    func make(name: String, findable: Bool) async throws {
        // Before the server hears of it: a refused name would leave a profile called "Player".
        guard !PlayerName.isOffensive(name) else { throw PlayerIdentity.Failure.refused(Self.nameNotAllowed) }
        let made = try await save(name: name, findable: findable)
        setDeleted(false)
        hasAgreed = true
        keep(made)
        useName(made.name)
        problem = nil
        guard made.nameRefused != true else { throw PlayerIdentity.Failure.refused(Self.nameNotAllowed) }
    }

    private static let nameNotAllowed = "That name isn't allowed. Pick another."

    /// The same name in games, nearby ones too.
    private func useName(_ name: String) {
        NearbyMatch.shared.playerName = name
        NearbyMatch.shared.refreshAdvertisement()
    }

    /// The player edited their name on the Multiplayer page.
    func nameChanged() async {
        guard me != nil, me?.name != NearbyMatch.shared.displayName else { return }
        await load()
    }

    func setFindable(_ findable: Bool) async {
        await perform { _ = try await self.save(findable: findable) }
    }

    func delete() async {
        await perform {
            let _: Empty = try await PlayerIdentity.shared.call("DELETE", "v1/profile")
            Keychain.delete(Self.secretAccount)
            self.setDeleted(true)
            self.hasAgreed = false
            self.keep(nil)
            self.people = []
            self.recent = []
            self.blocked = []
            self.friendsLoaded = false
        }
    }

    /// From the edit page. Throws for the page to show. A name that isn't allowed stays as it was.
    func saveCard(name: String, avatar: String?, gender: Gender?) async throws {
        let checked = try await save(name: name, avatar: avatar ?? "", gender: gender?.rawValue ?? "")
        guard checked.nameRefused != true else { throw PlayerIdentity.Failure.refused(Self.nameNotAllowed) }
        useName(checked.name)
        problem = nil
    }

    @discardableResult
    private func save(name: String? = nil, findable: Bool? = nil, avatar: String? = nil, gender: String? = nil) async throws -> Me {
        let changes = Changes(secret: Self.secret(), name: name, findable: findable, avatar: avatar, gender: gender)
        let saved: Me = try await PlayerIdentity.shared.call("POST", "v1/profile", body: changes)
        if !isDeleted { keep(saved) }
        return saved
    }

    private func keep(_ me: Me?) {
        self.me = me
        UserDefaults.standard.set(me.flatMap { try? JSONEncoder().encode($0) }, forKey: Self.savedKey)
    }

    private func setDeleted(_ deleted: Bool) {
        isDeleted = deleted
        UserDefaults.standard.set(deleted, forKey: Self.deletedKey)
    }

    /// 32 random bytes, saved before the relay hears of them, so a lost answer loses nothing.
    private static func secret() -> String {
        if let secret = Keychain.read(secretAccount) { return secret }
        let bytes = (0..<32).map { _ in UInt8.random(in: .min ... .max) }
        let secret = Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        Keychain.write(secret, account: secretAccount, movesToNewPhone: true)
        return secret
    }

    // MARK: - Friends

    func loadFriends() async {
        guard me != nil, !isDeleted else { return }
        await perform { try await self.fetchFriends() }
    }

    private func fetchFriends() async throws {
        struct Reply: Decodable { let friends: [Friend] }
        let reply: Reply = try await PlayerIdentity.shared.call("GET", "v1/friends")
        people = reply.friends
        friendsLoaded = true
    }

    /// Everything on the Friends page.
    func loadAll() async {
        guard me != nil, !isDeleted else { return }
        await perform { try await self.fetchAll() }
    }

    private func fetchAll() async throws {
        struct RecentReply: Decodable { let players: [Recent] }
        struct BlockedReply: Decodable { let players: [Blocked] }
        async let recentReply: RecentReply = PlayerIdentity.shared.call("GET", "v1/recent")
        async let blockedReply: BlockedReply = PlayerIdentity.shared.call("GET", "v1/blocks")
        try await fetchFriends()
        recent = try await recentReply.players
        blocked = try await blockedReply.players
    }

    /// Players with this ID, or whose name starts with it. Throws for the page to show.
    func search(_ query: String) async throws -> [Found] {
        struct Query: Encodable { let query: String }
        struct Reply: Decodable { let players: [Found] }
        let reply: Reply = try await PlayerIdentity.shared.call("POST", "v1/players/search", body: Query(query: query))
        return reply.players
    }

    /// Sends a friend request, or accepts theirs. How things stand now, or nil on a problem.
    @discardableResult
    func add(_ id: String) async -> Relation? {
        struct Reply: Decodable { let state: Relation }
        var state: Relation?
        await perform {
            let reply: Reply = try await PlayerIdentity.shared.call("POST", "v1/friends/\(id)")
            state = reply.state
            try await self.fetchFriends()
        }
        return state
    }

    /// Removes a friend, declines their request, or takes ours back.
    func remove(_ id: String) async {
        await perform {
            let _: Empty = try await PlayerIdentity.shared.call("DELETE", "v1/friends/\(id)")
            self.people.removeAll { $0.id == id }
        }
    }

    /// An empty nickname goes back to their own name.
    func edit(_ id: String, nickname: String? = nil, pinned: Bool? = nil) async {
        struct Edit: Encodable {
            let nickname: String?
            let pinned: Bool?
        }
        await perform {
            let _: Empty = try await PlayerIdentity.shared.call("PATCH", "v1/friends/\(id)", body: Edit(nickname: nickname, pinned: pinned))
            try await self.fetchFriends()
        }
    }

    /// They can't find us, ask to be friends or join our online games any more, and are off
    /// every list here. True once the relay has it.
    @discardableResult
    func block(_ id: String) async -> Bool {
        var done = false
        await perform {
            let _: Empty = try await PlayerIdentity.shared.call("POST", "v1/blocks/\(id)")
            done = true
            try await self.fetchAll()
        }
        return done
    }

    func unblock(_ id: String) async {
        await perform {
            let _: Empty = try await PlayerIdentity.shared.call("DELETE", "v1/blocks/\(id)")
            try await self.fetchAll()
        }
    }

    /// True once the relay has it.
    func report(_ id: String, for reason: ReportReason) async -> Bool {
        var sent = false
        await perform {
            let _: Empty = try await PlayerIdentity.shared.call("POST", "v1/reports/\(id)", body: ["reason": reason.rawValue])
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
