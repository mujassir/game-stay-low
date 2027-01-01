package com.mujassir.staylow.progression

import com.mujassir.staylow.engine.Board
import com.mujassir.staylow.engine.Bot
import com.mujassir.staylow.engine.FieldSize
import com.mujassir.staylow.engine.LevelFeats
import com.mujassir.staylow.engine.LevelMap
import com.mujassir.staylow.engine.NewPlayerHelp
import com.mujassir.staylow.engine.PlayDelta
import com.mujassir.staylow.engine.PracticeOptions
import com.mujassir.staylow.engine.RunResult
import com.mujassir.staylow.engine.RunState
import java.io.File
import java.time.Clock
import java.time.Duration
import java.time.Instant
import java.time.ZoneId
import java.time.ZoneOffset
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

private const val DT = 1.0 / 60

private class TestClock(var now: Instant = Instant.parse("2026-12-22T10:00:00Z")) : Clock() {
    override fun getZone(): ZoneId = ZoneOffset.UTC
    override fun withZone(zone: ZoneId?): Clock = this
    override fun instant(): Instant = now
    fun advance(duration: Duration) { now += duration }
}

private class MemoryStorage : Storage {
    val files = mutableMapOf<String, String>()
    override fun read(name: String) = files[name]
    override fun write(name: String, text: String) { files[name] = text }
    override fun readBytes(name: String): ByteArray? = null
    override fun writeBytes(name: String, bytes: ByteArray?) = error("no pictures here")
    override fun setAside(name: String) { files["$name.unreadable"] = files.remove(name)!! }
}

class SessionTest {
    private val clock = TestClock()
    private val storage = MemoryStorage()
    private var profile = Profile(storage, clock)
    private var session = GameSession(profile)
    private val field = FieldSize(393.0, 852.0)
    private val engine get() = session.engine
    private val saved get() = profile.progress

    /** As if the app was closed and opened again. */
    private fun reopen() {
        profile = Profile(storage, clock)
        session = GameSession(profile)
    }

    private fun play(seconds: Double) = repeat((seconds / DT).toInt()) { engine.step(DT) }

    /** Stands still until the bar reaches the top. */
    private fun die() {
        while (engine.state == RunState.COUNTDOWN) engine.step(DT)
        while (engine.state == RunState.PLAY) engine.step(DT)
        assertEquals(RunState.DEAD, engine.state)
    }

    private fun dropAlong(seconds: Double) {
        val bot = Bot(engine)
        repeat((seconds / DT).toInt()) {
            if (engine.state != RunState.PLAY) return
            bot.steer()
            engine.step(DT)
        }
    }

    // MARK: - Runs

    @Test
    fun aRunIsRecordedOnceWhenItIsLeft() {
        session.startArcade(field, 5uL)
        dropAlong(30.0)
        if (engine.state == RunState.PLAY) die()
        val result = engine.result
        assertTrue("the test run scored", result.score > 0)
        assertTrue(saved.topRuns.isEmpty())
        assertEquals("rings are banked at the death", engine.ringsEarned, saved.rings)
        session.quit()
        assertEquals(listOf(result.score), saved.topRuns.map { it.score })
        assertEquals(1, saved.gamesPlayed)
        assertEquals(result.score, profile.device.pendingScores[Board.HIGH_SCORE])
        assertEquals(1, profile.device.pendingScores[Board.GAMES_PLAYED])
        assertNull(profile.device.unfinishedRun)
        session.quit()
        assertEquals(1, saved.topRuns.size)
    }

    @Test
    fun aRunLeftBehindIsRecordedAtTheNextLaunch() {
        session.startArcade(field, 5uL)
        dropAlong(8.0)
        assertTrue(session.pause())
        val (score, rings) = engine.score to engine.ringsEarned
        assertTrue(score > 0)
        reopen()
        assertEquals(listOf(score), saved.topRuns.map { it.score })
        assertEquals(rings, saved.rings)
        reopen()
        assertEquals("only once", 1, saved.topRuns.size)
    }

    @Test
    fun quittingFromPauseCountsLikeAGameOver() {
        session.startArcade(field, 5uL)
        dropAlong(8.0)
        session.pause()
        session.quit()
        assertEquals(1, saved.topRuns.size)
        assertEquals(1, saved.missions.overall.rounds)
        assertTrue(saved.missions.overall.seconds > 5)
    }

