import Foundation
import Combine

/// Saves challenge progress on device and pays out rewards.
@MainActor
final class ChallengeStore: ObservableObject {
    static let shared = ChallengeStore()

    @Published private(set) var progress: ChallengeProgress

    private let key = "challenges.progress.v1"

    private init() {
        let now = Date()
        if let data = UserDefaults.standard.data(forKey: key),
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
        switch challenge.reward {
        case .rings(let count): LocalLeaderboard.shared.recordRings(count)
        case .gems(let count): LocalLeaderboard.shared.recordGems(count)
        }
        return true
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(progress) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}
