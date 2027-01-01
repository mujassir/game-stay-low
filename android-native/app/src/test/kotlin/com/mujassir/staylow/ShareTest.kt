package com.mujassir.staylow

import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import androidx.activity.ComponentActivity
import androidx.compose.runtime.snapshots.Snapshot
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import com.mujassir.staylow.engine.MatchMode
import com.mujassir.staylow.engine.RunState
import com.mujassir.staylow.ui.GameRoot
import com.mujassir.staylow.ui.ShareCard
import com.mujassir.staylow.ui.ShareText
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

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
        // Drawn and saved on another thread.
        var chooser: Intent? = null
        repeat(200) {
            Thread.sleep(20)
            pass(20)
            if (chooser == null) chooser = shadowOf(rule.activity).nextStartedActivity
        }
        assertEquals(Intent.ACTION_CHOOSER, chooser!!.action)
        @Suppress("DEPRECATION")
        val sent = chooser!!.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)!!
        assertEquals(ShareText.score(game.hud.score, game.hud.level, game.session.beatBest), sent.getStringExtra(Intent.EXTRA_TEXT))
        assertEquals("image/png", sent.type)
        assertTrue(sent.flags and Intent.FLAG_GRANT_READ_URI_PERMISSION != 0)
        @Suppress("DEPRECATION")
        val picture = sent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)!!
        assertEquals("${rule.activity.packageName}.share", picture.authority)
        val size = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        rule.activity.contentResolver.openInputStream(picture)!!.use { BitmapFactory.decodeStream(it, null, size) }
        assertEquals(ShareCard.WIDTH to ShareCard.HEIGHT, size.outWidth to size.outHeight)
    }

    @Test
    fun aStandInNameIsLeftOut() {
        val win = ShareCard.Win(MatchMode.SURVIVE)
        assertNull(ShareCard.of("Player", null, win).name)
        assertNull(ShareCard.of("Player4821", null, win).name)
        assertEquals("Player4821", ShareCard.of("Player4821", "cat", win).name)
        assertEquals("SkyJumper", ShareCard.of("SkyJumper", null, win).name)
    }

    /** Draws each kind into build/outputs/share-cards, for people to look at. */
    @Test
    @GraphicsMode(GraphicsMode.Mode.NATIVE)
    fun everyKindIsDrawn() {
        val folder = File("build/outputs/share-cards").apply { mkdirs() }
        val cards = mapOf(
            "score" to ShareCard.of("SkyJumper", "flatgamer", ShareCard.Score(14_700, 3, 184, newBest = false)),
            "best" to ShareCard.of("Captain Bounce The Third", "cat", ShareCard.Score(12_345_678, 104, 2_612, newBest = true)),
            "nobody" to ShareCard.of("Player", null, ShareCard.Score(2_300, 1, 12, newBest = false)),
            "win" to ShareCard.of("Ana", null, ShareCard.Win(MatchMode.SURVIVE)),
            "team" to ShareCard.of("SkyJumper", "toyking", ShareCard.Win(MatchMode.TAG_TEAM)),
        )
        for ((name, card) in cards) {
            val picture = card.draw(rule.activity)
            assertEquals(ShareCard.WIDTH to ShareCard.HEIGHT, picture.width to picture.height)
            File(folder, "$name.png").outputStream().use { picture.compress(Bitmap.CompressFormat.PNG, 100, it) }
        }
    }
}
