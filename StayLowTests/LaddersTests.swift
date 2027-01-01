import XCTest
@testable import Stay_Low

final class LaddersTests: XCTestCase {
    private func date(_ text: String) -> Date {
        let f = ISO8601DateFormatter()
        return f.date(from: text + "T12:00:00Z")!
    }

    private func win(_ opponent: String = "A", mode: String = "survive", group: String = "survive") -> LadderMatch {
        LadderMatch(mode: mode, group: group, seconds: 90, won: true, online: true, versus: true, opponents: [opponent])
    }

    // MARK: Career titles

    func testNewPlayerIsNoviceOne() {
        XCTAssertEqual(CareerLadder.rank(for: CareerFacts()), CareerRank(title: .novice, step: 1))
    }

    func testPointsAloneMoveStepsButNotTitle() {
        var f = CareerFacts()
        f.points = 600
        XCTAssertEqual(CareerLadder.rank(for: f).name, "Career 2")
        f.points = 50_000
        XCTAssertEqual(CareerLadder.rank(for: f).name, "Career 3", "no column done, so still Novice")
    }

    func testRookieNeedsAnyOneColumn() {
        var f = CareerFacts()
        f.points = 2_500
        XCTAssertEqual(CareerLadder.title(for: f), .novice)
        f.arcadeBestLevel = 5
        XCTAssertEqual(CareerLadder.title(for: f), .rookie)
        var g = CareerFacts()
        g.points = 2_500
        g.matches = 5
        XCTAssertEqual(CareerLadder.title(for: g), .rookie)
    }

    func testStrikerNeedsTwoColumns() {
        var f = CareerFacts()
        f.points = 10_000
        f.arcadeBestLevel = 10
        f.arcadeBestSeconds = 120
        XCTAssertEqual(CareerLadder.title(for: f), .rookie, "one column only")
        f.mapLevelsPassed = 40
        f.mapStars = 90
        XCTAssertEqual(CareerLadder.title(for: f), .striker)
    }

    func testVeteranNeedsAllThreeColumns() {
        var f = CareerFacts()
        f.points = 25_000
        f.mapLevelsPassed = 70
        f.mapStars = 170
        f.arcadeBestLevel = 20
        f.arcadeBestSeconds = 300
        f.arcadeBestLevelNoResume = 10
        XCTAssertEqual(CareerLadder.title(for: f), .striker, "a player with no matches stops at Striker")
        f.matches = 60
        f.wins = 15
        f.groupsWon = ["survive", "sprint"]
        XCTAssertEqual(CareerLadder.title(for: f), .striker, "needs a win in all three groups")
        f.groupsWon.insert("team")
        XCTAssertEqual(CareerLadder.title(for: f), .veteran)
        XCTAssertEqual(CareerLadder.rank(for: f).name, "Career 10")
    }

    func testLegendNeedsEverything() {
        var f = CareerFacts()
        f.points = 400_000
        f.mapLevelsPassed = 116
        f.mapStars = 348
        f.arcadeBestLevel = 50
        f.arcadeBestSeconds = 900
        f.arcadeBestLevelNoResume = 30
        f.matches = 500
        f.wins = 200
        f.bestWinStreak = 5
        f.groupsWon = ["survive", "sprint", "team"]
        f.modesWon = Set((1...8).map { "m\($0)" })
        XCTAssertEqual(CareerLadder.title(for: f), .master, "8 of 9 versus modes")
        f.modesWon.insert("m9")
        XCTAssertEqual(CareerLadder.rank(for: f).name, "Career 21")
        XCTAssertEqual(CareerLadder.progress(for: f).fraction, 1)
    }

    func testTitleNeverDropsAsFactsGrow() {
        var f = CareerFacts()
        var last = CareerTitle.novice
        for i in 0..<400 {
            f.points += 700
            f.arcadeBestLevel = min(50, i / 6)
            f.arcadeBestSeconds += 3
            f.arcadeBestLevelNoResume = min(30, i / 10)
            f.mapLevelsPassed = min(116, i / 3)
            f.mapStars = min(348, i)
            f.matches += 2
            f.wins += 1
            f.bestWinStreak = min(6, i / 40)
            if i == 30 { f.groupsWon = ["survive", "sprint", "team"] }
            if i > 200 { f.modesWon.insert("m\(i % 9)") }
            let title = CareerLadder.title(for: f)
            XCTAssertGreaterThanOrEqual(title, last)
            last = title
        }
        XCTAssertEqual(last, .legend)
    }

