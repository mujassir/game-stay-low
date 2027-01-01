package com.mujassir.staylow.progression

import com.mujassir.staylow.engine.Ability
import com.mujassir.staylow.engine.BallWeight
import com.mujassir.staylow.engine.BarKind
import com.mujassir.staylow.engine.CareerTitle
import com.mujassir.staylow.engine.FieldSize
import com.mujassir.staylow.engine.LevelFeats
import com.mujassir.staylow.engine.LevelMap
import com.mujassir.staylow.engine.RunState
import java.time.Clock
import java.time.Duration
import java.time.Instant
import java.time.ZoneId
import java.time.ZoneOffset
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

private class LadderClock(var now: Instant = Instant.parse("2027-01-10T10:00:00Z")) : Clock() {
    override fun getZone(): ZoneId = ZoneOffset.UTC
    override fun withZone(zone: ZoneId?): Clock = this
    override fun instant(): Instant = now
    fun advance(duration: Duration) { now += duration }
}

private class LadderStorage : Storage {
    val files = mutableMapOf<String, String>()
    override fun read(name: String) = files[name]
    override fun write(name: String, text: String) { files[name] = text }
    override fun readBytes(name: String): ByteArray? = null
    override fun writeBytes(name: String, bytes: ByteArray?) = error("no pictures here")
    override fun setAside(name: String) { files["$name.unreadable"] = files.remove(name)!! }
}

/** Career, season and skills as they are saved and fed by play. Ported from StayLowTests/ProgressStoreTests.swift. */
class LadderProgressTest {
    private val clock = LadderClock()
    private val storage = LadderStorage()
    private var profile = Profile(storage, clock)
    private val field = FieldSize(393.0, 852.0)

    private fun reopen() {
        profile = Profile(storage, clock)
    }

    private fun run(level: Int, seconds: Int = 60, beforeResume: Int = level, landings: Map<BarKind, Int> = emptyMap()) =
        profile.recordLadderRun(level, seconds, beforeResume, landings, deathBar = null)

    private fun match(
        won: Boolean = true,
        online: Boolean = true,
        mode: String = "survive",
        group: String = "survive",
        seconds: Int = 60,
        versus: Boolean = true,
        opponents: List<String> = listOf("AAA-111"),
    ) = profile.recordLadderMatch(LadderMatch(mode, group, seconds, won, online, versus, opponents))

    // MARK: - Runs

    @Test
    fun aNewPlayerStartsAtCareer1InSilver() {
        assertEquals(CareerRank(CareerTitle.NOVICE, 1), profile.rank)
        assertEquals("Silver I", profile.season.rank.name)
        assertEquals("2027-01", profile.season.month)
        assertEquals(22, profile.seasonDaysLeft)
        assertFalse(profile.ladders.seeded)
    }

    @Test
    fun anArcadeRunPaysBothLadders() {
        val reward = run(level = 6, seconds = 90, beforeResume = 4)
        // 60 for the levels and 100 for a new best; the season 12 and 20 for the day's first run.
        assertEquals(160, reward.careerPoints)
        assertEquals(32, reward.seasonPoints)
        assertTrue(reward.newBestLevel)
        assertEquals(160, profile.ladders.facts.points)
        assertEquals(6, profile.ladders.facts.arcadeBestLevel)
        assertEquals(90, profile.ladders.facts.arcadeBestSeconds)
        assertEquals(4, profile.ladders.facts.arcadeBestLevelNoResume)
        assertEquals(32, profile.season.points)
        assertEquals(reward, profile.lastReward)

        val second = run(level = 3)
        assertEquals(30, second.careerPoints)
        assertEquals(6, second.seasonPoints)
        assertFalse(second.newBestLevel)
    }

    @Test
    fun aRunUnderFiveSecondsPaysNothing() {
        val reward = run(level = 1, seconds = 3)
        assertEquals(0, reward.careerPoints)
        assertEquals(0, reward.seasonPoints)
        assertEquals(0, profile.ladders.facts.arcadeBestLevel)
        assertFalse(profile.season.played)
    }

