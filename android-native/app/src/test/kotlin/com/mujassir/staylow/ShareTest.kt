package com.mujassir.staylow

import android.content.Intent
import android.graphics.BitmapFactory
import android.net.Uri
import androidx.activity.ComponentActivity
import androidx.compose.runtime.snapshots.Snapshot
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import com.mujassir.staylow.engine.MatchMode
import com.mujassir.staylow.engine.RunState
import com.mujassir.staylow.progression.SeasonRank
import com.mujassir.staylow.progression.SeasonTier
import com.mujassir.staylow.ui.GameRoot
import com.mujassir.staylow.ui.GifPalette
import com.mujassir.staylow.ui.GifWriter
import com.mujassir.staylow.ui.ScoreCard
import com.mujassir.staylow.ui.ShareCard
import com.mujassir.staylow.ui.ShareText
import java.io.File
import kotlin.random.Random
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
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
        assertEquals("I scored 12,450 in Stay Low and cleared 164 bars! Can you beat it? https://staylow.io", ShareText.score(12_450, 164, newBest = false))
        assertEquals("New best in Stay Low: 12,450, 164 bars cleared! Can you beat it? https://staylow.io", ShareText.score(12_450, 164, newBest = true))
        assertEquals("I scored 90 in Stay Low and cleared 1 bar! Can you beat it? https://staylow.io", ShareText.score(90, 1, newBest = false))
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
        assertEquals(ShareText.score(game.hud.score, game.hud.bars, game.session.beatBest), sent.getStringExtra(Intent.EXTRA_TEXT))
        assertEquals("image/gif", sent.type)
        assertTrue(sent.flags and Intent.FLAG_GRANT_READ_URI_PERMISSION != 0)
        @Suppress("DEPRECATION")
        val picture = sent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)!!
        assertEquals("${rule.activity.packageName}.share", picture.authority)
        val size = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        rule.activity.contentResolver.openInputStream(picture)!!.use { BitmapFactory.decodeStream(it, null, size) }
        assertEquals(ScoreCard.WIDTH to ScoreCard.HEIGHT, size.outWidth to size.outHeight)
        assertFalse(game.together.sharing)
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
    fun everyWinIsDrawn() {
        val cards = mapOf(
            "win" to ShareCard.of("Ana", null, ShareCard.Win(MatchMode.SURVIVE)),
            "team" to ShareCard.of("SkyJumper", "toyking", ShareCard.Win(MatchMode.TAG_TEAM)),
        )
        for ((name, card) in cards) {
            val file = write(name, card)
            val picture = BitmapFactory.decodeFile(file.path)
            assertEquals(ShareCard.WIDTH to ShareCard.HEIGHT, picture.width to picture.height)
        }
    }

    /** Each rank's shield has its own shape, so each is drawn. */
    @Test
    @GraphicsMode(GraphicsMode.Mode.NATIVE)
    fun everyScoreMoves() {
        val cards = mapOf(
            "silver" to ShareCard.of("Player", null, ShareCard.Score(90, 1, SeasonRank(SeasonTier.SILVER), newBest = false)),
            "gold" to ShareCard.of("Ana", null, ShareCard.Score(14_700, 58, SeasonRank(SeasonTier.GOLD, 3), newBest = false)),
            "platinum" to ShareCard.of("Captain Bounce The Third", "cat", ShareCard.Score(12_345_678, 2_612, SeasonRank(SeasonTier.PLATINUM), newBest = true)),
            "diamond" to ShareCard.of("SkyJumper", "flatgamer", ShareCard.Score(215_000, 164, SeasonRank(SeasonTier.DIAMOND, 2), newBest = false)),
            "ace" to ShareCard.of("SkyJumper", "toyking", ShareCard.Score(301_250, 240, SeasonRank(SeasonTier.ACE), newBest = false)),
            "master" to ShareCard.of("SkyJumper", "toyking", ShareCard.Score(480_900, 377, SeasonRank(SeasonTier.MASTER, 3), newBest = false)),
            "legend" to ShareCard.of("SkyJumper", "flatgamer", ShareCard.Score(912_400, 655, SeasonRank(SeasonTier.LEGEND), newBest = true)),
        )
        for ((name, card) in cards) {
            val file = write(name, card)
            val frames = frames(file)
            assertEquals(name, ScoreCard.FRAMES, frames.size)
            assertTrue("$name moves", frames.toSet().size == frames.size)
            // Small enough for any chat.
            assertTrue("$name is ${file.length()} bytes", file.length() < 5_000_000)
        }
    }

    /** What a GIF says is what was put in: read back by Java's own reader. */
    @Test
    fun aGifKeepsItsPictures() {
        val width = 97
        val height = 61
        val colors = intArrayOf(0xFF000000.toInt(), -1, 0xFFFF0000.toInt(), 0xFF00FF00.toInt(), 0xFF0000FF.toInt())
        val random = Random(7)
        // Noise fills the code table more than once; then only a corner changes; then nothing does.
        val noise = IntArray(width * height) { colors[random.nextInt(colors.size)] }
        val corner = noise.copyOf().also { for (x in 0 until 5) it[x] = colors[2] }
        val pictures = listOf(noise, corner, corner, IntArray(width * height) { -1 })
        val palette = GifPalette().apply { pictures.forEach(::count) }
        val file = File.createTempFile("pictures", ".gif")
        file.outputStream().use { out -> GifWriter(out, width, height, palette, 8).run { pictures.forEach(::add); finish() } }
        val read = frames(file, width, height)
        assertEquals(pictures.size, read.size)
        for ((put, got) in pictures.zip(read)) assertEquals(put.toList(), got)
    }

    private fun write(name: String, card: ShareCard): File {
        val file = File(File("build/outputs/share-cards").apply { mkdirs() }, "$name.${card.type.substringAfter('/')}")
        file.outputStream().buffered().use { card.write(rule.activity, it) }
        return file
    }

    /** Every picture as a player would show it. Android's own classes only give the first, and Java's are hidden from its tests. */
    private fun frames(file: File, width: Int = ScoreCard.WIDTH, height: Int = ScoreCard.HEIGHT): List<List<Int>> {
        val io = Class.forName("javax.imageio.ImageIO")
        val readers = io.getMethod("getImageReadersByFormatName", String::class.java).invoke(null, "gif") as Iterator<*>
        val reader = readers.next()!!
        val type = Class.forName("javax.imageio.ImageReader")
        type.getMethod("setInput", Any::class.java).invoke(reader, io.getMethod("createImageInputStream", Any::class.java).invoke(null, file))
        val count = type.getMethod("getNumImages", Boolean::class.java).invoke(reader, true) as Int
        val image = Class.forName("java.awt.image.BufferedImage")
        val shown = IntArray(width * height)
        return List(count) { index ->
            val picture = type.getMethod("read", Int::class.java).invoke(reader, index)
            val left = place(reader, type, index, "imageLeftPosition")
            val top = place(reader, type, index, "imageTopPosition")
            val wide = image.getMethod("getWidth").invoke(picture) as Int
            val tall = image.getMethod("getHeight").invoke(picture) as Int
            val int = Int::class.java
            val pixels = image.getMethod("getRGB", int, int, int, int, IntArray::class.java, int, int).invoke(picture, 0, 0, wide, tall, null, 0, wide) as IntArray
            for (i in pixels.indices) if (pixels[i] ushr 24 != 0) shown[(top + i / wide) * width + left + i % wide] = pixels[i]
            shown.toList()
        }
    }

    private fun place(reader: Any, type: Class<*>, index: Int, name: String): Int {
        val data = type.getMethod("getImageMetadata", Int::class.java).invoke(reader, index)
        val tree = Class.forName("javax.imageio.metadata.IIOMetadata").getMethod("getAsTree", String::class.java).invoke(data, "javax_imageio_gif_image_1.0") as org.w3c.dom.Element
        return (tree.getElementsByTagName("ImageDescriptor").item(0) as org.w3c.dom.Element).getAttribute(name).toInt()
    }
}
