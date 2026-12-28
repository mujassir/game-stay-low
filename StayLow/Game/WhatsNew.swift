import Foundation

/// What's New after an update: the items per release, and which version the player last saw.
/// Shown once per update on Home; new installs never see it.
enum WhatsNew {
    struct Item: Identifiable {
        let symbol: String
        let title: String
        let detail: String

        var id: String { title }
    }

    struct Release {
        let version: String
        let headline: String
        /// 3 to 5 items. Keep in step with the App Store What's New for this version.
        let items: [Item]
    }

    /// Newest first. Each entry lists what changed since the version before it.
    /// Add an item here as each feature for that version is finished.
    static let releases: [Release] = [
        // Lists everything since 1.5.3, the last version players had.
        Release(
            version: "1.5.4",
            headline: "New in Stay Low",
            items: [
                Item(
                    symbol: "paintbrush.fill",
                    title: "A New Look",
                    detail: "Home and every menu are redrawn, with new icons. Pick day or night in Settings."
                ),
                Item(
                    symbol: "graduationcap.fill",
                    title: "Learn by Playing",
                    detail: "A new How to Play where everything moves, with lessons in the real game."
                ),
                Item(
                    symbol: "person.crop.circle.fill",
                    title: "New Avatars",
                    detail: "Over 60 new characters. Yours now shows on Home, with your name."
                ),
                Item(
                    symbol: "person.3.fill",
                    title: "Teams Stay Together",
                    detail: "Your online team stays for the next match."
                ),
                Item(
                    symbol: "trophy.fill",
                    title: "Clearer Matches",
                    detail: "See everyone's progress, and why the winner won."
                )
            ]
        ),
        // Lists everything since 1.5.2.
        Release(
            version: "1.5.3",
            headline: "New in Stay Low",
            items: [
                Item(
                    symbol: "globe",
                    title: "Friends Anywhere",
                    detail: "Send an invite link or enter a friend's code. No Game Center sign-in needed."
                ),
                Item(
                    symbol: "mic.fill",
                    title: "Voice Chat",
                    detail: "Talk with your team in online games. Set the volume in Settings."
                ),
                Item(
                    symbol: "person.2.fill",
                    title: "Add Friends",
                    detail: "Find players by name or ID, or add someone you just played."
                ),
                Item(
                    symbol: "person.crop.circle.fill",
                    title: "Player Profile",
                    detail: "Pick a name and an avatar in Settings, and share your player ID."
                )
            ]
        ),
        // Lists everything since 1.4.6, the last version players had, so it covers 1.4.7 and 1.5.0 too.
        Release(
            version: "1.5.2",
            headline: "New in Stay Low",
            items: [
                Item(
                    symbol: "map.fill",
                    title: "The Map",
                    detail: "100 levels in 9 zones, then Boss Rush: every boss again, faster. Pass them all to become Champion."
                ),
                Item(
                    symbol: "star.fill",
                    title: "Earn 3 Stars",
                    detail: "Pass for 1 star, collect half the rings for 2. For 3, collect more with no resume. Stars open new zones."
                ),
                Item(
                    symbol: "crown.fill",
                    title: "Boss Levels",
                    detail: "From level 25, every fifth level is a boss with a rising saw. Win with 2 stars for double rings and gems."
                ),
                Item(
                    symbol: "heart.fill",
                    title: "Hearts",
                    detail: "New levels from Zone 2 cost a heart, given back when you pass. They refill over time, or at once for gems."
                ),
                Item(
                    symbol: "play.fill",
                    title: "Arcade and Quick Play",
                    detail: "The endless game is now Arcade, and Play starts what you played last. In battles, the last one in wins."
                )
            ]
        ),
        Release(
            version: "1.5.0",
            headline: "New in Stay Low",
            items: [
                Item(
                    symbol: "map.fill",
                    title: "The Map",
                    detail: "100 levels across 9 zones. Reach the finish bar to pass a level, then take on the next."
                ),
                Item(
                    symbol: "star.fill",
                    title: "Earn 3 Stars",
                    detail: "Pass for 1 star. Collect half the rings for 2, or 60% with no resume for 3. Stars open new zones."
                ),
                Item(
                    symbol: "crown.fill",
                    title: "Boss Levels",
                    detail: "From level 25, every fifth level is a boss with a rising saw and a new kind of bar. Beat one with 2 stars to double your rings and gems."
                ),
                Item(
                    symbol: "play.fill",
                    title: "Arcade and Quick Play",
                    detail: "The endless game is now Arcade, alone or with friends. Play on Home starts whatever you played last."
                )
            ]
        ),
        Release(
            version: "1.4.7",
            headline: "New in Stay Low",
            items: [
                Item(
                    symbol: "trophy.fill",
                    title: "Last One In Wins",
                    detail: "In every battle, the game ends once everyone else is out, and the last one in wins. In 2 v 2, the last team in."
                ),
                Item(
                    symbol: "circle.circle.fill",
                    title: "Always See Each Other",
                    detail: "Other players' balls stay on your screen after a Burst."
                ),
                Item(
                    symbol: "equal.circle.fill",
                    title: "No Points, No Winner",
                    detail: "A battle where nobody scores a point is a draw."
                ),
                Item(
                    symbol: "suit.diamond.fill",
                    title: "Earn the Win",
                    detail: "Clear at least 15 bars to get gems for a win."
                )
            ]
        ),
        Release(
            version: "1.4.6",
            headline: "New in Stay Low",
            items: [
                Item(
                    symbol: "person.2.fill",
                    title: "Tag Team for Two",
                    detail: "Team up with one friend. When one of you is down, the other keeps playing to bring you back."
                ),
                Item(
                    symbol: "heart.fill",
                    title: "Fill the Heart",
                    detail: "Collect rings to fill your partner's heart and revive them: 10 rings, then 50, 100 and 200."
                ),
                Item(
                    symbol: "suit.diamond.fill",
                    title: "Gems for Rescues",
                    detail: "Earn 1 gem for your first rescue, 2 for the next, then 5 for every rescue after that."
                ),
                Item(
                    symbol: "bolt.fill",
                    title: "Better Together",
                    detail: "Magnets and slowdowns you pick up help your partner too, and points count ×1.2 while you're both in."
                )
            ]
        ),
        Release(
            version: "1.4.5",
            headline: "New in Stay Low",
            items: [
                Item(
                    symbol: "person.2.fill",
                    title: "Multiplayer",
                    detail: "Race friends nearby, or anywhere over the internet, on the same course."
                ),
                Item(
                    symbol: "square.and.arrow.up",
                    title: "Share an Invite Link",
                    detail: "Send a link on WhatsApp or Messages. Friends tap it to join, or enter your code."
                ),
                Item(
                    symbol: "person.crop.circle.badge.plus",
                    title: "Invite Game Center Friends",
                    detail: "Pick friends from Game Center and they get an invite to your game."
                ),
                Item(
                    symbol: "flag.checkered",
                    title: "Survive, Sprint and Tag Team",
                    detail: "Last one standing, best score, or team up 2\u{00A0}v\u{00A0}2 and rescue your partner."
                ),
                Item(
                    symbol: "trophy.fill",
                    title: "Celebrate the Win",
                    detail: "Confetti for the winner, and trophies for 1st, 2nd and 3rd."
                )
            ]
        ),
        Release(
            version: "1.3.2",
            headline: "New in Stay Low",
            items: [
                Item(
                    symbol: "figure.play",
                    title: "Practice",
                    detail: "Play with no score. Pick a start level, add more rings, gems, magnets or slowdowns, and continue as often as you like."
                ),
                Item(
                    symbol: "hand.thumbsup.fill",
                    title: "A Gentler Start",
                    detail: "Your first runs start slower. After a few quick falls, you get a tip and a free resume."
                ),
                Item(
                    symbol: "ipad",
                    title: "Made for iPad",
                    detail: "Stay Low now fills the iPad screen, with larger menus and buttons."
                ),
                Item(
                    symbol: "arrow.clockwise",
                    title: "Check for Update",
                    detail: "See your version in Settings and check the App Store for a newer one."
                )
            ]
        ),
        Release(
            version: "1.3.0",
            headline: "New in Stay Low",
            items: [
                Item(
                    symbol: "trophy.fill",
                    title: "New Leaderboards and Challenges",
                    detail: "Seven new Game Center boards, from Highest Score to 60-Second Sprint, and challenges to play with friends."
                ),
                Item(
                    symbol: "flame.fill",
                    title: "Keep Your Streak",
                    detail: "Missed a day? Spend 5 gems per missed day to keep your Welcome Back streak going."
                ),
                Item(
                    symbol: "forward.fill",
                    title: "2× Speed in the Shop",
                    detail: "Unlock the 2× button for 5 gems from level 10. Already past level 10? It's yours free."
                ),
                Item(
                    symbol: "play.circle.fill",
                    title: "Power-Up Demos",
                    detail: "Tap a power-up in How to Play to watch it in action."
                )
            ]
        )
    ]