    @Test
    fun aPreviewKeepsNothing() {
        val before = storage.files[Profile.PROGRESS_FILE]
        val preview = profile.previewLadderRun(8, 100, 8, emptyMap(), BarKind.CRUMBLING)
        assertEquals(180, preview.careerPoints)
        assertEquals(BarKind.CRUMBLING, preview.deathBar)
        assertEquals(before, storage.files[Profile.PROGRESS_FILE])
        assertEquals(0, profile.ladders.facts.points)
        assertNull(profile.lastReward)
        assertEquals(preview.copy(deathBar = null), run(level = 8, seconds = 100))
    }

    @Test
    fun progressSurvivesClosingTheApp() {
        run(level = 6, landings = mapOf(BarKind.MOVING to 12))
        match()
        profile.setWeight(BallWeight.STANDARD)
        reopen()
        assertEquals(6, profile.ladders.facts.arcadeBestLevel)
        assertEquals(1, profile.ladders.facts.wins)
        assertEquals(12, profile.ladders.book.landings[BarKind.MOVING])
        assertEquals(1, profile.device.winStreak)
    }

    // MARK: - Titles

    @Test
    fun reachingRookieQueuesThePopupAndUnlocksBrake() {
        // 400 for the first (a new best), then 300 each.
        repeat(7) { run(level = 30) }
        assertEquals(CareerTitle.NOVICE, profile.rank.title)
        val reward = run(level = 30)
        assertEquals(2_500, profile.ladders.facts.points)
        assertTrue(reward.newTitle)
        assertEquals(CareerTitle.ROOKIE, reward.rankAfter.title)
        assertEquals(3, reward.skillPoints)
        assertEquals(CareerRank(CareerTitle.ROOKIE, 1), profile.pendingTitle)
        assertEquals(listOf("rank Career 4"), profile.device.notices.list.map { it.id })
        assertEquals(3, profile.ladders.levelCap)
        profile.closeTitlePopup()
        assertNull(profile.pendingTitle)
    }

    @Test
    fun mapStarsPayOnceAndAreNotPaidAgainAsStartingPoints() {
        // Passing level 1 with every ring is three stars: 60 career points when it is passed.
        profile.recordPass(LevelMap.level(1), 1.0, 0, 0, usedResume = false, feats = LevelFeats())
        assertEquals(60, profile.ladders.facts.points)
        assertEquals(1, profile.ladders.facts.mapLevelsPassed)
        assertEquals(3, profile.ladders.facts.mapStars)
        // The same stars again pay nothing, and starting points don't pay them twice.
        profile.recordPass(LevelMap.level(1), 1.0, 0, 0, usedResume = false, feats = LevelFeats())
        assertEquals(60, profile.ladders.facts.points)
        reopen()
        assertTrue(profile.ladders.seeded)
        assertEquals(3, profile.ladders.starsPaid)
        assertEquals(60, profile.ladders.facts.points)
    }

    @Test
    fun aPlayerFromBeforeRanksGetsStartingPointsOnce() {
        // A save from before ranks: 12 stars on 5 levels, best level 12, 200 games.
        val old = LadderState().seededFrom(mapStars = 12, mapLevelsPassed = 5, bestLevel = 12, gamesPlayed = 200)
        assertEquals(12 * 20 + 12 * 100 + 200 * 20, old.facts.points)
        assertEquals(12, old.facts.arcadeBestLevel)
        assertEquals(5, old.facts.mapLevelsPassed)
        assertEquals(12, old.starsPaid)
        assertEquals(old, old.seededFrom(mapStars = 12, mapLevelsPassed = 5, bestLevel = 12, gamesPlayed = 200))
        // The stars were paid: only new ones pay from here.
        assertEquals(old.facts.points + 40, old.withMap(stars = 14, levelsPassed = 6).facts.points)
        // A new player has nothing to start with, and is asked again later.
        assertFalse(LadderState().seededFrom(0, 0, 0, 0).seeded)
    }

    // MARK: - Matches

    @Test
    fun matchesCountAndOnlyOnlineVersusWinsAreWins() {
        val win = match()
        assertEquals(100, win.careerPoints)
        // 30 + 30, and 40 for the day's first match.
        assertEquals(100, win.seasonPoints)
        assertTrue(win.winCounted)

        val wifi = match(online = false)
        assertEquals(40, wifi.careerPoints)
        assertFalse(wifi.winCounted)

        val together = match(mode = "tagDuo", group = "team", versus = false)
        assertFalse(together.winCounted)

        val short = match(seconds = 20)
        assertEquals(0, short.careerPoints)

        val facts = profile.ladders.facts
        assertEquals(3, facts.matches)
        assertEquals(1, facts.wins)
        assertEquals(setOf("survive"), facts.groupsWon)
        assertEquals(1, profile.season.wins)
    }