    func testProgressTowardNextStep() {
        var f = CareerFacts()
        f.points = 250
        let p = CareerLadder.progress(for: f)
        XCTAssertEqual(p.target, 500)
        XCTAssertEqual(p.fraction, 0.5, accuracy: 0.001)
    }

    func testMergeKeepsTheBestOfBothPhones() {
        var a = CareerFacts()
        a.points = 100
        a.wins = 4
        a.modesWon = ["survive"]
        var b = CareerFacts()
        b.points = 80
        b.wins = 9
        b.modesWon = ["sprint60"]
        let m = a.merged(with: b)
        XCTAssertEqual(m.points, 100)
        XCTAssertEqual(m.wins, 9)
        XCTAssertEqual(m.modesWon, ["survive", "sprint60"])
    }

    // MARK: Career points

    func testRunPointsFollowTheLevelWithALimit() {
        XCTAssertEqual(CareerPoints.arcadeRun(level: 6, seconds: 40), 60)
        XCTAssertEqual(CareerPoints.arcadeRun(level: 45, seconds: 600), 300)
        XCTAssertEqual(CareerPoints.arcadeRun(level: 3, seconds: 4), 0, "runs under 5 seconds pay nothing")
    }

    func testStartingPoints() {
        XCTAssertEqual(CareerPoints.starting(mapStars: 100, bestLevel: 12, gamesPlayed: 50), 2_000 + 1_200 + 1_000)
    }

    // MARK: Season points

    func testSingleRunsPayFullThenAQuarter() {
        var s = Season(month: "2027-01")
        let d = date("2027-01-10")
        XCTAssertEqual(s.addRun(level: 20, seconds: 200, at: d), 40 + 20, "run limit 40, plus the first run of the day")
        XCTAssertEqual(s.addRun(level: 20, seconds: 200, at: d), 40)
        XCTAssertEqual(s.addRun(level: 20, seconds: 200, at: d), 40)
        XCTAssertEqual(s.addRun(level: 20, seconds: 200, at: d), 10, "past 120 a day: a quarter")
        XCTAssertEqual(s.points, 150)
        XCTAssertEqual(s.addRun(level: 20, seconds: 200, at: date("2027-01-11")), 60, "a new day is full again")
        XCTAssertEqual(s.daysPlayed, 2)
    }

    func testShortRunPaysNothing() {
        var s = Season(month: "2027-01")
        XCTAssertEqual(s.addRun(level: 2, seconds: 3, at: date("2027-01-10")), 0)
        XCTAssertFalse(s.played)
    }

    func testMatchPaysMoreThanASingleRun() {
        var s = Season(month: "2027-01")
        let d = date("2027-01-10")
        let got = s.addMatch(win(), at: d)
        XCTAssertEqual(got.points, 30 + 30 + 40)
        XCTAssertTrue(got.winCounted)
        XCTAssertEqual(s.wins, 1)
        var lost = win("B")
        lost.won = false
        XCTAssertEqual(s.addMatch(lost, at: d).points, 30)
    }

    func testWifiWinAndTagDuoNeverCountAsWins() {
        var s = Season(month: "2027-01")
        let d = date("2027-01-10")
        var wifi = win()
        wifi.online = false
        XCTAssertFalse(s.addMatch(wifi, at: d).winCounted)
        var duo = win()
        duo.versus = false
        XCTAssertFalse(s.addMatch(duo, at: d).winCounted)
        var short = win()
        short.seconds = 20
        XCTAssertEqual(s.addMatch(short, at: d).points, 0)
        XCTAssertEqual(s.wins, 0)
    }

    func testOnlyThreeWinsADayAgainstTheSameOpponent() {
        var s = Season(month: "2027-01")
        let d = date("2027-01-10")
        for _ in 0..<3 { XCTAssertTrue(s.addMatch(win("A"), at: d).winCounted) }
        XCTAssertFalse(s.addMatch(win("A"), at: d).winCounted)
        XCTAssertTrue(s.addMatch(win("B"), at: d).winCounted)
        XCTAssertTrue(s.addMatch(win("A"), at: date("2027-01-11")).winCounted, "the next day counts again")
        XCTAssertEqual(s.wins, 5)
    }

    func testMatchDailyLimit() {
        var s = Season(month: "2027-01")
        let d = date("2027-01-10")
        var total = 0
        for i in 0..<5 { total += s.addMatch(win("P\(i)"), at: d).points }
        XCTAssertEqual(total, 300 + 40)
        XCTAssertEqual(s.addMatch(win("P9"), at: d).points, 15, "past 300 a day: a quarter of 60")
    }

