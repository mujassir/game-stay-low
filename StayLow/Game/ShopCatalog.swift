import Foundation

/// A look sold in the Shop. Each kind has a free Classic style.
protocol LookStyle: CaseIterable, Identifiable, Hashable, RawRepresentable where RawValue == String {
    static var kind: LookKind { get }
    static var classic: Self { get }
    var title: String { get }
    /// One line saying what it looks like.
    var blurb: String { get }
}

extension LookStyle {
    var id: String { rawValue }
    /// Key for ownership, unique across kinds.
    var ownershipID: String { "\(Self.kind.rawValue).\(rawValue)" }
    var isClassic: Bool { self == Self.classic }
    /// Looks are only sold for a time; Classic is always free.
    static var passes: [TimePass] { kind.passes }
}

enum LookKind: String, CaseIterable {
    case burst
    case landing
    case bar

    var title: String {
        switch self {
        case .burst: return "Burst effect"
        case .landing: return "Landing effect"
        case .bar: return "Bar style"
        }
    }

    /// Nothing is sold forever: each look is worn for a set real time from purchase.
    var passes: [TimePass] {
        switch self {
        case .burst: return [TimePass(duration: TimePass.day, gems: 6), TimePass(duration: 7 * TimePass.day, gems: 20)]
        case .landing: return [TimePass(duration: TimePass.day, gems: 3), TimePass(duration: 7 * TimePass.day, gems: 10)]
        case .bar: return [TimePass(duration: TimePass.day, gems: 8), TimePass(duration: 7 * TimePass.day, gems: 25)]
        }
    }
}

/// A length of real time sold for gems. The clock runs whether the player plays or not.
struct TimePass: Identifiable, Equatable {
    static let day: TimeInterval = 86_400

    let duration: TimeInterval
    let gems: Int

    var id: TimeInterval { duration }

    /// "30 min", "1 hour", "1 day", "7 days".
    static func durationText(_ duration: TimeInterval) -> String {
        let minutes = Int(duration / 60)
        if minutes < 60 { return "\(minutes) min" }
        let hours = minutes / 60
        if hours >= 24, hours % 24 == 0 {
            let days = hours / 24
            return days == 1 ? "1 day" : "\(days) days"
        }
        return hours == 1 ? "1 hour" : "\(hours) hours"
    }

    /// Time left, e.g. "42 min", "23 h 10 min" or "6 d 4 h".
    static func remainingText(_ remaining: TimeInterval) -> String {
        let minutes = max(1, Int((remaining / 60).rounded(.up)))
        guard minutes >= 60 else { return "\(minutes) min" }
        let hours = minutes / 60
        if hours >= 24 {
            let rest = hours % 24
            return rest == 0 ? "\(hours / 24) d" : "\(hours / 24) d \(rest) h"
        }
        let rest = minutes % 60
        return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }
}

enum BurstStyle: String, LookStyle {
    case classic
    case fireworks
    case gemShatter
    case lightning

    static let kind = LookKind.burst

    var title: String {
        switch self {
        case .classic: return "Classic"
        case .fireworks: return "Fireworks"
        case .gemShatter: return "Gem Shatter"
        case .lightning: return "Lightning"
        }
    }

    var blurb: String {
        switch self {
        case .classic: return "Gold and orange."
        case .fireworks: return "Bursts of every color."
        case .gemShatter: return "Bars break into purple gem pieces."
        case .lightning: return "Blue and white flashes."
        }
    }
}

enum LandingStyle: String, LookStyle {
    case classic
    case dust
    case ripple
    case stars

    static let kind = LookKind.landing

    var title: String {
        switch self {
        case .classic: return "Classic"
        case .dust: return "Dust"
        case .ripple: return "Ripple"
        case .stars: return "Stars"
        }
    }

    var blurb: String {
        switch self {
        case .classic: return "No effect."
        case .dust: return "Puffs at the ball's sides."
        case .ripple: return "A ring spreads over the bar."
        case .stars: return "Gold sparks."
        }
    }
}

enum BarStyle: String, LookStyle {
    case classic
    case neon
    case wood
    case ice
    case candy

    static let kind = LookKind.bar

    var title: String {
        switch self {
        case .classic: return "Classic"
        case .neon: return "Neon"
        case .wood: return "Wood"
        case .ice: return "Ice"
        case .candy: return "Candy"
        }
    }

    var blurb: String {
        switch self {
        case .classic: return "Plain bars."
        case .neon: return "Bright teal with a glowing edge."
        case .wood: return "Warm brown planks."
        case .ice: return "Pale blue with a frosty edge."
        case .candy: return "Pink with a white edge."
        }
    }
}

/// Doubles what is collected in runs, for a set real time from purchase.
enum Doubler: String, CaseIterable, Identifiable {
    /// Rings collected in runs.
    case rings
    /// Gems found on bars.
    case gems

    var id: String { rawValue }

    var title: String {
        switch self {
        case .rings: return "Ring Doubler"
        case .gems: return "Gem Doubler"
        }
    }

    var blurb: String {
        switch self {
        case .rings: return "Rings you collect in runs count twice. The clock runs whether you play or not."
        case .gems: return "Gems you find on bars count twice. The clock runs whether you play or not."
        }
    }

    typealias Pack = TimePass

    var packs: [Pack] {
        switch self {
        case .rings: return [Pack(duration: 3_600, gems: 5), Pack(duration: 86_400, gems: 20)]
        // No long Gem Doubler: gems that earn more gems could become a loop.
        case .gems: return [Pack(duration: 1_800, gems: 15)]
        }
    }
}

/// Auto Burst for an hour of real time, instead of single saves.
enum AutoBurstPass: String, CaseIterable, Identifiable {
    /// One save in each run while the hour lasts.
    case oncePerRun
    /// Every save while the hour lasts. Burst must still be full.
    case unlimited

    var id: String { rawValue }

    var duration: TimeInterval { 3_600 }

    var gems: Int {
        switch self {
        case .oncePerRun: return 12
        case .unlimited: return 30
        }
    }

    /// Button text.
    var label: String {
        switch self {
        case .oncePerRun: return "1 hour, 1 per run"
        case .unlimited: return "1 hour, unlimited"
        }
    }

    var title: String {
        switch self {
        case .oncePerRun: return "Auto Burst, 1 per run"
        case .unlimited: return "Auto Burst, unlimited"
        }
    }
}

/// Start the next run at a higher level. Bought as single uses.
enum HeadStart: Int, CaseIterable, Identifiable {
    case level5 = 5
    case level10 = 10

    var id: Int { rawValue }
    var level: Int { rawValue }
    var title: String { "Level \(level)" }

    var gems: Int {
        switch self {
        case .level5: return 5
        case .level10: return 12
        }
    }

    /// Only up to half the player's best level.
    var requiredBestLevel: Int { level * 2 }
}
