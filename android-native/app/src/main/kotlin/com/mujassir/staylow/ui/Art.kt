package com.mujassir.staylow.ui

import android.graphics.Bitmap
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.painter.Painter
import com.mujassir.staylow.game.FieldColors
import com.mujassir.staylow.game.FieldText
import com.mujassir.staylow.game.SpriteBrush
import com.mujassir.staylow.game.Sprites
import kotlin.math.PI
import kotlin.math.cos

val FieldInk = Color(FieldColors.ink)
val FieldGreen = Color(FieldColors.green)
val FieldDanger = Color(FieldColors.danger)

/** Draws small pictures of the game with its own pieces. Units are the picture's own points: see [canvas]. */
class Artist(private val text: FieldText) {
    private val brush = SpriteBrush()

    /** Draws [content] in a [width]-point wide canvas that fills this one. */
    inline fun canvas(scope: DrawScope, width: Float, content: DrawScope.() -> Unit) = scope.scale(scope.size.width / width, Offset.Zero) { content() }

    fun sprite(scope: DrawScope, bitmap: Bitmap, x: Float, y: Float, side: Float, degrees: Float = 0f, alpha: Float = 1f) =
        scope.drawIntoCanvas { brush.draw(it.nativeCanvas, bitmap, x, y, side, degrees, alpha) }

    fun ball(scope: DrawScope, x: Float, y: Float, side: Float = 24f, alpha: Float = 1f) = sprite(scope, Sprites.ball, x, y, side, alpha = alpha)

    fun saw(scope: DrawScope, width: Float, bottom: Float, seconds: Double, spins: Boolean) =
        scope.drawIntoCanvas { brush.saw(it.nativeCanvas, width, bottom - 30, bottom, seconds, spins) }

    fun word(scope: DrawScope, text: String, x: Float, y: Float, size: Float, color: Color, alpha: Float = 1f) =
        scope.drawIntoCanvas {
            this.text.draw(it.nativeCanvas, text, x, y, size, android.graphics.Color.argb(color.alpha, color.red, color.green, color.blue), alpha)
        }

    /** A bar around its middle. */
    fun bar(scope: DrawScope, x: Float, y: Float, width: Float, alpha: Float = 1f) {
        val size = Size(width, 12f)
        val at = Offset(x - width / 2, y - 6)
        scope.drawRoundRect(FieldInk.copy(alpha = 0.15f * alpha), at + Offset(0f, 4f), size, CornerRadius(6f))
        scope.drawRoundRect(FieldInk.copy(alpha = alpha), at, size, CornerRadius(6f))
    }

    /** Streaks above a falling ball. */
    fun streaks(scope: DrawScope, x: Float, y: Float, alpha: Float = 1f) {
        for ((dx, top, height) in listOf(Triple(-8f, 0f, 14f), Triple(0f, -13f, 22f), Triple(8f, 0f, 14f))) {
            scope.drawRoundRect(FieldInk.copy(alpha = 0.25f * alpha), Offset(x + dx - 1.5f, y - 7 + top), Size(3f, height), CornerRadius(1.5f))
        }
    }

    fun glyph(scope: DrawScope, painter: Painter, x: Float, y: Float, side: Float, color: Color, alpha: Float = 1f) {
        if (alpha > 0) scope.icon(painter, x, y, side, ColorFilter.tint(color), alpha)
    }

    /** A thumb from above, its tip at ([x], [y]) and leaning [degrees]; [pressed] from 0 to 1. */
    fun thumb(scope: DrawScope, x: Float, y: Float, degrees: Float, pressed: Float) {
        scope.drawCircle(Ink.accent.copy(alpha = 0.47f * pressed), 16 + 4 * pressed, Offset(x, y))
        val alpha = 0.32f + 0.63f * pressed
        scope.withTransform({ rotate(degrees, Offset(x, y)); scale(1 - 0.05f * pressed, 1 - 0.05f * pressed, Offset(x, y)); translate(x, y - 18) }) {
            drawPath(thumbShape, Ink.text.copy(alpha = alpha))
            drawRoundRect(Color.White.copy(alpha = 0.32f * alpha), Offset(-9f, 5f), Size(18f, 19f), CornerRadius(7f))
            drawRoundRect(Color.White.copy(alpha = 0.3f * alpha), Offset(-9f, 50f), Size(18f, 1.8f), CornerRadius(0.9f))
        }
    }

    private companion object {
        /** A broad rounded tip that widens toward the base. */
        val thumbShape = Path().apply {
            arcTo(Rect(-15f, 2f, 15f, 32f), 180f, 180f, true)
            lineTo(16f, 35f)
            lineTo(18.5f, 67f)
            lineTo(20f, 120f)
            lineTo(-20f, 120f)
            lineTo(-18.5f, 67f)
            lineTo(-16f, 35f)
            close()
        }
    }
}

/** Eases 0…1, clamped. */
fun eased(t: Float): Float = (0.5 - 0.5 * cos(PI * t.coerceIn(0f, 1f))).toFloat()

/** 0 to 1 and back over one loop. */
fun swings(t: Float): Float = if (t < 0.5f) eased(t * 2) else 1 - eased((t - 0.5f) * 2)
