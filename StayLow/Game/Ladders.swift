import Foundation

// Career and season ladders (#15, #29). Pure rules, no saving and no clock of their own,
// so the same numbers can be checked in tests, on Android and on the server.
// Every number here is a first guess to tune after test play.

// MARK: - Career

/// The seven parts of the career, lowest first. Players see only the career number (`CareerRank.number`):
/// each part is three numbers, and entering one asks for more than points. None is ever lost.
enum CareerTitle: Int, CaseIterable, Codable, Comparable {
    case novice, rookie, striker, veteran, elite, master, legend

    static func < (lhs: CareerTitle, rhs: CareerTitle) -> Bool { lhs.rawValue < rhs.rawValue }

    /// The first career number of this part: 1, 4, 7, 10, 13, 16 or 19.
    var firstNumber: Int { rawValue * 3 + 1 }
    var name: String { "Career \(firstNumber)" }

    var next: CareerTitle? { CareerTitle(rawValue: rawValue + 1) }
}

/// Everything the career conditions read. All of it only grows.
struct CareerFacts: Codable, Equatable {
    var points = 0
    // Map
    var mapLevelsPassed = 0
    var mapStars = 0
    // Arcade single
    var arcadeBestLevel = 0
    var arcadeBestSeconds = 0
    /// Highest level reached in a run before its first Resume.
    var arcadeBestLevelNoResume = 0
    // Multiplayer
    var matches = 0
    var wins = 0
    var bestWinStreak = 0
    /// Mode groups won at least once: "survive", "sprint", "team".
    var groupsWon: Set<String> = []
    /// Versus modes won at least once, by `MatchMode.rawValue`.
    var modesWon: Set<String> = []

    func merged(with other: CareerFacts) -> CareerFacts {
        CareerFacts(
            points: max(points, other.points),
            mapLevelsPassed: max(mapLevelsPassed, other.mapLevelsPassed),
            mapStars: max(mapStars, other.mapStars),
            arcadeBestLevel: max(arcadeBestLevel, other.arcadeBestLevel),
            arcadeBestSeconds: max(arcadeBestSeconds, other.arcadeBestSeconds),
            arcadeBestLevelNoResume: max(arcadeBestLevelNoResume, other.arcadeBestLevelNoResume),
            matches: max(matches, other.matches),
            wins: max(wins, other.wins),
            bestWinStreak: max(bestWinStreak, other.bestWinStreak),
            groupsWon: groupsWon.union(other.groupsWon),
            modesWon: modesWon.union(other.modesWon)
        )
    }
}

/// One of the three ways to play that a title checks.
enum CareerColumn: String, CaseIterable, Codable {
    case map, arcade, multiplayer

    var name: String {
        switch self {
        case .map: return "Map"
        case .arcade: return "Arcade single"
        case .multiplayer: return "Multiplayer"
        }
    }
}

/// What one title needs.
struct CareerRequirement: Equatable {
    var points: Int
    var mapLevel = 0
    var mapStars = 0
    var arcadeLevel = 0
    var arcadeSeconds = 0
    var arcadeLevelNoResume = 0
    var matches = 0
    var wins = 0
    var winStreak = 0
    var groupsWon = 0
    var modesWon = 0
    /// How many of the three columns must be done.
    var columnsNeeded = 3

    func done(_ column: CareerColumn, _ f: CareerFacts) -> Bool {
        switch column {
        case .map:
            return f.mapLevelsPassed >= mapLevel && f.mapStars >= mapStars
        case .arcade:
            return f.arcadeBestLevel >= arcadeLevel && f.arcadeBestSeconds >= arcadeSeconds
                && f.arcadeBestLevelNoResume >= arcadeLevelNoResume
        case .multiplayer:
            return f.matches >= matches && f.wins >= wins && f.bestWinStreak >= winStreak
                && f.groupsWon.count >= groupsWon && f.modesWon.count >= modesWon
        }
    }

