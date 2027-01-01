import XCTest
import SpriteKit
@testable import Stay_Low

/// Playing, finishing, rescues, rematches and lost connections. IDs as in
/// Docs/multiplayer-test-cases.md.
@MainActor
final class MultiplayerMatchTests: XCTestCase {
    private var lab: MatchLab!

    override func setUp() async throws {
        // A failed check ends its test there, rather than crash the app on what comes after.
        continueAfterFailure = false
        lab = MatchLab()
    }
    override func tearDown() async throws { lab = nil }

    private func playing(_ names: [String], _ mode: MatchMode = .survive, older: Set<String> = []) -> [MatchLab.Phone] {
        let team = names.map { name in
            let phone = lab.phone(name)
            phone.isOlder = older.contains(name)
            return phone
        }
        team[0].match.matchmaker.createGame()
        lab.settle()
        for guest in team.dropFirst() { lab.join(guest, team[0]) }
        lab.start(team, mode)
        XCTAssertEqual(team.map(\.match.phase), team.map { _ in .playing })
        return team
    }

    private func outcomes(_ team: [MatchLab.Phone]) -> [MatchOutcome?] { team.map(\.match.outcome) }

    // MARK: - Playing

    func testP1_ScoresReachEveryPhone() {
        let team = playing(["Ana", "Bo", "Cy"])
        lab.ball(team[0], score: 10)
        lab.ball(team[1], score: 20)
        lab.ball(team[2], score: 30)
        XCTAssertEqual(team[0].match.opponents.map(\.score), [20, 30])
        XCTAssertEqual(team[1].match.opponents.map(\.score), [10, 30])
        XCTAssertEqual(team[2].match.opponents.map(\.score), [10, 20])
    }

    /// Every mix of old and new versions, and what each round of balls costs.
    func testP4_EachBallReachesEveryoneOnceWithOldAndNewVersions() {
        let names = ["Ana", "Bo", "Cy", "Dee"]
        for mix in 0..<16 {
            let older = Set(names.enumerated().filter { mix & (1 << $0.offset) != 0 }.map(\.element))
            let team = playing(names, older: older)
            team.forEach { $0.heard = [] }
            let before = lab.sent
            for (index, phone) in team.enumerated() { lab.ball(phone, score: 10 * (index + 1)) }
            for (index, phone) in team.enumerated() {
                let balls = phone.heard.filter(\.isBall).compactMap(\.sender)
                XCTAssertEqual(balls, team.filter { $0 !== phone }.map(\.match.myID), "older: \(older)")
                XCTAssertEqual(phone.match.opponents.map(\.score), (0..<4).filter { $0 != index }.map { 10 * ($0 + 1) }, "older: \(older)")
            }
            if older.isEmpty { XCTAssertEqual(lab.sent - before, 4) }
            team.forEach { $0.match.leave() }
            lab.settle()
        }
    }

    /// The others' balls keep coming without the captain: that isn't the captain being there.
    func testD7_ASilentCaptainIsNoticedWhileTheOthersPlayOn() {
        let team = playing(["Ana", "Bo", "Cy"])
        lab.goSilent(team[0])
        for _ in 0..<10 { // 0.3 seconds each: a ball takes 0.1
            lab.ball(team[1], score: 5)
            lab.ball(team[2], score: 5)
            lab.advance(0.1, step: 0.1)
        }
        XCTAssertEqual(team.dropFirst().map(\.match.reconnecting), [true, true])
        XCTAssertEqual(team.dropFirst().map(\.match.cancelled), [false, false])
        for _ in 0..<10 {
            lab.ball(team[1], score: 5)
            lab.ball(team[2], score: 5)
            lab.advance(0.1, step: 0.1)
        }
        // Called off, as when the captain leaves.
        XCTAssertEqual(team.dropFirst().map(\.match.cancelled), [true, true])
    }

    func testP2_PositionsGoOutFifteenTimesASecondAtMost() {
        let team = playing(["Ana", "Bo"])
        let before = team[1].heard.count
        for _ in 0..<120 { // 2 seconds at 60 frames a second
            lab.ball(team[0], score: 1)
            // `ball` moved the clock 0.1 s; report more often than that too.
            for _ in 0..<5 {
                team[0].match.localBall(x: 0, y: 0, bar: 0, score: 1, level: 1, progress: 0, elapsed: 0, screenX: 0, screenY: 0)
            }
        }
        lab.settle()
        let balls = team[1].heard.dropFirst(before).filter { if case .ball = $0 { true } else { false } }
        XCTAssertEqual(balls.count, 120)
    }

