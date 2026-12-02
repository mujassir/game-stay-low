import Foundation

enum ChallengePeriod: String, CaseIterable, Identifiable, Codable {
    case daily, weekly, overall

    var id: String { rawValue }

    var title: String {
        switch self {
        case .daily: return "Daily"
        case .weekly: return "Weekly"
        case .overall: return "Overall"
        }
    }
}

enum ChallengeMetric {
    case playSeconds
    case ringsCollected
    case ringsInOneGame
    case gemsCollected
    case rounds
    case bestScore
    case bestLevel
    /// One level above the player's best at the start of the day.
    case nextMaxLevel
    case consecutiveDays
    case playDays
    case daysSinceInstall
}

enum ChallengeReward: Equatable {
    case rings(Int)
    case gems(Int)
}

struct Challenge: Identifiable {
    let id: String
    let period: ChallengePeriod
    let title: String
    let metric: ChallengeMetric
    /// Fixed target; `nextMaxLevel` uses `ChallengeProgress.target` instead.
    let target: Int
    let reward: ChallengeReward

    static let all: [Challenge] = [
        // Daily
        Challenge(id: "d.play1m", period: .daily, title: "Play for 1 minute", metric: .playSeconds, target: 60, reward: .rings(500)),
        Challenge(id: "d.rings1000", period: .daily, title: "Collect 1,000 rings in a day", metric: .ringsCollected, target: 1_000, reward: .gems(1)),
        Challenge(id: "d.game500", period: .daily, title: "Collect 500 rings in a single game", metric: .ringsInOneGame, target: 500, reward: .gems(1)),
        Challenge(id: "d.nextMax", period: .daily, title: "Beat your max level", metric: .nextMaxLevel, target: 0, reward: .gems(2)),

        // Weekly
        Challenge(id: "w.days4", period: .weekly, title: "Play 4 days in a row", metric: .consecutiveDays, target: 4, reward: .gems(5)),
        Challenge(id: "w.play30m", period: .weekly, title: "Play for 30 minutes", metric: .playSeconds, target: 30 * 60, reward: .gems(3)),
        Challenge(id: "w.rings3000", period: .weekly, title: "Collect 3,000 rings in play", metric: .ringsCollected, target: 3_000, reward: .gems(3)),
        Challenge(id: "w.rounds25", period: .weekly, title: "Play 25 rounds", metric: .rounds, target: 25, reward: .rings(1_500)),

        // Overall
        Challenge(id: "o.installed15", period: .overall, title: "15 days since you installed", metric: .daysSinceInstall, target: 15, reward: .gems(5)),
        Challenge(id: "o.days30", period: .overall, title: "Play on 30 days", metric: .playDays, target: 30, reward: .gems(20)),
        Challenge(id: "o.score1m", period: .overall, title: "Score 1 million in a round", metric: .bestScore, target: 1_000_000, reward: .gems(50)),
        Challenge(id: "o.level10", period: .overall, title: "Reach level 10", metric: .bestLevel, target: 10, reward: .gems(3)),
        Challenge(id: "o.level20", period: .overall, title: "Reach level 20", metric: .bestLevel, target: 20, reward: .gems(15)),
        Challenge(id: "o.rings25k", period: .overall, title: "Collect 25,000 rings in play", metric: .ringsCollected, target: 25_000, reward: .gems(15)),
        Challenge(id: "o.play10h", period: .overall, title: "Play for 10 hours", metric: .playSeconds, target: 10 * 3600, reward: .gems(20)),
        Challenge(id: "o.gems50", period: .overall, title: "Find 50 gems in play", metric: .gemsCollected, target: 50, reward: .rings(10_000))
    ]

    static func list(_ period: ChallengePeriod) -> [Challenge] {
        all.filter { $0.period == period }
    }
}

/// What happened in the game since the last update.
struct PlayDelta {
    var seconds: Double = 0
    var rings = 0
    var gems = 0
    var rounds = 0
    var score = 0
    var level = 0
    /// Rings collected so far in the current game.
    var gameRings = 0
}

/// Counters for one period.
struct ChallengeStats: Codable, Equatable {
    var seconds: Double = 0
    var rings = 0
    var gems = 0
    var rounds = 0
    var bestScore = 0
    var bestLevel = 0
    /// Day keys played in this period (daily / weekly only).
    var days: [String] = []
    var claimed: Set<String> = []
    // Optional so progress saved before they existed still loads.
    var bestGameRings: Int?
    /// Best level when the day began (daily only).
    var startMaxLevel: Int?

    mutating func add(_ delta: PlayDelta) {
        seconds += delta.seconds
        rings += delta.rings
        gems += delta.gems
        rounds += delta.rounds
        bestScore = max(bestScore, delta.score)
        bestLevel = max(bestLevel, delta.level)
        bestGameRings = max(bestGameRings ?? 0, delta.gameRings)
    }
}

