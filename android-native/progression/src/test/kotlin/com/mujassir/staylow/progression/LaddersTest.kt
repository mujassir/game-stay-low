package com.mujassir.staylow.progression

import com.mujassir.staylow.engine.Ability
import com.mujassir.staylow.engine.BallWeight
import com.mujassir.staylow.engine.BarKind
import com.mujassir.staylow.engine.CareerTitle
import com.mujassir.staylow.engine.Handling
import com.mujassir.staylow.engine.HurdlePlan
import com.mujassir.staylow.engine.SkillBook
import java.time.LocalDate
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import com.mujassir.staylow.engine.LevelStep
import com.mujassir.staylow.engine.SkillPoints
import org.junit.Assert.assertNotEquals
import org.junit.Test

/** Ported from StayLowTests/LaddersTests.swift and ProgressStoreTests.swift: the numbers must match the iPhone app. */
class LaddersTest {
    private val jan1: LocalDate = LocalDate.parse("2027-01-01")

    private fun win(rival: String = "AAA-111") =
        LadderMatch("survive", "survive", seconds = 90, won = true, online = true, versus = true, opponents = listOf(rival))

    @Test
    fun pointsAloneNeverGiveATitle() {
        assertEquals(CareerTitle.NOVICE, CareerLadder.title(CareerFacts(points = 500_000)))
    }

    @Test
    fun rookieNeedsOneColumnAndStrikerTwo() {
        val arcade = CareerFacts(points = 12_000, arcadeBestLevel = 10, arcadeBestSeconds = 130)
        assertEquals(CareerTitle.ROOKIE, CareerLadder.title(arcade))
        assertEquals(CareerTitle.STRIKER, CareerLadder.title(arcade.copy(matches = 20, wins = 5)))
    }

    @Test
    fun veteranNeedsAllThreeColumns() {
        val facts = CareerFacts(
            points = 30_000, arcadeBestLevel = 20, arcadeBestSeconds = 130, arcadeBestLevelNoResume = 10,
            matches = 60, wins = 15, groupsWon = setOf("survive", "sprint", "team"),
        )
        assertEquals(CareerTitle.STRIKER, CareerLadder.title(facts))
        assertEquals(CareerTitle.VETERAN, CareerLadder.title(facts.copy(mapLevelsPassed = 70, mapStars = 170)))
    }

    @Test
    fun legendNeedsEverything() {
        val facts = CareerFacts(
            points = 230_000, mapLevelsPassed = 116, mapStars = 348, arcadeBestLevel = 50, arcadeBestSeconds = 400,
            arcadeBestLevelNoResume = 30, matches = 500, wins = 200, bestWinStreak = 5,
            groupsWon = setOf("survive", "sprint", "team"), modesWon = (1..9).map { "m$it" }.toSet(),
        )
        assertEquals(CareerTitle.LEGEND, CareerLadder.title(facts))
        assertEquals(CareerTitle.MASTER, CareerLadder.title(facts.copy(modesWon = setOf("a"))))
    }

    @Test
    fun stepsAndProgress() {
        val facts = CareerFacts(points = 12_520, arcadeBestLevel = 12, arcadeBestSeconds = 140, matches = 24, wins = 7)
        assertEquals("Striker I", CareerLadder.rank(facts).name)
        val (target, fraction) = CareerLadder.progress(facts)
        assertEquals(14_000, target)
        assertEquals(0.63, fraction, 0.001)
    }

    @Test
    fun careerPoints() {
        assertEquals(0, CareerPoints.arcadeRun(level = 9, seconds = 4))
        assertEquals(90, CareerPoints.arcadeRun(level = 9, seconds = 60))
        assertEquals(300, CareerPoints.arcadeRun(level = 80, seconds = 600))
        assertEquals(60 * 20 + 12 * 100 + 200 * 20, CareerPoints.starting(mapStars = 60, bestLevel = 12, gamesPlayed = 200))
    }

