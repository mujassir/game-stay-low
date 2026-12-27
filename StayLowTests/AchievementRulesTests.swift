import XCTest
@testable import Stay_Low

final class AchievementRulesTests: XCTestCase {
    /// Every achievement set up in App Store Connect has a rule, and only those.
    func testEveryAchievementHasOneRule() {
        let expected: Set<String> = [
            "staylow_survive_30", "staylow_survive_60", "staylow_survive_120",
            "staylow_games_10", "staylow_games_100", "staylow_games_1000",
            "staylow_score_100k", "staylow_score_1m",
            "staylow_rings_500", "staylow_rings_1000",
            "staylow_sprint_25k",
            "staylow_chain_5", "staylow_chain_10",
            "staylow_onelife_250k",
            "staylow_drop_3000", "staylow_drop_10000",
        ]
        XCTAssertEqual(Set(AchievementRules.order), expected)
        XCTAssertEqual(AchievementRules.order.count, expected.count)
    }

    /// Every rule reads a board the run actually sends.
    func testRulesReadKnownLeaderboards() {
        for rule in AchievementRules.all {
            XCTAssertTrue(GameCenterIDs.allLeaderboards.contains(rule.leaderboardID), rule.achievementID)
        }
    }

    func testNothingForAnEmptyRun() {
        XCTAssertEqual(AchievementRules.progress(for: RunResult().leaderboardScores), [:])
    }

    func testThresholdsAreInclusive() {
        var stats = RunStats()
        stats.noteTime(elapsed: 60, bankedScore: 25_000)
        stats.noteBankedDrop(points: 3_000, barsSkipped: 5)
        var run = RunResult(seconds: 30, score: 100_000, rings: 500, stats: stats)
        run.gamesPlayed = 10

        let progress = AchievementRules.progress(for: run.leaderboardScores)
        for id in [
            "staylow_survive_30", "staylow_games_10", "staylow_score_100k", "staylow_rings_500",
            "staylow_sprint_25k", "staylow_chain_5", "staylow_drop_3000",
        ] {
            XCTAssertEqual(progress[id], 100, id)
        }
        XCTAssertNil(progress["staylow_survive_60"])
        XCTAssertNil(progress["staylow_score_1m"])
        XCTAssertNil(progress["staylow_rings_1000"])
        XCTAssertNil(progress["staylow_chain_10"])
        XCTAssertNil(progress["staylow_drop_10000"])
        // One Life is the final score here (no death noted): 100,000 is short of 250,000.
        XCTAssertNil(progress["staylow_onelife_250k"])
    }

    func testJustBelowThresholdsEarnsNothing() {
        let scores = [
            GameCenterIDs.leaderboardSurvival: 29,
            GameCenterIDs.leaderboardHighScore: 99_999,
            GameCenterIDs.leaderboardRingsRun: 499,
            GameCenterIDs.leaderboardSprint60: 24_999,
            GameCenterIDs.leaderboardChainLeap: 4,
            GameCenterIDs.leaderboardOneLife: 249_999,
            GameCenterIDs.leaderboardBiggestDrop: 2_999,
        ]
        XCTAssertEqual(AchievementRules.progress(for: scores), [:])
    }

    func testTopTiersEarnEveryTier() {
        let scores = [
            GameCenterIDs.leaderboardSurvival: 120,
            GameCenterIDs.leaderboardHighScore: 1_000_000,
            GameCenterIDs.leaderboardRingsRun: 1_000,
            GameCenterIDs.leaderboardGamesPlayed: 1_000,
            GameCenterIDs.leaderboardSprint60: 25_000,
            GameCenterIDs.leaderboardChainLeap: 10,
            GameCenterIDs.leaderboardOneLife: 250_000,
            GameCenterIDs.leaderboardBiggestDrop: 10_000,
        ]
        let progress = AchievementRules.progress(for: scores)
        XCTAssertEqual(progress.count, AchievementRules.all.count)
        XCTAssertTrue(progress.values.allSatisfy { $0 == 100 })
    }

    /// Games Played shows progress toward each tier; one-run achievements don't.
    func testGamesPlayedReportsPartialProgress() {
        let progress = AchievementRules.progress(for: [
            GameCenterIDs.leaderboardGamesPlayed: 55,
            GameCenterIDs.leaderboardHighScore: 50_000,
        ])
        XCTAssertEqual(progress["staylow_games_10"], 100)
        XCTAssertEqual(progress["staylow_games_100"], 55)
        XCTAssertEqual(progress["staylow_games_1000"], 5)
        XCTAssertNil(progress["staylow_score_100k"])
    }

    /// One Life counts the score at the first death, so a Resume can't earn it.
    func testOneLifeIgnoresScoreAfterResume() {
        var stats = RunStats()
        stats.noteDeath(bankedScore: 200_000)
        let run = RunResult(seconds: 300, score: 400_000, rings: 0, stats: stats)
        let progress = AchievementRules.progress(for: run.leaderboardScores)
        XCTAssertNil(progress["staylow_onelife_250k"])
        XCTAssertEqual(progress["staylow_score_100k"], 100)
    }

    /// A drop that ends in death is never banked, so it can't earn Chain or Drop achievements.
    func testFatalDropDoesNotCount() {
        var stats = RunStats()
        stats.noteBankedDrop(points: 1_000, barsSkipped: 3)
        stats.noteDeath(bankedScore: 5_000)
        let run = RunResult(seconds: 40, score: 5_000, rings: 0, stats: stats)
        let progress = AchievementRules.progress(for: run.leaderboardScores)
        XCTAssertNil(progress["staylow_chain_5"])
        XCTAssertNil(progress["staylow_drop_3000"])
    }
}
