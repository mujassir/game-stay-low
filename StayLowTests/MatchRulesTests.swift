import XCTest
@testable import Stay_Low

final class MatchRulesTests: XCTestCase {
    private func result(_ score: Int, _ elapsed: Double, forfeit: Bool = false) -> MatchRunResult {
        MatchRunResult(score: score, elapsed: elapsed, atBottom: false, forfeit: forfeit)
    }

    func testSurviveLastAliveWinsWhateverTheScore() {
        XCTAssertEqual(MatchRules.outcome(mode: .survive, me: result(100, 40), them: result(9_000, 30)), .win)
        XCTAssertEqual(MatchRules.outcome(mode: .survive, me: result(9_000, 30), them: result(100, 40)), .lose)
    }

    func testSurviveLastStandingWinsEvenRightAfterTheOthers() {
        // The others went out a moment ago: the one left still wins, whatever the score.
        let last = MatchRunResult(score: 100, elapsed: 30.1, atBottom: false, finished: true)
        for mode in [MatchMode.survive, .suddenDeath, .lowGround] {
            XCTAssertEqual(MatchRules.outcome(mode: mode, me: last, others: [result(9_000, 30.0), result(5_000, 12)]), .win)
            XCTAssertEqual(MatchRules.outcome(mode: mode, me: result(9_000, 30.0), them: last), .lose)
        }
    }

    func testVersusNearlySameTimeGoesToScore() {
        XCTAssertEqual(MatchRules.outcome(mode: .survive, me: result(500, 30.2), them: result(400, 30.0)), .win)
        XCTAssertEqual(MatchRules.outcome(mode: .survive, me: result(400, 30.2), them: result(500, 30.0)), .lose)
        XCTAssertEqual(MatchRules.outcome(mode: .survive, me: result(500, 30.2), them: result(500, 30.0)), .draw)
    }

    func testBothPhonesAgree() {
        let a = result(1_200, 51.3)
        let b = result(1_900, 47.0)
        for mode in MatchMode.allCases {
            let mine = MatchRules.outcome(mode: mode, me: a, them: b)
            let theirs = MatchRules.outcome(mode: mode, me: b, them: a)
            switch mine {
            case .win: XCTAssertEqual(theirs, .lose)
            case .lose: XCTAssertEqual(theirs, .win)
            case .draw: XCTAssertEqual(theirs, .draw)
            }
        }
    }

    func testSprintIsBestScore() {
        XCTAssertEqual(MatchRules.outcome(mode: .sprint60, me: result(3_000, 60), them: result(2_000, 60)), .win)
        // Dying early keeps your score; it can still win.
        XCTAssertEqual(MatchRules.outcome(mode: .sprint60, me: result(3_000, 20), them: result(2_000, 60)), .win)
        XCTAssertEqual(MatchRules.outcome(mode: .sprint60, me: result(2_000, 60), them: result(2_000, 60)), .draw)
    }

    func testRaceFirstToTargetWins() {
        func race(_ score: Int, _ elapsed: Double, _ progress: Int, finished: Bool = false) -> MatchRunResult {
            MatchRunResult(score: score, elapsed: elapsed, atBottom: false, progress: progress, finished: finished)
        }
        for mode in [MatchMode.rings100, .bars100] {
            // Reaching 100 beats any score.
            XCTAssertEqual(MatchRules.outcome(mode: mode, me: race(10, 50, 100, finished: true), them: race(9_000, 50, 99)), .win)
            // Both reached it: the quicker one.
            XCTAssertEqual(MatchRules.outcome(mode: mode, me: race(10, 50, 100, finished: true), them: race(9_000, 48, 100, finished: true)), .lose)
            // No one did: the most rings or bars, then the score.
            XCTAssertEqual(MatchRules.outcome(mode: mode, me: race(10, 20, 40), them: race(9_000, 60, 39)), .win)
            XCTAssertEqual(MatchRules.outcome(mode: mode, me: race(10, 20, 40), them: race(20, 60, 40)), .lose)
        }
    }