    @Test
    fun practiceNeverBanksOrCounts() {
        val before = saved
        session.startPractice(PracticeOptions(startLevel = 5, manyRings = true, gemsOften = true), field)
        dropAlong(20.0)
        if (engine.state == RunState.PLAY) die()
        assertTrue(session.canResume)
        assertTrue(session.resume())
        play(4.0)
        session.pause()
        session.quit()
        assertEquals(before, saved)
        assertEquals(PracticeOptions(startLevel = 5, manyRings = true, gemsOften = true), profile.device.practice)
        assertTrue(profile.device.pendingScores.isEmpty())
    }

    @Test
    fun arcadeStartsWithThreeLivesAndIsRecordedAfterTheLast() {
        session.startArcade(field, 5uL)
        assertEquals(3, engine.lives)
        while (engine.livesLost < 2) engine.step(DT)
        assertFalse(session.canResume && engine.state == RunState.DEAD)
        assertNull("no Game Over yet", session.ladderReward)
        die()
        assertNotNull(session.ladderReward)
        assertTrue(session.startLevel(1, field))
        assertEquals("map levels use hearts", 0, engine.lives)
    }

    // MARK: - Resume

    @Test
    fun resumesDoubleWithinARunAndChangeTier() {
        profile.earn(rings = 10_000, gems = 100)
        session.startArcade(field, 1uL)
        val prices = mutableListOf<ResumePrice>()
        repeat(9) {
            die()
            assertFalse(session.freeResume && it > 0)
            prices += session.resumePrice
            assertTrue(session.resume())
        }
        assertEquals(listOf(250, 500, 1_000, 2_000, 4_000, 5, 5, 10, 20), prices.map { it.cost })
        assertEquals(10_000 - 7_750, saved.rings - engine.ringsEarned)
        assertEquals(60, saved.gems - engine.gemsFound)
        die()
        session.quit()
        session.startArcade(field, 1uL)
        assertEquals("a new run starts at the base price", 10, session.resumePrice.cost)
    }

    @Test
    fun aResumeNeedsTheMoney() {
        session.startArcade(field, 1uL)
        die()
        assertFalse(session.canResume)
        assertFalse(session.resume())
        assertEquals(RunState.DEAD, engine.state)
        assertEquals(0, saved.resumesEver)
    }

    @Test
    fun threeQuickDeathsBringAFreeResumeOnceADay() {
        fun deaths(): List<Boolean> = List(3) {
            session.startArcade(field, 1uL)
            die()
            session.freeResume
        }
        // Not gentle, so standing still dies within 20 s.
        profile.recordPlay(PlayDelta(rounds = 3))
        assertEquals(listOf(false, false, true), deaths())
        assertEquals(NewPlayerHelp.Tip.DROP, session.helpTip)
        assertTrue(session.resume())
        assertEquals("free resumes don't raise the price", 0, saved.resumesEver)
        assertEquals(listOf(false, false, false), deaths())
        clock.advance(Duration.ofDays(1))
        assertTrue(deaths().any { it })
    }

    // MARK: - Map levels

    private fun openZone2() {
        for (n in 1..20) {
            profile.recordPass(LevelMap.level(n), 1.0, 0, 0, usedResume = n > 5, feats = LevelFeats())
        }
        for (n in 6..20) {
            if (LevelMap.level(n).starGoal == null) profile.recordPass(LevelMap.level(n), 1.0, 0, 0, false, LevelFeats())
        }
        assertTrue(saved.map.isZoneOpen(2))
    }

    @Test
    fun aTryAtANewLevelCostsAHeartAndAPassGivesItBack() {
        openZone2()
        repeat(4) {
            assertTrue(session.startLevel(21, field))
            session.quit()
        }
        assertEquals(1, profile.hearts.count)
        assertTrue(session.startLevel(21, field))
        assertEquals(0, profile.hearts.count)
        session.onLevelCleared()
        assertEquals(1, profile.hearts.count)
        assertNotNull(session.levelResult)
        assertTrue("replays are free", session.startLevel(21, field))
        assertEquals(1, profile.hearts.count)
        assertTrue(session.startLevel(22, field))
        assertFalse("none left", session.startLevel(22, field))
        assertEquals(RunState.PLAY, engine.state)
        profile.earn(gems = 15)
        assertTrue(profile.refillHearts())
        assertEquals(5, profile.hearts.count)
        assertFalse("already full", profile.refillHearts())
    }

