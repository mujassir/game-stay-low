package com.mujassir.staylow.ui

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

/** The game's colours. It is always light. */
object Ink {
    val canvas = Color(0xFFF2F0FB)
    val text = Color(0xFF1B1440)
    val softText = Color(0xFF443B70)
    val secondaryText = Color(0xFF2C2457)
    val mutedText = Color(0xFF645C8C)
    val dimText = Color(0xFF6B6392)
    val accent = Color(0xFF7BE01E)
    val accentEdge = Color(0xFF458D08)
    val onAccent = Color(0xFF10220A)

    /** Lime for small icons and text, dark enough to read on white. */
    val accentInk = Color(0xFF3B8206)
    val key = Color.White
    val keyEdge = Color(0xFFC6BFE6)

    /** Face of a big button that can't be tapped yet. */
    val keyOff = Color(0xFFE1DCF2)
    val gold = Color(0xFF946000)
    val gem = Color(0xFF8A1FD6)
    val flame = Color(0xFFD95A05)
    val sky = Color(0xFF0B78B8)
    val glow = Color(0xFFB9A6FF)
    val divider = Color(0xFFDFDAF3)
    val controlTint = Color(0xFF4FAE10)

    val ringGold = Color(1f, .84f, .18f)
    val badge = Color(.90f, .18f, .20f)
    val gameOver = Color(.78f, .18f, .18f)
    val gameOverStroke = Color(.75f, .22f, .22f, .85f)
    val danger = Color(.70f, .16f, .16f, .35f)
    val magnetTimer = badge
    val slowdownTimer = Color(.05f, .55f, .62f)
    val field = Color(0xFFF5F5F0)
}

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