    @Test
    fun winStreaksEndWithALoss() {
        match(opponents = listOf("A"))
        match(opponents = listOf("B"))
        assertEquals(2, profile.ladders.facts.bestWinStreak)
        match(won = false, opponents = listOf("C"))
        assertEquals(0, profile.device.winStreak)
        match(opponents = listOf("D"))
        assertEquals(2, profile.ladders.facts.bestWinStreak)
        assertEquals(1, profile.device.winStreak)
    }

    @Test
    fun onlyThreeWinsADayAgainstTheSamePlayerCount() {
        repeat(3) { assertTrue(match().winCounted) }
        assertFalse(match().winCounted)
        assertEquals(3, profile.ladders.facts.wins)
        clock.advance(Duration.ofDays(1))
        assertTrue(match().winCounted)
    }

    // MARK: - The season

    @Test
    fun dailyLimitThenAQuarter() {
        // 40 a run: three runs reach the 120 limit, the fourth counts for a quarter.
        assertEquals(60, run(level = 20).seasonPoints)
        assertEquals(40, run(level = 20).seasonPoints)
        assertEquals(40, run(level = 20).seasonPoints)
        assertEquals(10, run(level = 20).seasonPoints)
        clock.advance(Duration.ofDays(1))
        assertEquals(60, run(level = 20).seasonPoints)
        assertEquals(2, profile.season.daysPlayed)
    }

    @Test
    fun aNewMonthKeepsTheMedalAndPaysTheCareer() {
        profile.debugSetLadders { copy(season = Season("2027-01", points = 5_400, wins = 9, bestLevel = 14, played = true, daysPlayed = 17)) }
        assertEquals(SeasonTier.DIAMOND, profile.season.tier)
        val points = profile.ladders.facts.points
        clock.advance(Duration.ofDays(25))
        profile.refreshLadders()
        assertEquals("2027-02", profile.season.month)
        // Two ranks down from Diamond.
        assertEquals(SeasonTier.GOLD, profile.season.tier)
        assertEquals(600, profile.season.points)
        assertEquals(SeasonTier.DIAMOND, profile.pendingRecap?.tier)
        assertEquals(listOf("Diamond I"), profile.device.notices.list.filter { it.kind == NoticeKind.SEASON_ENDED }.map { it.name })
        assertEquals(listOf("2027-01"), profile.ladders.medals.map { it.month })
        assertEquals(points + 800, profile.ladders.facts.points)
        // Coming back again in the same month changes nothing.
        profile.closeSeasonRecap()
        profile.refreshLadders()
        assertNull(profile.pendingRecap)
        assertEquals(points + 800, profile.ladders.facts.points)
    }

    @Test
    fun aMonthWithoutPlayStartsInSilverWithNoMedal() {
        clock.advance(Duration.ofDays(40))
        reopen()
        assertEquals("2027-02", profile.season.month)
        assertTrue(profile.ladders.medals.isEmpty())
        assertNull(profile.pendingRecap)
    }

    @Test
    fun rewardsPayOnce() {
        profile.debugSetLadders { copy(season = Season("2027-01", points = 700, played = true)) }
        // Silver II, Silver III and Gold I.
        assertEquals(listOf(1, 2, 3), profile.seasonRewardsToClaim)
        val rings = profile.progress.rings
        val gems = profile.progress.gems
        assertTrue(profile.claimSeasonReward(1))
        assertFalse(profile.claimSeasonReward(1))
        assertFalse(profile.claimSeasonReward(4))
        assertTrue(profile.claimSeasonReward(3))
        assertEquals(rings + 400, profile.progress.rings)
        assertEquals(gems + 1, profile.progress.gems)
        reopen()
        assertEquals(listOf(2), profile.seasonRewardsToClaim)
    }

