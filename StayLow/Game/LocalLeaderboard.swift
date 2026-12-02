import Foundation
import Combine

struct LeaderboardEntry: Codable, Identifiable, Equatable {
    let id: UUID
    let score: Int
    let level: Int
    let date: Date

    init(score: Int, level: Int, date: Date = Date()) {
        self.id = UUID()
        self.score = score
        self.level = level
        self.date = date
    }
}

@MainActor
final class LocalLeaderboard: ObservableObject {
    static let shared = LocalLeaderboard()

    @Published private(set) var entries: [LeaderboardEntry] = []
    /// Lifetime rings collected across all runs.
    @Published private(set) var totalRings: Int = 0
    /// Lifetime gem bank.
    @Published private(set) var totalGems: Int = 0
    /// Resumes paid for across all runs.
    @Published private(set) var resumesEver: Int = 0
    /// Today's first forge is still available.
    @Published private(set) var isForgeHot: Bool = false
    /// Daily Welcome Back gift is waiting to be claimed.
    @Published private(set) var dailyBonusAvailable: Bool = false
    /// Today's streak gift, or nil once it's claimed.
    @Published private(set) var nextDailyClaim: DailyStreak.Claim?

    static let welcomeBonusRings = 500
    static let welcomeBonusGems = 10

    private let storageKey = "leaderboard.local.v1"
    private let ringsKey = "leaderboard.totalRings.v1"
    private let hotForgeDayKey = "forge.lastHotDay.v1"
    private let resumesEverKey = "resume.totalUsed.v1"
    private let gemsKey = "leaderboard.totalGems.v1"
    private let dailyClaimKey = "leaderboard.dailyBonusClaimDay.v1"
    private let streakDayKey = "leaderboard.dailyStreakDay.v1"
    private let streakGraceKey = "leaderboard.dailyStreakGraceUsed.v1"
    private let welcomeBonusKey = "leaderboard.welcomeBonusClaimed.v1"
    private let maxEntries = 10

    private init() {
        load()
        skipWelcomeBackOnFirstInstall()
        refreshDailyBonusAvailability()
        refreshForge()
    }

    /// A brand-new player has nothing to be welcomed back to: mark today as claimed
    /// (without granting rings) so the first Welcome Back gift appears tomorrow.
    /// The welcome bonus counts as streak day 1, so tomorrow is day 2.
    /// Existing players always have a claim day, a score, or rings, so they're unaffected.
    private func skipWelcomeBackOnFirstInstall() {
        let defaults = UserDefaults.standard
        guard defaults.string(forKey: dailyClaimKey) == nil,
              entries.isEmpty,
              totalRings == 0 else { return }
        defaults.set(todayKey, forKey: dailyClaimKey)
        defaults.set(1, forKey: streakDayKey)
    }

    private var streak: DailyStreak {
        let defaults = UserDefaults.standard
        return DailyStreak(
            day: defaults.integer(forKey: streakDayKey),
            graceUsed: defaults.bool(forKey: streakGraceKey)
        )
    }