    func testP3_ABurstHitsTheLeaderOnly() {
        let team = playing(["Ana", "Bo", "Cy"])
        lab.ball(team[1], score: 50)
        lab.ball(team[2], score: 10)
        func hits(_ phone: MatchLab.Phone) -> Int {
            phone.heard.filter { if case let .attack(_, to, _) = $0 { to == phone.match.myID } else { false } }.count
        }
        team[0].match.localBurst()
        lab.settle()
        XCTAssertEqual(team.map(hits), [0, 1, 0])
        // From a guest to another guest, through the captain.
        team[2].match.localBurst()
        lab.settle()
        XCTAssertEqual(team.map(hits), [0, 2, 0])
        // Bo is out: the next in line.
        lab.ball(team[0], score: 30)
        lab.end(team[1], score: 50, at: 5)
        team[2].match.localBurst()
        lab.settle()
        XCTAssertEqual(team.map(hits), [1, 2, 0])
    }

    // MARK: - Finishing

    func testF1_EveryoneAgreesInEveryModeAndNumberOfPlayers() {
        var random = SeededRandom(seed: 7)
        for mode in MatchMode.allCases where !mode.isTeam {
            for count in 2...4 {
                for _ in 0..<12 {
                    lab = MatchLab()
                    let team = playing(Array(["Ana", "Bo", "Cy", "Dee"].prefix(count)), mode)
                    for phone in team.shuffled(using: &random) {
                        lab.end(phone, score: Int.random(in: 0...3, using: &random) * 100, at: Double(Int.random(in: 1...6, using: &random)),
                                progress: Int.random(in: 0...3, using: &random) * 10)
                    }
                    XCTAssertEqual(team.map(\.match.phase), team.map { _ in .results }, "\(mode)")
                    let wins = outcomes(team).filter { $0 == .win }.count
                    let draws = outcomes(team).filter { $0 == .draw }.count
                    XCTAssertTrue((wins == 1 && draws == 0) || (wins == 0 && draws >= 2), "\(mode): \(outcomes(team))")
                    XCTAssertEqual(team.map(\.match.place).min(), 1)
                    // Each phone has the others' results as they were.
                    for phone in team {
                        for other in team where other !== phone {
                            XCTAssertEqual(phone.match.opponents.first { $0.id == other.match.myID }?.result, other.match.myResult)
                        }
                    }
                }
            }
        }
    }

    func testF2_ARaceEndsForEveryoneWhenOneGetsThere() {
        for mode in [MatchMode.rings100, .bars100, .score10k] {
            lab = MatchLab()
            let team = playing(["Ana", "Bo", "Cy"], mode)
            lab.end(team[1], score: 10_000, at: 30, progress: 100, finished: true)
            lab.end(team[0], score: 5_000, at: 30.2, progress: 60)
            lab.end(team[2], score: 6_000, at: 30.3, progress: 80)
            XCTAssertEqual(outcomes(team), [.lose, .win, .lose], "\(mode)")
            XCTAssertEqual(team.map(\.match.place), [3, 1, 2])
        }
    }

    func testF4_WatchingAndTheLobbyDontStopTheMatch() {
        let team = playing(["Ana", "Bo", "Cy"])
        lab.end(team[1], score: 5, at: 5)
        team[1].match.watch()
        XCTAssertTrue(team[1].match.watching)
        XCTAssertEqual(team[1].match.playersStillIn.map(\.name), ["Ana", "Cy"])
        team[1].match.openLobby()
        XCTAssertTrue(team[1].match.lobbyOpen)
        XCTAssertFalse(team[1].match.watching)
        lab.end(team[2], score: 8, at: 9)
        lab.end(team[0], score: 9, at: 12, finished: true)
        XCTAssertEqual(outcomes(team), [.win, .lose, .lose])
        XCTAssertEqual(team[1].match.phase, .guestLobby, "with the team, for the next one")
    }

    // MARK: - Leaving a match

    func testD1_AGuestLeavingLosesAndTheOtherWins() {
        let team = playing(["Ana", "Bo"])
        lab.ball(team[0], score: 10)
        lab.ball(team[1], score: 99)
        team[1].match.exitToHome()
        lab.settle()
        lab.end(team[0], score: 10, at: 20, finished: true)
        XCTAssertEqual(team[0].match.outcome, .win)
        XCTAssertEqual(team[0].match.opponents[0].result?.forfeit, true)
        XCTAssertEqual(team[1].match.phase, .idle)
        XCTAssertFalse(team[0].match.canRematch)
    }

    func testD2_WithThreeTheOthersPlayOnWhenAGuestLeaves() {
        let team = playing(["Ana", "Bo", "Cy"])
        team[1].match.leave()
        lab.settle()
        XCTAssertEqual([team[0], team[2]].map(\.match.phase), [.playing, .playing])
        XCTAssertEqual(team[2].match.opponents.first { $0.name == "Bo" }?.gone, true)
        lab.end(team[2], score: 5, at: 5)
        lab.end(team[0], score: 9, at: 9, finished: true)
        XCTAssertEqual(outcomes([team[0], team[2]]), [.win, .lose])
        XCTAssertEqual([team[0], team[2]].map(\.match.place), [1, 2])
        // Each phone reports its match to the career and the season, once.
        XCTAssertEqual(team[0].ladderMatches.map(\.won), [true])
        XCTAssertEqual(team[2].ladderMatches.map(\.won), [false])
        XCTAssertEqual(team[0].ladderMatches.first?.mode, team[0].match.mode.rawValue)
        XCTAssertEqual(team[0].ladderMatches.first?.versus, true)
    }