    func testMissions() {
        var s = Season(month: "2027-01")
        let d = date("2027-01-10")
        XCTAssertEqual(s.addDailyMissions(at: d), 20)
        XCTAssertEqual(s.addDailyMissions(at: d), 0)
        XCTAssertEqual(s.addWeeklyMission(), 15)
    }

    // MARK: Season tiers

    func testRanksAndStepsByPoints() {
        var s = Season(month: "2027-01")
        XCTAssertEqual(s.rank.name, "Silver I")
        for (points, name) in [(199, "Silver I"), (200, "Silver II"), (400, "Silver III"), (600, "Gold I"), (1_500, "Gold III"),
                               (2_000, "Platinum I"), (5_000, "Diamond I"), (7_500, "Ace I"), (9_100, "Ace III")] {
            s.points = points
            XCTAssertEqual(s.rank.name, name, "\(points) points")
        }
    }

    func testTheLadderHasNineteenRanksInOrder() {
        XCTAssertEqual(SeasonTier.allCases.map(\.name), ["Silver", "Gold", "Platinum", "Diamond", "Ace", "Master", "Legend"])
        XCTAssertEqual(SeasonRank.all.count, 19)
        XCTAssertEqual(SeasonRank.all.map(\.place), Array(0...18))
        XCTAssertEqual(SeasonRank.all, SeasonRank.all.sorted())
        XCTAssertEqual(SeasonRank.all.map(\.points), SeasonRank.all.map(\.points).sorted())
        XCTAssertEqual(SeasonRank.all.last?.name, "Legend", "no steps at the top")
        XCTAssertNil(SeasonRank.all.last?.next)
    }

    func testMasterAndLegendNeedWinsAndSkill() {
        var s = Season(month: "2027-01")
        s.points = 20_000
        XCTAssertEqual(s.rank.name, "Ace III", "single player only stops at Ace")
        XCTAssertEqual(s.fraction, 1, "the points are done, the wins aren't")
        s.wins = 5
        XCTAssertEqual(s.rank.name, "Master III")
        s.wins = 10
        XCTAssertEqual(s.tier, .master, "Legend also needs a run to level 25")
        s.bestLevel = 25
        XCTAssertEqual(s.rank.name, "Legend")
        XCTAssertEqual(s.fraction, 1)
    }

    func testFractionRunsToTheNextStep() {
        var s = Season(month: "2027-01")
        s.points = 800
        XCTAssertEqual(s.fraction, 0.5, accuracy: 0.001, "halfway from Gold I, 600, to Gold II, 1,000")
    }

    func testOneRewardForEachStepUp() {
        var s = Season(month: "2027-01")
        XCTAssertEqual(s.rewardsReached, 0)
        s.points = 200
        XCTAssertEqual(s.rewardsReached, 1)
        s.points = 600
        XCTAssertEqual(s.rewardsReached, 3)
        s.points = 13_000
        s.wins = 10
        s.bestLevel = 25
        XCTAssertEqual(s.rewardsReached, 18)
        // As much in all as the 30 steps before paid.
        let all = (1...Season.rewardCount).map(Season.reward)
        XCTAssertEqual(all.reduce(0) { $0 + $1.rings }, 10_800)
        XCTAssertEqual(all.reduce(0) { $0 + $1.gems }, 21)
    }

    func testCareerIsANumberFrom1To21() {
        let all = CareerTitle.allCases.flatMap { title in (1...3).map { CareerRank(title: title, step: $0) } }
        XCTAssertEqual(all.map(\.number), Array(1...21))
        XCTAssertEqual(CareerRank(title: .elite, step: 2).name, "Career 14")
        XCTAssertEqual(CareerTitle.veteran.name, "Career 10")
    }

    // MARK: Saves from 1.5.5 and before

    func testOldMedalsGetTheRankTheirPointsReachNow() throws {
        func medal(_ tier: Int, _ points: Int, wins: Int = 0, level: Int = 0) throws -> SeasonMedal {
            let json = #"{"month":"2026-12","tier":\#(tier),"points":\#(points),"wins":\#(wins),"bestLevel":\#(level),"daysPlayed":4}"#
            return try JSONDecoder().decode(SeasonMedal.self, from: Data(json.utf8))
        }
        XCTAssertEqual(try medal(0, 100).rank.name, "Silver I", "was Bronze")
        XCTAssertEqual(try medal(1, 1_420).rank.name, "Gold II", "was Silver")
        XCTAssertEqual(try medal(2, 2_000).rank.name, "Platinum I", "was Gold")
        XCTAssertEqual(try medal(3, 5_400).rank.name, "Diamond I", "was Diamond")
        XCTAssertEqual(try medal(4, 9_000, wins: 5).rank.name, "Ace II", "was Platinum")
        XCTAssertEqual(try medal(5, 13_000, wins: 20, level: 25).rank.name, "Legend", "was Ace")
    }

