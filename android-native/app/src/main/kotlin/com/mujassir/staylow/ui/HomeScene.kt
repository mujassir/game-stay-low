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
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.rememberTextMeasurer
import com.mujassir.staylow.game.HomeGame
import kotlin.math.PI
import kotlin.math.hypot
import kotlin.math.min
import kotlin.math.sin
import kotlin.random.Random

/** Sky, clouds, hills and bushes, at Home and behind the other menus. */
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
                    )) withTransform({ translate(x, y); scale(scale, scale, Offset.Zero) }) {
                        if (!colors.hasStars) translate(0f, 3f) { drawPath(cloud, Color(0xFFB4DFF5), alpha * colors.cloud * 0.8f) }
                        drawPath(cloud, Color.White, alpha * colors.cloud)
                    }
                }
                hill(back, 768f, 45f, colors.hillBack, colors.crest)
                hill(front, 803.5f, 39f, colors.hillFront, colors.crest)
                scale(density.density, Offset.Zero) {
                    bush(24f, height - 24, 0.95f, colors)
                    bush(width * 0.52f, height - 8, 0.8f, colors)
                    bush(width - 22, height - 30, 1.05f, colors)
                }
            }
        },
    )
}

/** The other menus' background: Home's place. */
@Composable
internal fun MenuPlace() = HomePlace(if (ink === MenuNight) HomeColors.night else HomeColors.day)

/** Sky, hills and the self-playing game behind Home. Nothing here is touched, heard or saved. */
@Composable
internal fun HomeScene(layout: HomeLayout, colors: HomeColors, moves: Boolean) {
    val game = remember(layout) { HomeGame(layout.lane, layout.height, layout.gameTarget) }
    var frame by remember { mutableLongStateOf(0L) }
    // Frames stop coming while the app is in the background.
    val fps = LocalGame.current.graphics.pictureFrames
    LaunchedEffect(game, moves, fps) {
        var last = 0L
        if (moves) eachFrame(fps) { now ->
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
        val round = CornerRadius(size.height / 2)
        drawRoundRect(colors.barEdge, at + Offset(0f, 3.5f), size, round, alpha = alpha)
        drawRoundRect(colors.bar, at, size, round, alpha = alpha)
        drawRoundRect(Color.White, at + Offset(6f, 2f), Size((size.width - 14).coerceAtLeast(0f), 2.5f), CornerRadius(1.25f), alpha = alpha * 0.4f)
        drawRoundRect(Color.White, at, size, round, Stroke(1.3f), alpha * 0.75f)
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
        val shade = Brush.radialGradient(listOf(Color(0xFFFFB37A), colors.ball, colors.ballEdge), Offset(-radius * 0.3f, -radius * 1.45f), radius * 1.6f)
        drawCircle(shade, radius, Offset(0f, -radius))
        drawOval(Color.White, Offset(-6.6f, -radius - 7.2f), Size(7.2f, 4.4f), 0.85f)
    }
}

private fun DrawScope.drawPopup(word: TextLayoutResult, popup: HomeGame.Popup, color: Color, dp: Float) =
    drawText(word, color, Offset(popup.x * dp - word.size.width / 2, (popup.y - 5) * dp - word.size.height / 2), popup.alpha.coerceAtLeast(0f))

/** A hill in two tones with a light line along its crest. */
private fun DrawScope.hill(path: Path, middle: Float, swing: Float, tones: List<Color>, crest: Color) {
    val dp = density
    val top = size.height + (middle - 844 - swing) * dp
    drawPath(path, Brush.verticalGradient(tones, top, top + (swing * 2 + 20) * dp))
    // Its other sides are off the screen's edge or under the bushes.
    drawPath(path, crest, style = Stroke(2.5f * dp))
}

private fun DrawScope.bush(x: Float, y: Float, scale: Float, colors: HomeColors) = withTransform({ translate(x, y); scale(scale, scale, Offset.Zero) }) {
    for ((center, radius) in listOf(Offset(-17f, 7f) to 11f, Offset(17f, 7f) to 11f, Offset.Zero to 17f)) {
        drawCircle(Brush.radialGradient(colors.bush, center - Offset(radius * 0.24f, radius * 0.5f), radius * 1.6f), radius, center)
    }
}