    @Test
    fun onlyAWholeNewRankIsCelebrated() {
        profile.debugSetLadders { copy(season = Season("2027-01", points = 190, played = true)) }
        val step = run(level = 5)
        assertEquals("Silver II", step.seasonAfter.name)
        assertTrue(step.seasonUp)
        // A step only shows on Game Over.
        assertNull(profile.pendingSeasonRank)
        profile.debugSetLadders { copy(season = season!!.copy(points = 595)) }
        profile.previewLadderRun(5, 60, 5, emptyMap(), deathBar = null)
        assertNull(profile.pendingSeasonRank)
        run(level = 5)
        assertEquals("Gold I", profile.pendingSeasonRank?.name)
        profile.closeSeasonRankPopup()
        assertNull(profile.pendingSeasonRank)
        // A match does it too, and a win can go past a rank's first step.
        profile.debugSetLadders { copy(season = season!!.copy(points = 12_000, wins = 4)) }
        assertEquals("Ace III", profile.season.rank.name)
        match()
        assertEquals("Master III", profile.pendingSeasonRank?.name)
    }

    @Test
    fun missionsPayTheSeason() {
        val weekly = Mission.list(Period.WEEKLY).first { it.id == "w.rounds25" }
        profile.recordPlay(com.mujassir.staylow.engine.PlayDelta(seconds = 2_000.0, rings = 1_200, rounds = 25))
        assertTrue(profile.claim(weekly))
        assertEquals(15, profile.season.points)
        val daily = Profile.dailyForSeason
        assertEquals(3, daily.size)
        profile.recordPlay(com.mujassir.staylow.engine.PlayDelta(gameRings = 600))
        for (mission in daily.dropLast(1)) assertTrue(mission.id, profile.claim(mission))
        assertEquals(15, profile.season.points)
        assertTrue(profile.claim(daily.last()))
        assertEquals(35, profile.season.points)
    }

    // MARK: - Skills

    @Test
    fun theDailyTasteIsLentOnceADay() {
        val taste = profile.tasteToday!!
        val first = profile.beginArcadeRun()
        assertEquals(taste, first.taste)
        assertEquals(Ability.TASTE_LEVELS, first.handling.level(taste))
        assertNull(profile.tasteToday)
        val second = profile.beginArcadeRun()
        assertNull(second.taste)
        assertTrue(second.handling.abilities.isEmpty())
        clock.advance(Duration.ofDays(1))
        assertNotNull(profile.beginArcadeRun().taste)
    }

    private fun becomeStriker() {
        profile.debugSetLadders {
            copy(facts = CareerFacts(points = 12_000, mapLevelsPassed = 40, mapStars = 90, arcadeBestLevel = 10, arcadeBestSeconds = 120))
        }
        assertEquals(CareerTitle.STRIKER, profile.rank.title)
    }

    @Test
    fun skillPointsBuyTheLevelsThePlayerPicks() {
        assertEquals(3, profile.skillPoints)
        assertTrue(profile.upgradeAbility(Ability.GRIP))
        assertTrue(profile.upgradeAbility(Ability.GRIP))
        assertEquals(2, profile.ladders.book.level(Ability.GRIP))
        assertFalse(profile.upgradeAbility(Ability.GRIP))
        assertTrue(profile.upgradeAbility(Ability.BRAKE))
        assertEquals(0, profile.skillPoints)
        assertFalse(profile.upgradeAbility(Ability.BRAKE))
        assertEquals(setOf(Ability.GRIP, Ability.BRAKE), profile.abilities)
        reopen()
        assertEquals(2, profile.ladders.book.level(Ability.GRIP))
        assertEquals(0, profile.skillPoints)
    }

    @Test
    fun landingsAndSeasonTiersPaySkillPoints() {
        run(level = 9, landings = mapOf(BarKind.CONVEYOR to 99))
        val before = profile.ladders.skillPointsEarned
        val reward = run(level = 9, landings = mapOf(BarKind.CONVEYOR to 1))
        assertEquals(1, reward.skillPoints)
        assertEquals(before + 1, profile.ladders.skillPointsEarned)
        profile.debugSetLadders { copy(season = season!!.copy(points = 2_100)) }
        assertEquals(SeasonTier.PLATINUM, profile.season.tier)
        assertEquals(before + 1 + 4, profile.ladders.skillPointsEarned)
        profile.debugSetLadders { copy(season = season!!.copy(points = 2_200)) }
        assertEquals(before + 5, profile.ladders.skillPointsEarned)
    }