    func testSprintOptions() {
        XCTAssertEqual(MatchMode.sprints, [.sprint60, .sprint120, .rings100, .bars100, .score10k])
        XCTAssertEqual(MatchMode.survives, [.survive, .suddenDeath, .lowGround])
        XCTAssertEqual(MatchMode.score10k.target, 10_000)
        XCTAssertEqual(MatchMode.score10k.shown(score: 4_500, progress: 4_500), "4,500/10K")
        XCTAssertEqual(MatchMode.tagTeam.requiredPlayers, 4)
        XCTAssertEqual(MatchMode.tagDuo.requiredPlayers, 2)
        XCTAssertEqual(MatchMode.teams, [.tagDuo, .tagTeam])
        XCTAssertEqual(MatchMode.tagDuo.title, "Tag Team · 2 Players")
        XCTAssertNil(MatchMode.survive.requiredPlayers)
        XCTAssertEqual(MatchMode.sprint120.timeLimit, 120)
        XCTAssertNil(MatchMode.rings100.timeLimit)
        XCTAssertEqual(MatchMode.bars100.target, 100)
        XCTAssertFalse(MatchMode.survive.isSprint)
        XCTAssertEqual(MatchMode.rings100.title, "Sprint · 100 Rings")
        XCTAssertEqual(MatchMode.bars100.shown(score: 5_000, progress: 37), "37/100")
    }

    func testSuddenDeathSpeedsUpEveryTenSeconds() {
        XCTAssertEqual(MatchMode.suddenDeath.riseFactor(elapsed: 9.9), 1)
        XCTAssertEqual(MatchMode.suddenDeath.riseFactor(elapsed: 10), 1.15, accuracy: 0.0001)
        XCTAssertEqual(MatchMode.suddenDeath.riseFactor(elapsed: 35), 1.45, accuracy: 0.0001)
        XCTAssertEqual(MatchMode.survive.riseFactor(elapsed: 35), 1)
        // Like Classic, the last one standing wins.
        XCTAssertEqual(MatchRules.outcome(mode: .lowGround, me: result(100, 40), them: result(9_000, 30)), .win)
    }

    func testLastOneInWinsEveryVersusGame() {
        func last(_ score: Int, _ elapsed: Double) -> MatchRunResult {
            var r = result(score, elapsed); r.finished = true; return r
        }
        for mode in [MatchMode.survive, .suddenDeath, .lowGround, .sprint60, .sprint120, .rings100, .bars100, .score10k] {
            // Out first with more points still loses to the last one in.
            XCTAssertEqual(MatchRules.outcome(mode: mode, me: last(100, 30), them: result(5_000, 20)), .win, "\(mode)")
            XCTAssertEqual(MatchRules.outcome(mode: mode, me: result(5_000, 20), them: last(100, 30)), .lose, "\(mode)")
        }
    }

    func testWinGemsNeedFifteenBars() {
        XCTAssertEqual(MatchRules.winnerGems(bars: 0), 0)
        XCTAssertEqual(MatchRules.winnerGems(bars: 14), 0)
        XCTAssertEqual(MatchRules.winnerGems(bars: 15), MatchRules.winnerGems)
        XCTAssertEqual(MatchRules.winnerGems(bars: 40), MatchRules.winnerGems)
    }

    func testNobodyWinsOnZeroPoints() {
        // 0 to 0: a draw, whoever lasted longer.
        XCTAssertEqual(MatchRules.outcome(mode: .survive, me: result(0, 30), them: result(0, 9)), .draw)
        XCTAssertEqual(MatchRules.outcome(mode: .survive, me: result(0, 30), others: [result(0, 9)]), .draw)
        XCTAssertEqual(MatchRules.place(mode: .survive, of: result(0, 9), among: [result(0, 30)]), 1)
        XCTAssertEqual(MatchRules.teamOutcome(us: [result(0, 30), result(0, 9)], them: [result(0, 20), result(0, 5)]), .draw)
        // One point is enough to win.
        XCTAssertEqual(MatchRules.outcome(mode: .survive, me: result(1, 30), them: result(0, 9)), .win)
    }