    @Test
    fun mapRunsBankRingsButHaveNoScore() {
        assertTrue(session.startLevel(1, field))
        dropAlong(15.0)
        if (engine.state == RunState.PLAY) session.pause()
        val rings = engine.ringsEarned
        session.quit()
        assertTrue(saved.topRuns.isEmpty())
        assertEquals(0, saved.gamesPlayed)
        assertEquals(0, saved.missions.overall.bestScore)
        assertEquals(1, saved.missions.overall.rounds)
        assertEquals(rings, saved.rings)
        assertNull(profile.device.unfinishedRun)
        assertEquals(PlayMode.MAP, profile.playMode)
    }

    @Test
    fun bossRewardsArePaidOnce() {
        val boss = LevelMap.level(25)
        val first = profile.recordPass(boss, 1.0, 40, 2, false, LevelFeats())
        assertEquals(3, first.stars)
        assertEquals(40 + 30, saved.rings)
        assertEquals(2 + 5, saved.gems)
        val again = profile.recordPass(boss, 1.0, 40, 2, false, LevelFeats())
        assertEquals(0, again.reward.bonusGems)
        assertEquals("the run's rings again, no new stars", 70 + 40, saved.rings)
        assertEquals(9, saved.gems)
    }

    // MARK: - Shop

    @Test
    fun autoBurstPaysWithPassesFirst() {
        profile.earn(gems = 200)
        assertTrue(profile.buy(AutoBurstPack.all[1]))
        assertTrue(profile.buy(AutoBurstPass.ONCE_PER_RUN))
        session.startArcade(field, 1uL)
        assertEquals("×4", session.autoBurstBadge)
        clock.advance(Duration.ofHours(2))
        assertEquals("a pass that ends mid-run lasts until the run ends", "This run's pass save", session.useAutoBurst())
        assertEquals("2 saves left", session.useAutoBurst())
        assertEquals("1 save left", session.useAutoBurst())
        assertEquals("No saves left", session.useAutoBurst())
        assertNull(session.useAutoBurst())
        assertNull(session.autoBurstBadge)
        profile.buy(AutoBurstPass.UNLIMITED)
        session.startArcade(field, 1uL)
        assertEquals("∞", session.autoBurstBadge)
        profile.setAutoBurst(false)
        assertNull(session.autoBurstBadge)
        assertNull(session.useAutoBurst())
        profile.setAutoBurst(true)
        session.startLevel(1, field)
        assertNull("never on the map", session.autoBurstBadge)
    }

    @Test
    fun timedItemsAddUpAndRunOut() {
        profile.earn(gems = 200)
        val day = LookKind.BAR.passes[0]
        assertTrue(profile.buy(Look.NEON, day))
        assertTrue(profile.buy(Look.NEON, day))
        assertEquals(2 * TimePass.DAY, saved.shop.remaining(Look.NEON, profile.nowMs))
        session.startArcade(field)
        assertEquals(Look.NEON, session.looks[LookKind.BAR])
        clock.advance(Duration.ofDays(3))
        assertEquals(Look.NEON, session.looks[LookKind.BAR])
        session.startArcade(field)
        assertEquals(Look.BAR_CLASSIC, session.looks[LookKind.BAR])
        assertTrue(saved.shop.everBought(Look.NEON))
        assertEquals(Look.NEON, saved.shop.picked(LookKind.BAR))
        profile.wear(Look.WOOD)
        assertEquals("only bought looks", Look.NEON, saved.shop.picked(LookKind.BAR))
        assertTrue(profile.buy(Doubler.RINGS, Doubler.RINGS.packs[0]))
        assertTrue(session.ringDoublerActive)
        clock.advance(Duration.ofHours(1))
        assertFalse(session.ringDoublerActive)
    }