    /// This build's version, e.g. "1.2.0".
    static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    /// The newest release at or below `version`: what this build has to show.
    static func release(for version: String) -> Release? {
        releases
            .filter { !$0.items.isEmpty && compare($0.version, version) != .orderedDescending }
            .max { compare($0.version, $1.version) == .orderedAscending }
    }

    /// The release to show on launch, or nil.
    /// - Parameters:
    ///   - lastSeen: the version whose What's New the player last saw; nil if none recorded.
    ///   - isExistingPlayer: the install already has progress, so a missing `lastSeen`
    ///     means an update from a version without this sheet, not a new install.
    static func releaseToShow(appVersion: String, lastSeen: String?, isExistingPlayer: Bool) -> Release? {
        guard let release = release(for: appVersion) else { return nil }
        guard let lastSeen else { return isExistingPlayer ? release : nil }
        return compare(release.version, lastSeen) == .orderedDescending ? release : nil
    }

    /// Compares dotted versions part by part, so 1.10.0 is above 1.9.0 and 1.2 equals 1.2.0.
    static func compare(_ a: String, _ b: String) -> ComparisonResult {
        let left = a.split(separator: ".").map { Int($0) ?? 0 }
        let right = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(left.count, right.count) {
            let l = i < left.count ? left[i] : 0
            let r = i < right.count ? right[i] : 0
            if l != r { return l < r ? .orderedAscending : .orderedDescending }
        }
        return .orderedSame
    }
}