    func testD3_TheCaptainLeavingAMatchOfTwoLoses() {
        let team = playing(["Ana", "Bo"])
        team[0].match.leave()
        lab.settle()
        lab.end(team[1], score: 10, at: 9, finished: true)
        XCTAssertEqual(team[1].match.outcome, .win)
        XCTAssertFalse(team[1].match.cancelled)
        XCTAssertFalse(team[1].match.canRematch)
    }

    func testD4_WithThreeTheMatchIsCalledOffWhenTheCaptainLeaves() {
        let team = playing(["Ana", "Bo", "Cy"])
        team[0].match.leave()
        lab.settle()
        for phone in team.dropFirst() {
            XCTAssertTrue(phone.match.cancelled)
            XCTAssertTrue(phone.match.captainLeft)
            lab.end(phone, score: 5, at: 5)
            XCTAssertNil(phone.match.outcome, "no one wins")
            phone.match.openLobby()
            XCTAssertEqual(phone.match.listRequested, 1)
            XCTAssertTrue(phone.match.leftOnline, "Arcade, not the players nearby")
            XCTAssertEqual(phone.match.phase, .idle)
        }
    }

    func testD5_NoSignalForFiveSecondsLosesTheMatch() {
        for silent in 0...1 {
            lab = MatchLab()
            let team = playing(["Ana", "Bo"])
            lab.goSilent(team[silent])
            lab.advance(3)
            XCTAssertTrue(team[1 - silent].match.reconnecting)
            XCTAssertNil(team[1 - silent].match.opponents[0].result)
            lab.advance(3)
            XCTAssertEqual(team[1 - silent].match.opponents[0].result?.forfeit, true)
            lab.end(team[1 - silent], score: 5, at: 9, finished: true)
            XCTAssertEqual(team[1 - silent].match.outcome, .win)
        }
    }

    func testD6_AShortHiccupChangesNothing() {
        let team = playing(["Ana", "Bo"])
        lab.goSilent(team[1])
        lab.advance(4)
        lab.relay(of: team[1])?.isSilent = false
        lab.advance(2)
        XCTAssertEqual(team.map(\.match.reconnecting), [false, false])
        XCTAssertEqual(team.map(\.match.phase), [.playing, .playing])
        XCTAssertNil(team[0].match.opponents[0].result)
    }

    // MARK: - Tag Team

    func testT1_APartnersRingsBringYouBack() {
        let team = playing(["Ana", "Bo"], .tagDuo)
        lab.ball(team[1], score: 0, progress: 4)
        XCTAssertTrue(team[0].match.bothInBonus)
        for (nth, need) in [10, 50, 100, 200, 200].enumerated() {
            let start = team[1].match.myProgress
            XCTAssertTrue(team[0].match.localDown(.init(score: 5, elapsed: 5, atBottom: true)))
            lab.settle()
            XCTAssertFalse(team[1].match.bothInBonus)
            XCTAssertEqual(team[1].match.partner?.rescue?.need, need)
            lab.ball(team[1], score: 0, progress: start + need - 1)
            XCTAssertNotNil(team[0].match.myRescue)
            XCTAssertEqual(team[1].match.partner?.rescue?.got, need - 1, "both see the same heart")
            lab.ball(team[1], score: 0, progress: start + need)
            XCTAssertNil(team[0].match.myRescue)
            XCTAssertNil(team[1].match.partner?.rescue)
            XCTAssertEqual(team.map(\.match.teamRescues), [nth + 1, nth + 1])
        }
    }

    func testT2_BothDownEndsTheTeamsRun() {
        let team = playing(["Ana", "Bo"], .tagDuo)
        XCTAssertTrue(team[0].match.localDown(.init(score: 5, elapsed: 5, atBottom: true)))
        lab.settle()
        XCTAssertFalse(team[1].match.localDown(.init(score: 9, elapsed: 7, atBottom: true)), "no one left to help")
        lab.end(team[1], score: 9_000, at: 7)
        XCTAssertNil(team[0].match.myRescue)
        lab.end(team[0], score: 2_000, at: 7)
        XCTAssertEqual(team.map(\.match.phase), [.results, .results])
        XCTAssertEqual(outcomes(team), [.draw, .draw], "one team: nobody to beat")
    }

    func testT3_BothDownAtTheSameMoment() {
        let team = playing(["Ana", "Bo"], .tagDuo)
        // Neither has heard of the other yet.
        XCTAssertTrue(team[0].match.localDown(.init(score: 5, elapsed: 5, atBottom: true)))
        XCTAssertTrue(team[1].match.localDown(.init(score: 5, elapsed: 5, atBottom: true)))
        lab.settle()
        XCTAssertEqual(team.map { $0.match.myRescue == nil }, [true, true], "neither waits for ever")
    }

