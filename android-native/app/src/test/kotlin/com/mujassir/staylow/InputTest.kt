package com.mujassir.staylow

import androidx.activity.ComponentActivity
import androidx.compose.runtime.snapshots.Snapshot
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.TouchInjectionScope
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.click
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import com.mujassir.staylow.engine.MoveInput
import com.mujassir.staylow.engine.RunState
import com.mujassir.staylow.ui.GameRoot
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** Real touches on the real screen, through every layer over the playfield. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w393dp-h852dp-xhdpi")
class InputTest {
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
    }

    private fun touch(what: TouchInjectionScope.() -> Unit) = rule.onRoot().performTouchInput(what)

    @Test
    fun playThenHoldEachSide() {
        val game = testGame()
        show(game)
        rule.onNodeWithText("Play", useUnmergedTree = true).performClick()
        pass(400)
        assertEquals(RunState.PLAY, game.runState)
        val start = game.engine.ballX
        touch { down(0, Offset(width * 0.25f, height * 0.6f)) }
        pass(200)
        assertEquals(MoveInput.LEFT, game.engine.moveInput)
        assertTrue(game.engine.ballX < start)
        touch { down(1, Offset(width * 0.8f, height * 0.6f)) }
        pass(100)
        assertEquals(MoveInput.RIGHT, game.engine.moveInput)
        touch { up(1); up(0) }
        pass(100)
        assertEquals(MoveInput.NONE, game.engine.moveInput)
    }

    @Test
    fun buttonsDoNotSteer() {
        val game = testGame()
        game.startPractice(game.device.practice.copy(burstAlwaysFull = true))
        show(game)
        rule.onNodeWithContentDescription("Pause").performTouchInput { click() }
        pass(400)
        assertEquals(RunState.PAUSED, game.runState)
        assertEquals(MoveInput.NONE, game.engine.moveInput)
        val before = game.engine.elapsed
        pass(1_000)
        assertEquals("Paused", before, game.engine.elapsed, 0.0)
        rule.onNodeWithText("Resume").performClick()
        pass(4_000)
        assertTrue(game.runState == RunState.PLAY || game.runState == RunState.DEAD)
    }

    @Test
    fun deadRunOffersAnotherGo() {
        val game = testGame()
        game.startArcade()
        show(game)
        repeat(1_800) { if (game.runState == RunState.PLAY) game.advance(1.0 / 60) }
        assertEquals(RunState.DEAD, game.runState)
        pass(4_000)
        rule.onNodeWithText("Play Again").assertIsDisplayed().performClick()
        pass(500)
        assertEquals(RunState.PLAY, game.runState)
    }

    @Test
    fun backLeavesPagesAndPausesRuns() {
        val game = testGame()
        game.screen = Screen.SHOP
        show(game)
        fun back() = rule.runOnUiThread { rule.activity.onBackPressedDispatcher.onBackPressed() }
        back()
        pass(500)
        assertEquals(Screen.HOME, game.screen)
        game.startArcade()
        pass(300)
        back()
        pass(300)
        assertEquals(RunState.PAUSED, game.runState)
        assertFalse(rule.activity.isFinishing)
    }

    @Test
    fun buyingAsksFirst() {
        val game = testGame { earn(gems = 20) }
        game.screen = Screen.SHOP
        show(game)
        val gems = game.progress.gems
        rule.press("1 save for 4 gems")
        pass(500)
        assertEquals("Not bought yet", gems, game.progress.gems)
        rule.press("Buy for 4 gems")
        pass(500)
        assertEquals(gems - 4, game.progress.gems)
        assertEquals(1, game.progress.shop.autoBurstSaves)
    }
}