    func columnsDone(_ f: CareerFacts) -> Int {
        CareerColumn.allCases.filter { done($0, f) }.count
    }

    func isMet(by f: CareerFacts) -> Bool {
        f.points >= points && columnsDone(f) >= columnsNeeded
    }
}

enum CareerLadder {
    /// Versus modes: every mode with an opponent (Tag Team for 2 has none).
    static let versusModeCount = 9
    /// Stars on the whole map.
    static let allMapStars = 348

    static func requirement(for title: CareerTitle) -> CareerRequirement {
        switch title {
        case .novice:
            return CareerRequirement(points: 0, columnsNeeded: 0)
        case .rookie:
            return CareerRequirement(points: 2_500, mapLevel: 20, arcadeLevel: 5, matches: 5, columnsNeeded: 1)
        case .striker:
            return CareerRequirement(points: 10_000, mapLevel: 40, mapStars: 90, arcadeLevel: 10, arcadeSeconds: 120,
                                     matches: 20, wins: 5, columnsNeeded: 2)
        case .veteran:
            return CareerRequirement(points: 25_000, mapLevel: 70, mapStars: 170, arcadeLevel: 20, arcadeLevelNoResume: 10,
                                     matches: 60, wins: 15, groupsWon: 3)
        case .elite:
            return CareerRequirement(points: 55_000, mapLevel: 100, mapStars: 250, arcadeLevel: 30, arcadeLevelNoResume: 15,
                                     matches: 150, wins: 40, winStreak: 3)
        case .master:
            return CareerRequirement(points: 115_000, mapLevel: 116, mapStars: 310, arcadeLevel: 40, arcadeLevelNoResume: 20,
                                     matches: 300, wins: 100, winStreak: 5)
        case .legend:
            return CareerRequirement(points: 225_000, mapLevel: 116, mapStars: allMapStars, arcadeLevel: 50,
                                     arcadeLevelNoResume: 30, matches: 500, wins: 200, modesWon: versusModeCount)
        }
    }

    /// Points where steps I, II and III of a title begin.
    static func stepPoints(for title: CareerTitle) -> [Int] {
        switch title {
        case .novice: return [0, 500, 1_200]
        case .rookie: return [2_500, 4_500, 7_000]
        case .striker: return [10_000, 14_000, 19_000]
        case .veteran: return [25_000, 33_000, 42_000]
        case .elite: return [55_000, 70_000, 90_000]
        case .master: return [115_000, 145_000, 180_000]
        case .legend: return [225_000, 300_000, 400_000]
        }
    }

    /// The highest title whose needs, and those of every title below it, are met.
    static func title(for facts: CareerFacts) -> CareerTitle {
        var result = CareerTitle.novice
        for title in CareerTitle.allCases.dropFirst() {
            guard requirement(for: title).isMet(by: facts) else { break }
            result = title
        }
        return result
    }

    /// Step 1, 2 or 3 inside `title`, from points alone.
    static func step(for facts: CareerFacts, in title: CareerTitle) -> Int {
        max(1, stepPoints(for: title).filter { facts.points >= $0 }.count)
    }

    static func rank(for facts: CareerFacts) -> CareerRank {
        let title = title(for: facts)
        return CareerRank(title: title, step: step(for: facts, in: title))
    }

    /// Points for the next step or title, and how far along the player is (0…1).
    static func progress(for facts: CareerFacts) -> (target: Int, fraction: Double) {
        let rank = rank(for: facts)
        let steps = stepPoints(for: rank.title)
        let from = steps[rank.step - 1]
        let target: Int
        if rank.step < 3 {
            target = steps[rank.step]
        } else if let next = rank.title.next {
            target = requirement(for: next).points
        } else {
            return (from, 1)
        }
        let fraction = Double(facts.points - from) / Double(max(1, target - from))
        return (target, min(1, max(0, fraction)))
    }
}

