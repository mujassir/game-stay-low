import XCTest
@testable import Stay_Low

/// Career and season end to end, through the store the game uses (#15, #78).
@MainActor
final class ProgressStoreTests: XCTestCase {
    private var clock = Date()
    private var defaults: UserDefaults!
    private var suite = ""
    /// The gem bank the store spends from.
    private var gems = 0
    /// What it told the notification list.
    private var notices: [Notice] = []

    override func setUp() async throws {
        suite = "progress.tests." + UUID().uuidString
        defaults = UserDefaults(suiteName: suite)
        clock = date("2027-01-01 10:00")
        gems = 0
        notices = []
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
    }

    private func date(_ text: String) -> Date {
        let format = DateFormatter()
        format.dateFormat = "yyyy-MM-dd HH:mm"
        format.timeZone = TimeZone(identifier: "UTC")
        return format.date(from: text)!
    }

    private func store() -> ProgressStore {
        ProgressStore(defaults: defaults, now: { [unowned self] in self.clock }, usesCloud: false, note: { [unowned self] in self.notices.append($0) }) { [unowned self] price in
            guard self.gems >= price else { return false }
            self.gems -= price
            return true
        }
    }

    private func season(_ month: String, points: Int, wins: Int = 0, bestLevel: Int = 0) -> Season {
        var season = Season(month: month)
        season.points = points
        season.wins = wins
        season.bestLevel = bestLevel
        season.played = true
        return season
    }

    private func win(_ mode: MatchMode = .survive, against rival: String = "AAA-111") -> LadderMatch {
        LadderMatch(mode: mode.rawValue, group: "\(mode.group)", seconds: 90, won: true, online: true, versus: true, opponents: [rival])
    }

    // MARK: Practice

    func testTheCareerTitleOpensPracticeBars() {
        let store = store()
        XCTAssertTrue(BarKind.hurdles.allSatisfy { !store.practiceAccess(to: $0).isOpen }, "a Novice has plain bars")
        XCTAssertEqual(store.practiceSkills(picked: [.moving, .saw]), .none)
        store.debugSet {
            $0.facts = CareerFacts(
                points: 12_520, mapLevelsPassed: 34, mapStars: 82, arcadeBestLevel: 12, arcadeBestSeconds: 140,
                arcadeBestLevelNoResume: 9, matches: 24, wins: 7, bestWinStreak: 2, groupsWon: ["survive", "sprint"],
                modesWon: ["survive", "sprint60"]
            )
        }
        XCTAssertEqual(store.rank.title, .striker)
        XCTAssertEqual(BarKind.hurdles.filter { store.practiceAccess(to: $0).isOpen }, [.moving, .crumbling])
        XCTAssertEqual(store.practiceSkills(picked: [.moving, .saw]).plan.allowed, [.moving], "a locked bar is left out")
        XCTAssertEqual(store.practiceSkills(picked: []), .none)
        XCTAssertEqual(store.practiceSkills(bar: .saw).plan.allowed, [.saw], "Game Over and Abilities practice stay open")
    }

    func testGemsOpenThePracticeBarsOfTheNextTwoTitles() {
        let store = store()
        XCTAssertEqual(store.practiceAccess(to: .moving), .price(20), "Rookie, one title ahead")
        XCTAssertEqual(store.practiceAccess(to: .crumbling), .price(40), "Striker, two ahead")
        XCTAssertEqual(store.practiceAccess(to: .conveyor), .locked, "Veteran, three ahead")

        gems = 39
        XCTAssertFalse(store.buyPracticeBar(.crumbling), "too few gems")
        XCTAssertFalse(store.buyPracticeBar(.conveyor), "not for sale")
        XCTAssertEqual(gems, 39)
        gems = 50
        XCTAssertTrue(store.buyPracticeBar(.crumbling))
        XCTAssertFalse(store.buyPracticeBar(.crumbling), "never paid twice")
        XCTAssertEqual(gems, 10)
        XCTAssertEqual(store.practiceAccess(to: .crumbling), .gems)
        XCTAssertEqual(store.practiceSkills(picked: [.moving, .crumbling]).plan.allowed, [.crumbling])
        XCTAssertEqual(self.store().practiceAccess(to: .crumbling), .gems, "kept after a restart")

        var other = SkillBook()
        other.practiceBars = ["moving"]
        XCTAssertEqual(store.book.merged(with: other).practiceBars, ["moving", "crumbling"], "both phones' bars are kept")
    }