    func testTagTeam() {
        // 1st and 3rd against 2nd and 4th.
        XCTAssertEqual((0..<4).map { MatchRules.team(ofIndex: $0, mode: .tagTeam) }, [0, 1, 0, 1])
        // Two players: one team.
        XCTAssertEqual((0..<2).map { MatchRules.team(ofIndex: $0, mode: .tagDuo) }, [0, 0])
        XCTAssertEqual([0, 1, 2, 3, 4, 9].map(MatchRules.rescueCost(after:)), [10, 50, 100, 200, 200, 200])
        // The rescuer: 1 gem, then 2, then 5 for every later revive.
        XCTAssertEqual([1, 2, 3, 4, 10].map(MatchRules.rescueGems(forRescue:)), [1, 2, 5, 5, 5])
        XCTAssertEqual([0, 4_999, 5_000, 12_000, 99_000].map(MatchRules.teamGems(teamScore:)), [0, 0, 1, 2, 5])
        // The team whose last player lasted longer wins, whatever the scores.
        XCTAssertEqual(MatchRules.teamOutcome(us: [result(10, 20), result(10, 61)], them: [result(9_000, 60), result(9_000, 59)]), .win)
        // Same time: team score.
        XCTAssertEqual(MatchRules.teamOutcome(us: [result(100, 30), result(50, 60)], them: [result(120, 60.2), result(10, 10)]), .win)
        // A team that left entirely loses.
        XCTAssertEqual(MatchRules.teamOutcome(us: [result(0, 0, forfeit: true), result(0, 0, forfeit: true)], them: [result(1, 1), result(1, 1)]), .lose)
    }

    func testForfeitLoses() {
        XCTAssertEqual(MatchRules.outcome(mode: .survive, me: result(0, 5, forfeit: true), them: result(10, 2)), .lose)
        XCTAssertEqual(MatchRules.outcome(mode: .sprint60, me: result(10, 2), them: result(9_999, 50, forfeit: true)), .win)
    }

    func testGroupHasAtMostOneWinnerAndAllAgree() {
        let results = [result(1_200, 51.3), result(1_900, 47.0), result(800, 51.1), result(50, 10, forfeit: true)]
        for mode in MatchMode.allCases {
            let outcomes = results.indices.map { i in
                MatchRules.outcome(mode: mode, me: results[i], others: results.enumerated().filter { $0.offset != i }.map(\.element))
            }
            XCTAssertLessThanOrEqual(outcomes.filter { $0 == .win }.count, 1)
            XCTAssertEqual(outcomes[3], .lose)
        }
        // Versus: 51.3 and 51.1 died at about the same time; 1,200 beats 800.
        let others = Array(results.dropFirst())
        XCTAssertEqual(MatchRules.outcome(mode: .survive, me: results[0], others: others), .win)
        XCTAssertEqual(MatchRules.place(mode: .survive, of: results[1], among: [results[0], results[2], results[3]]), 3)
        // Sprint: best score wins.
        XCTAssertEqual(MatchRules.outcome(mode: .sprint60, me: results[1], others: [results[0], results[2], results[3]]), .win)
    }

    func testEveryMessageSurvivesTheWire() throws {
        let players = [MatchPlayer(id: "a1", name: "Ana"), MatchPlayer(id: "b2", name: "Bo")]
        let messages: [NetMsg] = [
            .hello(id: "b2", name: "Bo", appVersion: "1.4.0", protocolVersion: NetMsg.protocolVersion),
            .hello(id: "b2", name: "Bo", appVersion: "1.5.4", protocolVersion: NetMsg.protocolVersion, profile: "7KQ4M2XP"),
            .lobby(mode: .survive, players: [MatchPlayer(id: "a1", name: "Ana", profile: "7KQ4M2XP", avatar: "fox")], ready: []),
            .lobby(mode: .survive, players: players, ready: [], waiting: [WaitingPlayer(id: "7KQ4M2XP", name: "Dee", avatar: "cat")]),
            .invited(from: "b2", player: WaitingPlayer(id: "7KQ4M2XP", name: "Dee")),
            .refused("Game is full."),
            .invite(hostID: "a1", hostName: "Ana", mode: .survive),
            .decline,
            .lobby(mode: .sprint60, players: players, ready: ["b2"]),
            .ready(from: "b2", isReady: true),
            .start(seed: 9_007_199_254_740_991, mode: .survive, startInMs: 3000, players: players),
            .ball(from: "a1", t: 12.5, x: 0.25, y: -10, bar: 7, score: 1_200, level: 3, progress: 42),
            .ball(from: "a1", t: 12.6, x: 0.4, y: 320, bar: nil, score: 1_200, level: 3, progress: 42),
            .ball(from: "a1", t: 12.7, x: 0.4, y: 320, bar: 9, score: 1_200, level: 3, progress: 42, sx: 0.5, sy: 0.7),
            .down(from: "a1", need: 5, deadline: 48.5),
            .revived(from: "a1"),
            .died(from: "b2", result: result(4_000, 33.3)),
            .attack(from: "a1", to: "b2", attack: .sawCreep),
            .rematch(from: "b2"),
            .left("a1"),
            .ping(1.5),
            .pong(1.5),
        ]
        for message in messages {
            var line = try message.encodedLine()
            XCTAssertEqual(line.last, 0x0A)
            // One message per line: no newline inside the JSON.
            XCTAssertEqual(line.filter { $0 == 0x0A }.count, 1)
            line.removeLast()
            XCTAssertEqual(try NetMsg.decode(line: line), message)
        }
    }

