package com.mujassir.staylow.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.rememberTextMeasurer
import com.mujassir.staylow.game.HomeGame
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.min
import kotlin.math.sin

/** Sky, hills, the self-playing game and the saw behind Home. Nothing here is touched, heard or saved. */
@Composable
internal fun HomeScene(layout: HomeLayout, moves: Boolean) {
    val game = remember(layout) { HomeGame(layout.lane, layout.height, layout.gameTarget) }
    var frame by remember { mutableLongStateOf(0L) }
    // Frames stop coming while the app is in the background.
    LaunchedEffect(game, moves) {
        var last = 0L
        while (moves) withFrameNanos { now ->
            if (last != 0L) game.advance((now - last) / 1e9f)
            last = now
            frame = now
        }
    }
    val measurer = rememberTextMeasurer()
    val density = LocalDensity.current
    val words = remember(density) { listOf("+25", "+100").associateWith { measurer.measure(it, Type.label(14), density = density) } }
    Spacer(
        Modifier.fillMaxSize().drawWithCache {
            val sky = Brush.radialGradient(
                listOf(Color(0xFFD9F6FF), Color(0xFF8FE0FF)), Offset(size.width / 2, size.height * 0.42f),
                0.75f * hypot(size.width / 2, size.height * 0.58f),
            )
            val back = hill(size, density.density, middle = 768f, swing = 45f, start = 4.14f, turns = 1.5f)
            val front = hill(size, density.density, middle = 803.5f, swing = 39f, start = 5.24f, turns = 1f)
            val cloud = cloud()
            onDrawBehind {
                drawRect(sky)
                scale(density.density, Offset.Zero) {
                    for ((x, y, scale, alpha) in listOf(
                        listOf(layout.width - 78, layout.height * 0.275f, 1.25f, 0.95f),
                        listOf(-22f, layout.height * 0.232f, 1.35f, 0.95f),
                        listOf(layout.width * 0.246f, layout.height * 0.616f, 0.95f, 0.75f),
                    )) withTransform({ translate(x, y); scale(scale, scale, Offset.Zero) }) { drawPath(cloud, Color.White, alpha) }
                }
                drawPath(back, Color(0xFF7FD66B))
                drawPath(front, Color(0xFF55B848))
            }
        },
    )
    Canvas(Modifier.fillMaxSize()) {
        frame
        scale(density.density, Offset.Zero) {
            drawGame(game, layout)
            drawSaw(layout, game.seconds * 3)
        }
        for (popup in game.popups) drawPopup(words.getValue(popup.text), popup, density.density)
    }
}

/** A wave across the bottom. [middle] and [swing] are the drawing's, on a screen 844 high. */
private fun hill(size: Size, dp: Float, middle: Float, swing: Float, start: Float, turns: Float) = Path().apply {
    moveTo(0f, size.height)
    for (i in 0..60) {
        val share = i / 60f
        lineTo(size.width * share, size.height + (middle - 844 + swing * sin(start + share * turns * 2 * PI.toFloat())) * dp)
    }
    lineTo(size.width, size.height)
    close()
}

private fun cloud() = Path().apply {
    addOval(Rect(0f, 12f, 28f, 40f))
    addOval(Rect(12f, 0f, 50f, 38f))
    addOval(Rect(43f, 10f, 73f, 40f))
    addRect(Rect(14f, 24f, 58f, 40f))
}

private fun DrawScope.drawGame(game: HomeGame, layout: HomeLayout) {
    // The line at the top that ends a run.
    drawRect(Color(0xFFE3263A), Offset.Zero, Size(layout.width, 5f))

    for (bar in game.bars) {
        val alpha = min(1f, min((bar.y - layout.gameTop) / 24, (layout.gameBottom - bar.y) / 24))
        if (alpha <= 0) continue
        val at = Offset(bar.x - bar.width / 2, bar.y)
        val size = Size(bar.width, HomeGame.BAR_HEIGHT)
        drawRoundRect(Color(0xFF5FB4DC), at + Offset(0f, 4f), size, CornerRadius(6f), alpha = alpha)
        drawRoundRect(Ink.text, at, size, CornerRadius(6f), alpha = alpha)
        for (ring in bar.rings) if (!ring.isTaken) {
            val center = Offset(ring.x, bar.y - HomeGame.RING_LIFT)
            drawCircle(Color(0xFF9A5B00), 6f, center, alpha, Stroke(7f))
            drawCircle(Color(0xFFFFC71F), 6f, center, alpha, Stroke(4.6f))
        }
    }

    // Landing squashes the ball against the bar.
    val radius = HomeGame.BALL_RADIUS
    withTransform({
        translate(game.ballX, game.ballY + radius)
        scale(1 + game.squash * 0.22f, 1 - game.squash * 0.25f, Offset.Zero)
    }) {
        drawCircle(Color(0xFFFF5A1F), radius, Offset(0f, -radius))
        drawCircle(HomeInk, radius, Offset(0f, -radius), style = Stroke(2.4f))
        drawOval(Color.White, Offset(-6.6f, -radius - 7.2f), Size(7.2f, 4.4f), 0.85f)
    }
}

private fun DrawScope.drawPopup(word: TextLayoutResult, popup: HomeGame.Popup, dp: Float) =
    drawText(word, Ink.text, Offset(popup.x * dp - word.size.width / 2, (popup.y - 5) * dp - word.size.height / 2), popup.alpha.coerceAtLeast(0f))

private val blade = Path().apply {
    for (i in 0 until 11) {
        val angle = i / 11f * 2 * PI.toFloat()
        if (i == 0) moveTo(18f, 0f) else lineTo(18 * cos(angle), 18 * sin(angle))
        lineTo(13 * cos(angle + 0.43f), 13 * sin(angle + 0.43f))
    }
    close()
}

private fun DrawScope.drawSaw(layout: HomeLayout, turn: Float) {
    val base = layout.height - 14
    for (i in 0..(layout.width / 30).toInt() + 1) withTransform({
        translate(i * 30f, base)
        rotate((turn + i * 30) * 180 / PI.toFloat(), Offset.Zero)
    }) {
        drawPath(blade, Color(0xFFCFD4E6))
        drawPath(blade, HomeInk, style = Stroke(2f))
    }
    drawRect(Color(0xFFC91F2C), Offset(0f, base), Size(layout.width, 14f))
    val stripes = Path()
    for (i in 0..(layout.width / 28).toInt() + 1) {
        val x = i * 28f - 14
        stripes.moveTo(x, layout.height)
        stripes.lineTo(x + 14, base)
        stripes.lineTo(x + 28, base)
        stripes.lineTo(x + 14, layout.height)
        stripes.close()
    }
    drawPath(stripes, Color(0xFF7D0D18))
}