    /// Calendar days since the last claim, or nil if there has never been one.
    private var daysSinceLastClaim: Int? {
        guard let key = UserDefaults.standard.string(forKey: dailyClaimKey),
              let last = dayFormatter.date(from: key) else { return nil }
        let calendar = Calendar.current
        return calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: last),
            to: calendar.startOfDay(for: Date())
        ).day
    }

    private var dayFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = Calendar.current
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = Calendar.current.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }

    private var todayKey: String {
        dayFormatter.string(from: Date())
    }

    func refreshDailyBonusAvailability() {
        nextDailyClaim = streak.nextClaim(daysSinceLastClaim: daysSinceLastClaim)
        dailyBonusAvailable = nextDailyClaim != nil
    }

    /// Claims today’s Welcome Back rings. Returns the claim, or nil if already taken.
    @discardableResult
    func claimDailyBonus() -> DailyStreak.Claim? {
        refreshDailyBonusAvailability()
        guard let claim = nextDailyClaim else { return nil }
        var updated = streak
        updated.apply(claim)
        let defaults = UserDefaults.standard
        defaults.set(todayKey, forKey: dailyClaimKey)
        defaults.set(updated.day, forKey: streakDayKey)
        defaults.set(updated.graceUsed, forKey: streakGraceKey)
        recordRings(claim.rings)
        refreshDailyBonusAvailability()
        return claim
    }

    /// One-time rings and gems for finishing the first-run tutorial.
    var welcomeBonusAvailable: Bool {
        !UserDefaults.standard.bool(forKey: welcomeBonusKey)
    }

    @discardableResult
    func claimWelcomeBonus() -> Int {
        guard welcomeBonusAvailable else { return 0 }
        UserDefaults.standard.set(true, forKey: welcomeBonusKey)
        recordRings(Self.welcomeBonusRings)
        recordGems(Self.welcomeBonusGems)
        return Self.welcomeBonusRings
    }

    @discardableResult
    func submit(score: Int, level: Int) -> Int? {
        guard score > 0 else { return nil }

        var next = entries
        next.append(LeaderboardEntry(score: score, level: level))
        next.sort { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            return lhs.date > rhs.date
        }
        if next.count > maxEntries {
            next = Array(next.prefix(maxEntries))
        }
        entries = next
        save()

        // 1-based rank if this run made the board
        if let rank = entries.firstIndex(where: { $0.score == score && $0.level == level }) {
            return rank + 1
        }
        return nil
    }

    func recordRings(_ count: Int) {
        guard count > 0 else { return }
        totalRings += count
        UserDefaults.standard.set(totalRings, forKey: ringsKey)
    }

    func recordGems(_ count: Int) {
        guard count > 0 else { return }
        totalGems += count
        UserDefaults.standard.set(totalGems, forKey: gemsKey)
    }

    // MARK: - Forge

    func refreshForge() {
        // Moving the clock back doesn't reheat it.
        let last = UserDefaults.standard.string(forKey: hotForgeDayKey) ?? ""
        isForgeHot = ChallengeProgress.dayKey(Date()) > last
    }

    /// Burns rings into gems. Returns the gems earned, or nil if there aren't enough rings.
    func forge(times: Int) -> Int? {
        refreshForge()
        guard times > 0, spendRings(RingEconomy.forgeCost(times: times)) else { return nil }
        let earned = RingEconomy.forgeGems(times: times, isHot: isForgeHot)
        if isForgeHot {
            UserDefaults.standard.set(ChallengeProgress.dayKey(Date()), forKey: hotForgeDayKey)
            isForgeHot = false
        }
        recordGems(earned)
        return earned
    }

    @discardableResult
    func spendRings(_ count: Int) -> Bool {
        guard count > 0, totalRings >= count else { return false }
        totalRings -= count
        UserDefaults.standard.set(totalRings, forKey: ringsKey)
        return true
    }

    // MARK: - Resume

    func canAfford(_ price: RingEconomy.ResumePrice) -> Bool {
        price.usesRings ? totalRings >= price.cost : totalGems >= price.cost
    }

    /// Pays for a resume in rings or gems.
    func payResume(_ price: RingEconomy.ResumePrice) -> Bool {
        guard canAfford(price) else { return false }
        if price.usesRings {
            guard spendRings(price.cost) else { return false }
        } else {
            totalGems -= price.cost
            UserDefaults.standard.set(totalGems, forKey: gemsKey)
        }
        resumesEver += 1
        UserDefaults.standard.set(resumesEver, forKey: resumesEverKey)
        return true
    }

    var bestScore: Int {
        entries.first?.score ?? 0
    }

    private func load() {
        totalRings = UserDefaults.standard.integer(forKey: ringsKey)
        totalGems = UserDefaults.standard.integer(forKey: gemsKey)
        resumesEver = UserDefaults.standard.integer(forKey: resumesEverKey)

        guard let data = UserDefaults.standard.data(forKey: storageKey) else {
            entries = []
            return
        }
        do {
            entries = try JSONDecoder().decode([LeaderboardEntry].self, from: data)
        } catch {
            entries = []
        }
    }

    private func save() {
        do {
            let data = try JSONEncoder().encode(entries)
            UserDefaults.standard.set(data, forKey: storageKey)
        } catch {
            // Ignore persistence failures.
        }
    }
}