    @Test
    fun aRunPaysTheSeasonWithADailyLimit() {
        var season = Season.starting("2027-01")
        val first = season.withRun(level = 3, seconds = 60, today = jan1)
        assertEquals(6 + 20, first.second)
        season = first.first
        repeat(3) { season = season.withRun(level = 30, seconds = 200, today = jan1).first }
        // 6 + 40 + 40 + 40 = 126 raw: the last run is cut at 120, the rest counts for a quarter.
        assertEquals(26 + 40 + 40 + 34 + 1, season.points)
        assertEquals(10, season.withRun(level = 30, seconds = 200, today = jan1).second)
        assertEquals(60, season.withRun(level = 30, seconds = 200, today = jan1.plusDays(1)).second)
    }

    @Test
    fun winsCountOnlineAndThreeADayPerOpponent() {
        var season = Season.starting("2027-01")
        repeat(5) { season = season.withMatch(win(), jan1).season }
        assertEquals(3, season.wins)
        assertFalse(season.withMatch(win().copy(online = false), jan1).winCounted)
        assertTrue(season.withMatch(win("BBB-222"), jan1).winCounted)
        assertTrue(season.withMatch(win(), jan1.plusDays(1)).winCounted)
        assertEquals(0, season.withMatch(win().copy(seconds = 10), jan1).points)
    }

    @Test
    fun tiersNeedWinsAndALevel() {
        assertEquals(SeasonTier.DIAMOND, Season("2027-01", points = 20_000, wins = 2, bestLevel = 30).tier)
        assertEquals(SeasonTier.PLATINUM, Season("2027-01", points = 20_000, wins = 25, bestLevel = 10).tier)
        assertEquals(SeasonTier.ACE, Season("2027-01", points = 20_000, wins = 25, bestLevel = 25).tier)
    }

    @Test
    fun rewardSteps() {
        assertEquals(0, Season("2027-01").stepsReached)
        assertEquals(5, Season("2027-01", points = 600).stepsReached)
        assertEquals(10, Season("2027-01", points = 2_340).stepsReached)
        assertEquals(30, Season("2027-01", points = 99_000, wins = 30, bestLevel = 30).stepsReached)
        assertEquals(200 to 0, Season.stepReward(1))
        assertEquals(0 to 1, Season.stepReward(5))
        assertEquals(300 to 0, Season.stepReward(6))
        assertEquals(0 to 6, Season.stepReward(30))
    }

    @Test
    fun aNewMonthStartsTwoTiersDownWithAMedal() {
        val old = Season("2027-01", points = 5_400, wins = 9, bestLevel = 14, played = true)
        val (season, medal) = Season.current(old, LocalDate.parse("2027-02-01"))
        assertEquals("2027-02", season.month)
        assertEquals(SeasonTier.SILVER, season.tier)
        assertEquals(SeasonTier.DIAMOND, medal?.tier)
        // A month away: Bronze. A clock moved back: nothing changes. Nothing played: no medal.
        assertEquals(SeasonTier.BRONZE, Season.current(old, LocalDate.parse("2027-04-10")).first.tier)
        assertEquals(old to null, Season.current(old, LocalDate.parse("2026-12-30")))
        assertNull(Season.current(old.copy(played = false), LocalDate.parse("2027-02-01")).second)
        assertEquals(12, Season.daysLeft(LocalDate.parse("2027-01-20")))
        assertEquals("2026-12", Season.monthBefore("2027-01"))
    }

    @Test
    fun missions() {
        val season = Season.starting("2027-01").withDailyMissions(jan1).withDailyMissions(jan1)
        assertEquals(20, season.points)
        assertEquals(35, season.withWeeklyMission().points)
    }

    @Test
    fun hurdlesArriveByLevel() {
        val plan = HurdlePlan.arcade
        assertTrue(plan.kinds(3).isEmpty())
        assertEquals(listOf(BarKind.MOVING), plan.kinds(4))
        assertEquals(BarKind.hurdles - BarKind.SAW, plan.kinds(31))
        assertEquals(BarKind.hurdles, plan.kinds(32))
        assertEquals(0.10, plan.share(4), 1e-9)
        assertEquals(0.30, plan.share(40), 1e-9)
        assertEquals(BarKind.PLAIN, plan.kind(4, roll = 0.5, pick = 0.0))
        assertEquals(BarKind.MOVING, plan.kind(4, roll = 0.05, pick = 0.0))
        assertEquals(1, plan.easedSteps(4))
        assertEquals(0, plan.easedSteps(6))
        assertEquals(setOf(BarKind.MOVING, BarKind.CRUMBLING), HurdlePlan.match(2, com.mujassir.staylow.engine.MatchMode.SURVIVE).allowed)
    }