    func testT4_ThePartnerLeavingWhileYoureDownEndsYourRun() {
        let team = playing(["Ana", "Bo"], .tagDuo)
        XCTAssertTrue(team[0].match.localDown(.init(score: 5, elapsed: 5, atBottom: true)))
        lab.settle()
        team[1].match.leave()
        lab.settle()
        XCTAssertNil(team[0].match.myRescue)
        XCTAssertFalse(team[0].match.canRematch)
    }

    func testT5_TwoAgainstTwo() {
        let team = playing(["Ana", "Bo", "Cy", "Dee"], .tagTeam)
        XCTAssertEqual(team.map(\.match.myTeam), [0, 1, 0, 1])
        XCTAssertEqual(team.map(\.match.partner?.name), ["Cy", "Dee", "Ana", "Bo"])
        // A magnet reaches the partner only, at half the time.
        team[1].match.localAssist(.magnet, seconds: 8)
        lab.settle()
        let assisted = team.map { phone in phone.heard.compactMap { if case let .assist(_, to, _, seconds) = $0, to == phone.match.myID { seconds } else { nil } } }
        XCTAssertEqual(assisted, [[], [], [], [4]])
        // A Burst never hits the partner.
        lab.ball(team[2], score: 999)
        lab.ball(team[1], score: 5)
        team[0].match.localBurst()
        lab.settle()
        XCTAssertTrue(team[1].heard.contains { if case .attack = $0 { true } else { false } })
        // Ana's team lasts longer.
        for (index, time) in [(1, 10.0), (3, 11), (0, 12), (2, 20)] { lab.end(team[index], score: 100, at: time) }
        XCTAssertEqual(outcomes(team), [.win, .lose, .win, .lose])
        XCTAssertEqual(team.map(\.match.place), [1, 2, 1, 2])
    }

    // MARK: - Again

    func testA1_RematchWaitsForEveryoneAndStartsClean() {
        let team = playing(["Ana", "Bo", "Cy"])
        for (index, phone) in team.enumerated() { lab.end(phone, score: 10 * (index + 1), at: Double(index + 1) * 3) }
        team[0].match.requestRematch()
        team[1].match.requestRematch()
        lab.settle()
        XCTAssertEqual(team.map(\.match.phase), [.results, .results, .results])
        team[2].match.requestRematch()
        lab.settle()
        for phone in team {
            XCTAssertEqual(phone.match.phase, .playing)
            XCTAssertNil(phone.match.outcome)
            XCTAssertNil(phone.match.myResult)
            XCTAssertEqual(phone.match.opponents.map(\.score), [0, 0])
            XCTAssertFalse(phone.match.meWantsRematch)
        }
    }

    func testA2_RematchGoesOnWithoutWhoeverLeft() {
        let team = playing(["Ana", "Bo", "Cy"])
        for phone in team { lab.end(phone, score: 10, at: 5) }
        team[0].match.requestRematch()
        team[1].match.requestRematch()
        lab.settle()
        team[2].match.leave()
        lab.settle()
        XCTAssertEqual([team[0], team[1]].map(\.match.phase), [.playing, .playing])
        XCTAssertEqual(team[0].match.members.map(\.name), ["Ana", "Bo"])
        XCTAssertEqual(team[1].match.opponents.map(\.name), ["Ana"])
    }

    func testA3_NoRematchWithoutTheCaptainOrAFullTeam() {
        var team = playing(["Ana", "Bo"])
        for phone in team { lab.end(phone, score: 10, at: 5) }
        team[0].match.leave()
        lab.settle()
        XCTAssertFalse(team[1].match.canRematch)
        XCTAssertTrue(team[1].match.captainLeft)

        lab = MatchLab()
        team = playing(["Ana", "Bo", "Cy", "Dee"], .tagTeam)
        for phone in team { lab.end(phone, score: 10, at: 5) }
        XCTAssertTrue(team[0].match.canRematch)
        team[3].match.leave()
        lab.settle()
        XCTAssertEqual(team.dropLast().map(\.match.canRematch), [false, false, false])
    }

    func testA3_TheLobbyAfterAMatchIsTheTeamAgain() {
        let team = playing(["Ana", "Bo"])
        for phone in team { lab.end(phone, score: 10, at: 5) }
        let (ana, bo) = (team[0].match!, team[1].match!)
        bo.openLobby()
        XCTAssertEqual(bo.phase, .guestLobby)
        XCTAssertEqual(bo.members.map(\.name), ["Ana", "Bo"])
        XCTAssertTrue(bo.leftOnline)
        XCTAssertEqual(bo.listRequested, 1, "Arcade opens")
        // The captain, still at the results, hears it as wanting a rematch, and not any more.
        bo.toggleReady()
        lab.settle()
        XCTAssertTrue(ana.everyoneWantsRematch)
        bo.toggleReady()
        lab.settle()
        XCTAssertFalse(ana.everyoneWantsRematch)
        bo.toggleReady()
        lab.settle()
        ana.openLobby()
        lab.settle()
        XCTAssertEqual(ana.phase, .hostLobby)
        XCTAssertTrue(ana.canStart)
        ana.startNow()
        lab.settle()
        XCTAssertEqual(team.map(\.match.phase), [.playing, .playing])
        XCTAssertFalse(ana.opponents[0].wantsRematch, "that was for this match")
        for phone in team { lab.end(phone, score: 10, at: 5) }
        bo.openLobby()
        ana.leave()
        lab.settle()
        XCTAssertEqual(bo.phase, .idle)
        XCTAssertEqual(bo.problem, .hostLeft)
    }

