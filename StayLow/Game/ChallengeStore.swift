import Foundation
import Combine

/// Saves challenge progress on device and pays out rewards.
@MainActor
final class ChallengeStore: ObservableObject {
    /// Whoever plays now: another player gets another one (`PhonePlayers`).
    static var shared = ChallengeStore()

    @Published private(set) var progress: ChallengeProgress

    private let defaults = UserDefaults.player
    private let key = "challenges.progress.v1"
    private let cloudKey = "challenges.sync.v1"

    init() {
        let now = Date()
        if let data = defaults.data(forKey: key),
           let saved = try? JSONDecoder().decode(ChallengeProgress.self, from: data) {
            progress = saved
            progress.roll(now: now)
        } else {
            // Players from before challenges existed: use their oldest saved run and best score.
            let board = LocalLeaderboard.shared
            progress = ChallengeProgress(now: now, installDate: board.entries.map(\.date).min())
            progress.overall.bestScore = board.bestScore
            progress.overall.bestLevel = board.entries.map(\.level).max() ?? 0
        }
        save()
        CloudSync.shared.observe(cloudKey) { [weak self] in
            self?.syncWithCloud()
        }
        syncWithCloud()
    }

    /// Combines with iCloud and takes on progress made on other installs.
    private func syncWithCloud() {
        var merged = CloudSync.shared.sync(progress, forKey: cloudKey)
        merged.roll(now: Date())
        guard merged != progress else { return }
        progress = merged
        saveLocally()
    }

    /// Challenges ready to claim.
    var claimableCount: Int {
        Challenge.all.filter { canClaim($0) }.count
    }

    func claimableCount(_ period: ChallengePeriod) -> Int {
        Challenge.list(period).filter { canClaim($0) }.count
    }

    func claimableCount(_ category: OverallCategory) -> Int {
        Challenge.list(overall: category).filter { canClaim($0) }.count
    }

    func value(_ challenge: Challenge) -> Int {
        progress.value(challenge, now: Date())
    }

    func target(_ challenge: Challenge) -> Int {
        progress.target(challenge)
    }

    func canClaim(_ challenge: Challenge) -> Bool {
        progress.canClaim(challenge, now: Date())
    }

    func isClaimed(_ challenge: Challenge) -> Bool {
        progress.isClaimed(challenge)
    }

    /// Picks up a new day or week.
    func refresh() {
        var updated = progress
        updated.roll(now: Date())
        // Assign even if unchanged so day-based progress redraws.
        progress = updated
        save()
    }

    func record(_ delta: PlayDelta) {
        progress.record(delta, now: Date())
        save()
    }

    @discardableResult
    func claim(_ challenge: Challenge) -> Bool {
        guard progress.claim(challenge, now: Date()) else { return false }
        save()
        pay([challenge])
        return true
    }

    /// Claims every finished mission in every tab at once; returns what they paid.
    func claimAll() -> (rings: Int, gems: Int) {
        let claimed = progress.claimAll(now: Date())
        guard !claimed.isEmpty else { return (0, 0) }
        save()
        return pay(claimed)
    }

    @discardableResult
    private func pay(_ claimed: [Challenge]) -> (rings: Int, gems: Int) {
        var rings = 0, gems = 0
        for challenge in claimed {
            switch challenge.reward {
            case .rings(let count): rings += count
            case .gems(let count): gems += count
            }
        }
        if rings > 0 { LocalLeaderboard.shared.recordRings(rings) }
        if gems > 0 { LocalLeaderboard.shared.recordGems(gems) }
        // Season points: the day's missions done, and each weekly mission.
        if claimed.contains(where: { $0.period == .daily }) {
            // "Beat your max level" can't be done every day, so it isn't asked for.
            let needed = Challenge.all.filter { $0.period == .daily && $0.metric != .nextMaxLevel }
            if needed.allSatisfy({ progress.isClaimed($0) }) {
                ProgressStore.shared.recordDailyMissionsDone()
            }
        }
        for challenge in claimed where challenge.period == .weekly {
            ProgressStore.shared.recordWeeklyMissionClaimed()
        }
        return (rings, gems)
    }

    private func save() {
        saveLocally()
        syncWithCloud()
    }

    private func saveLocally() {
        guard let data = try? JSONEncoder().encode(progress) else { return }
        defaults.set(data, forKey: key)
    }
}

// MARK: - Combining two installs

extension ChallengeStats {
    /// Counters keep the larger value, so nothing is counted twice; claims are kept from both.
    func merged(with other: ChallengeStats) -> ChallengeStats {
        var result = ChallengeStats()
        result.seconds = max(seconds, other.seconds)
        result.rings = max(rings, other.rings)
        result.gems = max(gems, other.gems)
        result.rounds = max(rounds, other.rounds)
        result.bestScore = max(bestScore, other.bestScore)
        result.bestLevel = max(bestLevel, other.bestLevel)
        result.days = Array(Set(days).union(other.days)).sorted()
        result.claimed = claimed.union(other.claimed)
        result.bestGameRings = Self.larger(bestGameRings, other.bestGameRings)
        result.magnets = Self.larger(magnets, other.magnets)
        // Fixed when the period began: the lower bar is the one set earlier.
        result.startMaxLevel = Self.smaller(startMaxLevel, other.startMaxLevel)
        result.maxLevelBeats = Self.larger(maxLevelBeats, other.maxLevelBeats)
        result.runCountedMaxBeat = Self.larger(
            runCountedMaxBeat.map { $0 ? 1 : 0 },
            other.runCountedMaxBeat.map { $0 ? 1 : 0 }
        ).map { $0 == 1 }
        return result
    }

    private static func larger(_ a: Int?, _ b: Int?) -> Int? {
        guard let a else { return b }
        guard let b else { return a }
        return max(a, b)
    }

    private static func smaller(_ a: Int?, _ b: Int?) -> Int? {
        guard let a else { return b }
        guard let b else { return a }
        return min(a, b)
    }
}

extension ChallengeProgress: CloudMergeable {
    /// Daily and weekly progress from the newer period wins; the same period is combined.
    func merged(with other: ChallengeProgress) -> ChallengeProgress {
        var result = self
        result.installDay = min(installDay, other.installDay)
        if dayKey == other.dayKey {
            result.daily = daily.merged(with: other.daily)
        } else if other.dayKey > dayKey {
            result.dayKey = other.dayKey
            result.daily = other.daily
        }
        if weekKey == other.weekKey {
            result.weekly = weekly.merged(with: other.weekly)
        } else if other.weekKey > weekKey {
            result.weekKey = other.weekKey
            result.weekly = other.weekly
        }
        result.overall = overall.merged(with: other.overall)
        result.playDays = max(playDays, other.playDays)
        result.lastPlayDay = max(lastPlayDay, other.lastPlayDay)
        return result
    }
}