    @Test
    fun levelPricesAndCaps() {
        assertEquals(listOf(1, 1, 2, 2, 3, 3, 4, 4, 5, 5), (1..10).map { Ability.pointPrice(it) })
        assertEquals(30, (1..10).sumOf { Ability.pointPrice(it) })
        assertEquals(190, Ability.gemPrice(9) + Ability.gemPrice(10))
        assertEquals(listOf(2, 3, 5, 6, 8, 9, 10), CareerTitle.entries.map { Ability.cap(it) })
        assertEquals(1, SkillPoints.steps(CareerTitle.NOVICE, 1))
        assertEquals(21, SkillPoints.steps(CareerTitle.LEGEND, 3))
        assertFalse(SkillBook().owns(BallWeight.LIGHT, CareerTitle.ROOKIE))
        assertTrue(SkillBook().owns(BallWeight.LIGHT, CareerTitle.STRIKER))
    }

    @Test
    fun pointsFillTheLevelsGemsDidNotBuy() {
        var book = SkillBook(bonusPoints = 100)
        repeat(8) { book = book.upgraded(Ability.BRAKE, CareerTitle.LEGEND, 21)!! }
        assertEquals(20, book.spent)
        assertEquals(90, book.gemPrice(Ability.BRAKE, CareerTitle.LEGEND))
        book = book.withGemLevel(Ability.BRAKE)
        assertEquals(100, book.gemPrice(Ability.BRAKE, CareerTitle.LEGEND))
        book = book.withGemLevel(Ability.BRAKE)
        assertEquals(10, book.level(Ability.BRAKE))
        assertNull(book.gemPrice(Ability.BRAKE, CareerTitle.LEGEND))
        assertNull(book.pointPrice(Ability.BRAKE, CareerTitle.LEGEND))
        assertEquals(20, book.spent)
        assertEquals(List(8) { LevelStep.POINTS } + listOf(LevelStep.GEMS, LevelStep.GEMS), book.steps(Ability.BRAKE, CareerTitle.LEGEND))
        val reset = book.reset()
        assertEquals(0, reset.spent)
        assertEquals(0, reset.level(Ability.BRAKE))
        assertEquals(listOf(LevelStep.WAITING_GEMS, LevelStep.WAITING_GEMS), reset.steps(Ability.BRAKE, CareerTitle.LEGEND).takeLast(2))
    }

    @Test
    fun anAbilityStartsWithSkillPoints() {
        var book = SkillBook()
        assertNull(book.gemPrice(Ability.GRIP, CareerTitle.LEGEND))
        assertEquals(1, book.pointPrice(Ability.GRIP, CareerTitle.NOVICE))
        assertNull(book.upgraded(Ability.GRIP, CareerTitle.NOVICE, careerSteps = 0))
        book = book.upgraded(Ability.GRIP, CareerTitle.NOVICE, 1)!!
        assertEquals(20, book.gemPrice(Ability.GRIP, CareerTitle.NOVICE))
        book = book.withGemLevel(Ability.GRIP)
        assertNull(book.gemPrice(Ability.GRIP, CareerTitle.NOVICE))
        assertEquals(30, book.gemPrice(Ability.GRIP, CareerTitle.ROOKIE))
    }

    @Test
    fun theDailyTasteIsTwoLevelsOnceADay() {
        val book = SkillBook(pointLevels = Ability.entries.associateWith { 3 })
        val (levels, taste) = book.runLevels("2027-01-10")
        assertEquals(5, levels[taste!!])
        assertEquals(4, levels.values.count { it == 3 })
        val (second, none) = book.copy(tasteDay = "2027-01-10").runLevels("2027-01-10")
        assertNull(none)
        assertEquals(setOf(3), second.values.toSet())
        assertNotEquals(taste, book.taste("2027-01-11"))
        assertNull(SkillBook(pointLevels = Ability.entries.associateWith { 10 }).taste("2027-01-12"))
    }

