package com.mujassir.staylow.ui

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.State
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.R
import com.mujassir.staylow.progression.Hearts
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.sin

// How to Play's pictures that aren't play: stars, hearts, the Forge and the kinds of game.

/** 0 to 1 over and over; [still] with reduced motion. */
@Composable
private fun looping(millis: Int, still: Float): State<Float> = if (LocalGame.current.reduceMotion) remember { mutableFloatStateOf(still) } else {
    rememberInfiniteTransition(label = "picture").animateFloat(0f, 1f, infiniteRepeatable(tween(millis, easing = LinearEasing), RepeatMode.Restart), label = "picture")
}

/** [time] from [start] to [end] as 0 to 1, eased. */
private fun ease(time: Float, start: Float, end: Float): Float {
    val share = ((time - start) / (end - start)).coerceIn(0f, 1f)
    return share * share * (3 - 2 * share)
}

/** Up past its size and back, as something lands: 0 before [at], 1 after. */
private fun popped(time: Float, at: Float): Float {
    val share = ((time - at) / 0.07f).coerceIn(0f, 1f)
    return if (share == 0f) 0f else share + 0.45f * wave(share / 2)
}

/** A sine wave, once from 0 to 1. */
private fun wave(share: Float) = sin(share * 2 * PI).toFloat()

private val heartRed = Color(0xFFF0384A)

/** A rimmed heart in the middle, [side] wide and red up to [fill]. */
private fun DrawScope.heart(painter: Painter, side: Float, fill: Float, empty: Color, grown: Float = 1f) {
    // Always drawn at one size and scaled: a painter keeps one picture, so a second size in the same frame spoils the first.
    fun part(width: Float, color: Color) = scale(width / side) { icon(painter, center.x, center.y, side, ColorFilter.tint(color)) }
    part(side + 5.dp.toPx(), Color(0xFFB3202F))
    part(side, empty)
    if (fill > 0) clipRect(0f, center.y + side / 2 - side * fill, size.width, size.height) { part(side * grown, heartRed) }
}

@Composable
internal fun ModeIcon(mode: HowToLesson) {
    val time by looping(if (mode == HowToLesson.SPRINT) 4_000 else 2_400, 0.6f)
    val color = when (mode) {
        HowToLesson.SPRINT -> Color(0xFFD6F0FF)
        HowToLesson.TAG_TEAM -> Color(0xFFFFD9DD)
        else -> Color(0xFFFFEFB3)
    }
    val heart = painterResource(R.drawable.ic_favorite)
    val drawn = when (mode) {
        // The hand goes round.
        HowToLesson.SPRINT -> Modifier.drawBehind {
            val dp = 1.dp.toPx()
            drawCircle(Color(0xFF1C5FC4), 17 * dp)
            drawCircle(Color.White, 14 * dp)
            drawArc(Color(0xFF5AB8F5), -90f, 360 * time, true, center - Offset(12 * dp, 12 * dp), Size(24 * dp, 24 * dp))
            rotate(360 * time) { drawRoundRect(HomeInk, center - Offset(1.5f * dp, 11.5f * dp), Size(3 * dp, 13 * dp), CornerRadius(1.5f * dp)) }
            drawRoundRect(Color(0xFF1C5FC4), center - Offset(5 * dp, 22 * dp), Size(10 * dp, 4 * dp), CornerRadius(1.5f * dp))
        }
        // Fills with the partner's rings, then beats.
        HowToLesson.TAG_TEAM -> Modifier.drawBehind {
            val beat = if (time > 0.65f) 1 + 0.18f * max(0f, wave((time - 0.65f) / 0.35f)) else 1f
            scale(beat) { heart(heart, 28.dp.toPx(), 0.1f + 0.8f * ease(time, 0.05f, 0.65f), Color(0xFFF2B8BE)) }
        }
        else -> Modifier
    }
    Box(Modifier.size(54.dp).menuBox(color, color, 15, 0, 0f).then(drawn).clearAndSetSemantics {}, Alignment.Center) {
        if (mode == HowToLesson.SURVIVE) {
            MenuIcon(R.drawable.ic_menu_crown, 28, Modifier.graphicsLayer { rotationZ = 7 * wave(time); translationY = -2.dp.toPx() * abs(wave(time)) })
        }
    }
}

