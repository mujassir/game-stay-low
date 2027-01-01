package com.mujassir.staylow

import android.content.Intent
import androidx.activity.ComponentActivity
import androidx.compose.runtime.snapshots.Snapshot
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import com.mujassir.staylow.engine.MatchMode
import com.mujassir.staylow.engine.RunState
import com.mujassir.staylow.ui.GameRoot
import com.mujassir.staylow.ui.ShareText
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

/** Share on the end screens. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w393dp-h852dp-xhdpi")
class ShareTest {
    @get:Rule
    val rule = createAndroidComposeRule<ComponentActivity>()

    private fun pass(millis: Long) {
        Snapshot.sendApplyNotifications()
        rule.waitForIdle()
        rule.mainClock.advanceTimeBy(millis)
    }

    private fun show(game: GameModel) {
        rule.mainClock.autoAdvance = false
        rule.setContent { GameRoot(game) }
        pass(1_200)
    }

    /** The same words as ShareTextTests on iPhone. */
    @Test
    fun theWords() {
        assertEquals("I scored 12,450 in Stay Low and reached level 8! Can you beat it? https://staylow.io", ShareText.score(12_450, 8, newBest = false))
        assertEquals("New best in Stay Low: 12,450, level 8! Can you beat it? https://staylow.io", ShareText.score(12_450, 8, newBest = true))
        assertEquals("I won a Classic match in Stay Low! Play me: https://staylow.io", ShareText.win(MatchMode.SURVIVE))
        assertEquals("My team won a 2 v 2 match in Stay Low! Play me: https://staylow.io", ShareText.win(MatchMode.TAG_TEAM))
    }

    @Test
    fun gameOverSharesTheScore() {
        val game = testGame()
        show(game)
        game.startArcade()
        var steps = 0
        while (game.runState != RunState.DEAD && steps++ < 60 * 120) game.advance(1.0 / 60)
        assertEquals(RunState.DEAD, game.runState)
        // One wait for each part that starts only once the one before is there.
        repeat(4) { pass(1_500) }
        rule.press("Share Score")
        pass(100)
        val chooser = shadowOf(rule.activity).nextStartedActivity
        assertEquals(Intent.ACTION_CHOOSER, chooser.action)
        @Suppress("DEPRECATION")
        val sent = chooser.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)!!
        assertEquals(ShareText.score(game.hud.score, game.hud.level, game.session.beatBest), sent.getStringExtra(Intent.EXTRA_TEXT))
    }
}