    func testAMedalKeepsItsRankAndStaysReadableForOldVersions() throws {
        let medal = SeasonMedal(month: "2027-01", tier: .legend, points: 13_500, wins: 11, bestLevel: 26, daysPlayed: 20)
        let data = try JSONEncoder().encode(medal)
        XCTAssertEqual(try JSONDecoder().decode(SeasonMedal.self, from: data), medal)
        let old = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(old["tier"] as? Int, 5, "the old versions know 0 to 5")
    }

    func testAnOldSeasonKeepsItsPointsAndNeverPaysARewardTwice() throws {
        let json = #"{"month":"2027-01","points":2340,"wins":6,"bestLevel":12,"played":true,"daysPlayed":9,"tierPaid":2,"stepsClaimed":[1,2,3,4,5],"day":"2027-01-09","singleToday":40,"matchToday":60,"firstRunPaid":true,"firstMatchPaid":true,"missionsPaid":false,"winsToday":{}}"#
        var s = try JSONDecoder().decode(Season.self, from: Data(json.utf8))
        XCTAssertEqual(s.rank.name, "Platinum I")
        XCTAssertNil(s.tierPaid, "the old number isn't read as a new rank")
        XCTAssertEqual(s.claimed, [1, 2, 3], "five old steps reached 600 points: up to Gold I")
        XCTAssertEqual(s.rewardsReached, 6)
        s.stepsClaimed = []
        XCTAssertEqual(s.claimed, [])
        s.rewardsClaimed = [1]
        XCTAssertEqual(try JSONDecoder().decode(Season.self, from: JSONEncoder().encode(s)), s)
    }

    // MARK: New month

    func testNewMonthStartsTwoRanksDown() {
        var s = Season(month: "2026-12")
        _ = s.addRun(level: 25, seconds: 300, at: date("2026-12-05"))
        s.points = 10_500
        s.wins = 6
        let next = Season.current(from: s, at: date("2027-01-01"))
        XCTAssertEqual(next.ended?.tier, .master)
        XCTAssertEqual(next.ended?.month, "2026-12")
        XCTAssertEqual(next.season.month, "2027-01")
        XCTAssertEqual(next.season.rank.name, "Diamond I")
        XCTAssertEqual(next.season.points, 5_000)
        XCTAssertEqual(next.season.wins, 0)
    }

    func testEveryRankReallyStartsTwoDownWithNoWinsYet() {
        for tier in SeasonTier.allCases {
            var s = Season(month: "2026-12")
            s.played = true
            s.points = tier.points
            s.wins = 50
            s.bestLevel = 50
            let start = Season.current(from: s, at: date("2027-01-01")).season
            XCTAssertEqual(start.tier.rawValue, max(0, tier.rawValue - 2), tier.name)
        }
    }

    func testGoldDropsToSilverAndNeverBelow() {
        var s = Season(month: "2026-12")
        _ = s.addRun(level: 5, seconds: 60, at: date("2026-12-05"))
        s.points = 1_200
        XCTAssertEqual(Season.current(from: s, at: date("2027-01-02")).season.points, 0)
    }

    func testMissedMonthStartsAtSilver() {
        var s = Season(month: "2026-10")
        _ = s.addRun(level: 5, seconds: 60, at: date("2026-10-05"))
        s.points = 10_500
        s.wins = 6
        let next = Season.current(from: s, at: date("2027-01-03"))
        XCTAssertEqual(next.ended?.tier, .master, "the old medal is still kept")
        XCTAssertEqual(next.season.points, 0)
    }

    func testSameMonthAndClockMovedBackKeepTheSeason() {
        var s = Season(month: "2027-01")
        s.points = 700
        XCTAssertEqual(Season.current(from: s, at: date("2027-01-28")).season, s)
        let back = Season.current(from: s, at: date("2026-12-28"))
        XCTAssertEqual(back.season, s)
        XCTAssertNil(back.ended)
    }