struct CareerRank: Equatable, Codable, Comparable {
    var title: CareerTitle
    /// 1, 2 or 3.
    var step: Int

    static func < (lhs: CareerRank, rhs: CareerRank) -> Bool {
        (lhs.title, lhs.step) < (rhs.title, rhs.step)
    }

    /// What players see, 1 to 21.
    var number: Int { title.rawValue * 3 + min(max(step, 1), 3) }
    var name: String { "Career \(number)" }
}

/// Career points for each thing a player does.
enum CareerPoints {
    static let perLevel = 10
    static let runLimit = 300
    static let newBestLevel = 100
    static let mapStar = 20
    static let matchFinished = 40
    static let matchWon = 60
    /// Starting points for players who had the game before ranks.
    static let startPerBestLevel = 100
    static let startPerGame = 20

    /// A finished Arcade single run.
    static func arcadeRun(level: Int, seconds: Int) -> Int {
        guard seconds >= RunResult.minimumCountedSeconds else { return 0 }
        return min(runLimit, max(0, level) * perLevel)
    }

    static func seasonEnd(_ tier: SeasonTier) -> Int {
        switch tier {
        case .silver: return 100
        case .gold: return 250
        case .platinum: return 500
        case .diamond: return 800
        case .ace: return 1_200
        case .master: return 1_600
        case .legend: return 2_000
        }
    }

    /// Given once to a player who already had progress when ranks arrived.
    static func starting(mapStars: Int, bestLevel: Int, gamesPlayed: Int) -> Int {
        mapStars * mapStar + bestLevel * startPerBestLevel + gamesPlayed * startPerGame
    }
}

// MARK: - Matches

/// One finished multiplayer match, as the ladders see it.
struct LadderMatch: Equatable {
    /// `MatchMode.rawValue`.
    var mode: String
    /// "survive", "sprint" or "team".
    var group: String
    var seconds: Int
    var won: Bool
    /// Online through the relay, so the result can be trusted. Wi-Fi matches never count as wins.
    var online: Bool
    /// The mode has an opponent (Tag Team for 2 has none).
    var versus: Bool
    /// Player IDs of the other side; empty when unknown.
    var opponents: [String] = []

    /// Matches shorter than this count for nothing.
    static let minimumSeconds = 30
    /// Wins a day that count against the same opponent.
    static let paidWinsPerOpponent = 3

    var counts: Bool { seconds >= Self.minimumSeconds }
    var winCanCount: Bool { counts && won && online && versus }
}

// MARK: - Season

/// Season ranks, lowest first: the player's main rank.
enum SeasonTier: Int, CaseIterable, Codable, Comparable {
    case silver, gold, platinum, diamond, ace, master, legend

    static func < (lhs: SeasonTier, rhs: SeasonTier) -> Bool { lhs.rawValue < rhs.rawValue }

    var name: String {
        switch self {
        case .silver: return "Silver"
        case .gold: return "Gold"
        case .platinum: return "Platinum"
        case .diamond: return "Diamond"
        case .ace: return "Ace"
        case .master: return "Master"
        case .legend: return "Legend"
        }
    }

    /// Points where steps I, II and III begin. Legend has no steps.
    var stepPoints: [Int] {
        switch self {
        case .silver: return [0, 200, 400]
        case .gold: return [600, 1_000, 1_500]
        case .platinum: return [2_000, 3_000, 4_000]
        case .diamond: return [5_000, 5_800, 6_600]
        case .ace: return [7_500, 8_300, 9_100]
        case .master: return [10_000, 11_000, 12_000]
        case .legend: return [13_000]
        }
    }

    var points: Int { stepPoints[0] }

    /// Online wins needed this season. Low on purpose until matches are easy to find.
    var winsNeeded: Int {
        switch self {
        case .master: return 5
        case .legend: return 10
        default: return 0
        }
    }

    /// Arcade single level needed this season.
    var levelNeeded: Int { self == .legend ? 25 : 0 }