    func testA3_AFriendJoinsBetweenMatches() async {
        let team = playing(["Ana", "Bo"])
        let (ana, bo) = (team[0].match!, team[1].match!)
        let cy = lab.phone("Cy"), dee = lab.phone("Dee"), eli = lab.phone("Eli")
        lab.join(cy, team[0])
        XCTAssertEqual(cy.match.phase, .idle, "not mid-match")
        for phone in team { lab.end(phone, score: 10, at: 5) }

        // The captain in the lobby adds one; Bo is still at the results.
        ana.openLobby()
        ana.matchmaker.invite([.init(id: cy.profile, name: "Cy", publicName: "Cy", avatar: nil)])
        await lab.settleAsync()
        XCTAssertEqual(team[0].invited.map(\.id), [cy.profile])
        XCTAssertEqual(ana.waitingFriends.map(\.name), ["Cy"])
        lab.join(cy, team[0])
        XCTAssertEqual(ana.members.map(\.name), ["Ana", "Bo", "Cy"])
        XCTAssertEqual(bo.phase, .results)
        XCTAssertEqual(bo.opponents.map(\.name), ["Ana"], "the results stay as they were")
        cy.match.toggleReady()
        bo.requestRematch()
        lab.settle()
        XCTAssertTrue(ana.canStart)
        ana.startNow()
        lab.settle()
        XCTAssertEqual((team + [cy]).map(\.match.phase), [.playing, .playing, .playing])
        XCTAssertEqual(bo.opponents.map(\.name), ["Ana", "Cy"])

        // Now Bo is there first and adds one, with the captain still at the results.
        for phone in team + [cy] { lab.end(phone, score: 10, at: 5) }
        bo.openLobby()
        bo.matchmaker.invite([.init(id: dee.profile, name: "Dee", publicName: "Dee", avatar: nil)])
        await lab.settleAsync()
        XCTAssertEqual(ana.waitingFriends.map(\.name), ["Dee"])
        lab.join(dee, team[0])
        XCTAssertEqual(bo.members.map(\.name), ["Ana", "Bo", "Cy", "Dee"])
        lab.join(eli, team[0])
        XCTAssertEqual(eli.match.phase, .idle, "full")
        XCTAssertEqual(ana.phase, .results)
        ana.requestRematch()
        cy.match.requestRematch()
        bo.toggleReady()
        lab.settle()
        XCTAssertEqual(ana.phase, .results, "Dee isn't ready")
        dee.match.toggleReady()
        lab.settle()
        XCTAssertEqual((team + [cy, dee]).map(\.match.phase), Array(repeating: .playing, count: 4))
        XCTAssertEqual(ana.opponents.map(\.name), ["Bo", "Cy", "Dee"])
    }

    func testA3_AloneAfterAMatchTheCaptainAddsSomeoneNew() {
        let team = playing(["Ana", "Bo"])
        for phone in team { lab.end(phone, score: 10, at: 5) }
        team[1].match.leave()
        lab.settle()
        let ana = team[0].match!
        XCTAssertFalse(ana.canRematch)
        ana.openLobby()
        XCTAssertEqual(ana.members.map(\.name), ["Ana"])
        let cy = lab.phone("Cy")
        lab.join(cy, team[0])
        XCTAssertEqual(ana.members.map(\.name), ["Ana", "Cy"])
        // Bo changed their mind.
        lab.join(team[1], team[0])
        XCTAssertEqual(ana.members.map(\.name), ["Ana", "Cy", "Bo"])
    }

    func testA3_TheLobbyWaitsWhileOthersPlay() {
        let team = playing(["Ana", "Bo", "Cy"])
        let (ana, bo) = (team[0].match!, team[1].match!)
        XCTAssertFalse(ana.inMatchLobby)
        lab.end(team[0], score: 5, at: 5)
        lab.end(team[1], score: 6, at: 6)
        ana.openLobby()
        bo.openLobby()
        XCTAssertTrue(ana.inMatchLobby)
        XCTAssertEqual(ana.lobbyHint, "Cy still playing. Start the next game once they're out and Ready.")
        XCTAssertEqual(bo.lobbyHint, "Cy still playing. Tap Ready for the next game.")
        XCTAssertFalse(ana.canPickGame)
        bo.requestRematch()
        lab.settle()

        lab.end(team[2], score: 8, at: 9, finished: true)
        XCTAssertEqual(team.map(\.match.phase), [.hostLobby, .guestLobby, .results])
        XCTAssertEqual(ana.notReady.map(\.name), ["Cy"])
        XCTAssertTrue(bo.isReady)
        team[2].match.leave()
        lab.settle()
        XCTAssertTrue(ana.canStart)
        XCTAssertEqual(bo.members.map(\.name), ["Ana", "Bo"])
    }

