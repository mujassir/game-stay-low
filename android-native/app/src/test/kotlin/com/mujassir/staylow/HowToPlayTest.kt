package com.mujassir.staylow

import androidx.activity.ComponentActivity
import androidx.compose.runtime.snapshots.Snapshot
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.test.core.app.ApplicationProvider
import com.mujassir.staylow.engine.Hurdle
import com.mujassir.staylow.engine.LessonPhase
import com.mujassir.staylow.engine.LessonStep
import com.mujassir.staylow.engine.RunState
import com.mujassir.staylow.progression.ControlStyle
import com.mujassir.staylow.progression.Economy
import com.mujassir.staylow.ui.GameRoot
import com.mujassir.staylow.ui.HowToBar
import com.mujassir.staylow.ui.HowToChapter
import com.mujassir.staylow.ui.HowToLesson
import com.mujassir.staylow.ui.HowToPage
import com.mujassir.staylow.ui.LessonClip
import com.mujassir.staylow.ui.LessonClips
import com.mujassir.staylow.ui.LessonRun
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** Every moving picture shows what its words say. The same checks as HowToPlayTests on iPhone. */
class LessonClipTest {
    /** Every number and word that pops in a clip, in order. */
    private fun popups(clip: LessonClip): List<String> {
        val run = LessonRun(clip)
        val seen = mutableListOf<String>()
        while (!run.isOver) {
            run.advance(1.0 / 120)
            for (popup in run.popups) if (popup.age < 0.01f && seen.lastOrNull() != popup.text) seen += popup.text
        }
        return seen
    }

    private fun end(clip: LessonClip) = LessonRun.at(clip.seconds, clip)

    @Test
    fun scoresAreTheGamesOwn() {
        assertEquals(listOf("+100"), popups(LessonClips.drop))
        assertEquals(listOf("+100", "+200"), popups(LessonClips.lowPaysDouble))
        assertEquals(listOf("2x Combo\n+500"), popups(LessonClips.combo))
        assertEquals("Sweep +100", popups(LessonClips.sweep).last())
        assertEquals(4, end(LessonClips.sweep).ringsTaken)
        assertEquals("+200", popups(LessonClips.double).last())
    }

    @Test
    fun powerUpsDoTheirThing() {
        assertEquals(LessonRun.BURST_COST, LessonRun.at(2.6, LessonClips.burst).charge)
        assertTrue("BURST! +600" in popups(LessonClips.burst))
        assertEquals(1, end(LessonClips.burst).bars.count { !it.isGone })
        assertNotNull(end(LessonClips.burst).balls[0].bar)
        assertEquals(6, end(LessonClips.magnet).ringsTaken)
        assertTrue(end(LessonClips.slowdown).slowLeft > 0)
    }

    @Test
    fun runsEndWhereTheyShould() {
        assertEquals(listOf("Too high!"), popups(LessonClips.tooHigh))
        assertEquals(listOf("Too low!"), popups(LessonClips.tooLow))
        assertTrue(end(LessonClips.goldBar).isFinished)
        assertEquals(1, end(LessonClips.goldBar).barsCleared)
        assertFalse(end(LessonClips.boss).balls[0].isOut)
        assertEquals(1, end(LessonClips.boss).balls[0].bar)
        assertTrue(LessonRun.at(4.8, LessonClips.resume).balls[0].isOut)
        assertFalse(end(LessonClips.resume).balls[0].isOut)
        assertEquals(4, end(LessonClips.keepRings).ringsTaken)
        for (ball in end(LessonClips.together).balls) assertNotNull(ball.bar)
    }

    @Test
    fun eachBarBehavesAsItSays() {
        val icy = end(LessonClips.bar(Hurdle.ICY))
        assertTrue(icy.balls[0].x > 150)
        assertNotNull(icy.balls[0].bar)
        assertNull(LessonRun.at(3.0, LessonClips.bar(Hurdle.BOUNCY)).balls[0].bar)
        val crumbled = end(LessonClips.bar(Hurdle.CRUMBLING))
        assertTrue(crumbled.bars[1].isGone)
        assertEquals(2, crumbled.balls[0].bar)
        val sticky = LessonRun.at(1.8, LessonClips.bar(Hurdle.STICKY))
        assertTrue(sticky.balls[0].x > sticky.balls[1].x + 40)
        assertTrue(LessonRun.at(2.0, LessonClips.bar(Hurdle.CONVEYOR)).balls[0].x > 200)
        assertEquals(1, LessonRun.at(3.7, LessonClips.bar(Hurdle.BLINKING)).balls[0].bar)
        assertEquals(1, LessonRun.at(2.5, LessonClips.bar(Hurdle.SIDE)).balls[0].bar)
    }