    var next: SeasonTier? { SeasonTier(rawValue: rawValue + 1) }

    /// The highest rank these reach; each one below has to be reached too.
    static func reached(points: Int, wins: Int, bestLevel: Int) -> SeasonTier {
        var result = SeasonTier.silver
        for tier in allCases.dropFirst() {
            guard points >= tier.points, wins >= tier.winsNeeded, bestLevel >= tier.levelNeeded else { break }
            result = tier
        }
        return result
    }
}

/// A season rank with its step: Silver I up to Master III, then Legend.
struct SeasonRank: Equatable, Comparable {
    var tier: SeasonTier
    /// 1, 2 or 3; always 1 for Legend.
    var step = 1

    /// Every rank, lowest first: 19 in all.
    static let all: [SeasonRank] = SeasonTier.allCases.flatMap { tier in
        tier.stepPoints.indices.map { SeasonRank(tier: tier, step: $0 + 1) }
    }

    init(tier: SeasonTier, step: Int = 1) {
        self.tier = tier
        self.step = min(max(step, 1), tier.stepPoints.count)
    }

    /// The step `points` reach inside `tier`.
    init(tier: SeasonTier, points: Int) {
        self.init(tier: tier, step: tier.stepPoints.filter { points >= $0 }.count)
    }

    static func < (lhs: SeasonRank, rhs: SeasonRank) -> Bool { (lhs.tier, lhs.step) < (rhs.tier, rhs.step) }

    var hasSteps: Bool { tier.stepPoints.count > 1 }
    var name: String { hasSteps ? "\(tier.name) \(["I", "II", "III"][step - 1])" : tier.name }
    var points: Int { tier.stepPoints[step - 1] }
    /// Steps up from Silver I: 0 to 18.
    var place: Int { tier.rawValue * 3 + step - 1 }
    var next: SeasonRank? { place + 1 < Self.all.count ? Self.all[place + 1] : nil }
}

/// A finished season, kept forever on the rank page.
struct SeasonMedal: Codable, Equatable, Identifiable {
    /// "2027-01", by UTC.
    var month: String
    var tier: SeasonTier
    var points: Int
    var wins: Int
    var bestLevel: Int
    var daysPlayed: Int

    var id: String { month }
    var rank: SeasonRank { SeasonRank(tier: tier, points: points) }
}

extension SeasonMedal {
    private enum CodingKeys: String, CodingKey {
        case month, points, wins, bestLevel, daysPlayed
        case tier = "rank"
        /// How versions up to 1.5.5 saved it: 0 to 5, Bronze to Ace.
        case oldTier = "tier"
    }

    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        month = try box.decode(String.self, forKey: .month)
        points = try box.decode(Int.self, forKey: .points)
        wins = try box.decode(Int.self, forKey: .wins)
        bestLevel = try box.decode(Int.self, forKey: .bestLevel)
        daysPlayed = try box.decode(Int.self, forKey: .daysPlayed)
        // An old medal gets the rank its points reach now: never a lower place than it had.
        tier = try box.decodeIfPresent(SeasonTier.self, forKey: .tier)
            ?? SeasonTier.reached(points: points, wins: wins, bestLevel: bestLevel)
    }

    func encode(to encoder: Encoder) throws {
        var box = encoder.container(keyedBy: CodingKeys.self)
        try box.encode(month, forKey: .month)
        try box.encode(points, forKey: .points)
        try box.encode(wins, forKey: .wins)
        try box.encode(bestLevel, forKey: .bestLevel)
        try box.encode(daysPlayed, forKey: .daysPlayed)
        try box.encode(tier, forKey: .tier)
        // An older version on another of the player's phones can't read the save without it.
        try box.encode(min(5, tier.rawValue), forKey: .oldTier)
    }
}

