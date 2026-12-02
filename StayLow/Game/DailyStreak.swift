import Foundation

/// Rules for the 7-day daily gift. Pure logic — storage lives in `LocalLeaderboard`.
struct DailyStreak: Equatable {
    /// Rings for days 1–7. Day 7 is the usual 250 plus a 1,000 bonus.
    static let rewards = [250, 250, 250, 300, 300, 350, 1250]
    static let finalDayBonus = 1000
    static var length: Int { rewards.count }

    /// Last claimed day in the cycle (1–7), or 0 if nothing has been claimed under the streak rules.
    var day: Int = 0
    /// One missed day is forgiven per cycle.
    var graceUsed: Bool = false

    struct Claim: Equatable {
        let day: Int
        let rings: Int
        let usesGrace: Bool

        var isFinalDay: Bool { day == DailyStreak.length }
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
        if gap == 1 { return Self.claim(day: day + 1) }
        if gap == 2, !graceUsed { return Self.claim(day: day + 1, usesGrace: true) }
        return Self.claim(day: 1)
    }

    mutating func apply(_ claim: Claim) {
        // A new cycle gets a fresh forgiven day.
        graceUsed = claim.day == 1 ? false : (graceUsed || claim.usesGrace)
        day = claim.day
    }

    private static func claim(day: Int, usesGrace: Bool = false) -> Claim {
        Claim(day: day, rings: rings(forDay: day), usesGrace: usesGrace)
    }
}