    func testL2_APlayerTakenOffCanBeAddedStraightBack() async {
        let team = lab.team("Ana", "Bo")
        let (ana, bo) = (team[0].match!, team[1].match!)
        let friend = NearbyMatch.WaitingFriend(id: team[1].profile, name: "Bo", publicName: "Bo", avatar: nil)
        for round in 1...2 {
            ana.remove(ana.members[1])
            lab.settle()
            XCTAssertEqual(bo.phase, .idle)
            XCTAssertEqual(bo.problem, .refused("Ana removed you from the team."))
            XCTAssertTrue(bo.canBeInvited)
            ana.matchmaker.invite([friend])
            await lab.settleAsync()
            XCTAssertEqual(team[0].invited.count, round)
            XCTAssertEqual(team[0].invited.last?.code, ana.hostCode)
            lab.join(team[1], team[0])
            XCTAssertEqual(ana.members.map(\.name), ["Ana", "Bo"])
            XCTAssertEqual(ana.waitingFriends, [])
            XCTAssertNil(bo.problem)
        }
    }

    func testL1_TheCaptainRemindsWhoIsntReady() {
        let team = lab.team("Ana", "Bo", "Cy")
        let (ana, bo, cy) = (team[0].match!, team[1].match!, team[2].match!)
        XCTAssertTrue(team.allSatisfy(\.match.isInOnlineTeam))
        cy.toggleReady()
        lab.settle()
        ana.remindToReady(ana.members[1])
        ana.remindToReady(ana.members[2])
        lab.settle()
        XCTAssertNotNil(bo.nudge)
        XCTAssertNil(cy.nudge, "ready already")
        XCTAssertEqual(ana.nudged, [bo.myID])
        let first = bo.nudge
        bo.answerNudge(ready: false)
        ana.remindToReady(ana.members[1])
        lab.settle()
        XCTAssertNil(bo.nudge, "not again so soon")
        lab.advance(10.5)
        XCTAssertEqual(ana.nudged, [])
        ana.remindToReady(ana.members[1])
        lab.settle()
        XCTAssertNotNil(bo.nudge)
        XCTAssertNotEqual(bo.nudge, first, "shows in a run again")
        bo.answerNudge(ready: true)
        lab.settle()
        XCTAssertNil(bo.nudge)
        XCTAssertTrue(ana.canStart)

        // Still at the results of the last match.
        ana.startNow()
        lab.settle()
        for phone in team { lab.end(phone, score: 10, at: 5) }
        ana.openLobby()
        ana.remindToReady(ana.members[1])
        lab.settle()
        XCTAssertNotNil(bo.nudge)
        bo.answerNudge(ready: true)
        lab.settle()
        XCTAssertEqual(ana.notReady.map(\.name), ["Cy"])
        // A guest can't, and leaving clears it.
        bo.remindToReady(bo.members[0])
        ana.remindToReady(ana.members[2])
        lab.settle()
        XCTAssertNil(ana.nudge)
        XCTAssertNotNil(cy.nudge)
        cy.leave()
        XCTAssertNil(cy.nudge)
    }

    func testA4_BetweenMatchesTheCaptainChangesTheGameAndRemovesPlayers() {
        let team = playing(["Ana", "Bo", "Cy"])
        team[0].match.setMode(.sprint60)
        XCTAssertEqual(team[0].match.mode, .survive, "not mid-match")
        for phone in team { lab.end(phone, score: 10, at: 5) }
        team[0].match.setMode(.sprint60)
        lab.settle()
        XCTAssertEqual(team.map(\.match.mode), [.sprint60, .sprint60, .sprint60])
        team[0].match.remove(team[0].match.members[2])
        lab.settle()
        XCTAssertEqual(team[2].match.phase, .idle)
        team[0].match.requestRematch()
        team[1].match.requestRematch()
        lab.settle()
        XCTAssertEqual(team[1].match.phase, .playing)
        XCTAssertEqual(team[1].match.opponents.map(\.name), ["Ana"])
    }

    func testA5_TenMatchesInARow() {
        let team = playing(["Ana", "Bo", "Cy", "Dee"])
        for round in 0..<10 {
            for (index, phone) in team.enumerated() { lab.end(phone, score: 10, at: Double((index + round) % 4) * 3 + 1) }
            XCTAssertEqual(outcomes(team).filter { $0 == .win }.count, 1)
            for phone in team { phone.match.requestRematch() }
            lab.settle()
            XCTAssertEqual(team.map(\.match.phase), team.map { _ in .playing }, "round \(round)")
        }
    }

    // MARK: - Bad messages