    @Test
    fun headStartsNeedALevelAndRunOut() {
        profile.earn(gems = 100)
        assertFalse(profile.buy(HeadStart.LEVEL_5))
        assertFalse(profile.buyDoubleSpeed())
        profile.recordPlay(PlayDelta(level = 10))
        assertTrue(profile.buy(HeadStart.LEVEL_5))
        assertTrue(profile.buyDoubleSpeed())
        assertFalse("once", profile.buyDoubleSpeed())
        profile.setNextHeadStart(HeadStart.LEVEL_5)
        session.startLevel(1, field)
        assertEquals("not used on the map", 1, saved.shop.uses(HeadStart.LEVEL_5))
        session.startArcade(field)
        assertEquals(5, engine.level)
        assertNull(saved.shop.choices.nextHeadStart)
        session.startArcade(field)
        assertEquals(1, engine.level)
        assertEquals(90, saved.gems)
    }

    @Test
    fun nothingIsBoughtWithoutTheGems() {
        profile.earn(gems = 3)
        assertFalse(profile.buy(AutoBurstPack.all[0]))
        assertFalse(profile.buy(Look.NEON, LookKind.BAR.passes[0]))
        assertEquals(3, saved.gems)
        assertEquals(ShopState(), saved.shop)
        assertEquals(3, ShopState.cheapest)
    }

    // MARK: - Gifts, forge, missions

    @Test
    fun aNewPlayersFirstGiftIsTomorrows() {
        assertNull(profile.nextGift)
        clock.advance(Duration.ofDays(1))
        assertEquals(DailyClaim(2), profile.nextGift)
        assertEquals(250, profile.claimGift()!!.rings)
        assertNull(profile.claimGift())
        assertEquals(250, saved.rings)
        clock.advance(Duration.ofDays(3))
        val offer = profile.nextGift!!
        assertEquals(10, offer.keepGems)
        assertNull("can't afford to keep it", profile.claimGift(keepStreak = true))
        profile.earn(gems = 12)
        assertEquals(DailyClaim(3, 2), profile.claimGift(keepStreak = true))
        assertEquals(2, saved.gems)
        clock.advance(Duration.ofDays(2))
        assertEquals("starting over", DailyClaim(1), profile.claimGift(keepStreak = false))
        assertEquals(2, saved.gems)
    }

    @Test
    fun onlyTheFirstForgeOfADayIsHot() {
        profile.earn(rings = 5_000)
        assertNull(profile.forge(6))
        assertTrue(profile.forgeIsHot)
        assertEquals(15, profile.forge(2))
        assertFalse(profile.forgeIsHot)
        assertEquals(5, profile.forge(1))
        clock.advance(Duration.ofDays(-2))
        assertFalse("a clock moved back doesn't reheat it", profile.forgeIsHot)
        clock.advance(Duration.ofDays(3))
        assertTrue(profile.forgeIsHot)
        assertEquals(2_000, saved.rings)
        assertEquals(20, saved.gems)
    }

    @Test
    fun missionsPayOnce() {
        val mission = Mission.all.first()
        assertFalse(profile.claim(mission))
        profile.recordPlay(PlayDelta(seconds = 60.0))
        assertEquals(1, profile.claimableMissions())
        assertTrue(profile.claim(mission))
        assertFalse(profile.claim(mission))
        assertEquals(500, saved.rings)
    }

    @Test
    fun theWelcomeBonusIsPaidOnce() {
        profile.finishTutorial(claimsBonus = true)
        profile.finishTutorial(claimsBonus = true)
        assertEquals(500, saved.rings)
        assertEquals(10, saved.gems)
        assertTrue(saved.tutorialSeen)
    }

    @Test
    fun settingsOffersARatingFromTheThirdDayOfPlay() {
        for (day in 1..3) {
            repeat(2) { profile.recordPlay(PlayDelta(seconds = 1.0)) }
            assertEquals("day $day", day == 3, profile.showsRateRow)
            clock.advance(Duration.ofDays(2))
        }
    }

