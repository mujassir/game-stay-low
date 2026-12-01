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
    /// Daily Welcome Back gift is waiting to be claimed.
    @Published private(set) var dailyBonusAvailable: Bool = false

    static let dailyBonusRings = 250

    private let storageKey = "leaderboard.local.v1"
    private let ringsKey = "leaderboard.totalRings.v1"
    private let dailyClaimKey = "leaderboard.dailyBonusClaimDay.v1"
    private let maxEntries = 10

    private init() {
        load()
        refreshDailyBonusAvailability()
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
        let last = UserDefaults.standard.string(forKey: dailyClaimKey)
        dailyBonusAvailable = last != todayKey
    }

    /// Claims today’s Welcome Back rings. Returns the amount granted, or 0 if already claimed.
    @discardableResult
    func claimDailyBonus() -> Int {
        refreshDailyBonusAvailability()
        guard dailyBonusAvailable else { return 0 }
        UserDefaults.standard.set(todayKey, forKey: dailyClaimKey)
        dailyBonusAvailable = false
        recordRings(Self.dailyBonusRings)
        return Self.dailyBonusRings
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

    @discardableResult
    func spendRings(_ count: Int) -> Bool {
        guard count > 0, totalRings >= count else { return false }
        totalRings -= count
        UserDefaults.standard.set(totalRings, forKey: ringsKey)
        return true
    }

    var bestScore: Int {
        entries.first?.score ?? 0
    }

    private func load() {
        totalRings = UserDefaults.standard.integer(forKey: ringsKey)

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