    @Test
    fun gemsBuyAtMostTwoLevelsOfAnAbility() {
        becomeStriker()
        profile.earn(gems = 1_000)
        val bank = profile.progress.gems
        assertFalse(profile.upgradeAbilityWithGems(Ability.GRIP))
        assertEquals(bank, profile.progress.gems)
        assertTrue(profile.upgradeAbility(Ability.GRIP))
        assertTrue(profile.upgradeAbility(Ability.GRIP))
        assertTrue(profile.upgradeAbilityWithGems(Ability.GRIP))
        assertEquals(bank - 30, profile.progress.gems)
        assertTrue(profile.upgradeAbilityWithGems(Ability.GRIP))
        assertEquals(bank - 70, profile.progress.gems)
        assertEquals(4, profile.ladders.book.level(Ability.GRIP))
        assertFalse(profile.upgradeAbilityWithGems(Ability.GRIP))
        val points = profile.skillPoints
        assertTrue(profile.upgradeAbility(Ability.GRIP))
        assertEquals(3, points - profile.skillPoints)
        assertFalse(profile.upgradeAbility(Ability.GRIP))
    }

    @Test
    fun gemsNeverPassTheTitleCapOrAnEmptyBank() {
        assertTrue(profile.upgradeAbility(Ability.BRAKE))
        val start = profile.progress.gems
        if (start < 20) {
            assertFalse(profile.upgradeAbilityWithGems(Ability.BRAKE))
            assertEquals(1, profile.ladders.book.level(Ability.BRAKE))
        }
        profile.earn(gems = 500)
        val bank = profile.progress.gems
        assertTrue(profile.upgradeAbilityWithGems(Ability.BRAKE))
        assertFalse(profile.upgradeAbilityWithGems(Ability.BRAKE))
        assertEquals(bank - 20, profile.progress.gems)
    }

    @Test
    fun resetReturnsThePointsAndKeepsGemLevels() {
        becomeStriker()
        profile.earn(gems = 1_000)
        val start = profile.skillPoints
        profile.upgradeAbility(Ability.GRIP)
        profile.upgradeAbility(Ability.GRIP)
        profile.upgradeAbilityWithGems(Ability.GRIP)
        profile.upgradeAbility(Ability.BRAKE)
        assertEquals(start - 3, profile.skillPoints)
        val bank = profile.progress.gems
        assertTrue(profile.resetAbilities())
        assertEquals(bank, profile.progress.gems)
        assertEquals(start, profile.skillPoints)
        assertEquals(0, profile.ladders.book.level(Ability.GRIP))
        assertFalse(profile.resetAbilities())
        profile.upgradeAbility(Ability.GRIP)
        profile.upgradeAbility(Ability.GRIP)
        assertEquals(3, profile.ladders.book.level(Ability.GRIP))
        assertEquals(start - 2, profile.skillPoints)
        assertEquals(1, profile.ladders.book.gemLevelsLeft(Ability.GRIP))
        assertTrue(profile.resetAbilities())
        assertEquals(bank - Ability.RESET_GEMS, profile.progress.gems)
    }

    @Test
    fun ballWeightsNeedTheirTitle() {
        profile.setWeight(BallWeight.LIGHT)
        assertEquals(BallWeight.STANDARD, profile.weight)
        profile.debugSetLadders {
            copy(facts = CareerFacts(points = 12_000, mapLevelsPassed = 40, mapStars = 90, arcadeBestLevel = 10, arcadeBestSeconds = 120))
        }
        assertEquals(CareerTitle.STRIKER, profile.rank.title)
        profile.setWeight(BallWeight.LIGHT)
        assertEquals(BallWeight.LIGHT, profile.weight)
        assertEquals(BallWeight.LIGHT, profile.beginArcadeRun().handling.weight)
        profile.setWeight(BallWeight.HEAVY)
        assertEquals(BallWeight.LIGHT, profile.weight)
    }

    @Test
    fun aBarIsMetOnce() {
        assertTrue(profile.meet(BarKind.MOVING))
        assertFalse(profile.meet(BarKind.MOVING))
        assertFalse(profile.meet(BarKind.PLAIN))
        reopen()
        assertFalse(profile.meet(BarKind.MOVING))
    }

    @Test
    fun practiceOnOneBarLendsTheAbility() {
        val skills = profile.practiceSkills(BarKind.CONVEYOR, Ability.GRIP)
        assertEquals(setOf(BarKind.CONVEYOR), skills.plan.allowed)
        assertEquals(Ability.TRY_LEVEL, skills.handling.level(Ability.GRIP))
        assertEquals(Ability.GRIP, skills.taste)
    }