    func testUnplayedSeasonGivesNoMedal() {
        let s = Season(month: "2026-12")
        XCTAssertNil(Season.current(from: s, at: date("2027-01-01")).ended)
    }

    func testMonthHelpers() {
        XCTAssertEqual(Season.month(of: date("2027-01-31")), "2027-01")
        XCTAssertEqual(Season.monthBefore("2027-01"), "2026-12")
        XCTAssertEqual(Season.monthBefore("2027-03"), "2027-02")
        XCTAssertEqual(Season.daysLeft(at: date("2027-01-20")), 12)
    }

    // MARK: Hurdles

    func testHurdlesArriveByLevel() {
        let plan = HurdlePlan.arcade
        XCTAssertEqual(plan.kinds(at: 3), [])
        XCTAssertEqual(plan.kinds(at: 4), [.moving])
        XCTAssertEqual(plan.kinds(at: 12), [.moving, .crumbling, .conveyor, .ice])
        XCTAssertEqual(plan.kinds(at: 25).count, 9)
        XCTAssertFalse(plan.kinds(at: 31).contains(.saw))
        XCTAssertTrue(plan.kinds(at: 32).contains(.saw))
        XCTAssertEqual(plan.share(at: 3), 0)
        XCTAssertEqual(plan.share(at: 4), 0.10, accuracy: 0.001)
        XCTAssertEqual(plan.share(at: 10), 0.30, accuracy: 0.001)
        XCTAssertEqual(plan.share(at: 40), 0.30, accuracy: 0.001)
    }

    func testBarPickIsPlainBelowTheShareAndRepeatable() {
        let plan = HurdlePlan.arcade
        XCTAssertEqual(plan.kind(at: 2, roll: 0, pick: 0), .plain)
        XCTAssertEqual(plan.kind(at: 4, roll: 0.5, pick: 0), .plain)
        XCTAssertEqual(plan.kind(at: 4, roll: 0.05, pick: 0.9), .moving)
        XCTAssertEqual(plan.kind(at: 30, roll: 0.05, pick: 0.999), plan.kind(at: 30, roll: 0.05, pick: 0.999))
    }

    func testNoHurdlesPlan() {
        XCTAssertEqual(HurdlePlan.none.kind(at: 50, roll: 0, pick: 0), .plain)
        XCTAssertEqual(HurdlePlan.none.easedSteps(at: 12), 0)
    }

    func testSpeedEasesWhenATypeStarts() {
        XCTAssertEqual(HurdlePlan.arcade.easedSteps(at: 12), 1)
        XCTAssertEqual(HurdlePlan.arcade.easedSteps(at: 13), 1)
        XCTAssertEqual(HurdlePlan.arcade.easedSteps(at: 14), 0)
    }

    // MARK: Bars in matches

    private func player(_ title: CareerTitle, _ tier: SeasonTier) -> MatchBars.Player {
        MatchBars.Player(career: title.rawValue, season: tier.rawValue)
    }

    func testMatchLevelIsTheAverageRoundedDown() {
        XCTAssertEqual(MatchBars.level([player(.striker, .platinum), player(.veteran, .gold)]), 2)
        XCTAssertEqual(MatchBars.level([player(.novice, .silver), player(.novice, .silver)]), 0)
        XCTAssertEqual(MatchBars.level([player(.legend, .master), player(.master, .master)]), 5)
        XCTAssertEqual(MatchBars.level([player(.legend, .legend), player(.legend, .legend)]), 5, "Legend counts as the fifth level too")
        XCTAssertEqual(MatchBars.level([player(.elite, .silver)]), 2, "Career counts double: (2 × 4 + 0) ÷ 3")
        XCTAssertEqual(MatchBars.level([player(.rookie, .master), player(.rookie, .master), player(.rookie, .master), player(.elite, .master)]), 2, "34 thirds over 4 players is 2.8")
    }

    func testMatchLevelIsAtMostOneAboveTheLowestPlayer() {
        XCTAssertEqual(MatchBars.level([player(.novice, .silver), player(.master, .platinum)]), 1)
        XCTAssertEqual(MatchBars.level([player(.rookie, .silver), player(.legend, .master)]), 1)
    }

    func testAMatchWithAnOlderVersionIsPlain() {
        XCTAssertEqual(MatchBars.level([player(.master, .master), nil]), 0)
        XCTAssertEqual(MatchBars.level([]), 0)
    }