    /// 1.5.3 and older don't send the player ID; they still join.
    func testOlderVersionsWithoutAPlayerIDAreUnderstood() throws {
        let hello = #"{"hello":{"id":"b2","name":"Bo","appVersion":"1.5.3","protocolVersion":11}}"#
        XCTAssertEqual(try NetMsg.decode(line: Data(hello.utf8)), .hello(id: "b2", name: "Bo", appVersion: "1.5.3", protocolVersion: 11))
        let player = #"{"id":"a1","name":"Ana"}"#
        XCTAssertEqual(try JSONDecoder().decode(MatchPlayer.self, from: Data(player.utf8)), MatchPlayer(id: "a1", name: "Ana"))
    }

    // MARK: - The reason on the results (the same cases as Android's MatchVerdictTest)

    private func run(_ score: Int, _ elapsed: Double, progress: Int = 0, finished: Bool = false, left: Bool = false) -> MatchRunResult {
        MatchRunResult(score: score, elapsed: elapsed, atBottom: false, forfeit: left, progress: progress, finished: finished)
    }

    private func verdict(_ mode: MatchMode, _ results: MatchRunResult...) -> MatchVerdict {
        let names = ["You", "Ana", "Bo", "Cy"]
        return MatchVerdict(mode: mode, players: results.enumerated().map { i, result in
            .init(name: names[i], team: MatchRules.team(ofIndex: i, mode: mode), result: result)
        })
    }

    /// Title, detail, then "place status value" for each player.
    private func check(_ verdict: MatchVerdict, _ title: String, _ detail: String, _ lines: String..., line: UInt = #line) {
        XCTAssertEqual(verdict.title, title, line: line)
        XCTAssertEqual(verdict.detail, detail, line: line)
        XCTAssertEqual(verdict.lines.map { "\($0.place.map(String.init) ?? "-") \($0.status ?? "-") \($0.value)" }, lines, line: line)
    }

    func testSurviveShowsTimesOnly() {
        check(verdict(.survive, run(100, 84.2, finished: true), run(9_000, 62)),
              "Last One Standing", "You lasted the longest: 1:24.", "1 Still in 1:24", "2 Out 1:02")
        check(verdict(.suddenDeath, run(9_000, 62), run(100, 84.2, finished: true), run(50, 20)),
              "Last One Standing", "Ana lasted the longest: 1:24.", "2 Out 1:02", "1 Still in 1:24", "3 Out 0:20")
    }

    func testSurviveTimesNeverContradictTheResult() {
        // The winner's phone started a moment later: it shows no less than the one it outlasted.
        check(verdict(.survive, run(100, 61.9, finished: true), run(9_000, 62.1)),
              "Last One Standing", "You lasted the longest: 1:02.", "1 Still in 1:02", "2 Out 1:02")
        // The same second: tenths tell them apart.
        check(verdict(.survive, run(100, 62.9), run(9_000, 62.1)),
              "Last One Standing", "You lasted the longest: 1:02.9.", "1 Still in 1:02.9", "2 Out 1:02.1")
    }

    func testOutTogetherIsDecidedByScore() {
        check(verdict(.survive, run(1_240, 30.0), run(980, 30.2)),
              "Decided by Score", "The last two went out together, so the score decided it: 1,240 to 980.", "1 Out 0:30.0", "2 Out 0:30.2")
    }

