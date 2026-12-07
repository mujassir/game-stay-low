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

/// Rings and gems one install has earned and spent. Totals only grow, so two devices
/// can combine them: balance = everything earned − everything spent.
struct WalletLedger: Codable, Equatable {
    var ringsEarned = 0
    var ringsSpent = 0
    var gemsEarned = 0
    var gemsSpent = 0

    func merged(with other: WalletLedger) -> WalletLedger {
        WalletLedger(
            ringsEarned: max(ringsEarned, other.ringsEarned),
            ringsSpent: max(ringsSpent, other.ringsSpent),
            gemsEarned: max(gemsEarned, other.gemsEarned),
            gemsSpent: max(gemsSpent, other.gemsSpent)
        )
    }
}

/// Everything `LocalLeaderboard` keeps in iCloud.
struct LeaderboardSnapshot: CloudMergeable {
    /// Scores kept on the board.
    static let maxEntries = 10

    /// By install (`CloudSync.deviceID`).
    var ledgers: [String: WalletLedger] = [:]
    var entries: [LeaderboardEntry] = []
    var resumesEver = 0
    /// Day of the last Welcome Back claim (yyyy-MM-dd); nil before the first real one.
    var dailyClaimDay: String?
    var streakDay = 0
    var streakGraceUsed = false
    var hotForgeDay = ""
    var welcomeBonusClaimed = false
    /// Lifetime finished games (Games Played board). Missing in snapshots written by 1.2.0.
    var gamesPlayed = 0

    func merged(with other: LeaderboardSnapshot) -> LeaderboardSnapshot {
        var result = LeaderboardSnapshot()
        result.ledgers = ledgers.merging(other.ledgers) { $0.merged(with: $1) }
        // Both lists, best 10.
        var byID: [UUID: LeaderboardEntry] = [:]
        for entry in entries + other.entries { byID[entry.id] = entry }
        result.entries = Array(byID.values.sorted(by: LeaderboardEntry.ranksAbove).prefix(Self.maxEntries))
        result.resumesEver = max(resumesEver, other.resumesEver)
        // The most recent streak; on the same day, the further one.
        let mine = (dailyClaimDay ?? "", streakDay, streakGraceUsed ? 1 : 0)
        let theirs = (other.dailyClaimDay ?? "", other.streakDay, other.streakGraceUsed ? 1 : 0)
        let newer = mine >= theirs ? self : other
        result.dailyClaimDay = newer.dailyClaimDay
        result.streakDay = newer.streakDay
        result.streakGraceUsed = newer.streakGraceUsed
        result.hotForgeDay = max(hotForgeDay, other.hotForgeDay)
        result.welcomeBonusClaimed = welcomeBonusClaimed || other.welcomeBonusClaimed
        result.gamesPlayed = max(gamesPlayed, other.gamesPlayed)
        return result
    }
}

extension LeaderboardSnapshot {
    // Written by hand so a snapshot saved by 1.2.0, without `gamesPlayed`, still decodes.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ledgers = try c.decode([String: WalletLedger].self, forKey: .ledgers)
        entries = try c.decode([LeaderboardEntry].self, forKey: .entries)
        resumesEver = try c.decode(Int.self, forKey: .resumesEver)
        dailyClaimDay = try c.decodeIfPresent(String.self, forKey: .dailyClaimDay)
        streakDay = try c.decode(Int.self, forKey: .streakDay)
        streakGraceUsed = try c.decode(Bool.self, forKey: .streakGraceUsed)
        hotForgeDay = try c.decode(String.self, forKey: .hotForgeDay)
        welcomeBonusClaimed = try c.decode(Bool.self, forKey: .welcomeBonusClaimed)
        gamesPlayed = try c.decodeIfPresent(Int.self, forKey: .gamesPlayed) ?? 0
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
    /// Finished games of at least `RunResult.minimumCountedSeconds`, across all devices.
    @Published private(set) var gamesPlayed: Int = 0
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
    private let gamesPlayedKey = "games.played.v1"
    private let gemsKey = "leaderboard.totalGems.v1"
    private let dailyClaimKey = "leaderboard.dailyBonusClaimDay.v1"
    private let streakDayKey = "leaderboard.dailyStreakDay.v1"
    private let streakGraceKey = "leaderboard.dailyStreakGraceUsed.v1"
    private let welcomeBonusKey = "leaderboard.welcomeBonusClaimed.v1"
    private let ledgersKey = "leaderboard.ledgers.v1"
    /// Today's claim day was set by `skipWelcomeBackOnFirstInstall`, not by a real claim.
    private let placeholderClaimKey = "leaderboard.dailyClaimIsPlaceholder.v1"
    private let cloudKey = "leaderboard.sync.v1"
    private static let maxEntries = LeaderboardSnapshot.maxEntries

