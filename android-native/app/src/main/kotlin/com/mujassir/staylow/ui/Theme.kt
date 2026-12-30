package com.mujassir.staylow.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.PlatformTextStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.unit.sp
import com.mujassir.staylow.GameModel
import com.mujassir.staylow.R

/** The colours of the playfield, the level map and what is over a run. Always light. The menus have [MenuDay] and [MenuNight]. */
open class Palette(
    val canvas: Color = Color(0xFFF2F0FB),
    val text: Color = Color(0xFF1B1440),
    val softText: Color = Color(0xFF443B70),
    val secondaryText: Color = Color(0xFF2C2457),
    val mutedText: Color = Color(0xFF645C8C),
    val dimText: Color = Color(0xFF6B6392),
    val accent: Color = Color(0xFF7BE01E),
    val accentEdge: Color = Color(0xFF458D08),
    val onAccent: Color = Color(0xFF10220A),
    /** For small icons and text, dark enough to read on a card. */
    val accentInk: Color = Color(0xFF3B8206),
    val key: Color = Color.White,
    val keyEdge: Color = Color(0xFFC6BFE6),
    /** Face of a big button that can't be tapped yet. */
    val keyOff: Color = Color(0xFFE1DCF2),
    val card: Color = Color.White,
    val cardEdge: Color = Color.White,
    /** A sunken place on a card. */
    val well: Color = Color.White,
    val gold: Color = Color(0xFF946000),
    val gem: Color = Color(0xFF8A1FD6),
    val flame: Color = Color(0xFFD95A05),
    val sky: Color = Color(0xFF0B78B8),
    val glow: Color = Color(0xFFB9A6FF),
    val divider: Color = Color(0xFFDFDAF3),
    val controlTint: Color = Color(0xFF4FAE10),
    val gameOver: Color = Color(.78f, .18f, .18f),
    val track: Color = divider,
    /** A bar's empty part, like the level map's road, with its dotted line. */
    val road: Color = divider,
    val roadEdge: Color = divider,
    val roadLine: Color = Color.Transparent,
    val pill: Color = Color.White,
    /** White rims, raised titles and the game's ball on bars and switches: MenuLook. */
    val isOutlined: Boolean = false,
    /** Around cards in the menus. */
    val rim: Color = Color.White,
    /** The box behind a team, a step away from the page's own sky, and its lip. What's written on it is [text]. */
    val team: Color = Color(0xFF6CC3EE),
    val teamEdge: Color = Color(0xFF3587B5),
    /** In text fields. */
    val cursor: Color = Color(0xFF1B1440),
) {
    val ringGold = Color(1f, .84f, .18f)
    val badge = Color(.90f, .18f, .20f)
    val gameOverStroke = Color(.75f, .22f, .22f, .85f)
    val danger = Color(.70f, .16f, .16f, .35f)
    val magnetTimer = badge
    val slowdownTimer = Color(.05f, .55f, .62f)
    val shieldTimer = Color(.07f, .52f, .22f)
    val field = Color(0xFFF5F5F0)
}

object Ink : Palette()

/** The menus by day, after Home. */
object MenuDay : Palette(
    canvas = Color(0xFF8FE0FF), softText = Color(0xFF3A3456), secondaryText = Color(0xFF3A3456), mutedText = Color(0xFF4F4A6B), dimText = Color(0xFF4F4A6B),
    accent = Color(0xFFFFD21F), accentEdge = Color(0xFFB87700), onAccent = Color(0xFF1B1440), accentInk = Color(0xFF2C7A12),
    key = Color(0xFFF1F5FD), keyEdge = Color(0xFFA3B2CE), keyOff = Color(0xFFE3E9F2), cardEdge = Color(0xFFDCE6F2), well = Color(0xFFE6F1FA),
    gold = Color(0xFF8F5B00), flame = Color(0xFFC24E00), sky = Color(0xFF0B6CA6), divider = Color(0xFFDCE6F2), controlTint = Color(0xFF3E8F1C),
    gameOver = Color(0xFFC21F2B), track = Color(0xFFCFE3F1), road = Color(0xFFFFF4DC), roadEdge = Color(0xFFD9BE8E), roadLine = Color(0xFFCDAE78), isOutlined = true,
)

/** The menus at night. Their keys stay white: what's on a key has the colours of [MenuDay]. */
object MenuNight : Palette(
    canvas = Color(0xFF121A52), text = Color.White, softText = Color(0xFFE4E8FF), secondaryText = Color(0xFFE4E8FF), mutedText = Color(0xFFC5CDF5),
    dimText = Color(0xFFC5CDF5), accent = Color(0xFFFFD21F), accentEdge = Color(0xFFB87700), onAccent = Color(0xFF1B1440), accentInk = Color(0xFF8CEB5C),
    key = Color(0xFFF1F5FD), keyEdge = Color(0xFFA3B2CE), keyOff = Color(0xFFC3CDDD), card = Color(0xFF26317D), cardEdge = Color(0xFF3D4A9E), well = Color(0xFF1B2464),
    gold = Color(0xFFFFD62E), gem = Color(0xFFDDB0FF), flame = Color(0xFFFFA15C), sky = Color(0xFF7FD4FF), divider = Color(0xFF3D4A9E),
    controlTint = Color(0xFF8CEB5C), gameOver = Color(0xFFFF9A9F), track = Color(0xFF4D5FB4), road = Color(0xFF3A489B), roadEdge = Color(0xFF5E70C9), roadLine = Color(0xFF7382D6), pill = Color(0xFF1B1440),
    isOutlined = true, rim = Color(0xFF7483D6), team = Color(0xFF4354AE), teamEdge = Color(0xFF25307A), cursor = Color(0xFFFFD21F),
)

val LocalInk = staticCompositionLocalOf<Palette> { Ink }

/** The colours here: the menus' or the game's. */
val ink: Palette
    @Composable @ReadOnlyComposable get() = LocalInk.current

object Type {
    val display = FontFamily(Font(R.font.archivo_display, FontWeight.Black))
    val body = FontFamily(
        Font(R.font.archivo_medium, FontWeight.Medium),
        Font(R.font.archivo_semibold, FontWeight.SemiBold),
        Font(R.font.archivo_bold, FontWeight.Bold),
        Font(R.font.archivo_heavy, FontWeight.ExtraBold),
    )

    private val centred = TextStyle(
        platformStyle = PlatformTextStyle(includeFontPadding = false),
        lineHeightStyle = LineHeightStyle(LineHeightStyle.Alignment.Center, LineHeightStyle.Trim.None),
        // Digits of equal width, so changing numbers don't wobble.
        fontFeatureSettings = "tnum",
    )

    /** Wide and heavy: the logo, titles and buttons. */
    fun display(size: Int) = centred.copy(fontFamily = display, fontWeight = FontWeight.Black, fontSize = size.sp, lineHeight = (size * 1.15f).sp)

    /** Tile labels and counters. */
    fun label(size: Int) = text(size, FontWeight.ExtraBold)
    fun text(size: Int, weight: FontWeight = FontWeight.Medium) =
        centred.copy(fontFamily = body, fontWeight = weight, fontSize = size.sp, lineHeight = (size * 1.3f).sp)
}

val LocalGame = staticCompositionLocalOf<GameModel> { error("No game") }