    // MARK: - Two phones

    @Test
    fun mergingTwoPhonesGivesTheSameFromEitherSide() {
        val a = LadderState(
            facts = CareerFacts(points = 900, arcadeBestLevel = 7, wins = 2, groupsWon = setOf("survive")),
            season = Season("2027-01", points = 300, wins = 1, bestLevel = 7, played = true, daysPlayed = 3, rewardsClaimed = setOf(1)),
            medals = listOf(SeasonMedal("2026-12", SeasonTier.GOLD, 900, 1, 5, 4)),
            seeded = true, starsPaid = 10,
        )
        val b = LadderState(
            facts = CareerFacts(points = 700, arcadeBestLevel = 9, wins = 3, groupsWon = setOf("sprint")),
            season = Season("2027-01", points = 250, wins = 2, bestLevel = 9, played = true, daysPlayed = 5, rewardsClaimed = setOf(2)),
            medals = listOf(SeasonMedal("2026-12", SeasonTier.PLATINUM, 2_100, 2, 6, 9)),
            starsPaid = 14,
        )
        val merged = a.merged(b)
        assertEquals(merged, b.merged(a))
        assertEquals(900, merged.facts.points)
        assertEquals(9, merged.facts.arcadeBestLevel)
        assertEquals(setOf("survive", "sprint"), merged.facts.groupsWon)
        assertEquals(300, merged.season?.points)
        assertEquals(2, merged.season?.wins)
        assertEquals(setOf(1, 2), merged.season?.rewardsClaimed)
        assertEquals(listOf(SeasonTier.PLATINUM), merged.medals.map { it.tier })
        assertEquals(14, merged.starsPaid)
        // What an older version claimed on the other phone counts: five of its steps reach Gold I.
        val older = b.copy(season = b.season!!.copy(rewardsClaimed = null, stepsClaimed = setOf(1, 2, 3, 4, 5)))
        assertEquals(setOf(1, 2, 3), a.merged(older).season?.claimed)
        assertEquals(a.merged(older), older.merged(a))
        // A later month always wins.
        val later = b.copy(season = Season("2027-02", points = 10))
        assertEquals("2027-02", a.merged(later).season?.month)
        assertEquals(a.merged(later), later.merged(a))
    }

    @Test
    fun aSaveFromBeforeRanksStillOpens() {
        val text = storage.files.getValue(Profile.PROGRESS_FILE)
        val old = text.replace(Regex(",?\"ladders\":\\{.*?\\}(?=,\"|\\}$)"), "")
        storage.files[Profile.PROGRESS_FILE] = if ("\"ladders\"" in old) text else old
        reopen()
        assertEquals(CareerTitle.NOVICE, profile.rank.title)
        assertTrue(profile.merge(profile.encoded()))
    }

    // MARK: - Through the game

    @Test
    fun aRealRunFeedsTheLadders() {
        val session = GameSession(profile)
        session.startArcade(field, 5uL)
        assertNotNull(session.runTaste)
        assertTrue(session.engine.skills.plan.allowed.isNotEmpty())
        while (session.engine.state == RunState.PLAY) session.engine.step(1.0 / 60)
        assertEquals(RunState.DEAD, session.engine.state)
        // Game Over shows what the run would give; nothing is kept yet.
        val preview = session.ladderReward
        assertNotNull(preview)
        assertEquals(10, preview!!.careerPoints)
        assertEquals(22, preview.seasonPoints)
        assertEquals(0, profile.ladders.facts.points)
        session.quit()
        assertEquals(10, profile.ladders.facts.points)
        assertEquals(22, profile.season.points)
        assertEquals(1, profile.ladders.facts.arcadeBestLevel)
        // The next run has no free taste left today.
        session.startArcade(field, 6uL)
        assertNull(session.runTaste)
    }

    @Test
    fun aRunLeftUnfinishedIsCountedOnTheNextLaunch() {
        val session = GameSession(profile)
        session.startArcade(field, 5uL)
        val bot = com.mujassir.staylow.engine.Bot(session.engine)
        repeat(1_200) { bot.steer(); session.engine.step(1.0 / 60) }
        assertTrue(session.pause())
        assertEquals(0, profile.ladders.facts.points)
        reopen()
        assertTrue(profile.ladders.facts.points > 0)
        assertTrue(profile.season.played)
    }
}