/// The last What's New version seen, kept in iCloud so a reinstall doesn't show it again.
struct WhatsNewSeen: CloudMergeable {
    var version: String

    func merged(with other: WhatsNewSeen) -> WhatsNewSeen {
        WhatsNew.compare(version, other.version) == .orderedDescending ? self : other
    }
}

@MainActor
final class WhatsNewStore {
    static let shared = WhatsNewStore()

    private let key = "whatsNew.lastSeenVersion.v1"

    private init() {}

    /// The last version seen, from this device or iCloud; nil if neither has one.
    var lastSeen: String? {
        let local = UserDefaults.standard.string(forKey: key)
        guard let local else {
            // Nothing on the device yet (e.g. a reinstall): take iCloud's without writing it back.
            return CloudSync.shared.stored(WhatsNewSeen.self, forKey: key)?.version
        }
        let merged = CloudSync.shared.sync(WhatsNewSeen(version: local), forKey: key).version
        if merged != local {
            UserDefaults.standard.set(merged, forKey: key)
        }
        return merged
    }

    /// Records `version` as seen here and in iCloud. Never moves the record backwards.
    func markSeen(_ version: String) {
        let current = lastSeen.map { WhatsNewSeen(version: $0) }
        let seen = current.map { WhatsNewSeen(version: version).merged(with: $0) } ?? WhatsNewSeen(version: version)
        let merged = CloudSync.shared.sync(seen, forKey: key)
        UserDefaults.standard.set(merged.version, forKey: key)
    }
}
