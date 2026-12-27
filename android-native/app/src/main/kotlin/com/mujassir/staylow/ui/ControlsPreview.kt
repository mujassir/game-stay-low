package com.mujassir.staylow.ui

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.R
import com.mujassir.staylow.progression.ControlStyle
import com.mujassir.staylow.progression.Settings
import com.mujassir.staylow.progression.SlideArea

private const val WIDTH = 360f
private const val HEIGHT = 150f

/** A small looping picture of the chosen controls. */
@Composable
fun ControlsPreview(settings: Settings, modifier: Modifier = Modifier) {
    val game = LocalGame.current
    val left = painterResource(R.drawable.ic_arrow_back)
    val right = painterResource(R.drawable.ic_arrow_forward)
    val time = if (game.reduceMotion) null else {
        rememberInfiniteTransition(label = "controls").animateFloat(0f, 1f, infiniteRepeatable(tween(2_400, easing = LinearEasing)), label = "controls")
    }
    val two = settings.controls == ControlStyle.TWO_THUMBS
    val spoken = if (two) "Hold the left or right half of the screen to roll the ball that way." else "Slide one thumb left or right and the ball follows."
    Box(
        modifier
            .fillMaxWidth()
            .aspectRatio(WIDTH / HEIGHT)
            .clip(RoundedCornerShape(16.dp))
            .border(3.dp, MenuDay.text, RoundedCornerShape(16.dp))
            .semantics { contentDescription = spoken }
            .drawBehind {
                val t = time?.value ?: 0.2f
                drawRect(MenuDay.field)
                game.artist.canvas(this, WIDTH) {
                    if (two) twoThumbs(game.artist, t, left, right) else oneThumb(game.artist, t, settings, left, right)
                    drawRect(FieldDanger, size = Size(WIDTH, 7f))
                }
            },
    )
}

private fun DrawScope.twoThumbs(art: Artist, t: Float, leftArrow: Painter, rightArrow: Painter) {
    // Hold left, cross over, hold right, then back as the loop restarts.
    val right = if (t < 0.75f) eased((t - 0.42f) / 0.12f) else 1 - eased((t - 0.92f) / 0.08f)
    val left = 1 - right
    drawRect(MenuDay.accent.copy(alpha = 0.24f * left), size = Size(WIDTH / 2, HEIGHT))
    drawRect(MenuDay.accent.copy(alpha = 0.24f * right), Offset(WIDTH / 2, 0f), Size(WIDTH / 2, HEIGHT))
    drawRoundRect(FieldInk.copy(alpha = 0.18f), Offset(179f, 26f), Size(2f, 100f), CornerRadius(1f))
    art.bar(this, 180f, 92f, 230f)
    art.ball(this, 110 + 140 * right, 75f, 22f)
    art.glyph(this, leftArrow, 74f, 74f, 20f, MenuDay.accentInk, left)
    art.glyph(this, rightArrow, 286f, 74f, 20f, MenuDay.accentInk, right)
    art.thumb(this, 66f, 118f, 32f, left)
    art.thumb(this, 294f, 118f, -32f, right)
}

private fun DrawScope.oneThumb(art: Artist, t: Float, settings: Settings, leftArrow: Painter, rightArrow: Painter) {
    val strip = settings.slideArea == SlideArea.THUMB_STRIP
    val stripTop = 98f
    val thumbY = if (strip) stripTop + 20 else 118f
    val barY = if (strip) 62f else 72f
    val thumbX = 120 + 120 * swings(t)
    val ballX = 110 + 140 * swings((t + 0.96f) % 1)
    val goingRight = t < 0.5f
    if (strip) {
        drawRect(MenuDay.keyEdge.copy(alpha = 0.45f), Offset(0f, stripTop), Size(WIDTH, HEIGHT - stripTop))
        drawRect(FieldInk.copy(alpha = 0.12f), Offset(0f, stripTop), Size(WIDTH, 1.5f))
    }
    drawRoundRect(FieldInk.copy(alpha = 0.15f), Offset(80f, thumbY - 1), Size(200f, 2f), CornerRadius(1f))
    val buttons = when {
        strip && settings.buttonsOnRight -> listOf(Offset(302f, thumbY), Offset(330f, thumbY))
        strip -> listOf(Offset(30f, thumbY), Offset(58f, thumbY))
        settings.buttonsOnRight -> listOf(Offset(330f, 100f), Offset(330f, 127f))
        else -> listOf(Offset(30f, 100f), Offset(30f, 127f))
    }
    for (button in buttons) {
        drawCircle(MenuDay.key, 11f, button)
        drawCircle(MenuDay.keyEdge, 10f, button, style = Stroke(2f))
    }
    art.bar(this, 180f, barY, 230f)
    art.ball(this, ballX, barY - 17, 22f)
    art.glyph(this, if (goingRight) rightArrow else leftArrow, thumbX + if (goingRight) 30 else -30, thumbY, 20f, MenuDay.accentInk, 0.9f)
    art.thumb(this, thumbX, thumbY, -28f, 1f)
}