    @Test
    fun ratingsAreAskedAfterRealPlayOncePerVersion() {
        profile.noteHappyMoment()
        assertFalse(profile.shouldAskForReview("1.0"))
        repeat(3) {
            profile.recordPlay(PlayDelta(seconds = 1.0, rounds = 7))
            clock.advance(Duration.ofDays(1))
        }
        assertTrue(profile.shouldAskForReview("1.0"))
        profile.markReviewAsked("1.0")
        profile.recordPlay(PlayDelta(level = 5))
        profile.noteRunEnded()
        assertFalse(profile.shouldAskForReview("1.0"))
        assertFalse("the moment was dropped", profile.shouldAskForReview("1.1"))
        profile.noteRunEnded()
        assertFalse("level 5 counts once", profile.shouldAskForReview("1.1"))
        profile.recordPlay(PlayDelta(level = 11))
        profile.noteRunEnded()
        assertTrue(profile.shouldAskForReview("1.1"))
    }

    // MARK: - Saving

    @Test
    fun everythingSurvivesAReopen() {
        profile.earn(rings = 900, gems = 90)
        profile.buy(Look.CANDY, LookKind.BAR.passes[1])
        profile.changeSettings { copy(controls = ControlStyle.ONE_THUMB) }
        profile.recordPass(LevelMap.level(1), 0.9, 5, 0, false, LevelFeats())
        profile.spendHeart()
        val (progress, device) = saved to profile.device
        assertTrue(saved.settings.usesThumbStrip && saved.settings.buttonsOnRight)
        reopen()
        assertEquals(progress, saved)
        assertEquals(device, profile.device)
    }

    @Test
    fun aRestoreMakesANewInstallWithTheSameBalance() {
        profile.earn(rings = 900)
        val old = profile.device.installId
        storage.files.remove(Profile.DEVICE_FILE)
        reopen()
        assertNotEquals(old, profile.device.installId)
        assertEquals(900, saved.rings)
        profile.earn(rings = 1)
        assertEquals(setOf(old, profile.device.installId), saved.wallets.keys)
        assertEquals(901, saved.rings)
    }

    @Test
    fun anUnreadableSaveIsKeptAside() {
        storage.files[Profile.PROGRESS_FILE] = "{ broken"
        reopen()
        assertEquals(0, saved.rings)
        assertEquals("{ broken", storage.files["${Profile.PROGRESS_FILE}.unreadable"])
        assertFalse(profile.merge("nonsense"))
    }

    @Test
    fun twoPhonesMeetInTheCloud() {
        val other = Profile(MemoryStorage(), clock)
        profile.earn(rings = 100)
        other.earn(rings = 40, gems = 3)
        other.recordRun(RunResult(seconds = 40, score = 9_000, rings = 12), 3)
        assertTrue(profile.merge(other.encoded()))
        assertTrue(other.merge(profile.encoded()))
        assertEquals(saved, other.progress)
        assertEquals(140, saved.rings)
        assertEquals(9_000, saved.bestScore)
    }

    @Test
    fun scoresWaitUntilTheyAreSent() {
        profile.recordRun(RunResult(seconds = 40, score = 9_000, rings = 12), 3)
        val sent = profile.device.pendingScores
        profile.recordRun(RunResult(seconds = 30, score = 12_000, rings = 12), 3)
        profile.scoresSent(sent)
        assertEquals(mapOf(Board.HIGH_SCORE to 12_000, Board.GAMES_PLAYED to 2), profile.device.pendingScores)
        profile.raiseBests(mapOf(Board.GAMES_PLAYED to 50))
        profile.recordRun(RunResult(seconds = 30, score = 1), 1)
        assertEquals(51, saved.gamesPlayed)
    }

    @Test
    fun filesAreWrittenWhole() {
        val folder = File.createTempFile("staylow", "").apply { delete() }
        try {
            val files = FileStorage(folder)
            assertNull(files.read("a.json"))
            repeat(200) { files.write("a.json", "text $it") }
            assertEquals("text 199", files.read("a.json"))
            files.setAside("a.json")
            assertNull(files.read("a.json"))
            assertEquals(listOf("a.json.unreadable"), folder.list()!!.toList())

            val picture = ByteArray(3_000) { it.toByte() }
            files.writeBytes("b.jpg", picture)
            assertTrue(picture.contentEquals(files.readBytes("b.jpg")))
            files.writeBytes("b.jpg", null)
            files.writeBytes("never there.jpg", null)
            assertNull(files.readBytes("b.jpg"))
            assertEquals("taken away", listOf("a.json.unreadable"), folder.list()!!.toList())
        } finally {
            folder.deleteRecursively()
        }
    }
}
