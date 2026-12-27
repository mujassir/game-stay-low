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
import kotlin.random.Random

/** Sky, clouds and hills, at Home and behind the other menus. */
@Composable
internal fun HomePlace(colors: HomeColors) {
    val density = LocalDensity.current
    Spacer(
        Modifier.fillMaxSize().drawWithCache {
            val sky = Brush.radialGradient(
                listOf(colors.skyMiddle, colors.sky), Offset(size.width / 2, size.height * 0.42f),
                0.75f * hypot(size.width / 2, size.height * 0.58f),
            )
            val back = hill(size, density.density, middle = 768f, swing = 45f, start = 4.14f, turns = 1.5f)
            val front = hill(size, density.density, middle = 803.5f, swing = 39f, start = 5.24f, turns = 1f)
            val cloud = cloud()
            val random = Random(34)
            val stars = if (!colors.hasStars) emptyList() else List(60) {
                listOf(random.nextFloat() * size.width, random.nextFloat() * size.height * 0.8f, 1.4f + 1.8f * random.nextFloat(), 0.35f + 0.55f * random.nextFloat())
            }
            val width = size.width / density.density
            val height = size.height / density.density
            onDrawBehind {
                drawRect(sky)
                for ((x, y, side, alpha) in stars) drawCircle(Color.White, side / 2 * density.density, Offset(x, y), alpha)
                scale(density.density, Offset.Zero) {
                    for ((x, y, scale, alpha) in listOf(
                        listOf(width - 78, height * 0.275f, 1.25f, 1f),
                        listOf(-22f, height * 0.232f, 1.35f, 1f),
                        listOf(width * 0.246f, height * 0.616f, 0.95f, 0.8f),
                    )) withTransform({ translate(x, y); scale(scale, scale, Offset.Zero) }) { drawPath(cloud, Color.White, alpha * colors.cloud) }
                }
                drawPath(back, colors.hillBack)
                drawPath(front, colors.hillFront)
            }
        },
    )
}

/** The other menus' background: Home's place, with its saw at rest. */
@Composable
internal fun MenuPlace() {
    val colors = if (ink === MenuNight) HomeColors.night else HomeColors.day
    HomePlace(colors)
    Canvas(Modifier.fillMaxSize()) { scale(density, Offset.Zero) { drawSaw(size.width / density, size.height / density, colors, 0f) } }
}

/** Sky, hills, the self-playing game and the saw behind Home. Nothing here is touched, heard or saved. */
@Composable
internal fun HomeScene(layout: HomeLayout, colors: HomeColors, moves: Boolean) {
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
    HomePlace(colors)
    Canvas(Modifier.fillMaxSize()) {
        frame
        scale(density.density, Offset.Zero) {
            drawGame(game, layout, colors)
            drawSaw(layout.width, layout.height, colors, game.seconds * 0.45f)
        }
        for (popup in game.popups) drawPopup(words.getValue(popup.text), popup, colors.popup, density.density)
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

private fun DrawScope.drawGame(game: HomeGame, layout: HomeLayout, colors: HomeColors) {
    // The line at the top that ends a run.
    drawRect(colors.topLine, Offset.Zero, Size(layout.width, 5f))

    for (bar in game.bars) {
        val alpha = min(1f, min((bar.y - layout.gameTop) / 24, (layout.gameBottom - bar.y) / 24))
        if (alpha <= 0) continue
        val at = Offset(bar.x - bar.width / 2, bar.y)
        val size = Size(bar.width, HomeGame.BAR_HEIGHT)
        drawRoundRect(colors.barEdge, at + Offset(0f, 4f), size, CornerRadius(6f), alpha = alpha)
        drawRoundRect(colors.bar, at, size, CornerRadius(6f), alpha = alpha)
        for (ring in bar.rings) if (!ring.isTaken) {
            val center = Offset(ring.x, bar.y - HomeGame.RING_LIFT)
            drawCircle(colors.ringEdge, 6f, center, alpha, Stroke(7f))
            drawCircle(colors.ring, 6f, center, alpha, Stroke(4.6f))
        }
    }

    // Landing squashes the ball against the bar.
    val radius = HomeGame.BALL_RADIUS
    withTransform({
        translate(game.ballX, game.ballY + radius)
        scale(1 + game.squash * 0.22f, 1 - game.squash * 0.25f, Offset.Zero)
    }) {
        drawCircle(colors.ball, radius, Offset(0f, -radius))
        drawCircle(colors.ballEdge, radius, Offset(0f, -radius), style = Stroke(2.4f))
        drawOval(Color.White, Offset(-6.6f, -radius - 7.2f), Size(7.2f, 4.4f), 0.85f)
    }
}

private fun DrawScope.drawPopup(word: TextLayoutResult, popup: HomeGame.Popup, color: Color, dp: Float) =
    drawText(word, color, Offset(popup.x * dp - word.size.width / 2, (popup.y - 5) * dp - word.size.height / 2), popup.alpha.coerceAtLeast(0f))

private val blade = Path().apply {
    for (i in 0 until 11) {
        val angle = i / 11f * 2 * PI.toFloat()
        if (i == 0) moveTo(28f, 0f) else lineTo(28 * cos(angle), 28 * sin(angle))
        lineTo(20.2f * cos(angle + 0.43f), 20.2f * sin(angle + 0.43f))
    }
    close()
}

/** Half sunk in the grass, in its colors. */
private fun DrawScope.drawSaw(width: Float, height: Float, colors: HomeColors, turn: Float) {
    for (i in 0..(width / 48).toInt() + 1) withTransform({
        translate(i * 48f, height - 4)
        rotate((turn + i) * 180 / PI.toFloat(), Offset.Zero)
    }) {
        drawPath(blade, colors.saw)
        drawPath(blade, colors.sawEdge, style = Stroke(1.5f))
        drawCircle(colors.hillFront, 8.4f, Offset.Zero)
    }
}