    func testRacesShowOnlyRingsOrBars() {
        check(verdict(.rings100, run(5_000, 70, progress: 100, finished: true), run(9_000, 70.1, progress: 87), run(400, 12, progress: 9)),
              "First to 100 Rings", "You got there in 1:10.", "1 - 100/100", "2 - 87/100", "3 Out early 9/100")
        check(verdict(.bars100, run(9_000, 70, progress: 87), run(5_000, 70, progress: 100, finished: true)),
              "First to 100 Bars", "Ana got there in 1:10.", "2 - 87/100", "1 - 100/100")
    }

    func testLastOneInWinsARaceWithFewerRings() {
        check(verdict(.rings100, run(500, 40, progress: 31, finished: true), run(9_000, 39, progress: 62)),
              "Last One Standing", "Everyone else was out, so you win. The rings didn’t decide it.", "1 Still in 31/100", "2 Out 62/100")
        check(verdict(.bars100, run(9_000, 39, progress: 62), run(500, 40, progress: 31, finished: true)),
              "Last One Standing", "Everyone else was out, so Ana wins. The bars didn’t decide it.", "2 Out 62/100", "1 Still in 31/100")
    }

    func testTimedSprints() {
        check(verdict(.sprint60, run(3_000, 60), run(2_000, 41)),
              "Best Score", "You had the most points when time was up.", "1 - 3,000", "2 Out early 2,000")
        check(verdict(.sprint60, run(2_000, 41), run(900, 42, finished: true)),
              "Last One Standing", "Everyone else was out, so Ana wins. The score didn’t decide it.", "2 Out early 2,000", "1 Still in 900")
    }

    func testTeams() {
        check(verdict(.tagTeam, run(100, 130), run(9_000, 100), run(100, 90), run(9_000, 115)),
              "Lasted Longer", "Your team lasted 2:10, the other team 1:55.", "1 - 2:10", "2 - 1:40", "1 - 1:30", "2 - 1:55")
        check(verdict(.tagTeam, run(300, 100), run(100, 100.2), run(300, 90), run(100, 80)),
              "Decided by Score", "Both teams went out together, so the team score decided it: 600 to 200.",
              "1 - 1:40.0", "2 - 1:40.2", "1 - 1:30.0", "2 - 1:20.0")
        check(verdict(.tagDuo, run(300, 134), run(100, 120)), "You Lasted 2:14", "", "- - 2:14", "- - 2:00")
    }

    func testLeavingAndTies() {
        check(verdict(.survive, run(300, 30, finished: true), run(100, 0, left: true)),
              "Ana Left", "There was no one left to beat.", "1 - 0:30", "2 Left –")
        check(verdict(.survive, run(0, 3), run(0, 3)), "Nobody Scored", "No one got a point, so no one wins.", "- Out 0:03", "- Out 0:03")
        check(verdict(.sprint60, run(500, 60), run(500, 60)), "Too Close to Call", "First place is a tie.", "1 - 500", "1 - 500")
    }

    func testOnlyTheLastPlayerLoses() {
        let (first, second, third, fourth) = (run(9, 80, finished: true), run(9, 60), run(9, 40), run(9, 20))
        XCTAssertFalse(verdict(.survive, second, first, third, fourth).isLast)
        XCTAssertFalse(verdict(.survive, third, first, second, fourth).isLast)
        XCTAssertTrue(verdict(.survive, fourth, first, second, third).isLast)
        XCTAssertTrue(verdict(.survive, second, first).isLast)
    }

    func testTheReasonAlwaysMatchesTheWinner() {
        let results = [run(0, 5), run(400, 30, progress: 40), run(900, 30.3, progress: 40), run(200, 31, progress: 20, finished: true),
                       run(700, 60, progress: 100, finished: true), run(700, 0, progress: 10, left: true)]
        for mode in MatchMode.allCases where !mode.isTeam {
            for a in results { for b in results { for c in results {
                let story = verdict(mode, a, b, c)
                let outcomes = [MatchRules.outcome(mode: mode, me: a, others: [b, c]), MatchRules.outcome(mode: mode, me: b, others: [a, c]),
                                MatchRules.outcome(mode: mode, me: c, others: [a, b])]
                XCTAssertEqual(outcomes.contains(.win), story.reason != .level && story.reason != .nobodyScored, "\(mode) \(a) \(b) \(c)")
                XCTAssertFalse(story.title.isEmpty)
            } } }
        }
    }
}
