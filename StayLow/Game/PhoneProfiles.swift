import Foundation

/// One of the players on this phone, as the Profiles page shows them. Everything else of theirs is
/// kept apart (`PlayerPlace`): progress, hearts, friends, and who they are to the relay.
struct PhoneProfile: Codable, Equatable, Identifiable {
    /// The player the phone had before there were profiles: theirs are iCloud and Game Center.
    static let first = "first"

    /// Names their place on this phone. Never used again once they're gone.
    let id: String
    // From here on as they last played.
    var name = ""
    var avatar: String?
    /// The public player ID; nil without a player profile.
    var playerID: String?
    /// An account is linked, as far as this phone knows.
    var linked = false
    var level = 1
    var rings = 0
    var gems = 0
    var rank = ""
    var season = ""
}

/// Who plays on this phone: up to `max`, one of them without a linked account.
struct PhoneProfiles: Codable, Equatable {
    static let max = 3
    static let key = "players.v1"

    private(set) var playing = PhoneProfile.first
    private(set) var all = [PhoneProfile(id: PhoneProfile.first)]

    var current: PhoneProfile { all.first { $0.id == playing } ?? all[0] }
    var hasRoom: Bool { all.count < Self.max }

    /// Whoever has no account linked. Another one can't go without while there is one.
    var unlinked: PhoneProfile? { all.first { !$0.linked } }

    /// Someone else without an account: then `id` can't take their last one off.
    func unlinked(besides id: String) -> PhoneProfile? { all.first { $0.id != id && !$0.linked } }

    /// Who on this phone, other than `id`, already is this player: two can't be one and the same.
    func player(_ playerID: String, besides id: String) -> PhoneProfile? {
        all.first { $0.id != id && $0.playerID == playerID }
    }

    mutating func change(_ id: String, _ change: (inout PhoneProfile) -> Void) {
        guard let index = all.firstIndex(where: { $0.id == id }) else { return }
        change(&all[index])
    }

    /// Adds and plays them. False, with nothing changed, when it can't be.
    mutating func add(_ profile: PhoneProfile) -> Bool {
        guard hasRoom, !all.contains(where: { $0.id == profile.id }), profile.linked || unlinked == nil else { return false }
        all.append(profile)
        playing = profile.id
        return true
    }

    mutating func play(_ id: String) {
        if all.contains(where: { $0.id == id }) { playing = id }
    }

    /// The next one plays if they did. The last one stays.
    mutating func remove(_ id: String) {
        guard all.count > 1 else { return }
        all.removeAll { $0.id == id }
        if playing == id { playing = all[0].id }
    }

    /// The first player alone when there is no list, or none that makes sense.
    static func decoded(_ data: Data?) -> PhoneProfiles {
        guard let data, let saved = try? JSONDecoder().decode(PhoneProfiles.self, from: data),
              saved.all.contains(where: { $0.id == saved.playing }) else { return PhoneProfiles() }
        return saved
    }
}

/// Where one player's things are on this phone. The first one's are where the game always had them.
enum PlayerPlace {
    /// Whose game this is. Only `PhonePlayers` changes it.
    static var playing = PhoneProfiles.decoded(UserDefaults.standard.data(forKey: PhoneProfiles.key)).playing

    /// iCloud and Game Center belong to one player: the first.
    static var isFirst: Bool { playing == PhoneProfile.first }

    static func defaults(of id: String) -> UserDefaults {
        id == PhoneProfile.first ? .standard : UserDefaults(suiteName: suite(id)) ?? .standard
    }

    static func account(_ name: String, of id: String) -> String {
        id == PhoneProfile.first ? name : "\(name)-\(id)"
    }

    private static func suite(_ id: String) -> String { "profile.\(id)" }

    /// The first player's things among the phone's own (sound, look, controls, notifications).
    private static let firstKeys = [
        "leaderboard.", "forge.", "resume.", "games.", "hearts.", "map.", "challenges.", "shop.", "ladders.", "howToPlay.",
        "notices.", "profile.", "links.", "onboarding.", "run.", "home.", "help.", "playground.", "nearby.", "multiplayer.", "pendingScores."
    ]

    static func isOfFirst(_ key: String) -> Bool { firstKeys.contains { key.hasPrefix($0) } }

    /// Everything of `id` on this phone goes.
    static func forget(_ id: String) {
        if id == PhoneProfile.first {
            for key in UserDefaults.standard.dictionaryRepresentation().keys where isOfFirst(key) {
                UserDefaults.standard.removeObject(forKey: key)
            }
        } else {
            UserDefaults.standard.removePersistentDomain(forName: suite(id))
        }
        for name in Keychain.playerAccounts { Keychain.delete(account(name, of: id)) }
    }
}

extension UserDefaults {
    /// What belongs to the one playing. `standard` is the phone's.
    static var player: UserDefaults { PlayerPlace.defaults(of: PlayerPlace.playing) }
}
