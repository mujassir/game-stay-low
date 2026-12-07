import Foundation

/// Rules for the 7-day daily gift. Pure logic — storage lives in `LocalLeaderboard`.
/// Missing a day breaks the streak, unless the player keeps it with gems.
struct DailyStreak: Equatable {
    /// Rings for days 1–7. Day 7 is the usual 250 plus a 1,000 bonus.
    static let rewards = [250, 250, 250, 300, 300, 350, 1250]
    static let finalDayBonus = 1000
    static var length: Int { rewards.count }

    /// Gems to keep the streak, for each missed day.
    static let recoveryGemsPerDay = 5
    /// Missed days that can still be kept; more and the streak starts over.
    static let maxRecoverableDays = 2

    /// Last claimed day in the cycle (1–7), or 0 if nothing has been claimed under the streak rules.
    var day: Int = 0

    struct Claim: Equatable {
        let day: Int
        let rings: Int
        /// Days missed since the last claim. Above 0, this claim keeps the streak only if
        /// the player pays `recoveryGems`; otherwise `restart` applies.
        var missedDays: Int = 0

        var isFinalDay: Bool { day == DailyStreak.length }
        var isRecovery: Bool { missedDays > 0 }
        var recoveryGems: Int { missedDays * DailyStreak.recoveryGemsPerDay }
        /// What the player gets by starting over instead.
        var restart: Claim { DailyStreak.claim(day: 1) }
    }

    static func rings(forDay day: Int) -> Int {
        rewards[min(max(day, 1), length) - 1]
    }

    /// The claim available now, or nil if today's gift is already taken.
    /// - Parameter daysSinceLastClaim: calendar days since the last claim; nil if there was none.
    ///   Zero or negative (clock moved back) gives nothing and leaves the streak alone.
    func nextClaim(daysSinceLastClaim: Int?) -> Claim? {
        guard let gap = daysSinceLastClaim else { return Self.claim(day: 1) }
        guard gap > 0 else { return nil }
        // Nothing claimed yet, or a finished cycle: start a new one.
        guard day > 0, day < Self.length else { return Self.claim(day: 1) }
        let missed = gap - 1
        if missed == 0 { return Self.claim(day: day + 1) }
        if missed <= Self.maxRecoverableDays {
            return Claim(day: day + 1, rings: Self.rings(forDay: day + 1), missedDays: missed)
        }
        return Self.claim(day: 1)
    }

    mutating func apply(_ claim: Claim) {
        day = claim.day
    }

    fileprivate static func claim(day: Int) -> Claim {
        Claim(day: day, rings: rings(forDay: day))
    }
}
