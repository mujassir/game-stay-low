import Foundation

/// Something that happened, kept for the notification list's Earlier part: a new friend, an invite
/// that ended unanswered, a season's medal, a new career title. What still waits for an answer isn't
/// here: that comes from the relay (`PlayerProfile`).
struct Notice: Codable, Equatable, Identifiable {
    enum Kind: String, Codable {
        case friends, missedInvite, seasonEnded, rankUp
    }

    /// One per kind and subject: the same thing again replaces the last.
    var id: String
    var kind: Kind
    /// The other player's public ID, for the two about people.
    var player: String?
    /// The other player's name, the medal's tier or the new title.
    var name: String
    var avatar: String?
    var detail: String?
    var at: Date
    var isRead: Bool

    static func friends(_ id: String, name: String, avatar: String?, at: Date, isRead: Bool = false) -> Notice {
        Notice(id: "friends \(id)", kind: .friends, player: id, name: name, avatar: avatar, detail: nil, at: at, isRead: isRead)
    }

    static func missedInvite(_ id: String, name: String, avatar: String?, at: Date) -> Notice {
        Notice(id: "missed \(id)", kind: .missedInvite, player: id, name: name, avatar: avatar, detail: nil, at: at, isRead: false)
    }

    /// Read from the start: the recap has just shown it.
    static func seasonEnded(_ medal: SeasonMedal, at: Date) -> Notice {
        Notice(
            id: "season \(medal.month)", kind: .seasonEnded, player: nil, name: medal.tier.name, avatar: nil,
            detail: "+\(CareerPoints.seasonEnd(medal.tier).formatted()) career points", at: at, isRead: true
        )
    }

    /// Read from the start, as a season's.
    static func rankUp(_ rank: CareerRank, at: Date) -> Notice {
        Notice(id: "rank \(rank.title.name)", kind: .rankUp, player: nil, name: rank.title.name, avatar: nil, detail: nil, at: at, isRead: true)
    }

    var text: String {
        switch kind {
        case .friends: return "You and \(name) are friends"
        case .missedInvite: return "Missed invite from \(name)"
        case .seasonEnded: return "Season ended: \(name) medal"
        case .rankUp: return "New career title: \(name)"
        }
    }
}

/// The notices on this phone, newest first. They aren't synced.
@MainActor
final class Notices: ObservableObject {
    /// Whoever plays now: another player gets another one (`PhonePlayers`).
    static var shared = Notices(defaults: .player)

    static let most = 50
    static let keptFor: TimeInterval = 30 * 24 * 60 * 60

    @Published private(set) var list: [Notice]

    private let defaults: UserDefaults
    private let now: () -> Date
    /// The profile whose friends these are, and the friends this phone has seen for it.
    private var friendsOf: String?
    private var knownFriends: Set<String>

    private enum Keys {
        static let list = "notices.list.v1"
        static let friendsOf = "notices.friendsOf.v1"
        static let friends = "notices.friends.v1"
    }

    init(defaults: UserDefaults = .standard, now: @escaping () -> Date = { .now }) {
        self.defaults = defaults
        self.now = now
        let saved = defaults.data(forKey: Keys.list).flatMap { try? JSONDecoder().decode([Notice].self, from: $0) } ?? []
        list = Self.kept(saved, now: now())
        friendsOf = defaults.string(forKey: Keys.friendsOf)
        knownFriends = Set(defaults.stringArray(forKey: Keys.friends) ?? [])
    }

    var unread: Int { list.filter { !$0.isRead }.count }

    func add(_ notice: Notice) {
        set(Self.kept(list, adding: notice, now: now()))
    }

    /// The list was opened.
    func markRead() {
        guard unread > 0 else { return }
        set(list.map { notice in
            var notice = notice
            notice.isRead = true
            return notice
        })
    }

    /// A blocked player is in no list.
    func forget(player id: String) {
        knownFriends.remove(id)
        defaults.set(knownFriends.sorted(), forKey: Keys.friends)
        set(list.filter { $0.player != id })
    }

    /// The profile was deleted: what was about other players goes with it.
    func forgetPlayers() {
        friendsOf = nil
        knownFriends = []
        defaults.removeObject(forKey: Keys.friendsOf)
        defaults.removeObject(forKey: Keys.friends)
        set(list.filter { $0.player == nil })
    }

    /// The relay's list of our friends. Whoever is new since the last one accepted our request, here
    /// or while the game was closed. The first list of a profile only says who they are.
    func heard(friends: [(id: String, name: String, avatar: String?)], of me: String) {
        let ids = Set(friends.map(\.id))
        if friendsOf == me {
            for friend in friends where !knownFriends.contains(friend.id) {
                add(.friends(friend.id, name: friend.name, avatar: friend.avatar, at: now()))
            }
        }
        guard friendsOf != me || knownFriends != ids else { return }
        friendsOf = me
        knownFriends = ids
        defaults.set(me, forKey: Keys.friendsOf)
        defaults.set(ids.sorted(), forKey: Keys.friends)
    }

    /// We accepted their request ourselves: kept, but nothing new to us.
    func accepted(_ id: String, name: String, avatar: String?) {
        knownFriends.insert(id)
        defaults.set(knownFriends.sorted(), forKey: Keys.friends)
        add(.friends(id, name: name, avatar: avatar, at: now(), isRead: true))
    }

    private func set(_ new: [Notice]) {
        guard new != list else { return }
        list = new
        defaults.set(try? JSONEncoder().encode(new), forKey: Keys.list)
    }

    // MARK: - Rules

    /// Newest first, one per id, the last 30 days, 50 at most.
    nonisolated static func kept(_ list: [Notice], adding notice: Notice? = nil, now: Date) -> [Notice] {
        var all = list
        if let notice {
            all.removeAll { $0.id == notice.id }
            all.append(notice)
        }
        return Array(
            all.filter { now.timeIntervalSince($0.at) < keptFor }
                .sorted { $0.at > $1.at }
                .prefix(most)
        )
    }

    /// Invites that were waiting and are gone from the relay's list without an answer from us. One
    /// from the same player with a new code is the same invite still.
    nonisolated static func missed<Invite: Identifiable>(_ before: [Invite], now: [Invite]) -> [Invite] where Invite.ID == String {
        let still = Set(now.map(\.id))
        return before.filter { !still.contains($0.id) }
    }

    /// "5 min ago", "Yesterday", "12 Dec".
    nonisolated static func age(_ at: Date, now: Date, calendar: Calendar = .current) -> String {
        let seconds = now.timeIntervalSince(at)
        if seconds < 60 { return "Just now" }
        if seconds < 60 * 60 { return "\(Int(seconds / 60)) min ago" }
        if calendar.isDate(at, inSameDayAs: now) {
            let hours = Int(seconds / 3600)
            return "\(hours) hour\(hours == 1 ? "" : "s") ago"
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(at, inSameDayAs: yesterday) { return "Yesterday" }
        return at.formatted(.dateTime.day().month(.abbreviated))
    }
}
