import XCTest
@testable import Stay_Low

final class RunStatsTests: XCTestCase {
    // MARK: 60-Second Sprint

    func testSprintSnapshotsBankedScoreAtSixtySeconds() {
        var stats = RunStats()
        stats.noteTime(elapsed: 59.9, bankedScore: 4_000)
        XCTAssertNil(stats.sprintScore)
        stats.noteTime(elapsed: 60.0, bankedScore: 4_200)
        stats.noteTime(elapsed: 75, bankedScore: 9_000)
        XCTAssertEqual(stats.sprintScore, 4_200)
        XCTAssertEqual(stats.sprint(finalScore: 12_000), 4_200)
    }

    func testSprintForRunUnderSixtySecondsIsFinalScore() {
        var stats = RunStats()
        stats.noteTime(elapsed: 42, bankedScore: 3_000)
        XCTAssertEqual(stats.sprint(finalScore: 3_100), 3_100)
    }

    // MARK: Chain Leap and Biggest Drop

    func testChainLeapIgnoresFatalDrop() {
        var stats = RunStats()
        stats.noteBankedDrop(points: 900, barsSkipped: 3)
        // A 6-bar drop that ends in death is discarded, never banked.
        stats.noteDeath(bankedScore: 2_000)
        XCTAssertEqual(stats.longestChain, 3)
        XCTAssertEqual(stats.biggestDrop, 900)
    }

    func testBiggestDropKeepsLargestSingleBank() {
        var stats = RunStats()
        stats.noteBankedDrop(points: 500, barsSkipped: 2)
        stats.noteBankedDrop(points: 2_800, barsSkipped: 4)
        stats.noteBankedDrop(points: 1_200, barsSkipped: 5)
        XCTAssertEqual(stats.biggestDrop, 2_800)
        XCTAssertEqual(stats.longestChain, 5)
    }

    // MARK: One Life

    func testOneLifeIgnoresScoreAfterResume() {
        var stats = RunStats()
        stats.noteDeath(bankedScore: 5_000)
        // Resume, play on, die again.
        stats.noteDeath(bankedScore: 11_000)
        XCTAssertEqual(stats.oneLife(finalScore: 11_000), 5_000)
    }

    func testOneLifeForRunThatNeverDiedIsFinalScore() {
        let stats = RunStats()
        XCTAssertEqual(stats.oneLife(finalScore: 7_500), 7_500)
    }

    // MARK: RunResult

    func testLeaderboardScoresLeaveOutZeros() {
        var stats = RunStats()
        stats.noteDeath(bankedScore: 800)
        let run = RunResult(seconds: 12, score: 800, rings: 0, stats: stats)
        let scores = run.leaderboardScores
        XCTAssertEqual(scores[GameCenterIDs.leaderboardSurvival], 12)
        XCTAssertEqual(scores[GameCenterIDs.leaderboardHighScore], 800)
        XCTAssertEqual(scores[GameCenterIDs.leaderboardSprint60], 800)
        XCTAssertEqual(scores[GameCenterIDs.leaderboardOneLife], 800)
        XCTAssertNil(scores[GameCenterIDs.leaderboardRingsRun])
        XCTAssertNil(scores[GameCenterIDs.leaderboardGamesPlayed])
        XCTAssertNil(scores[GameCenterIDs.leaderboardChainLeap])
        XCTAssertNil(scores[GameCenterIDs.leaderboardBiggestDrop])
    }

    func testSavedRunRoundTrips() {
        var stats = RunStats()
        stats.noteTime(elapsed: 60, bankedScore: 3_000)
        stats.noteBankedDrop(points: 1_400, barsSkipped: 4)
        stats.noteDeath(bankedScore: 6_000)
        let run = RunResult(seconds: 95, score: 9_000, rings: 31, stats: stats)
        XCTAssertEqual(RunResult(saved: run.savedFields), run)
    }

    func testRunSavedByOlderVersionSendsOnlyWhatItKnew() {
        let run = RunResult(saved: ["score": 4_000, "level": 3, "seconds": 80])
        XCTAssertEqual(run.score, 4_000)
        XCTAssertEqual(run.seconds, 80)
        XCTAssertEqual(run.rings, 0)
        XCTAssertEqual(run.sprint60, 0)
        XCTAssertEqual(run.oneLife, 0)
    }

    func testShortRunsDoNotCountAsGames() {
        XCTAssertFalse(RunResult(seconds: 4, score: 100, rings: 0, stats: RunStats()).countsAsGame)
        XCTAssertTrue(RunResult(seconds: 5, score: 100, rings: 0, stats: RunStats()).countsAsGame)
    }

    // MARK: iCloud snapshot

    func testSnapshotFromOlderVersionDecodesWithoutGamesPlayed() throws {
        var old = LeaderboardSnapshot()
        old.resumesEver = 2
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as! [String: Any]
        json.removeValue(forKey: "gamesPlayed")
        let data = try JSONSerialization.data(withJSONObject: json)
        let decoded = try JSONDecoder().decode(LeaderboardSnapshot.self, from: data)
        XCTAssertEqual(decoded.gamesPlayed, 0)
        XCTAssertEqual(decoded.resumesEver, 2)
    }

    func testSnapshotMergeKeepsHigherGamesPlayed() {
        var a = LeaderboardSnapshot()
        a.gamesPlayed = 40
        var b = LeaderboardSnapshot()
        b.gamesPlayed = 55
        XCTAssertEqual(a.merged(with: b).gamesPlayed, 55)
        XCTAssertEqual(b.merged(with: a).gamesPlayed, 55)
    }
}