    func testMatchLevelsAddBarsInTheCareersOrder() {
        XCTAssertEqual(HurdlePlan.match(level: 0, mode: .survive).allowed, [])
        XCTAssertEqual(HurdlePlan.match(level: 1, mode: .survive).allowed, [.moving])
        XCTAssertEqual(HurdlePlan.match(level: 3, mode: .bars100).allowed, [.moving, .crumbling, .conveyor, .ice])
        XCTAssertEqual(HurdlePlan.match(level: 5, mode: .tagTeam).allowed.count, 8)
        XCTAssertEqual(HurdlePlan.match(level: 9, mode: .tagTeam).allowed.count, 8)
    }

    func testMatchBarsArriveByDistance() {
        let plan = HurdlePlan.match(level: 5, mode: .survive)
        XCTAssertEqual(plan.kinds(at: 1), [], "Nothing before bar 20")
        XCTAssertEqual(plan.kinds(at: 2), [.moving])
        XCTAssertEqual(Set(plan.kinds(at: 3)), [.moving, .crumbling, .conveyor])
        XCTAssertEqual(plan.kinds(at: 5).count, 8)
        XCTAssertEqual(plan.share(at: 1), 0)
        XCTAssertEqual(plan.share(at: 2), 0.10, accuracy: 0.001)
        XCTAssertEqual(plan.share(at: 5), 0.25, accuracy: 0.001)
        XCTAssertEqual(plan.share(at: 40), 0.25, accuracy: 0.001)
        XCTAssertEqual(HurdlePlan.match(level: 1, mode: .survive).share(at: 40), 0.10, accuracy: 0.001)
    }

    func testModesLeaveOutUnfairBars() {
        XCTAssertFalse(HurdlePlan.match(level: 5, mode: .lowGround).allowed.contains(.bouncy))
        XCTAssertEqual(HurdlePlan.match(level: 5, mode: .suddenDeath).allowed, [.moving, .crumbling, .conveyor, .ice, .bouncy])
    }

    func testTheLobbyNamesTheBars() {
        XCTAssertNil(MatchBars.summary(level: 0, mode: .survive))
        XCTAssertEqual(MatchBars.summary(level: 2, mode: .survive), "Moving, Crumbling")
    }

    // MARK: Abilities

    func testLevelPricesAndCaps() {
        XCTAssertEqual((1...10).map { Ability.pointPrice(level: $0) }, [1, 1, 2, 2, 3, 3, 4, 4, 5, 5])
        XCTAssertEqual((1...10).reduce(0) { $0 + Ability.pointPrice(level: $1) }, 30)
        XCTAssertEqual(Ability.gemPrice(level: 9) + Ability.gemPrice(level: 10), 190)
        XCTAssertEqual(CareerTitle.allCases.map { Ability.cap(title: $0) }, [2, 3, 5, 6, 8, 9, 10])
        XCTAssertEqual(SkillPoints.steps(CareerRank(title: .novice, step: 1)), 1)
        XCTAssertEqual(SkillPoints.steps(CareerRank(title: .legend, step: 3)), 21)
    }

    func testPointsFillTheLevelsGemsDidNotBuy() {
        let legend = CareerRank(title: .legend, step: 3)
        var book = SkillBook()
        book.bonusPoints = 100
        for _ in 1...8 { XCTAssertTrue(book.upgrade(.brake, rank: legend)) }
        XCTAssertEqual(book.spent, 20)
        XCTAssertEqual(book.gemPrice(of: .brake, title: .legend), 90)
        book.addGemLevel(.brake)
        XCTAssertEqual(book.gemPrice(of: .brake, title: .legend), 100)
        book.addGemLevel(.brake)
        XCTAssertEqual(book.level(of: .brake), 10)
        XCTAssertNil(book.gemPrice(of: .brake, title: .legend))
        XCTAssertNil(book.pointPrice(of: .brake, title: .legend), "nothing above 10")
        XCTAssertEqual(book.spent, 20, "the gems saved levels 9 and 10")
        XCTAssertEqual(
            book.steps(of: .brake, title: .legend),
            Array(repeating: SkillBook.Step.points, count: 8) + [.gems, .gems]
        )
        book.reset()
        XCTAssertEqual(book.spent, 0)
        XCTAssertEqual(book.level(of: .brake), 0)
        XCTAssertEqual(book.steps(of: .brake, title: .legend).suffix(2), [.waitingGems, .waitingGems])
    }