    func testB1_NonsenseAndStrangersChangeNothing() throws {
        let team = playing(["Ana", "Bo", "Cy"])
        let bo = try XCTUnwrap(lab.relay(of: team[1]))
        let cy = team[2].match.myID
        for line in ["", "{", "[]", "null", #"{"ball":{}}"#, #"{"unknown":{"a":1}}"#, String(repeating: "x", count: 8_000)] {
            bo.send(line)
        }
        func send(_ message: NetMsg) throws { bo.send(String(decoding: try message.encodedLine().dropLast(), as: UTF8.self)) }
        try send(.died(from: "nobody", result: .init(score: 1, elapsed: 1, atBottom: true)))
        try send(.start(seed: 1, mode: .sprint60, startInMs: 0, players: []))
        try send(.lobby(mode: .sprint60, players: [], ready: []))
        try send(.ball(from: "nobody", t: 0, x: .greatestFiniteMagnitude, y: -.greatestFiniteMagnitude, bar: .max, score: 9, level: 1, progress: 0))
        lab.settle()
        XCTAssertEqual(team.map(\.match.phase), [.playing, .playing, .playing])
        XCTAssertEqual(team[0].match.mode, .survive)
        XCTAssertEqual(team[0].match.opponents.map(\.score), [0, 0])
        // Speaking for someone else.
        try send(.died(from: cy, result: .init(score: 0, elapsed: 0, atBottom: true)))
        try send(.left(cy))
        lab.settle()
        let cyOnAnas = team[0].match.opponents.first { $0.id == cy }
        XCTAssertNil(cyOnAnas?.result)
        XCTAssertEqual(cyOnAnas?.gone, false)
        XCTAssertNil(team[2].match.myResult)
    }

    func testB2_AnotherVersionIsToldAndTurnedAway() throws {
        let ana = lab.team("Ana")[0]
        let old = lab.phone("Old")
        let relay = MatchLab.Relay(lab: lab, phone: old, code: ana.match.hostCode!, role: .guest, member: "OLD")
        relay.onEvent = { _ in }
        relay.connect()
        lab.settle()
        let hello = NetMsg.hello(id: "OLD", name: "Old", appVersion: "1.0", protocolVersion: NetMsg.protocolVersion - 1)
        relay.send(String(decoding: try hello.encodedLine().dropLast(), as: UTF8.self))
        lab.settle()
        XCTAssertTrue(old.heard.contains { if case let .refused(why) = $0 { why.contains("version") } else { false } })
        XCTAssertEqual(ana.match.members.count, 1)
    }

    // MARK: - With the real game

    private func scene(for phone: MatchLab.Phone) -> (GameScene, GameSession) {
        let session = GameSession()
        let scene = GameScene(size: CGSize(width: 402, height: 874))
        scene.session = session
        scene.matchEngine = phone.match
        session.scene = scene
        phone.match.session = session
        return (scene, session)
    }

    func testG1_TwoRealGamesPlayAMatchToTheEnd() async {
        continueAfterFailure = true // stopping an async test hangs XCTest
        let team = lab.team("Ana", "Bo")
        let games = team.map(scene)
        lab.start(team)
        var time = 0.0
        // Nobody touches the screen: both balls fall behind sooner or later.
        while team.contains(where: { $0.match.phase == .playing }), time < 120 {
            time += 1.0 / 60
            games.forEach { $0.0.update(time) }
            lab.advance(1.0 / 60, step: 1.0 / 60)
            if Int(time * 60) % 4 == 0 { await lab.settleAsync() }
        }
        await lab.settleAsync()
        XCTAssertEqual(team.map(\.match.phase), [.results, .results])
        XCTAssertGreaterThan(team[1].heard.filter { if case .ball = $0 { true } else { false } }.count, 10)
        XCTAssertEqual(outcomes(team).filter { $0 == .lose }.count, outcomes(team).filter { $0 == .win }.count)
    }

    func testG3_TheTeamsGameStartsOverARunAlone() {
        let team = lab.team("Ana", "Bo")
        let (scene, session) = scene(for: team[1])
        team[1].match.toggleReady()
        scene.startPlay()
        var time = 0.0
        while scene.debugState != .play, time < 10 { time += 1.0 / 60; scene.update(time) }
        XCTAssertEqual(scene.debugState, .play)
        XCTAssertEqual(team[0].match.members.count, 2, "still in the team")
        lab.settle()
        team[0].match.startNow()
        lab.settle()
        XCTAssertEqual(scene.debugState, .countdown)
        XCTAssertEqual(team.map(\.match.phase), [.playing, .playing])
        time += 1.0 / 60
        scene.update(time)
        RunLoop.main.run(until: Date() + 0.05) // the scene tells the screen just after
        XCTAssertEqual(session.matchMode, .survive)
        while scene.debugState != .play, time < 20 { time += 1.0 / 60; scene.update(time) }
        XCTAssertEqual(scene.debugState, .play)
    }

    // MARK: - Special bars

    private func ladder(_ title: CareerTitle, _ tier: SeasonTier) -> MatchBars.Player {
        MatchBars.Player(career: title.rawValue, season: tier.rawValue)
    }

    /// The bar level every phone starts the match with, as the captain sent it.
    private func startBars(_ phone: MatchLab.Phone) -> Int? {
        for case let .start(_, _, _, _, bars) in phone.heard { return bars }
        return nil
    }