    /** No picture ends with the ball fallen out of it. */
    @Test
    fun noBallIsLost() {
        val clips = HowToLesson.entries.flatMap { it.clips } + HowToChapter.entries.map { it.card } + LessonClips.learnCard + LessonClips.barsCard +
            HowToBar.all.flatMap { listOf(LessonClips.smallBar(it.hurdle), LessonClips.bar(it.hurdle)) }
        for (clip in clips) for (ball in end(clip).balls) if (!ball.isOut) assertTrue("$clip", ball.y < clip.height)
    }

    @Test
    fun everyLessonHasItsPlace() {
        assertEquals(22, HowToChapter.entries.flatMap { it.lessons }.size)
        assertEquals(9, HowToBar.all.size)
        assertEquals(listOf(1, 2, 9), listOf(1, 25, 100).map { level -> HowToBar.all.count { it.isFound(level) } })
        assertEquals(HowToChapter.BASICS, HowToChapter.next(emptySet()))
        assertEquals(HowToChapter.SCORE, HowToChapter.next(HowToChapter.BASICS.steps.flatMap(HowToLesson::taughtBy).map { it.name }.toSet()))
        assertNull(HowToChapter.next(HowToLesson.entries.map { it.name }.toSet()))
    }
}

/** Real taps through How to Play and its lessons. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w393dp-h852dp-xhdpi")
class HowToPlayTest {
    @get:Rule
    val rule = createAndroidComposeRule<ComponentActivity>()

    private fun show(game: GameModel) {
        rule.mainClock.autoAdvance = false
        rule.setContent { GameRoot(game) }
        pass(1_000)
    }

    private fun pass(millis: Long) {
        Snapshot.sendApplyNotifications()
        rule.waitForIdle()
        rule.mainClock.advanceTimeBy(millis)
        Snapshot.sendApplyNotifications()
        rule.waitForIdle()
    }

    private fun tap(text: String) {
        rule.press(text)
        pass(500)
    }

    private fun back() {
        rule.runOnUiThread { rule.activity.onBackPressedDispatcher.onBackPressed() }
        pass(500)
    }

    private fun newPlayer() = GameModel(ApplicationProvider.getApplicationContext(), MemoryStorage(), TestClock(), sounds = null)

    /** Rolls off the edge below the ball with a real thumb, until [until]. */
    private fun roll(game: GameModel, until: () -> Boolean) {
        repeat(60) {
            if (until()) return
            val right = game.hud.lesson?.rollsRight == true
            rule.onRoot().performTouchInput { down(Offset(width * (if (right) 0.8f else 0.2f), height * 0.6f)) }
            pass(150)
            rule.onRoot().performTouchInput { up() }
            pass(50)
        }
        error("Stuck at ${game.hud.lesson}")
    }

    private fun waitFor(game: GameModel, phase: LessonPhase) {
        repeat(200) { if (game.hud.lesson?.phase != phase) pass(100) }
        assertEquals(phase, game.hud.lesson?.phase)
        pass(500)
    }

    /** A new player lands on the play screen: two drops, the controls question, a fall, and Skip into Level 1. */
    @Test
    fun theFirstLessonLeadsToTheFirstRun() {
        val game = newPlayer()
        show(game)
        assertEquals("No menu before it", LessonStep.DROP, game.hud.lesson?.step)
        rule.onNodeWithContentDescription("Goal 1 of 6").assertIsDisplayed()
        roll(game) { game.hud.lesson?.phase == LessonPhase.CONTROLS }
        pass(500)
        rule.onNodeWithText("How do you want to play?").assertIsDisplayed()
        tap("Two thumbs. Hold a side. You’re using this now.")
        assertEquals(LessonStep.STAY_LOW, game.hud.lesson?.step)
        // Standing still: the bar carries the ball into the red line.
        waitFor(game, LessonPhase.TOO_HIGH)
        rule.onNodeWithText("Too high!").assertIsDisplayed()
        tap("Continue")
        assertEquals(LessonPhase.DOING, game.hud.lesson?.phase)
        // Back answers the card too, instead of pausing under it.
        waitFor(game, LessonPhase.TOO_HIGH)
        back()
        assertEquals(LessonPhase.DOING, game.hud.lesson?.phase)
        assertEquals(RunState.PLAY, game.runState)
        tap("Skip")
        assertNull(game.hud.lesson)
        assertNull(game.tutorial)
        assertFalse(game.engine.isPractice)
        assertEquals(1, game.engine.mapLevel?.number)
        assertEquals(Economy.WELCOME_RINGS, game.progress.rings)
        assertTrue(game.device.howToSeen.isEmpty())
    }

    /** Three quick deaths: one thing to practise, then back into a run. */
    @Test
    fun quickDeathsLeadToPractice() {
        val game = testGame { playedABit() }
        show(game)
        game.dieQuickly()
        pass(4_000)
        rule.onNodeWithText("Red line trouble?").assertIsDisplayed()
        rule.onNodeWithText("Play Again").assertDoesNotExist()
        tap("Practice This")
        assertEquals(listOf(LessonStep.STAY_LOW), game.hud.lesson?.steps)
        tap("Skip")
        assertEquals(RunState.TITLE to Screen.HOME, game.runState to game.screen)
    }

    @Test
    fun aChapterIsReadThenTried() {
        val game = testGame()
        show(game)
        rule.onNodeWithContentDescription("How to Play").performClick()
        pass(500)
        tap("Next: Basics")
        pass(1_500)
        assertTrue(HowToLesson.ROLL.name in game.device.howToSeen)
        back()
        assertEquals(HowToPage.Chapters, game.howToPage)
        game.howToPage = HowToPage.Chapter(HowToChapter.POWER_UPS)
        pass(500)
        val rings = game.progress.rings
        val options = game.device.practice
        tap("Try Burst")
        assertEquals(listOf(LessonStep.BURST), game.hud.lesson?.steps)
        // Back pauses; Skip Lesson goes back to the chapter.
        back()
        assertEquals(RunState.PAUSED, game.runState)
        tap("Skip Lesson")
        assertEquals(RunState.TITLE, game.runState)
        assertEquals(HowToPage.Chapter(HowToChapter.POWER_UPS), game.howToPage)
        tap("Try Burst")
        rule.onNodeWithContentDescription("Burst ready").performTouchInput { down(center); up() }
        repeat(30) { if (game.hud.lesson?.phase != LessonPhase.FINISHED) pass(100) }
        pass(500)
        tap("Practice Again")
        assertEquals(LessonPhase.DOING, game.hud.lesson?.phase)
        rule.onNodeWithContentDescription("Burst ready").performTouchInput { down(center); up() }
        repeat(30) { if (game.hud.lesson?.phase != LessonPhase.FINISHED) pass(100) }
        pass(500)
        tap("Done")
        assertEquals(RunState.TITLE, game.runState)
        assertTrue(HowToLesson.BURST.name in game.device.howToSeen)
        assertEquals("Banks nothing", rings, game.progress.rings)
        assertEquals("Practice's own choices stay", options, game.device.practice)
        back()
        back()
        assertNull(game.tutorial)
        assertEquals(Screen.HOME, game.screen)
    }

    /** One thumb picked at the lesson's question: the strip, the hint and the run after it follow. */
    @Test
    fun theLessonTeachesBothControls() {
        val game = newPlayer()
        show(game)
        assertFalse(game.hud.hasThumbStrip)
        roll(game) { game.hud.lesson?.phase == LessonPhase.CONTROLS }
        pass(500)
        tap("One thumb. Slide it. The ball follows.")
        assertEquals(ControlStyle.ONE_THUMB, game.progress.settings.controls)
        assertTrue(game.hud.hasThumbStrip)
        assertEquals(LessonStep.STAY_LOW, game.hud.lesson?.step)
        assertEquals("Not asked twice", 1, game.hud.lesson?.index)
        // A real slide in the strip rolls the ball.
        val from = game.engine.ballX
        rule.onRoot().performTouchInput {
            down(Offset(width * 0.4f, height * 0.93f))
            repeat(5) { moveBy(Offset(width * 0.04f, 0f)) }
        }
        pass(200)
        rule.onRoot().performTouchInput { up() }
        assertTrue(game.engine.ballX > from)
        tap("Skip")
        assertTrue("The first run keeps the choice", game.hud.hasThumbStrip)
        pass(4_000)
        game.pause()
        pass(300)
        game.leaveRun(Screen.HOME)
        game.replayTutorial()
        game.howToPage = HowToPage.Chapter(HowToChapter.BASICS)
        pass(600)
        rule.onNodeWithText("Slide your thumb and the ball follows. It stops under it.").assertIsDisplayed()
        tap("Two thumbs")
        assertEquals(ControlStyle.TWO_THUMBS, game.progress.settings.controls)
        rule.onNodeWithText("Hold the left or right side of the screen. Let go to stop.").assertIsDisplayed()
    }

    @Test
    fun chaptersLeadToTheirPlaces() {
        val game = testGame()
        show(game)
        for ((chapter, key, screen) in listOf(
            Triple(HowToChapter.LEVELS, "Open the Map", Screen.MAP), Triple(HowToChapter.FRIENDS, "Play with Friends", Screen.ARCADE),
            Triple(HowToChapter.RINGS, "Open the Forge", Screen.FORGE),
        )) {
            game.open(Screen.HOME)
            game.replayTutorial()
            game.howToPage = HowToPage.Chapter(chapter)
            pass(600)
            tap(key)
            assertNull(game.tutorial)
            assertEquals(screen, game.screen)
        }
    }
}
