import Foundation
import CoreGraphics

/// Helps new players past their first minutes (#32): gentler first runs, and a free
/// resume with a tip after a few quick deaths in a row.
enum NewPlayerHelp {
    /// Runs since install that start gentler. Counted from lifetime rounds, so a
    /// reinstall with iCloud progress doesn't start gentle again.
    static let gentleRuns = 3
    /// Gentle runs: bars rise this much of their normal speed.
    static let gentleRiseFactor: CGFloat = 0.8
    /// Gentle runs: level 2 comes after 10 bars instead of 20; later levels every 20 as usual.
    static let gentleLevelBonusBars = 10

    /// A death this early in a run counts as quick.
    static let quickDeathSeconds: TimeInterval = 20
    /// Quick deaths in a row that bring the help.
    static let quickDeathsForHelp = 3

    static func isGentle(roundsPlayed: Int) -> Bool {
        roundsPlayed < gentleRuns
    }

    enum Tip: Equatable {
        /// Touched the top: drop off a bar instead of riding it up.
        case drop
        /// Fell to the saw: land on a bar on the way down.
        case land

        var title: String {
            switch self {
            case .drop: return "Red line trouble?"
            case .land: return "Saw trouble?"
            }
        }

        var text: String {
            switch self {
            case .drop: return "Roll off the edge sooner."
            case .land: return "Wait for a bar below, then drop."
            }
        }

        /// The goal of Learn by playing that practises it.
        var step: LessonStep {
            switch self {
            case .drop: return .stayLow
            case .land: return .landLow
            }
        }
    }

    static func tip(diedAtBottom: Bool) -> Tip {
        diedAtBottom ? .land : .drop
    }
}

/// Counts quick deaths in a row and offers help at most once a day.
struct QuickDeathTracker: Equatable {
    var streak = 0
    /// Day the help was last offered (yyyy-MM-dd).
    var lastHelpDay: String?

    /// Records a death; true when this Game Over should offer the help.
    mutating func noteDeath(elapsed: TimeInterval, today: String) -> Bool {
        guard elapsed < NewPlayerHelp.quickDeathSeconds else {
            streak = 0
            return false
        }
        streak += 1
        guard streak >= NewPlayerHelp.quickDeathsForHelp, lastHelpDay != today else { return false }
        streak = 0
        lastHelpDay = today
        return true
    }
}

extension QuickDeathTracker {
    private static let streakKey = "help.quickDeathStreak.v1"
    private static let dayKey = "help.lastHelpDay.v1"

    static func load(_ defaults: UserDefaults = .player) -> QuickDeathTracker {
        QuickDeathTracker(
            streak: defaults.integer(forKey: streakKey),
            lastHelpDay: defaults.string(forKey: dayKey)
        )
    }

    func save(_ defaults: UserDefaults = .player) {
        defaults.set(streak, forKey: Self.streakKey)
        defaults.set(lastHelpDay, forKey: Self.dayKey)
    }

    static func dayString(_ date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}