    func testAnAbilityStartsWithSkillPoints() {
        var book = SkillBook()
        XCTAssertNil(book.gemPrice(of: .grip, title: .legend), "gems can't unlock")
        XCTAssertEqual(book.pointPrice(of: .grip, title: .novice), 1)
        XCTAssertTrue(book.upgrade(.grip, rank: CareerRank(title: .novice, step: 1)))
        XCTAssertEqual(book.gemPrice(of: .grip, title: .novice), 20)
        book.addGemLevel(.grip)
        XCTAssertNil(book.gemPrice(of: .grip, title: .novice), "the title's cap")
        XCTAssertEqual(book.gemPrice(of: .grip, title: .rookie), 30)
    }

    func testDailyTasteIsTwoLevelsOnceADay() {
        var book = SkillBook()
        book.pointLevels = Dictionary(uniqueKeysWithValues: Ability.allCases.map { ($0.rawValue, 3) })
        let first = book.runLevels(day: "2027-01-10")
        let taste = try! XCTUnwrap(first.taste)
        XCTAssertEqual(first.levels[taste], 5)
        XCTAssertEqual(first.levels.values.filter { $0 == 3 }.count, 4)
        book.tasteDay = "2027-01-10"
        let second = book.runLevels(day: "2027-01-10")
        XCTAssertNil(second.taste)
        XCTAssertEqual(Set(second.levels.values), [3])
        XCTAssertNotEqual(book.taste(day: "2027-01-11"), taste, "another ability the next day")
        book.pointLevels = Dictionary(uniqueKeysWithValues: Ability.allCases.map { ($0.rawValue, 10) })
        XCTAssertNil(book.taste(day: "2027-01-12"), "nothing left to taste")
    }

    func testASaveFromBeforeLevelsKeepsItsAbilities() throws {
        // What the first build of abilities saved: landings only.
        let old = #"{"landings":{"bouncy":150},"met":[],"weight":"standard","tasteDay":""}"#
        var book = try JSONDecoder().decode(SkillBook.self, from: Data(old.utf8))
        let striker = CareerRank(title: .striker, step: 1)
        let before = book.earned(rank: striker)
        book.adoptLevels(title: .striker)
        XCTAssertEqual(book.level(of: .brake), 5, "owned by title")
        XCTAssertEqual(book.level(of: .lightFeet), 5)
        XCTAssertEqual(book.level(of: .softLanding), 5, "owned by 150 landings")
        XCTAssertEqual(book.level(of: .grip), 0)
        XCTAssertEqual(book.balance(rank: striker), before, "the levels were a gift")
        book.adoptLevels(title: .legend)
        XCTAssertEqual(book.level(of: .grip), 0, "once only")
    }

    func testTwoPhonesKeepTheHigherLevels() {
        var a = SkillBook()
        a.pointLevels = [Ability.brake.rawValue: 4]
        a.gemSlots = [Ability.brake.rawValue: [3]]
        var b = SkillBook()
        b.pointLevels = [Ability.brake.rawValue: 2, Ability.grip.rawValue: 1]
        b.gemSlots = [Ability.brake.rawValue: [3, 5]]
        b.bonusPoints = 7
        let merged = a.merged(with: b)
        XCTAssertEqual(merged.pointLevels(of: .brake), 4)
        XCTAssertEqual(merged.gemSlots(of: .brake), [3, 5])
        XCTAssertEqual(merged.level(of: .brake), 6)
        XCTAssertEqual(merged.level(of: .grip), 1)
        XCTAssertEqual(merged.bonusPoints, 7)
    }

    func testBallWeightsUnlockByTitle() {
        let book = SkillBook()
        XCTAssertTrue(book.owns(.standard, title: .novice))
        XCTAssertFalse(book.owns(.light, title: .rookie))
        XCTAssertTrue(book.owns(.light, title: .striker))
        XCTAssertTrue(book.owns(.heavy, title: .veteran))
    }

    func testStandardHandlingIsTheGameAsItWas() {
        let plain = Handling.standard
        XCTAssertEqual(plain.speedFactor, 1)
        XCTAssertEqual(plain.movingRideFactor, 1)
        XCTAssertEqual(plain.crumbleTime(at: 0), 0.5)
        XCTAssertEqual(plain.crumbleTime(at: 1), 0.25)
        XCTAssertEqual(plain.conveyorPush, 85)
        XCTAssertEqual(plain.iceFriction, 0.6)
        XCTAssertEqual(plain.iceAnswer, 520)
        XCTAssertEqual(plain.bounceSpeed, 470)
        XCTAssertEqual(plain.burstCost, 1)
        XCTAssertTrue(plain.bounces(steering: false))
    }

