package com.mujassir.staylow

import androidx.compose.ui.input.pointer.PointerId
import com.mujassir.staylow.engine.DoubleSpeedMode
import com.mujassir.staylow.engine.LevelMap
import com.mujassir.staylow.engine.MoveInput
import com.mujassir.staylow.engine.LessonPhase
import com.mujassir.staylow.engine.LessonStep
import com.mujassir.staylow.engine.RunState
import com.mujassir.staylow.engine.Tuning
import com.mujassir.staylow.progression.ControlStyle
import com.mujassir.staylow.progression.DailyClaim
import com.mujassir.staylow.progression.Economy
import com.mujassir.staylow.progression.Mission
import com.mujassir.staylow.ui.DemoPlayer
import com.mujassir.staylow.ui.PowerUp
import com.mujassir.staylow.ui.WhatsNew
import com.mujassir.staylow.ui.forgeNote
import com.mujassir.staylow.ui.giftMessage
import com.mujassir.staylow.ui.lockedReason
import com.mujassir.staylow.ui.missionProgress
import com.mujassir.staylow.ui.toBest
import com.mujassir.staylow.ui.zoneNote
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class LogicTest {
    private val first = PointerId(1)
    private val second = PointerId(2)

    private fun playing(controls: ControlStyle = ControlStyle.TWO_THUMBS): GameModel {
        val game = testGame { changeSettings { copy(controls = controls) } }
        game.startArcade()
        game.autoplay(5.0) { runState == RunState.PLAY }
        assertEquals(RunState.PLAY, game.runState)
        return game
    }

    // MARK: - Touch

    @Test
    fun newestThumbSteers() {
        val game = playing()
        val pad = game.steering
        pad.down(first, 50f); pad.hold(200f)
        assertEquals(MoveInput.LEFT, game.engine.moveInput)
        pad.down(second, 300f); pad.hold(200f)
        assertEquals(MoveInput.RIGHT, game.engine.moveInput)
        pad.up(second); pad.hold(200f)
        assertEquals(MoveInput.LEFT, game.engine.moveInput)
        pad.move(first, 210f); pad.hold(200f)
        assertEquals("Crossing the middle turns the ball", MoveInput.RIGHT, game.engine.moveInput)
        pad.up(first); pad.hold(200f)
        assertEquals(MoveInput.NONE, game.engine.moveInput)
    }

    @Test
    fun oneThumbMovesTheBallByTheThumbsWay() {
        val game = playing(ControlStyle.ONE_THUMB)
        val start = game.engine.ballX
        game.steering.down(first, 100f)
        game.steering.move(first, 130f)
        game.steering.up(first)
        repeat(60) { if (game.runState == RunState.PLAY) game.advance(1.0 / 60) }
        assertEquals("The flick finishes after the thumb lifts", start + 30 * Tuning.SLIDE_GAIN, game.engine.ballX, 2.0)
    }

    @Test
    fun draggingTwiceSuggestsSlidingOnce() {
        val game = playing()
        fun drag() {
            game.steering.down(first, 100f); game.steering.move(first, 150f); game.steering.up(first)
        }
        drag()
        assertFalse(game.suggestsSliding)
        drag()
        assertTrue(game.suggestsSliding)
        assertEquals(RunState.PAUSED, game.runState)
        game.unpause()
        game.autoplay(5.0) { runState == RunState.PLAY }
        drag(); drag()
        assertFalse("Only once ever", game.suggestsSliding)
    }

    // MARK: - Getting around

    @Test
    fun firstLaunchTeachesThenPlays() {
        val game = GameModel(androidx.test.core.app.ApplicationProvider.getApplicationContext(), MemoryStorage(), TestClock(), sounds = null)
        assertEquals(true, game.tutorial)
        assertFalse(game.showsGift)
        game.beginFirstLesson()
        assertEquals(LessonOrigin.LEVEL, game.lessonOrigin)
        assertEquals(LessonStep.DROP, game.hud.lesson?.step)
        game.leaveLesson(done = false)
        assertNull(game.tutorial)
        assertNull(game.hud.lesson)
        assertEquals(Economy.WELCOME_RINGS, game.progress.rings)
        assertEquals(1, game.hud.level)
        assertTrue(game.runState != RunState.TITLE)
        game.leaveRun(Screen.HOME)
        game.replayTutorial()
        game.closeTutorial()
        assertEquals("Paid once", Economy.WELCOME_RINGS, game.progress.rings)
    }

    /** Home's Arcade button before the lesson was seen: the lesson first, then Arcade. */
    @Test
    fun arcadeTeachesFirst() {
        val game = GameModel(androidx.test.core.app.ApplicationProvider.getApplicationContext(), MemoryStorage(), TestClock(), sounds = null)
        game.startArcade()
        assertEquals(LessonOrigin.ARCADE, game.lessonOrigin)
        assertEquals(LessonStep.entries, game.hud.lesson?.steps)
        game.leaveLesson(done = false)
        assertNull(game.hud.lesson)
        assertFalse(game.engine.isPractice)
        assertNull("Arcade, not a level", game.engine.mapLevel)
        assertEquals(Economy.WELCOME_RINGS, game.progress.rings)
    }

    /** A lesson's card holds the game still: nothing to pause, and no countdown over it. */
    @Test
    fun aLessonCardIsNotPaused() {
        val game = testGame()
        game.startLesson(listOf(LessonStep.STAY_LOW))
        repeat(30 * 60) { if (game.hud.lesson?.phase?.isFall != true) game.advance(1.0 / 60) }
        assertEquals(LessonPhase.TOO_HIGH, game.hud.lesson?.phase)
        game.enterBackground()
        assertEquals(RunState.PLAY, game.runState)
        game.continueLesson()
        assertEquals(LessonPhase.DOING, game.hud.lesson?.phase)
        game.enterBackground()
        assertEquals(RunState.PAUSED, game.runState)
    }

    @Test
    fun giftWaitsForAFreeMenu() {
        val clock = TestClock()
        val game = testGame(clock)
        game.startArcade()
        clock.now = clock.now.plusSeconds(86_400)
        game.checkGift()
        assertFalse(game.showsGift)
        game.leaveRun(Screen.HOME)
        assertTrue(game.showsGift)
        game.closeGift(later = true)
        game.open(Screen.HOME)
        assertFalse("Not again right away", game.showsGift)
    }

    @Test
    fun noHeartsOpensTheMap() {
        val game = testGame { passLevels(22); repeat(5) { spendHeart() } }
        game.startLevel(23)
        assertEquals(Screen.MAP, game.screen)
        assertTrue(game.outOfHearts)
        assertEquals(RunState.TITLE, game.runState)
        game.startLevel(5)
        assertFalse("A passed level is free", game.outOfHearts)
        assertTrue(game.runState != RunState.TITLE)
    }

    @Test
    fun backgroundPauses() {
        val game = playing()
        game.enterBackground()
        assertEquals(RunState.PAUSED, game.runState)
        assertFalse(game.isMoving)
    }

    @Test
    fun aStallSlowsTheGameInsteadOfJumping() {
        val game = playing()
        val before = game.engine.elapsed
        game.advance(2.0)
        assertTrue(game.engine.elapsed - before <= 0.05)
    }

    // MARK: - Demos

    @Test
    fun everyDemoEnds() {
        for (power in PowerUp.entries) {
            var bursts = 0
            val player = DemoPlayer(power.script) { bursts++; assertTrue(it.bars.isNotEmpty()) }
            assertTrue(player.caption.isNotEmpty())
            var seconds = 0f
            while (!player.finished && seconds < 60) {
                player.advance(1 / 60f)
                seconds += 1 / 60f
                assertTrue(power.title, player.world.ballTop in -20f..520f)
            }
            assertTrue(power.title, player.finished)
            assertNull(player.spot)
            assertEquals(if (power == PowerUp.BURST) 1 else 0, bursts)
        }
    }

    @Test
    fun demosShowWhatTheySay() {
        val burst = DemoPlayer(PowerUp.BURST.script) {}
        while (burst.caption != "Burst is full — tap it!") burst.advance(1 / 60f)
        assertEquals(5, burst.world.charge)
        val speed = DemoPlayer(PowerUp.DOUBLE_SPEED.script) {}
        while (!speed.finished) speed.advance(1 / 60f)
        assertEquals(DoubleSpeedMode.AUTO, speed.world.doubleSpeed)
        val magnet = DemoPlayer(PowerUp.MAGNET.script) {}
        while (!magnet.finished) magnet.advance(1 / 60f)
        assertTrue(magnet.world.rings.all { it.taken == 1f })
    }

    // MARK: - Words

    @Test
    fun versionsCompareByPart() {
        assertTrue(WhatsNew.compare("1.10", "1.9") > 0)
        assertEquals(0, WhatsNew.compare("1.0", "1.0.0"))
        val all = listOf(WhatsNew.Release("1.2", emptyList()), WhatsNew.Release("1.1", emptyList()))
        assertEquals("1.2", WhatsNew.unseen("1.2.1", "1.1", all)?.version)
        assertNull(WhatsNew.unseen("1.2.1", "1.2", all))
        assertEquals("1.1", WhatsNew.current("1.1.5", all)?.version)
    }

    @Test
    fun bestIsOnlyMentionedWhenClose() {
        assertNull(toBest(700, 1_000))
        assertNull(toBest(50, 0))
        assertEquals("200 to beat your best", toBest(800, 1_000))
        assertEquals("You matched your best", toBest(1_000, 1_000))
        assertEquals("Congrats! 1,500 over your old best", toBest(2_500, 1_000))
    }

    @Test
    fun lockedLevelsSayWhy() {
        val game = testGame { passLevels(4) }
        val map = game.progress.map
        assertEquals("Pass level 5 first", lockedReason(LevelMap.level(6), map))
        assertEquals("Open Zone 2 first", lockedReason(LevelMap.level(22), map))
        assertEquals("Finish Zone 1 first", lockedReason(LevelMap.level(21), map))
        assertEquals("Learn the ropes", zoneNote(LevelMap.zone(1), open = true))
        assertEquals("To open: Zone 1", zoneNote(LevelMap.zone(2), open = false))
    }

    @Test
    fun forgeAndGiftNotes() {
        assertEquals("500 / 1,000 rings", forgeNote(500, 1_000, 0))
        assertEquals("Leaves 200 rings.", forgeNote(1_200, 1_000, Economy.RING_RESUMES))
        assertTrue(forgeNote(1_200, 1_000, 0).startsWith("Leaves 200 rings: enough for"))
        val offer = DailyClaim(day = 3, missedDays = 2)
        assertEquals("You missed 2 days. Keep your streak for ${offer.keepGems} gems?", giftMessage(offer, null))
        assertTrue(giftMessage(offer, offer).startsWith("Come back tomorrow"))
    }

    @Test
    fun missionsCountInTheirUnits() {
        val game = testGame { experienced() }
        for (mission in Mission.all) assertNotNull(missionProgress(mission, game.progress.missions, game.profile.today))
        val minute = Mission.all.first { it.title == "Play for 1 minute" }
        assertEquals("0 / 60 s", missionProgress(minute, game.progress.missions, game.profile.today))
    }
}
