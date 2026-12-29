package com.mujassir.staylow.ui

import com.mujassir.staylow.progression.MenuTheme
import kotlin.math.max
import kotlin.math.min

/**
 * Where everything on Home goes. The edges and the bottom row keep their size on every screen and
 * the centre grows. Values are Home's own dp: [scale] of the menu's each.
 */
class HomeLayout(screenWidth: Float, screenHeight: Float, safe: SafeArea, showsBest: Boolean) {
    /** The smallest screens draw Home a little smaller. */
    val scale = min(1f, min(screenWidth / 360, (screenHeight - safe.top - safe.bottom) / 680)).coerceAtLeast(0.1f)
    val width = screenWidth / scale
    val height = screenHeight / scale

    /** The keys and pills stay within this width, centred on a tablet. */
    private val menuWidth = min(width, 560f)
    val left = (width - menuWidth) / 2 + MARGIN
    val right = (width + menuWidth) / 2 - MARGIN

    private val top = max(safe.top / scale, 12f)
    private val bottom = safe.bottom / scale
    val barTop = top + 3
    val bottomTop = height - bottom - 132
    val friendsTop = bottomTop - FRIENDS_ROW

    /** Short screens shrink the title first, then the player's ball, then the space around them. */
    private val room = friendsTop - barTop - (if (showsBest) 6 + BEST_HEIGHT else 0f) - 3 * SIDE_HEIGHT - 24

    /** The player's ball stands on a bar with their name. */
    val playerTop = barTop - 3
    val ballSize = (room - UNDER_BALL - TITLE_SMALLEST * TITLE_HEIGHT).coerceIn(36f, 56f)

    /** The name's bar grows this wide, clear of the gems and Settings. */
    val nameWidth = min(200f, menuWidth - 2 * (MARGIN + PILL_WIDTH + 6))
    val titleScale = ((room - UNDER_BALL - ballSize) / TITLE_HEIGHT).coerceIn(TITLE_SMALLEST, TITLE_LIMIT)
    val titleTop = barTop + ballSize + UNDER_BALL + 6 * (titleScale - TITLE_SMALLEST) / (TITLE_LIMIT - TITLE_SMALLEST)
    private val titleBottom = titleTop + TITLE_HEIGHT * titleScale
    val bestTop = titleBottom + 6

    /** Under the title, or the best score. */
    val headerBottom = if (showsBest) bestTop + BEST_HEIGHT else titleBottom
    private val free = friendsTop - headerBottom - 3 * SIDE_HEIGHT

    /** Narrower on narrow phones, to keep its distance from Map and Arcade. */
    val playWidth = min(178f, right - left - 2 * BOTTOM_KEY - 24)
    val sideGap = ((free - 30) / 4).coerceIn(4f, 22f)
    val sideTop = headerBottom + max(0f, free - 2 * sideGap) * 0.4f

    /** The game's lane, between the side keys. */
    val lane = min(150f, width / 2 - (left + SIDE_KEY + 14)).let { width / 2 - it..width / 2 + it }

    /** Bars fade out past these, so nothing crosses the title or Play with Friends. */
    val gameTop = headerBottom + 16
    val gameBottom = friendsTop - 14

    /** Where the ball rolls off a bar. */
    val gameTarget = gameTop + (gameBottom - gameTop) * 0.264f

    companion object {
        const val MARGIN = 14f
        const val SETTINGS_KEY = 46f

        /** The bell stands left of Settings, as large. From the menu's right margin to its left edge. */
        const val BELL_GAP = 6f
        const val BELL_LEFT = 2 * SETTINGS_KEY + BELL_GAP
        const val SIDE_KEY = 56f
        const val BOTTOM_KEY = 74f
        const val PLAY_HEIGHT = 86f

        /** A side key with its lip and name. */
        const val SIDE_HEIGHT = SIDE_KEY + 25

        /** "Play with Friends", with its lip and the space down to Play. */
        const val FRIENDS_HEIGHT = 58f
        const val FRIENDS_ROW = FRIENDS_HEIGHT + 26
        const val TITLE_HEIGHT = 152f
        const val BEST_HEIGHT = 20f

        /** The title's largest size: the player stands above it. */
        const val TITLE_LIMIT = 0.86f
        private const val TITLE_SMALLEST = 0.62f
        const val NAME_BAR = 28f
        const val NAME_LIP = 5f

        /** From the top row down to the title, without the ball. */
        private const val UNDER_BALL = NAME_BAR + NAME_LIP + 1

        /** Rings over gems, left of the player. */
        const val PILL_HEIGHT = 30f
        const val PILL_WIDTH = 96f
    }
}

/** Home and the menus are drawn by day or by night: Theme in Settings. */
enum class HomeTime {
    DAY, NIGHT;

    companion object {
        fun of(theme: MenuTheme, systemIsDark: Boolean) = when (theme) {
            MenuTheme.SYSTEM -> if (systemIsDark) NIGHT else DAY
            MenuTheme.LIGHT -> DAY
            MenuTheme.DARK -> NIGHT
        }
    }
}