/// This month's season. Days and months are by UTC, so every player shares one season.
struct Season: Codable, Equatable {
    static let singleDailyLimit = 120
    static let matchDailyLimit = 300
    /// After a daily limit, points count for this share.
    static let overLimitDivisor = 4
    static let perLevel = 2
    static let runLimit = 40
    static let matchFinished = 30
    static let matchWon = 30
    static let firstMatchOfDay = 40
    static let firstRunOfDay = 20
    static let allDailyMissions = 20
    static let weeklyMission = 15
    /// One reward for each step up, Silver II to Legend.
    static let rewardCount = SeasonRank.all.count - 1

    var month: String
    var points = 0
    var wins = 0
    var bestLevel = 0
    /// Any Arcade game this month.
    var played = false
    var daysPlayed = 0
    /// The highest tier already paid in Skill points this month; nil until the season is first seen.
    var tierPaid: SeasonTier?
    /// Rewards already claimed, 1…18; nil in a save from before the steps (see `claimed`).
    var rewardsClaimed: Set<Int>?
    /// Versions up to 1.5.5: 30 reward steps, five in each of six tiers. Only read.
    var stepsClaimed: Set<Int> = []

    // Today, by UTC.
    var day = ""
    var singleToday = 0
    var matchToday = 0
    var firstRunPaid = false
    var firstMatchPaid = false
    var missionsPaid = false
    var winsToday: [String: Int] = [:]

    private enum CodingKeys: String, CodingKey {
        case month, points, wins, bestLevel, played, daysPlayed, rewardsClaimed, stepsClaimed
        /// "tierPaid" was the old tiers' number.
        case tierPaid = "rankPaid"
        case day, singleToday, matchToday, firstRunPaid, firstMatchPaid, missionsPaid, winsToday
    }

    init(month: String, startingAt tier: SeasonTier = .silver) {
        self.month = month
        self.points = tier.points
    }

    // MARK: Dates

    private static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    static func month(of date: Date) -> String {
        let c = utc.dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", c.year ?? 0, c.month ?? 0)
    }

