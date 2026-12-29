package com.mujassir.staylow

import com.mujassir.staylow.game.HomeGame
import com.mujassir.staylow.progression.MenuTheme
import com.mujassir.staylow.ui.HomeLayout
import com.mujassir.staylow.ui.HomeTime
import com.mujassir.staylow.ui.SafeArea
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** Home's layout on every size of screen, and the game that plays itself behind it. */
class HomeTest {
    private val screens = mapOf(
        "small phone" to { best: Boolean -> HomeLayout(320f, 533f, SafeArea(0f, 0f), best) },
        "short phone" to { best: Boolean -> HomeLayout(360f, 640f, SafeArea(0f, 0f), best) },
        "short phone with a camera hole" to { best: Boolean -> HomeLayout(360f, 640f, SafeArea(32f, 24f), best) },
        "the drawing" to { best: Boolean -> HomeLayout(390f, 844f, SafeArea(47f, 34f), best) },
        "tall phone" to { best: Boolean -> HomeLayout(412f, 1004f, SafeArea(40f, 24f), best) },
        "tablet" to { best: Boolean -> HomeLayout(640f, 1024f, SafeArea(0f, 16f), best) },
        "tablet on its side" to { best: Boolean -> HomeLayout(1376f, 860f, SafeArea(0f, 16f), best) },
        "short window" to { best: Boolean -> HomeLayout(700f, 420f, SafeArea(0f, 0f), best) },
    )

    @Test
    fun nothingOverlaps() {
        for ((name, make) in screens) for (best in listOf(false, true)) {
            val layout = make(best)
            assertTrue(name, layout.titleTop >= layout.barTop + HomeLayout.SETTINGS_KEY + 7)
            assertTrue(name, layout.titleTop >= layout.playerTop + layout.ballSize - 2 + HomeLayout.NAME_BAR + HomeLayout.NAME_LIP + 6 - 0.01f)
            // The name's widest bar keeps clear of the gems; Settings is narrower than they are.
            assertTrue(name, (layout.width - layout.nameWidth) / 2 >= layout.left + HomeLayout.PILL_WIDTH + 6 - 0.01f)
            assertTrue(name, layout.nameWidth >= 120)
            // The bell and Settings keep clear of it on the other side.
            assertTrue(name, layout.right - HomeLayout.BELL_LEFT >= (layout.width + layout.nameWidth) / 2 + 4 - 0.01f)
            assertTrue(name, layout.sideTop >= layout.headerBottom)
            assertTrue(name, layout.sideTop + 3 * HomeLayout.SIDE_HEIGHT + 2 * layout.sideGap + 4 <= layout.friendsTop)
            assertTrue(name, layout.bottomTop - layout.friendsTop >= HomeLayout.FRIENDS_HEIGHT + 20)
            assertTrue(name, layout.right - layout.left - 2 * HomeLayout.BOTTOM_KEY - layout.playWidth >= 24)
            assertTrue(name, layout.gameTarget >= layout.gameTop)
            assertTrue(name, layout.lane.endInclusive - layout.lane.start > 180)
        }
    }

    @Test
    fun matchesTheDrawing() {
        // Docs/home-redesign.md: 390 × 844, no best score.
        val layout = screens.getValue("the drawing")(false)
        assertEquals(1f, layout.scale, 0f)
        assertEquals(50f, layout.barTop, 0f)
        assertEquals(47f, layout.playerTop, 0f)
        assertEquals(56f, layout.ballSize, 0f)
        assertEquals(158f, layout.nameWidth, 0f)
        assertEquals(146f, layout.titleTop, 0.01f)
        assertEquals(0.86f, layout.titleScale, 0.001f)
        assertEquals(292f, layout.sideTop, 6f)
        assertEquals(10f, layout.sideGap, 4f)
        assertEquals(594f, layout.friendsTop, 0f)
        assertEquals(178f, layout.playWidth, 0f)
        assertEquals(678f, layout.bottomTop, 0f)
        assertEquals(84f..306f, layout.lane)
        assertEquals(292.72f, layout.gameTop, 0.01f)
        assertEquals(580f, layout.gameBottom, 0f)
    }

    @Test
    fun themeSaysDayOrNight() {
        assertEquals(HomeTime.DAY, HomeTime.of(MenuTheme.SYSTEM, systemIsDark = false))
        assertEquals(HomeTime.NIGHT, HomeTime.of(MenuTheme.SYSTEM, systemIsDark = true))
        for (dark in listOf(false, true)) {
            assertEquals(HomeTime.DAY, HomeTime.of(MenuTheme.LIGHT, dark))
            assertEquals(HomeTime.NIGHT, HomeTime.of(MenuTheme.DARK, dark))
        }
    }

    /** Five minutes on every screen: the ball never leaves its lane or misses a bar. */
    @Test
    fun theGamePlaysOnInItsLane() {
        for ((seed, screen) in screens.entries.withIndex()) {
            val (name, make) = screen
            val layout = make(true)
            val game = HomeGame(layout.lane, layout.height, layout.gameTarget, seed.toULong())
            var landings = 0
            var rings = 0
            var known = emptySet<HomeGame.Popup>()
            repeat(5 * 60 * 60) {
                game.advance(1f / 60)
                assertTrue(name, game.ballX in layout.lane)
                assertTrue(name, game.ballY > layout.gameTop && game.ballY < layout.gameBottom)
                for (popup in game.popups) if (popup !in known) if (popup.text == "+100") landings++ else rings++
                known = game.popups.toSet()
            }
            assertTrue("$name: $landings landings", landings > 100)
            assertTrue("$name: $rings rings", rings > 100)
            assertTrue("Old bars are let go: $name", game.bars.size < 30)
        }
    }

    @Test
    fun aLongBreakDoesNotJump() {
        val game = HomeGame(84f..306f, 844f, 354f, 7uL)
        val before = game.seconds
        game.advance(3_600f)
        game.advance(-5f)
        assertTrue(game.seconds - before < 0.05f)
    }
}