    /// Ring and gem ledgers by install, this one included.
    private var ledgers: [String: WalletLedger] = [:]
    private var deviceID: String { CloudSync.shared.deviceID }

    private init() {
        load()
        skipWelcomeBackOnFirstInstall()
        refreshDailyBonusAvailability()
        refreshForge()
        CloudSync.shared.observe(cloudKey) { [weak self] in
            self?.syncWithCloud()
        }
        syncWithCloud()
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
        // A reinstall looks the same until iCloud answers; its streak then wins.
        defaults.set(true, forKey: placeholderClaimKey)
    }

    private var streak: DailyStreak {
        let defaults = UserDefaults.standard
        return DailyStreak(day: defaults.integer(forKey: streakDayKey))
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
    /// After missed days, `keepStreak` pays the gems to continue the streak (nil if the
    /// player can't afford it); otherwise the streak starts over at day 1.
    @discardableResult
    func claimDailyBonus(keepStreak: Bool = false) -> DailyStreak.Claim? {
        refreshDailyBonusAvailability()
        guard let offer = nextDailyClaim else { return nil }
        var claim = offer
        if offer.isRecovery {
            if keepStreak {
                guard spendGems(offer.recoveryGems) else { return nil }
            } else {
                claim = offer.restart
            }
        }
        var updated = streak
        updated.apply(claim)
        let defaults = UserDefaults.standard
        defaults.set(todayKey, forKey: dailyClaimKey)
        defaults.set(updated.day, forKey: streakDayKey)
        // The free missed day is gone; kept only so older saves still read.
        defaults.set(false, forKey: streakGraceKey)
        defaults.set(false, forKey: placeholderClaimKey)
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
        syncWithCloud()
        return Self.welcomeBonusRings
    }

    @discardableResult
    func submit(score: Int, level: Int) -> Int? {
        guard score > 0 else { return nil }

        var next = entries
        next.append(LeaderboardEntry(score: score, level: level))
        next.sort(by: LeaderboardEntry.ranksAbove)
        if next.count > Self.maxEntries {
            next = Array(next.prefix(Self.maxEntries))
        }
        entries = next
        save()
        syncWithCloud()

        // 1-based rank if this run made the board
        if let rank = entries.firstIndex(where: { $0.score == score && $0.level == level }) {
            return rank + 1
        }
        return nil
    }

    func recordRings(_ count: Int) {
        guard count > 0 else { return }
        updateLedger { $0.ringsEarned += count }
    }

    func recordGems(_ count: Int) {
        guard count > 0 else { return }
        updateLedger { $0.gemsEarned += count }
    }

    @discardableResult
    func spendGems(_ count: Int) -> Bool {
        guard count > 0, totalGems >= count else { return false }
        updateLedger { $0.gemsSpent += count }
        return true
    }

    /// Changes this install's ledger, saves it and updates the banks.
    private func updateLedger(_ change: (inout WalletLedger) -> Void) {
        var mine = ledgers[deviceID] ?? WalletLedger()
        change(&mine)
        ledgers[deviceID] = mine
        saveLedgers()
        syncWithCloud()
    }

    private func applyLedgerTotals() {
        let all = ledgers.values
        // Two devices spending the same rings offline can briefly go below zero; show 0.
        totalRings = max(0, all.reduce(0) { $0 + $1.ringsEarned - $1.ringsSpent })
        totalGems = max(0, all.reduce(0) { $0 + $1.gemsEarned - $1.gemsSpent })
    }

    private func saveLedgers() {
        applyLedgerTotals()
        let defaults = UserDefaults.standard
        if let data = try? JSONEncoder().encode(ledgers) {
            defaults.set(data, forKey: ledgersKey)
        }
        // Kept current for older builds.
        defaults.set(totalRings, forKey: ringsKey)
        defaults.set(totalGems, forKey: gemsKey)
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
        // recordGems syncs the forge day with the gems.
        recordGems(earned)
        return earned
    }

    @discardableResult
    func spendRings(_ count: Int) -> Bool {
        guard count > 0, totalRings >= count else { return false }
        updateLedger { $0.ringsSpent += count }
        return true
    }

    // MARK: - Resume

    func canAfford(_ price: RingEconomy.ResumePrice) -> Bool {
        price.usesRings ? totalRings >= price.cost : totalGems >= price.cost
    }

    /// Pays for a resume in rings or gems.
    func payResume(_ price: RingEconomy.ResumePrice) -> Bool {
        guard canAfford(price) else { return false }
        resumesEver += 1
        UserDefaults.standard.set(resumesEver, forKey: resumesEverKey)
        let paid = price.usesRings ? spendRings(price.cost) : spendGems(price.cost)
        guard paid else {
            resumesEver -= 1
            UserDefaults.standard.set(resumesEver, forKey: resumesEverKey)
            return false
        }
        return true
    }

    /// Adds one finished game and returns the new total.
    @discardableResult
    func recordGamePlayed() -> Int {
        setGamesPlayed(gamesPlayed + 1)
        return gamesPlayed
    }

    /// Carries on from Game Center's count after a reinstall or on a new phone.
    func raiseGamesPlayed(to count: Int) {
        guard count > gamesPlayed else { return }
        setGamesPlayed(count)
    }

    private func setGamesPlayed(_ count: Int) {
        gamesPlayed = count
        UserDefaults.standard.set(count, forKey: gamesPlayedKey)
        syncWithCloud()
    }

    var bestScore: Int {
        entries.first?.score ?? 0
    }

    private func load() {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: ledgersKey),
           let saved = try? JSONDecoder().decode([String: WalletLedger].self, from: data) {
            ledgers = saved
        } else {
            // First launch with iCloud sync: what the banks hold now was earned on this install.
            ledgers = [deviceID: WalletLedger(
                ringsEarned: defaults.integer(forKey: ringsKey),
                gemsEarned: defaults.integer(forKey: gemsKey)
            )]
            if let data = try? JSONEncoder().encode(ledgers) {
                defaults.set(data, forKey: ledgersKey)
            }
        }
        applyLedgerTotals()
        resumesEver = defaults.integer(forKey: resumesEverKey)
        gamesPlayed = defaults.integer(forKey: gamesPlayedKey)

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

    // MARK: - iCloud

    private var snapshot: LeaderboardSnapshot {
        let defaults = UserDefaults.standard
        let placeholder = defaults.bool(forKey: placeholderClaimKey)
        return LeaderboardSnapshot(
            ledgers: ledgers,
            entries: entries,
            resumesEver: resumesEver,
            dailyClaimDay: placeholder ? nil : defaults.string(forKey: dailyClaimKey),
            streakDay: placeholder ? 0 : defaults.integer(forKey: streakDayKey),
            streakGraceUsed: placeholder ? false : defaults.bool(forKey: streakGraceKey),
            hotForgeDay: defaults.string(forKey: hotForgeDayKey) ?? "",
            welcomeBonusClaimed: defaults.bool(forKey: welcomeBonusKey),
            gamesPlayed: gamesPlayed
        )
    }

    /// Combines with iCloud and takes on anything new from there.
    private func syncWithCloud() {
        let local = snapshot
        let merged = CloudSync.shared.sync(local, forKey: cloudKey)
        guard merged != local else { return }
        let defaults = UserDefaults.standard

        if merged.ledgers != ledgers {
            ledgers = merged.ledgers
            saveLedgers()
        }
        if merged.entries != entries {
            entries = merged.entries
            save()
        }
        if merged.resumesEver != resumesEver {
            resumesEver = merged.resumesEver
            defaults.set(resumesEver, forKey: resumesEverKey)
        }
        if merged.gamesPlayed != gamesPlayed {
            gamesPlayed = merged.gamesPlayed
            defaults.set(gamesPlayed, forKey: gamesPlayedKey)
        }
        // Without a real claim anywhere, this install's placeholder stays.
        if let claimDay = merged.dailyClaimDay {
            defaults.set(claimDay, forKey: dailyClaimKey)
            defaults.set(merged.streakDay, forKey: streakDayKey)
            defaults.set(merged.streakGraceUsed, forKey: streakGraceKey)
            defaults.set(false, forKey: placeholderClaimKey)
        }
        defaults.set(merged.hotForgeDay, forKey: hotForgeDayKey)
        if merged.welcomeBonusClaimed {
            defaults.set(true, forKey: welcomeBonusKey)
        }
        refreshDailyBonusAvailability()
        refreshForge()
    }
}

extension LeaderboardEntry {
    /// Higher score first; then newer; then by id so every device sorts the same way.
    static func ranksAbove(_ lhs: LeaderboardEntry, _ rhs: LeaderboardEntry) -> Bool {
        if lhs.score != rhs.score { return lhs.score > rhs.score }
        if lhs.date != rhs.date { return lhs.date > rhs.date }
        return lhs.id.uuidString < rhs.id.uuidString
    }
}
