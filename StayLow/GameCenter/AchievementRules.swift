import Foundation

/// Which achievements a set of leaderboard values earns.
///
/// Every achievement is read from a leaderboard value, so the same rules work for a run just
/// finished (`RunResult.leaderboardScores`), for scores queued while signed out, and for the
/// player's Game Center bests loaded at sign-in.
enum AchievementRules {
    struct Rule: Equatable {
        let achievementID: String
        let leaderboardID: String
        let target: Int
        /// Reports partial progress (Games Played); the others are earned in one run or not at all.
        let showsProgress: Bool
    }

    /// In the order they unlock, which is also the order the Settings card lists them.
    static let all: [Rule] = [
        rule(GameCenterIDs.achieveSurvive30, GameCenterIDs.leaderboardSurvival, 30),
        rule(GameCenterIDs.achieveGames10, GameCenterIDs.leaderboardGamesPlayed, 10, progress: true),
        rule(GameCenterIDs.achieveChain5, GameCenterIDs.leaderboardChainLeap, 5),
        rule(GameCenterIDs.achieveDrop3000, GameCenterIDs.leaderboardBiggestDrop, 3_000),
        rule(GameCenterIDs.achieveSurvive60, GameCenterIDs.leaderboardSurvival, 60),
        rule(GameCenterIDs.achieveSprint25k, GameCenterIDs.leaderboardSprint60, 25_000),
        rule(GameCenterIDs.achieveScore100k, GameCenterIDs.leaderboardHighScore, 100_000),
        rule(GameCenterIDs.achieveRings500, GameCenterIDs.leaderboardRingsRun, 500),
        rule(GameCenterIDs.achieveGames100, GameCenterIDs.leaderboardGamesPlayed, 100, progress: true),
        rule(GameCenterIDs.achieveChain10, GameCenterIDs.leaderboardChainLeap, 10),
        rule(GameCenterIDs.achieveDrop10000, GameCenterIDs.leaderboardBiggestDrop, 10_000),
        rule(GameCenterIDs.achieveSurvive120, GameCenterIDs.leaderboardSurvival, 120),
        rule(GameCenterIDs.achieveOneLife250k, GameCenterIDs.leaderboardOneLife, 250_000),
        rule(GameCenterIDs.achieveRings1000, GameCenterIDs.leaderboardRingsRun, 1_000),
        rule(GameCenterIDs.achieveScore1M, GameCenterIDs.leaderboardHighScore, 1_000_000),
        rule(GameCenterIDs.achieveGames1000, GameCenterIDs.leaderboardGamesPlayed, 1_000, progress: true),
    ]

    static var order: [String] { all.map(\.achievementID) }

    /// Percent complete per achievement for these leaderboard values. Leaves out achievements
    /// with no progress. Game Center keeps the highest percent reported, so resending is safe.
    static func progress(for scores: [String: Int]) -> [String: Double] {
        var result: [String: Double] = [:]
        for rule in all {
            guard let value = scores[rule.leaderboardID], value > 0 else { continue }
            if value >= rule.target {
                result[rule.achievementID] = 100
            } else if rule.showsProgress {
                result[rule.achievementID] = (Double(value) / Double(rule.target) * 100).rounded(.down)
            }
        }
        return result.filter { $0.value > 0 }
    }

    private static func rule(_ id: String, _ board: String, _ target: Int, progress: Bool = false) -> Rule {
        Rule(achievementID: id, leaderboardID: board, target: target, showsProgress: progress)
    }
}