/// Saved challenge progress. Pure logic — the date is always passed in.
struct ChallengeProgress: Codable, Equatable {
    var installDay: String
    var dayKey: String
    var weekKey: String
    var daily = ChallengeStats()
    var weekly = ChallengeStats()
    var overall = ChallengeStats()
    var playDays = 0
    var lastPlayDay = ""

    init(now: Date, installDate: Date? = nil) {
        installDay = Self.dayKey(min(installDate ?? now, now))
        dayKey = Self.dayKey(now)
        weekKey = Self.weekKey(now)
    }

    // MARK: Dates (Gregorian, local time zone, weeks start on Monday)

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        calendar.firstWeekday = 2
        return calendar
    }

    static func dayKey(_ date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func weekKey(_ date: Date) -> String {
        dayKey(calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? date)
    }

    private static func date(_ key: String) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    private static func days(from: String, to: String) -> Int {
        guard let a = date(from), let b = date(to) else { return 0 }
        return calendar.dateComponents([.day], from: a, to: b).day ?? 0
    }

    // MARK: Updates

    /// Starts a new day / week when one has begun. Moving the clock back changes nothing,
    /// so claimed rewards can't be reopened that way.
    mutating func roll(now: Date) {
        let day = Self.dayKey(now)
        if day > dayKey {
            dayKey = day
            daily = ChallengeStats()
        }
        // Fixed for the day, so a new best completes the challenge instead of moving it.
        if daily.startMaxLevel == nil {
            daily.startMaxLevel = overall.bestLevel
        }
        let week = Self.weekKey(now)
        if week > weekKey {
            weekKey = week
            weekly = ChallengeStats()
        }
    }

    mutating func record(_ delta: PlayDelta, now: Date) {
        roll(now: now)
        daily.add(delta)
        weekly.add(delta)
        overall.add(delta)

        let day = Self.dayKey(now)
        if delta.seconds > 0, day > lastPlayDay {
            lastPlayDay = day
            playDays += 1
            weekly.days.append(day)
        }
    }

    // MARK: Reading

    func stats(_ period: ChallengePeriod) -> ChallengeStats {
        switch period {
        case .daily: return daily
        case .weekly: return weekly
        case .overall: return overall
        }
    }

    /// The player's highest level ever.
    var maxLevel: Int { max(1, overall.bestLevel) }

    func target(_ challenge: Challenge) -> Int {
        guard challenge.metric == .nextMaxLevel else { return challenge.target }
        return max(1, daily.startMaxLevel ?? overall.bestLevel) + 1
    }

    /// Progress capped at the target.
    func value(_ challenge: Challenge, now: Date) -> Int {
        let stats = stats(challenge.period)
        let raw: Int
        switch challenge.metric {
        case .playSeconds: raw = Int(stats.seconds)
        case .ringsCollected: raw = stats.rings
        case .ringsInOneGame: raw = stats.bestGameRings ?? 0
        case .gemsCollected: raw = stats.gems
        case .rounds: raw = stats.rounds
        case .bestScore: raw = stats.bestScore
        case .bestLevel, .nextMaxLevel: raw = stats.bestLevel
        case .consecutiveDays: raw = Self.longestRun(stats.days)
        case .playDays: raw = playDays
        case .daysSinceInstall: raw = Self.days(from: installDay, to: Self.dayKey(now))
        }
        return min(max(raw, 0), target(challenge))
    }

    func isComplete(_ challenge: Challenge, now: Date) -> Bool {
        value(challenge, now: now) >= target(challenge)
    }

    func isClaimed(_ challenge: Challenge) -> Bool {
        stats(challenge.period).claimed.contains(challenge.id)
    }

    func canClaim(_ challenge: Challenge, now: Date) -> Bool {
        !isClaimed(challenge) && isComplete(challenge, now: now)
    }

    /// Marks it claimed; false if it isn't claimable.
    mutating func claim(_ challenge: Challenge, now: Date) -> Bool {
        roll(now: now)
        guard canClaim(challenge, now: now) else { return false }
        switch challenge.period {
        case .daily: daily.claimed.insert(challenge.id)
        case .weekly: weekly.claimed.insert(challenge.id)
        case .overall: overall.claimed.insert(challenge.id)
        }
        return true
    }

    static func longestRun(_ days: [String]) -> Int {
        let sorted = Array(Set(days)).sorted()
        var best = 0
        var run = 0
        var previous: String?
        for day in sorted {
            run = previous.map { Self.days(from: $0, to: day) == 1 } == true ? run + 1 : 1
            best = max(best, run)
            previous = day
        }
        return best
    }
}
