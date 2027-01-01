package com.mujassir.staylow

import com.mujassir.staylow.game.HomeGame
import com.mujassir.staylow.progression.Graphics
import com.mujassir.staylow.ui.FramePace
import com.mujassir.staylow.ui.ShieldShine
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** How often things are drawn on every kind of screen. */
class GraphicsTest {
    /** Frames drawn a second on a screen of [hertz], and the times between them. */
    private fun drawn(fps: Int, hertz: Int): Pair<Double, Set<Long>> {
        val pace = FramePace(fps)
        val times = (1..hertz * 10).map { 1_000_000_000L + it * 1_000_000_000L / hertz }.filter(pace::draws)
        return times.size / 10.0 to times.zipWithNext { a, b -> (b - a) / 1_000_000 }.drop(1).toSet()
    }

    @Test
    fun aRunIsNeverUnder60() {
        for (choice in Graphics.entries) for (hertz in listOf(60, 90, 120, 144, 165)) {
            val (rate, _) = drawn(choice.runFrames, hertz)
            assertTrue("$choice on $hertz Hz: $rate", rate >= 59.5)
        }
        assertEquals(60.0, drawn(60, 120).first, 0.5)
        assertEquals(90.0, drawn(60, 90).first, 0.5)
        assertEquals(120.0, drawn(120, 120).first, 0.5)
    }

    @Test
    fun menusAreDrawnEvenlyAtAbout30() {
        for (hertz in listOf(60, 90, 120, 144)) {
            val (rate, gaps) = drawn(30, hertz)
            assertEquals("$hertz Hz", 30.0, rate, 1.5)
            assertTrue("$hertz Hz: $gaps", gaps.max() - gaps.min() <= 1)
        }
    }

    @Test
    fun thePhonesBatterySaverCounts() {
        for (choice in Graphics.entries) {
            assertEquals(Graphics.SAVER, choice.inUse(isSavingPower = true))
            assertEquals(choice, choice.inUse(isSavingPower = false))
        }
        assertFalse(Graphics.SAVER.homeMoves)
    }

    @Test
    fun homesBallIsAsFastAt30() {
        fun played(fps: Int) = HomeGame(84f..306f, 844f, 354f, 7uL).apply { repeat(fps * 10) { advance(1f / fps) } }
        val slow = played(30)
        val fast = played(60)
        assertEquals(fast.seconds, slow.seconds, 0.01f)
        assertEquals(fast.ballX, slow.ballX, 1f)
        assertEquals(fast.ballY, slow.ballY, 1f)
    }

    @Test
    fun theShieldsLightCrossesOnceAndEnds() {
        assertEquals(0f, ShieldShine.sweep(0f), 0f)
        assertEquals(0.5f, ShieldShine.sweep(ShieldShine.TIME / 2), 0.001f)
        assertEquals(1f, ShieldShine.sweep(ShieldShine.TIME + 1), 0f)
        // Not before the light is nearly across.
        assertEquals(0f, ShieldShine.sparkle(1f), 0f)
        val length = ShieldShine.length(ShieldShine.Kind.SPARKLE)
        assertEquals(1f, ShieldShine.sparkle(length - 0.52f), 0.01f)
        assertEquals(0f, ShieldShine.sparkle(length), 0.001f)
        // Half the frames to save battery, never more than 60 a second.
        assertEquals(listOf(30, 60, 60), Graphics.entries.map { it.shineFrames })
    }
}