    func testB1_TheMatchLevelComesFromEveryonesCareerAndSeason() {
        let team = lab.team("Ana", "Bo")
        team[0].ladder = ladder(.striker, .platinum)
        team[1].ladder = ladder(.veteran, .gold)
        let again = [lab.phone("Cy"), lab.phone("Dee")]
        again[0].ladder = ladder(.striker, .platinum)
        again[1].ladder = ladder(.veteran, .gold)
        again[0].match.matchmaker.createGame()
        lab.settle()
        lab.join(again[1], again[0])
        XCTAssertEqual(again[0].match.barsNote, "Moving, Crumbling")
        XCTAssertEqual(again[1].match.barsNote, "Moving, Crumbling", "the guest sees the same line")
        lab.start(again)
        XCTAssertEqual(startBars(again[1]), 2)
        // The first team joined as new players: plain bars.
        XCTAssertNil(team[0].match.barsNote)
        lab.start(team)
        XCTAssertEqual(startBars(team[1]), 0)
    }

    func testB2_AnOlderVersionKeepsTheMatchPlain() {
        let team = [lab.phone("Ana"), lab.phone("Bo")]
        team[0].ladder = ladder(.master, .master)
        team[1].ladder = nil
        team[0].match.matchmaker.createGame()
        lab.settle()
        lab.join(team[1], team[0])
        XCTAssertNil(team[0].match.barsNote)
        lab.start(team)
        XCTAssertEqual(startBars(team[1]), 0)
    }

    func testB3_BothGamesGetTheSameSpecialBars() {
        let team = [lab.phone("Ana"), lab.phone("Bo")]
        team.forEach { $0.ladder = ladder(.legend, .legend) }
        team[0].match.matchmaker.createGame()
        lab.settle()
        lab.join(team[1], team[0])
        let games = team.map(scene)
        lab.start(team)
        func course(_ scene: GameScene) -> [Int: BarKind] {
            var seen: [Int: BarKind] = [:]
            for bar in scene.debugBarKinds { seen[bar.index] = bar.kind }
            scene.debugScrollCourse(bars: 200) { bars in
                for bar in bars { seen[bar.index] = bar.kind }
            }
            return seen
        }
        let (mine, theirs) = (course(games[0].0), course(games[1].0))
        XCTAssertEqual(mine, theirs)
        XCTAssertGreaterThan(mine.count, 180)
        for index in 0..<20 { XCTAssertEqual(mine[index], .plain, "bar \(index)") }
        for (index, kind) in mine where kind != .plain {
            XCTAssertEqual(index % 2, 1, "a plain bar sits under every special one")
            XCTAssertGreaterThanOrEqual(index / 20 + 1, kind.matchStart, "\(kind) at bar \(index)")
        }
        XCTAssertGreaterThanOrEqual(Set(mine.values).count, 5, "several kinds within 200 bars")
        XCTAssertEqual(games[0].0.debugRunSkills.handling, .standard, "no abilities in a match")
    }

    func testB4_APlainMatchHasNoSpecialBars() {
        let team = lab.team("Ana", "Bo")
        let games = team.map(scene)
        lab.start(team)
        var kinds: Set<BarKind> = []
        games[0].0.debugScrollCourse(bars: 200) { bars in kinds.formUnion(bars.map(\.kind)) }
        XCTAssertEqual(kinds, [.plain])
    }

    func testG2_NoDoubleSpeedInMatches() {
        let team = lab.team("Ana", "Bo")
        let (scene, _) = scene(for: team[0])
        func play(_ start: () -> Void) -> Bool {
            start()
            var time = 0.0
            while scene.debugState != .play, time < 10 { time += 1.0 / 60; scene.update(time) }
            XCTAssertEqual(scene.debugState, .play)
            scene.doubleSpeedArmAuto()
            return scene.debugDoubleSpeedMode != .off
        }
        XCTAssertTrue(play { scene.startPlay() }, "single player has it")
        XCTAssertFalse(play { scene.startMatch(seed: 1, mode: .survive, countdown: 0.5) })
        scene.doubleSpeedSingleTap()
        XCTAssertEqual(scene.debugDoubleSpeedMode, .off)
    }

    /// The same check in Arcade, so it would notice gems.
    func testF3_NoGemsOnTheBarsInAMatch() {
        func gems(_ start: (GameScene, UInt64) -> Void) -> Int {
            (1...60).reduce(0) { found, seed in
                let scene = GameScene(size: CGSize(width: 402, height: 874))
                let session = GameSession()
                scene.session = session
                scene.matchEngine = MatchLab().phone("Ana").match
                start(scene, UInt64(seed))
                return found + scene.debugGemsOnBars
            }
        }
        XCTAssertEqual(gems { $0.startMatch(seed: $1, mode: .survive, countdown: 0.5) }, 0)
        XCTAssertGreaterThan(gems { scene, _ in scene.startPlay() }, 0)
    }
}