    static func day(of date: Date) -> String {
        let c = utc.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// The month before `month` ("2027-01" → "2026-12").
    static func monthBefore(_ month: String) -> String {
        let parts = month.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2 else { return "" }
        return parts[1] == 1 ? String(format: "%04d-12", parts[0] - 1) : String(format: "%04d-%02d", parts[0], parts[1] - 1)
    }

    /// Whole days left in the month of `date`, today included.
    static func daysLeft(at date: Date) -> Int {
        guard let range = utc.range(of: .day, in: .month, for: date) else { return 0 }
        return range.count - utc.component(.day, from: date) + 1
    }

    // MARK: Rank

    var tier: SeasonTier { SeasonTier.reached(points: points, wins: wins, bestLevel: bestLevel) }
    var rank: SeasonRank { SeasonRank(tier: tier, points: points) }

    /// Points toward the next step, 0…1; 1 at Legend, and while only wins or a level are missing.
    var fraction: Double {
        guard let next = rank.next else { return 1 }
        let from = rank.points
        return min(1, max(0, Double(points - from) / Double(next.points - from)))
    }

    /// Rewards reached so far, 0…18: one for each step up.
    var rewardsReached: Int { rank.place }

    /// Rewards already claimed. Old reward steps count for every new one up to the same points.
    var claimed: Set<Int> {
        if let rewardsClaimed { return rewardsClaimed }
        guard let top = stepsClaimed.max() else { return [] }
        let starts = [0, 600, 2_000, 5_000, 9_000, 13_000, 18_000]
        let tier = min(5, (top - 1) / 5)
        let points = starts[tier] + (starts[tier + 1] - starts[tier]) * ((top - 1) % 5 + 1) / 5
        return Set((1...Self.rewardCount).filter { SeasonRank.all[$0].points <= points })
    }

    // MARK: Earning

    private mutating func open(_ date: Date) {
        let today = Self.day(of: date)
        guard today != day else { return }
        day = today
        singleToday = 0
        matchToday = 0
        firstRunPaid = false
        firstMatchPaid = false
        missionsPaid = false
        winsToday = [:]
        daysPlayed += 1
    }

    /// Full value up to the daily limit, then a quarter.
    static func limited(_ raw: Int, used: Int, limit: Int) -> Int {
        let full = min(raw, max(0, limit - used))
        return full + (raw - full) / overLimitDivisor
    }

    /// A finished Arcade single run. Returns the points given.
    @discardableResult
    mutating func addRun(level: Int, seconds: Int, at date: Date) -> Int {
        guard seconds >= RunResult.minimumCountedSeconds else { return 0 }
        open(date)
        played = true
        bestLevel = max(bestLevel, level)
        let raw = min(Self.runLimit, max(0, level) * Self.perLevel)
        var gained = Self.limited(raw, used: singleToday, limit: Self.singleDailyLimit)
        singleToday += raw
        if !firstRunPaid {
            firstRunPaid = true
            gained += Self.firstRunOfDay
        }
        points += gained
        return gained
    }

    /// Whether this win is paid: online, with an opponent, and not the 4th today against the same players.
    func winIsPaid(_ match: LadderMatch) -> Bool {
        guard match.winCanCount else { return false }
        return !match.opponents.contains { (winsToday[$0] ?? 0) >= LadderMatch.paidWinsPerOpponent }
    }

    /// A finished multiplayer match. Returns the points given and whether the win counted.
    @discardableResult
    mutating func addMatch(_ match: LadderMatch, at date: Date) -> (points: Int, winCounted: Bool) {
        guard match.counts else { return (0, false) }
        open(date)
        played = true
        let winCounted = winIsPaid(match)
        let raw = Self.matchFinished + (winCounted ? Self.matchWon : 0)
        var gained = Self.limited(raw, used: matchToday, limit: Self.matchDailyLimit)
        matchToday += raw
        if !firstMatchPaid {
            firstMatchPaid = true
            gained += Self.firstMatchOfDay
        }
        if winCounted {
            wins += 1
            for opponent in match.opponents { winsToday[opponent, default: 0] += 1 }
        }
        points += gained
        return (gained, winCounted)
    }

    /// All four daily missions claimed. Paid once a day.
    @discardableResult
    mutating func addDailyMissions(at date: Date) -> Int {
        open(date)
        guard !missionsPaid else { return 0 }
        missionsPaid = true
        points += Self.allDailyMissions
        return Self.allDailyMissions
    }

    @discardableResult
    mutating func addWeeklyMission() -> Int {
        points += Self.weeklyMission
        return Self.weeklyMission
    }

    // MARK: New month

    /// What the `reward`-th step up pays: gems for a new rank, rings for a step inside one.
    static func reward(_ reward: Int) -> (rings: Int, gems: Int) {
        let rank = SeasonRank.all[min(max(reward, 1), rewardCount)]
        return rank.step == 1 ? (0, rank.tier.rawValue) : (400 + 200 * rank.tier.rawValue, 0)
    }

    var medal: SeasonMedal {
        SeasonMedal(month: month, tier: tier, points: points, wins: wins, bestLevel: bestLevel, daysPlayed: daysPlayed)
    }

    /// The season for `date`. When the month has changed, also gives the medal of the one that ended
    /// (nil if nothing was played in it). A new season starts two ranks down, and at Silver
    /// after a month with no play.
    static func current(from old: Season?, at date: Date) -> (season: Season, ended: SeasonMedal?) {
        let now = month(of: date)
        guard let old else { return (Season(month: now), nil) }
        // A clock moved back never reopens an older month.
        guard now > old.month else { return (old, nil) }
        guard old.played else { return (Season(month: now), nil) }
        let wasLastMonth = monthBefore(now) == old.month
        let start = wasLastMonth ? SeasonTier(rawValue: max(0, old.tier.rawValue - 2)) ?? .silver : .silver
        return (Season(month: now, startingAt: start), old.medal)
    }
}