/** The stars come in one by one, each with what it takes. */
@Composable
internal fun StarsPicture() {
    val time = looping(5_000, 0.8f)
    Column(
        Modifier.fillMaxWidth().background(PictureSky).padding(14.dp).clearAndSetSemantics {
            contentDescription = "One star: finish the level. Two: collect half the rings. Three: 60 to 75 percent, with no resume."
        }.graphicsLayer { alpha = 1 - ease(time.value, 0.95f, 1f) * 0.6f },
        verticalArrangement = Arrangement.spacedBy(9.dp),
    ) {
        for ((row, text) in listOf("Finish the level", "Collect half the rings", "60 to 75%, no resume").withIndex()) {
            Row(horizontalArrangement = Arrangement.spacedBy(5.dp), verticalAlignment = Alignment.CenterVertically) {
                for (place in 0..2) Box {
                    MenuIcon(R.drawable.ic_menu_star_off, 27)
                    if (place <= row) {
                        MenuIcon(R.drawable.ic_menu_star, 27, Modifier.graphicsLayer {
                            val grown = popped(time.value, 0.06f + 0.24f * row + 0.045f * place)
                            scaleX = grown
                            scaleY = grown
                        })
                    }
                }
                Label(text, Type.label(14), Modifier.padding(start = 6.dp), MenuText, TextAlign.Start, shrinkTo = 0.7f)
            }
        }
    }
}

/** A try takes a heart, and the clock brings it back. */
@Composable
internal fun HeartsPicture() {
    val time = looping(5_000, 0.3f)
    val painter = painterResource(R.drawable.ic_favorite)
    val minutes by remember(time) {
        derivedStateOf { if (time.value > 0.12f && time.value < 0.8f) max(1, ceil(20 * (1 - ease(time.value, 0.25f, 0.8f))).toInt()) else null }
    }
    Row(
        Modifier.fillMaxWidth().height(96.dp).background(PictureSky).clearAndSetSemantics {},
        Arrangement.spacedBy(10.dp, Alignment.CenterHorizontally), Alignment.CenterVertically,
    ) {
        for (place in 0 until Hearts.MAX) {
            val isLast = place == Hearts.MAX - 1
            Box(Modifier.size(38.dp).drawBehind {
                val now = time.value
                val isLost = isLast && now > 0.12f && now < 0.8f
                heart(painter, 29.dp.toPx(), if (isLost) 0f else 1f, Color(0xFFF6C9CE), if (isLast && now >= 0.8f) popped(now, 0.8f).coerceAtMost(1f) else 1f)
            }, Alignment.Center) {
                if (isLast) minutes?.let { Label("$it min", Type.label(11), Modifier.offset(y = 29.dp), MenuText, lines = 1) }
            }
        }
    }
}

/** Rings go into the fire and gems come out. */
@Composable
internal fun ForgePicture(modifier: Modifier = Modifier, isSmall: Boolean = false) {
    val time = looping(3_200, 0.75f)
    val flame = painterResource(R.drawable.ic_menu_flame)
    val ring = painterResource(R.drawable.ic_home_ring)
    val gem = painterResource(R.drawable.ic_home_gem)
    Spacer(
        modifier.fillMaxWidth().background(PictureSky).clipToBounds().clearAndSetSemantics {}.drawBehind {
            val now = time.value
            val unit = 1.dp.toPx() * if (isSmall) 0.62f else 1f
            val middle = Offset(size.width / 2, size.height * 0.56f)
            val leap = 0.2f * max(0f, 1 - abs(now - 0.56f) * 14)
            scale(1 + 0.05f * wave(now * 4), 1 + 0.09f * wave(now * 3) + leap, middle + Offset(0f, 37 * unit)) { picture(flame, middle.x, middle.y, 74 * unit) }
            for (i in 0..4) {
                val share = ease(now, 0.04f + 0.07f * i, 0.28f + 0.07f * i)
                if (share <= 0 || share >= 1) continue
                picture(ring, 26 * unit + (middle.x - 26 * unit) * share, middle.y - 14 * unit - wave(share / 2) * 34 * unit, 26 * unit, 1 - 0.5f * share)
            }
            val out = ease(now, 0.56f, 0.74f)
            if (out > 0) {
                picture(
                    gem, middle.x + (size.width - 40 * unit - middle.x) * out, middle.y - 10 * unit - wave(out / 2) * 30 * unit, 36 * unit, 0.4f + 0.6f * out,
                    1 - ease(now, 0.94f, 1f),
                )
            }
        },
    )
}

/** Scaled, not drawn at another size, for the same reason as [heart]. */
private fun DrawScope.picture(painter: Painter, x: Float, y: Float, side: Float, grown: Float = 1f, alpha: Float = 1f) =
    scale(grown, Offset(x, y)) { translate(x - side / 2, y - side / 2) { with(painter) { draw(Size(side, side), alpha) } } }