    func testPracticeChoicesKeepTheirBars() throws {
        PlaygroundOptions(bars: [.ice, .hot]).save(defaults)
        XCTAssertEqual(PlaygroundOptions.load(defaults).bars, [.ice, .hot])
        let old = try JSONDecoder().decode(PlaygroundOptions.self, from: Data(#"{"startLevel":5}"#.utf8))
        XCTAssertEqual(old, PlaygroundOptions(startLevel: 5))
        let newer = try JSONDecoder().decode(PlaygroundOptions.self, from: Data(#"{"manyRings":true,"bars":["ice","lava"]}"#.utf8))
        XCTAssertEqual(newer, PlaygroundOptions(manyRings: true, bars: [.ice]))
    }

    // MARK: Career

    func testANewPlayerStartsAtCareer1InSilver() {
        let store = store()
        XCTAssertEqual(store.rank, CareerRank(title: .novice, step: 1))
        XCTAssertEqual(store.season.rank.name, "Silver I")
        XCTAssertEqual(store.season.month, "2027-01")
        XCTAssertTrue(store.abilities.isEmpty)
        XCTAssertEqual(store.skillPoints, 3, "Novice I starts with one step's points")
        XCTAssertEqual(store.levelCap, 2)
        XCTAssertEqual(store.weight, .standard)
    }

    func testAFirstRunPaysBothLadders() {
        let store = store()
        let reward = store.recordArcadeRun(level: 3, seconds: 60, levelBeforeResume: 3)
        XCTAssertEqual(reward.careerPoints, 30 + 100, "10 a level, and a new best")
        XCTAssertEqual(reward.seasonPoints, 6 + 20, "2 a level, and the day's first run")
        XCTAssertEqual(store.facts.points, 130)
        XCTAssertEqual(store.season.points, 26)
        XCTAssertEqual(store.facts.arcadeBestLevel, 3)
        XCTAssertTrue(reward.newBestLevel)
        XCTAssertEqual(store.lastReward, reward)
    }

    func testAPreviewKeepsNothing() {
        let store = store()
        let preview = store.previewArcadeRun(level: 6, seconds: 80, levelBeforeResume: 6, deathBar: .moving)
        XCTAssertGreaterThan(preview.careerPoints, 0)
        XCTAssertEqual(preview.deathBar, .moving)
        XCTAssertEqual(store.facts.points, 0)
        XCTAssertEqual(store.season.points, 0)
        XCTAssertNil(store.lastReward)
        // And the real one afterwards gives what the preview showed.
        let real = store.recordArcadeRun(level: 6, seconds: 80, levelBeforeResume: 6, deathBar: .moving)
        XCTAssertEqual(real, preview)
    }

    func testProgressIsSavedAndReadBack() {
        store().recordArcadeRun(level: 8, seconds: 100, levelBeforeResume: 8, landings: [.moving: 12])
        let again = store()
        XCTAssertEqual(again.facts.arcadeBestLevel, 8)
        XCTAssertEqual(again.book.landings[BarKind.moving.rawValue], 12)
        XCTAssertGreaterThan(again.season.points, 0)
    }

    func testPointsAloneNeverGiveATitle() {
        let store = store()
        store.debugSet { $0.facts.points = 500_000 }
        XCTAssertEqual(store.rank.title, .novice)
        XCTAssertNil(store.pendingTitle)
    }

    func testRookieComesFromPointsAndOneColumn() {
        let store = store()
        store.debugSet { $0.facts.points = 2_400 }
        XCTAssertEqual(store.rank, CareerRank(title: .novice, step: 3))
        let reward = store.recordArcadeRun(level: 5, seconds: 70, levelBeforeResume: 5)
        XCTAssertEqual(reward.rankAfter.title, .rookie)
        XCTAssertTrue(reward.newTitle)
        XCTAssertEqual(reward.skillPoints, 3, "one career step")
        XCTAssertEqual(store.pendingTitle?.title, .rookie)
        XCTAssertEqual(notices.map(\.id), ["rank Career 4"])
        XCTAssertEqual(store.levelCap, 3)
        XCTAssertEqual(store.skillPoints, 12, "four steps so far")
    }

    /// The whole climb: each title needs the map, Arcade alone and multiplayer as the report says.
    func testTheWholeCareerClimb() {
        let store = store()
        func set(_ change: @escaping (inout CareerFacts) -> Void) { store.debugSet { change(&$0.facts) } }

        set { $0.points = 12_000; $0.arcadeBestLevel = 10; $0.arcadeBestSeconds = 130 }
        XCTAssertEqual(store.rank.title, .rookie, "Striker needs two columns")
        set { $0.matches = 20; $0.wins = 5 }
        XCTAssertEqual(store.rank.title, .striker)
        XCTAssertEqual(store.levelCap, 5)

        set { $0.points = 30_000; $0.arcadeBestLevel = 20; $0.arcadeBestLevelNoResume = 10; $0.matches = 60; $0.wins = 15; $0.groupsWon = ["survive", "sprint", "team"] }
        XCTAssertEqual(store.rank.title, .striker, "Veteran needs the map too")
        set { $0.mapLevelsPassed = 70; $0.mapStars = 170 }
        XCTAssertEqual(store.rank.title, .veteran)
        XCTAssertEqual(store.levelCap, 6)

        set {
            $0.points = 60_000; $0.mapLevelsPassed = 100; $0.mapStars = 250
            $0.arcadeBestLevel = 30; $0.arcadeBestLevelNoResume = 15
            $0.matches = 150; $0.wins = 40; $0.bestWinStreak = 3
        }
        XCTAssertEqual(store.rank.title, .elite)

        set {
            $0.points = 120_000; $0.mapLevelsPassed = 116; $0.mapStars = 310
            $0.arcadeBestLevel = 40; $0.arcadeBestLevelNoResume = 20
            $0.matches = 300; $0.wins = 100; $0.bestWinStreak = 5
        }
        XCTAssertEqual(store.rank.title, .master)

        set {
            $0.points = 230_000; $0.mapStars = 348
            $0.arcadeBestLevel = 50; $0.arcadeBestLevelNoResume = 30
            $0.matches = 500; $0.wins = 200
            $0.modesWon = Set(MatchMode.allCases.filter { $0 != .tagDuo }.map(\.rawValue))
        }
        XCTAssertEqual(store.rank.title, .legend)
        XCTAssertEqual(store.levelCap, 10)
    }

    func testMapStarsPayOnce() {
        let store = store()
        store.recordMap(stars: 3, levelsPassed: 1)
        XCTAssertEqual(store.facts.points, 60)
        store.recordMap(stars: 3, levelsPassed: 1)
        XCTAssertEqual(store.facts.points, 60)
        store.recordMap(stars: 5, levelsPassed: 2)
        XCTAssertEqual(store.facts.points, 100)
        XCTAssertEqual(store.facts.mapLevelsPassed, 2)
    }

    func testAPlayerFromBeforeRanksGetsStartingPointsOnce() {
        let store = store()
        store.seedIfNeeded(mapStars: 60, mapLevelsPassed: 25, bestLevel: 12, gamesPlayed: 200)
        let points = store.facts.points
        XCTAssertEqual(points, 60 * 20 + 12 * 100 + 200 * 20)
        XCTAssertEqual(store.facts.arcadeBestLevel, 12)
        XCTAssertEqual(store.rank.title, .rookie, "Points and bests, but matches are still to play")
        store.seedIfNeeded(mapStars: 60, mapLevelsPassed: 25, bestLevel: 12, gamesPlayed: 200)
        XCTAssertEqual(store.facts.points, points)
        // Their old stars aren't paid a second time.
        store.recordMap(stars: 60, levelsPassed: 25)
        XCTAssertEqual(store.facts.points, points)
    }

    // MARK: Matches

    func testAWinCountsOnlineAgainstAnOpponent() {
        let store = store()
        let reward = store.recordMatch(win())
        XCTAssertTrue(reward.winCounted)
        XCTAssertEqual(reward.careerPoints, 100)
        XCTAssertEqual(store.facts.matches, 1)
        XCTAssertEqual(store.facts.wins, 1)
        XCTAssertEqual(store.facts.groupsWon, ["survive"])
        XCTAssertEqual(store.season.wins, 1)

        var wifi = win()
        wifi.online = false
        let second = store.recordMatch(wifi)
        XCTAssertFalse(second.winCounted, "A Wi-Fi win can't be checked")
        XCTAssertEqual(store.facts.wins, 1)
        XCTAssertEqual(store.facts.matches, 2)
    }

    func testAShortMatchCountsForNothing() {
        let store = store()
        var short = win()
        short.seconds = 10
        let reward = store.recordMatch(short)
        XCTAssertEqual(reward.careerPoints, 0)
        XCTAssertEqual(reward.seasonPoints, 0)
        XCTAssertEqual(store.facts.matches, 0)
    }

    func testOnlyThreeWinsADayAgainstTheSamePlayer() {
        let store = store()
        for _ in 0..<5 { store.recordMatch(win(against: "AAA-111")) }
        XCTAssertEqual(store.facts.wins, 3)
        store.recordMatch(win(against: "BBB-222"))
        XCTAssertEqual(store.facts.wins, 4)
        clock = date("2027-01-02 10:00")
        store.recordMatch(win(against: "AAA-111"))
        XCTAssertEqual(store.facts.wins, 5)
    }

    func testWinStreakEndsWithALoss() {
        let store = store()
        store.recordMatch(win(against: "A"))
        store.recordMatch(win(against: "B"))
        XCTAssertEqual(store.facts.bestWinStreak, 2)
        var loss = win(against: "C")
        loss.won = false
        store.recordMatch(loss)
        store.recordMatch(win(against: "D"))
        XCTAssertEqual(store.facts.bestWinStreak, 2)
    }

    // MARK: Season

    func testASeasonFromSilverUp() {
        let store = store()
        // Twenty days of play: three matches won and three runs a day.
        for day in 1...20 {
            clock = date(String(format: "2027-01-%02d 18:00", day))
            for rival in ["A", "B", "C"] { store.recordMatch(win(against: rival + "\(day)")) }
            for _ in 0..<3 { store.recordArcadeRun(level: 12, seconds: 150, levelBeforeResume: 12) }
        }
        XCTAssertGreaterThanOrEqual(store.season.tier, .platinum)
        XCTAssertEqual(store.season.wins, 60)
        XCTAssertGreaterThan(store.season.rewardsReached, 6)
        XCTAssertEqual(store.daysLeft, 12, "20 to 31 January, today included")
    }

    func testLegendNeedsWinsAndALevel() {
        let store = store()
        store.debugSet { $0.season = self.season("2027-01", points: 20_000, wins: 2, bestLevel: 30) }
        XCTAssertEqual(store.season.tier, .ace, "Master needs 5 wins")
        store.debugSet { $0.season?.wins = 12; $0.season?.bestLevel = 10 }
        XCTAssertEqual(store.season.tier, .master, "Legend needs level 25")
        store.debugSet { $0.season?.bestLevel = 25 }
        XCTAssertEqual(store.season.tier, .legend)
    }

    func testOnlyAWholeNewRankIsCelebrated() {
        let store = store()
        store.debugSet { $0.season = self.season("2027-01", points: 190) }
        var reward = store.recordArcadeRun(level: 5, seconds: 60, levelBeforeResume: 5)
        XCTAssertEqual(reward.seasonAfter.name, "Silver II")
        XCTAssertTrue(reward.seasonUp)
        XCTAssertNil(store.pendingSeasonRank, "a step only shows on Game Over")
        store.debugSet { $0.season?.points = 595 }
        _ = store.previewArcadeRun(level: 5, seconds: 60, levelBeforeResume: 5, deathBar: nil)
        XCTAssertNil(store.pendingSeasonRank, "a preview celebrates nothing")
        reward = store.recordArcadeRun(level: 5, seconds: 60, levelBeforeResume: 5)
        XCTAssertEqual(store.pendingSeasonRank?.name, "Gold I")
        XCTAssertTrue(store.claimReward(3))
        XCTAssertFalse(store.claimReward(3), "once only")
        XCTAssertFalse(store.claimReward(4), "not reached")
    }

    func testTheMonthEndsWithAMedalAndASoftReset() {
        let store = store()
        store.debugSet { $0.season = self.season("2027-01", points: 5_400, wins: 9, bestLevel: 14) }
        XCTAssertEqual(store.season.tier, .diamond)
        let careerBefore = store.facts.points

        clock = date("2027-02-01 00:05")
        store.refresh()
        XCTAssertEqual(store.season.month, "2027-02")
        XCTAssertEqual(store.season.tier, .gold, "Two ranks down from Diamond")
        XCTAssertEqual(store.season.wins, 0)
        XCTAssertEqual(store.medals.map(\.month), ["2027-01"])
        XCTAssertEqual(store.medals.first?.tier, .diamond)
        XCTAssertEqual(store.pendingRecap?.tier, .diamond)
        XCTAssertEqual(notices.filter { $0.kind == .seasonEnded }.map(\.name), ["Diamond I"])
        XCTAssertEqual(store.facts.points, careerBefore + CareerPoints.seasonEnd(.diamond))

        // Opening the app again gives nothing twice.
        store.refresh()
        XCTAssertEqual(store.medals.count, 1)
        XCTAssertEqual(store.facts.points, careerBefore + CareerPoints.seasonEnd(.diamond))
    }

    func testAMonthAwayStartsInSilverAndTheCareerStays() {
        let store = store()
        store.debugSet {
            $0.facts.points = 9_000
            $0.season = self.season("2027-01", points: 5_400, wins: 9, bestLevel: 14)
        }
        let rank = store.rank
        clock = date("2027-04-10 09:00")
        store.refresh()
        XCTAssertEqual(store.season.tier, .silver)
        XCTAssertGreaterThanOrEqual(store.rank, rank, "The career never goes down")
    }

    func testMissionsGiveSeasonPoints() {
        let store = store()
        store.recordDailyMissionsDone()
        store.recordDailyMissionsDone()
        XCTAssertEqual(store.season.points, 20, "Once a day")
        store.recordWeeklyMissionClaimed()
        XCTAssertEqual(store.season.points, 35)
    }

    func testRewardsAreClaimedOnce() {
        let store = store()
        store.debugSet { $0.season = self.season("2027-01", points: 700) }
        let reached = store.season.rewardsReached
        XCTAssertEqual(reached, 3, "Silver II, Silver III and Gold I")
        XCTAssertTrue(store.claimReward(1))
        XCTAssertFalse(store.claimReward(1))
        XCTAssertFalse(store.claimReward(reached + 1))
    }

    // MARK: Unlocking

    func testSkillPointsBuyTheLevelsThePlayerPicks() {
        let store = store()
        XCTAssertEqual(store.skillPoints, 3)
        XCTAssertTrue(store.upgrade(.grip))
        XCTAssertTrue(store.upgrade(.grip))
        XCTAssertEqual(store.book.level(of: .grip), 2)
        XCTAssertEqual(store.skillPoints, 1)
        XCTAssertFalse(store.upgrade(.grip), "level 2 is the top for a Novice")
        XCTAssertTrue(store.upgrade(.brake))
        XCTAssertEqual(store.skillPoints, 0)
        XCTAssertFalse(store.upgrade(.brake), "no points left")
        XCTAssertEqual(store.abilities, [.grip, .brake])
        XCTAssertEqual(store.beginArcadeRun().handling.level(.grip) >= 2, true)
    }

    func testLandingsAndMissionsAndSeasonTiersPaySkillPoints() {
        let store = store()
        store.recordArcadeRun(level: 9, seconds: 100, levelBeforeResume: 9, landings: [.conveyor: 99])
        let before = store.skillPointsEarned
        let reward = store.recordArcadeRun(level: 9, seconds: 100, levelBeforeResume: 9, landings: [.conveyor: 1])
        XCTAssertEqual(reward.skillPoints, 1, "100 landings on one special bar")
        XCTAssertEqual(store.skillPointsEarned, before + 1)

        store.recordDailyMissionsDone()
        XCTAssertEqual(store.skillPointsEarned, before + 2)
        store.recordDailyMissionsDone()
        XCTAssertEqual(store.skillPointsEarned, before + 2, "once a day")

        store.debugSet { $0.season?.points = 2_100 }
        XCTAssertEqual(store.season.tier, .platinum)
        XCTAssertEqual(store.skillPointsEarned, before + 2 + 4, "Gold and Platinum, 2 each")
        store.debugSet { $0.season?.points = 2_200 }
        XCTAssertEqual(store.skillPointsEarned, before + 6, "a rank pays once")
    }

    func testANewMonthDoesNotPayTheTierItOpensIn() {
        let store = store()
        store.debugSet { $0.season = self.season("2027-01", points: 5_400, wins: 9) }
        let before = store.book.bonusPoints
        clock = date("2027-02-01 09:00")
        store.refresh()
        XCTAssertEqual(store.season.tier, .gold, "two ranks down from Diamond")
        XCTAssertEqual(store.book.bonusPoints, before, "the opening rank pays nothing")
        store.debugSet { $0.season?.points = 2_000 }
        XCTAssertEqual(store.book.bonusPoints, before + 2, "Platinum, earned again this month")
    }

    func testGemsBuyAtMostTwoLevelsOfAnAbility() {
        let store = store()
        store.debugSet {
            $0.facts.points = 12_000; $0.facts.arcadeBestLevel = 10; $0.facts.arcadeBestSeconds = 130
            $0.facts.matches = 20; $0.facts.wins = 5
        }
        XCTAssertEqual(store.rank.title, .striker)
        gems = 1_000
        XCTAssertFalse(store.upgradeWithGems(.grip), "the first level takes Skill points")
        XCTAssertEqual(gems, 1_000)
        XCTAssertTrue(store.upgrade(.grip))
        XCTAssertTrue(store.upgrade(.grip))
        XCTAssertTrue(store.upgradeWithGems(.grip))
        XCTAssertEqual(gems, 1_000 - 30, "10 gems times the level reached")
        XCTAssertTrue(store.upgradeWithGems(.grip))
        XCTAssertEqual(gems, 1_000 - 30 - 40)
        XCTAssertEqual(store.book.level(of: .grip), 4)
        XCTAssertFalse(store.upgradeWithGems(.grip), "both gem levels used")
        let points = store.skillPoints
        XCTAssertTrue(store.upgrade(.grip))
        XCTAssertEqual(points - store.skillPoints, 3, "level 5 at level 5's price")
        XCTAssertFalse(store.upgrade(.grip), "level 5 is the top for a Striker")
    }

    func testGemsNeverPassTheTitleCapOrAnEmptyBank() {
        let store = store()
        XCTAssertTrue(store.upgrade(.brake))
        gems = 10
        XCTAssertFalse(store.upgradeWithGems(.brake), "level 2 costs 20")
        XCTAssertEqual(store.book.level(of: .brake), 1)
        gems = 500
        XCTAssertTrue(store.upgradeWithGems(.brake))
        XCTAssertFalse(store.upgradeWithGems(.brake), "a Novice stops at level 2")
        XCTAssertEqual(gems, 480)
    }

    func testResetReturnsThePointsAndKeepsGemLevels() {
        let store = store()
        store.debugSet { $0.facts.points = 12_000; $0.facts.arcadeBestLevel = 10; $0.facts.arcadeBestSeconds = 130; $0.facts.matches = 20; $0.facts.wins = 5 }
        gems = 1_000
        let start = store.skillPoints
        store.upgrade(.grip)
        store.upgrade(.grip)
        store.upgradeWithGems(.grip)
        store.upgrade(.brake)
        XCTAssertEqual(store.skillPoints, start - 3)
        XCTAssertTrue(store.resetSkills())
        XCTAssertEqual(gems, 970, "the first reset is free")
        XCTAssertEqual(store.skillPoints, start)
        XCTAssertEqual(store.book.level(of: .grip), 0, "gem levels wait for the levels under them")
        XCTAssertFalse(store.resetSkills(), "nothing to give back")
        store.upgrade(.grip)
        XCTAssertEqual(store.book.level(of: .grip), 1)
        store.upgrade(.grip)
        XCTAssertEqual(store.book.level(of: .grip), 3, "the gem level counts again")
        XCTAssertEqual(store.skillPoints, start - 2, "and costs the same as before")
        XCTAssertEqual(store.book.gemLevelsLeft(of: .grip), 1)
        XCTAssertTrue(store.resetSkills())
        XCTAssertEqual(gems, 970 - Ability.resetGems)
    }

    func testLevelsSurviveAReopen() {
        let first = store()
        gems = 100
        first.upgrade(.softLanding)
        first.upgradeWithGems(.softLanding)
        let second = store()
        XCTAssertEqual(second.book.level(of: .softLanding), 2)
        XCTAssertEqual(second.book.gemSlots(of: .softLanding), [2])
        XCTAssertEqual(second.skillPoints, 2)
    }

    func testTheDailyTasteIsOneRunADay() {
        let store = store()
        let taste = try! XCTUnwrap(store.tasteToday)
        let first = store.beginArcadeRun()
        XCTAssertEqual(first.taste, taste)
        XCTAssertEqual(first.handling.level(taste), Ability.tasteLevels, "two levels over the player's own")
        XCTAssertEqual(first.plan, .arcade)
        let second = store.beginArcadeRun()
        XCTAssertNil(second.taste)
        XCTAssertTrue(second.handling.abilities.isEmpty)
        clock = date("2027-01-02 08:00")
        XCTAssertNotNil(store.beginArcadeRun().taste)
    }

    func testBallWeightsUnlockWithTitles() {
        let store = store()
        store.setWeight(.light)
        XCTAssertEqual(store.weight, .standard, "Light comes with Striker")
        store.debugSet {
            $0.facts.points = 12_000; $0.facts.arcadeBestLevel = 10; $0.facts.arcadeBestSeconds = 130
            $0.facts.matches = 20; $0.facts.wins = 5
        }
        store.setWeight(.light)
        XCTAssertEqual(store.weight, .light)
        XCTAssertEqual(store.beginArcadeRun().handling.weight, .light)
        store.setWeight(.heavy)
        XCTAssertEqual(store.weight, .light, "Heavy comes with Veteran")
    }

    func testANewBarIsMetOnce() {
        let store = store()
        XCTAssertTrue(store.meet(.moving))
        XCTAssertFalse(store.meet(.moving))
        XCTAssertFalse(store.meet(.plain))
    }

    func testPracticeLendsAnAbilityOnOneBar() {
        let skills = store().practiceSkills(bar: .conveyor, lend: .grip)
        XCTAssertEqual(skills.plan.kinds(at: 1), [.conveyor])
        XCTAssertEqual(skills.handling.level(.grip), Ability.tryLevel)
    }

    func testTwoPhonesMergeWithoutLosingProgress() {
        var phone = LadderSnapshot()
        phone.facts.points = 4_000
        phone.facts.arcadeBestLevel = 9
        phone.season = season("2027-01", points: 700, wins: 3)
        phone.medals = [SeasonMedal(month: "2026-12", tier: .gold, points: 2_100, wins: 4, bestLevel: 9, daysPlayed: 12)]
        var pad = LadderSnapshot()
        pad.facts.points = 3_000
        pad.facts.wins = 7
        pad.season = season("2027-02", points: 40)
        pad.book.landings = [BarKind.moving.rawValue: 30]
        let merged = phone.merged(with: pad)
        XCTAssertEqual(merged, pad.merged(with: phone).with(weight: merged.book.weight))
        XCTAssertEqual(merged.facts.points, 4_000)
        XCTAssertEqual(merged.facts.wins, 7)
        XCTAssertEqual(merged.season?.month, "2027-02")
        XCTAssertEqual(merged.medals.count, 1)
        XCTAssertEqual(merged.book.landings[BarKind.moving.rawValue], 30)
    }
}

private extension LadderSnapshot {
    func with(weight: BallWeight) -> LadderSnapshot {
        var copy = self
        copy.book.weight = weight
        return copy
    }
}

/// Claim all on the Missions screen.
final class ClaimAllMissionsTests: XCTestCase {
    func testClaimAllTakesEveryFinishedMissionOnceAndNoOther() {
        let now = Date()
        var progress = ChallengeProgress(now: now)
        progress.daily.seconds = 60
        progress.overall.seconds = 60
        let ready = Set(Challenge.all.filter { progress.canClaim($0, now: now) }.map(\.id))
        XCTAssertTrue(ready.contains("d.play1m"))
        XCTAssertLessThan(ready.count, Challenge.all.count)

        XCTAssertEqual(Set(progress.claimAll(now: now).map(\.id)), ready)
        XCTAssertEqual(Set(Challenge.all.filter { progress.isClaimed($0) }.map(\.id)), ready)
        XCTAssertTrue(progress.claimAll(now: now).isEmpty)
    }
}