    func testEachAbilityChangesItsOwnBar() {
        let plain = Handling.standard
        XCTAssertLessThan(Handling(abilities: [.brake]).movingRideFactor, 1)
        XCTAssertGreaterThan(Handling(abilities: [.lightFeet]).crumbleTime(at: 1), plain.crumbleTime(at: 1))
        XCTAssertGreaterThan(Handling(abilities: [.lightFeet]).hotTime(at: 1), plain.hotTime(at: 1))
        let grip = Handling(abilities: [.grip])
        XCTAssertLessThan(grip.conveyorPush, plain.conveyorPush)
        XCTAssertGreaterThan(grip.iceFriction, plain.iceFriction)
        let soft = Handling(abilities: [.softLanding])
        XCTAssertFalse(soft.bounces(steering: false))
        XCTAssertTrue(soft.bounces(steering: true))
    }

    func testEveryLevelIsAStepBetter() {
        func at(_ ability: Ability, _ level: Int) -> Handling { Handling(levels: [ability: level]) }
        for level in 1...10 {
            XCTAssertLessThan(at(.brake, level).movingRideFactor, at(.brake, level - 1).movingRideFactor)
            XCTAssertGreaterThan(at(.lightFeet, level).crumbleTime(at: 1), at(.lightFeet, level - 1).crumbleTime(at: 1))
            XCTAssertGreaterThan(at(.lightFeet, level).hotTime(at: 1), at(.lightFeet, level - 1).hotTime(at: 1))
            XCTAssertLessThan(at(.grip, level).effectTime(at: 1), at(.grip, level - 1).effectTime(at: 1))
            XCTAssertLessThan(at(.grip, level).conveyorPush, at(.grip, level - 1).conveyorPush)
            XCTAssertGreaterThan(at(.grip, level).iceFriction, at(.grip, level - 1).iceFriction)
            XCTAssertLessThan(at(.softLanding, level).bounceSpeed, at(.softLanding, level - 1).bounceSpeed)
            XCTAssertLessThan(at(.fastBurst, level).burstCost, at(.fastBurst, level - 1).burstCost)
        }
        // The top level of each, as the plan says.
        XCTAssertEqual(at(.brake, 10).movingRideFactor, 0.4, accuracy: 0.001)
        XCTAssertEqual(at(.lightFeet, 10).crumbleTime(at: 1), 0.5, accuracy: 0.001)
        XCTAssertEqual(at(.lightFeet, 10).hotTime(at: 1), 2.7, accuracy: 0.001)
        XCTAssertEqual(at(.grip, 10).effectTime(at: 1), 3, accuracy: 0.001)
        XCTAssertEqual(at(.grip, 10).conveyorPush, 85 * 0.4, accuracy: 0.001)
        XCTAssertEqual(at(.fastBurst, 10).burstCost, 0.7, accuracy: 0.001)
        XCTAssertTrue(at(.softLanding, 9).bounces(steering: false), "no bounce only at the top")
        XCTAssertFalse(at(.softLanding, 10).bounces(steering: false))
        XCTAssertEqual(Ability.brake.effect(at: 5), "Moving bars 30% slower")
        XCTAssertEqual(Ability.fastBurst.effect(at: 10), "Burst costs 30% less")
    }

    func testBallWeightsEachHaveAWeakness() {
        let plain = Handling.standard
        let light = Handling(weight: .light)
        let heavy = Handling(weight: .heavy)
        XCTAssertGreaterThan(light.speedFactor, 1)
        XCTAssertGreaterThan(light.conveyorPush, plain.conveyorPush, "the Light ball is pushed more")
        XCTAssertLessThan(light.iceFriction, plain.iceFriction)
        XCTAssertLessThan(heavy.speedFactor, 1)
        XCTAssertLessThan(heavy.conveyorPush, plain.conveyorPush)
        XCTAssertLessThan(heavy.bounceSpeed, plain.bounceSpeed)
    }

    func testEveryHurdleHasAHelper() {
        for bar in BarKind.hurdles where ![.blinking, .narrow, .saw].contains(bar) {
            XCTAssertNotNil(Ability.helping(bar), "\(bar)")
        }
        XCTAssertNil(Ability.helping(.blinking), "timing only")
        XCTAssertNil(Ability.helping(.narrow), "aim only")
        XCTAssertNil(Ability.helping(.saw), "aim only")
        XCTAssertEqual(Ability.helping(.sticky), .grip)
        XCTAssertEqual(Ability.helping(.conveyor), .grip)
    }

}