    @Test
    fun aSaveFromBeforeLevelsKeepsItsAbilities() {
        val old = SkillBook(landings = mapOf(BarKind.BOUNCY to 150))
        val steps = SkillPoints.steps(CareerTitle.STRIKER, 1)
        val book = old.adopted(CareerTitle.STRIKER)
        assertEquals(5, book.level(Ability.BRAKE))
        assertEquals(5, book.level(Ability.LIGHT_FEET))
        assertEquals(5, book.level(Ability.SOFT_LANDING))
        assertEquals(0, book.level(Ability.GRIP))
        assertEquals(old.earned(steps), book.balance(steps))
        assertEquals(0, book.adopted(CareerTitle.LEGEND).level(Ability.GRIP))
    }

    @Test
    fun twoPhonesKeepTheHigherLevels() {
        val a = SkillBook(pointLevels = mapOf(Ability.BRAKE to 4), gemSlots = mapOf(Ability.BRAKE to listOf(3)))
        val b = SkillBook(pointLevels = mapOf(Ability.BRAKE to 2, Ability.GRIP to 1), gemSlots = mapOf(Ability.BRAKE to listOf(3, 5)), bonusPoints = 7)
        val merged = a.merged(b)
        assertEquals(merged, b.merged(a))
        assertEquals(listOf(3, 5), merged.gemSlots(Ability.BRAKE))
        assertEquals(6, merged.level(Ability.BRAKE))
        assertEquals(1, merged.level(Ability.GRIP))
        assertEquals(7, merged.bonusPoints)
    }

    @Test
    fun handlingStartsAsTheGameWas() {
        val plain = Handling()
        assertEquals(85.0, plain.conveyorPush, 1e-9)
        assertEquals(0.6, plain.crumbleTime, 1e-9)
        assertEquals(470.0, plain.bounceSpeed, 1e-9)
        assertEquals(1.0, plain.burstCost, 1e-9)
        assertTrue(Handling(BallWeight.LIGHT).conveyorPush > plain.conveyorPush)
        assertTrue(Handling(BallWeight.HEAVY).speedFactor < 1.0)
        assertEquals(Ability.GRIP, Ability.helping(BarKind.ICE))
        assertNull(Ability.helping(BarKind.NARROW))
    }

    @Test
    fun everyLevelIsAStepBetter() {
        fun at(ability: Ability, level: Int) = Handling(levels = mapOf(ability to level))
        for (level in 1..10) {
            assertTrue(at(Ability.BRAKE, level).movingRideFactor < at(Ability.BRAKE, level - 1).movingRideFactor)
            assertTrue(at(Ability.LIGHT_FEET, level).crumbleTime > at(Ability.LIGHT_FEET, level - 1).crumbleTime)
            assertTrue(at(Ability.LIGHT_FEET, level).hotTime > at(Ability.LIGHT_FEET, level - 1).hotTime)
            assertTrue(at(Ability.GRIP, level).conveyorPush < at(Ability.GRIP, level - 1).conveyorPush)
            assertTrue(at(Ability.SOFT_LANDING, level).bounceSpeed < at(Ability.SOFT_LANDING, level - 1).bounceSpeed)
            assertTrue(at(Ability.FAST_BURST, level).burstCost < at(Ability.FAST_BURST, level - 1).burstCost)
        }
        assertEquals(0.4, at(Ability.BRAKE, 10).movingRideFactor, 1e-9)
        assertEquals(1.1, at(Ability.LIGHT_FEET, 10).crumbleTime, 1e-9)
        assertEquals(3.5, at(Ability.LIGHT_FEET, 10).hotTime, 1e-9)
        assertEquals(85 * 0.4, at(Ability.GRIP, 10).conveyorPush, 1e-9)
        assertEquals(0.7, at(Ability.FAST_BURST, 10).burstCost, 1e-9)
        assertTrue(at(Ability.SOFT_LANDING, 9).bounces(steering = false))
        assertFalse(at(Ability.SOFT_LANDING, 10).bounces(steering = false))
        assertTrue(at(Ability.SOFT_LANDING, 10).bounces(steering = true))
        assertEquals("Moving bars 30% slower", Ability.BRAKE.effect(5))
        assertEquals("Burst costs 30% less", Ability.FAST_BURST.effect(10))
    }
}
