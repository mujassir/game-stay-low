package com.mujassir.staylow.ui

import androidx.annotation.DrawableRes
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Fill
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import com.mujassir.staylow.R
import kotlin.math.max
import kotlin.math.min

// The menus' look, after Home: ink outlines, raised letters, and the game's ball on every bar and
// switch. Design: Docs/menu-redesign.md. The shared parts use these where `Palette.isOutlined`.

/** Dark words on anything light, day and night. */
internal val MenuText = Color(0xFF1B1440)

/** An outlined box with a lip along its bottom, all inside [size]. [sunk] goes from 0 to 1 while pressed. Lengths are in dp. */
internal fun DrawScope.menuBox(
    fill: Color, edge: Color, radius: Float = 18f, depth: Float = 5f, shine: Float = 0.42f, sunk: Float = 0f, line: Float = 3f,
    topLeft: Offset = Offset.Zero, size: Size = this.size,
) {
    val px = 1.dp.toPx()
    val inner = CornerRadius(max(2f, min(radius, min(size.width, size.height) / 2 / px) - line) * px)
    drawRoundRect(HomeInk, topLeft, size, CornerRadius(min(radius * px, size.minDimension / 2)))
    val at = topLeft + Offset(line * px, line * px)
    val room = Size(size.width - 2 * line * px, size.height - 2 * line * px)
    if (room.width <= 0 || room.height <= depth * px) return
    drawRoundRect(edge, at, room, inner)
    val face = Rect(at + Offset(0f, (depth - 1).coerceAtLeast(0f) * sunk * px), Size(room.width, room.height - depth * px))
    drawRoundRect(fill, face.topLeft, face.size, inner)
    if (shine <= 0) return
    // The shine is what shows of a light face above a lower one.
    drawRoundRect(Color.White.copy(alpha = shine), face.topLeft, face.size, inner)
    clipPath(Path().apply { addRoundRect(RoundRect(face, inner)) }) { drawRoundRect(fill, face.topLeft + Offset(0f, line * px), face.size, inner) }
}

internal fun Modifier.menuBox(fill: Color, edge: Color, radius: Int = 18, depth: Int = 5, shine: Float = 0.42f) =
    drawBehind { menuBox(fill, edge, radius.toFloat(), depth.toFloat(), shine) }

/** One of the menus' drawn icons: Docs/menu-redesign/icons, or Home's. */
@Composable
fun MenuIcon(@DrawableRes icon: Int, size: Int, modifier: Modifier = Modifier) = Image(painterResource(icon), null, modifier.size(size.dp))

// MARK: - Titles

/** A title's light top, main colour and side. */
enum class TitleTint(light: Long, main: Long, edge: Long) {
    BLUE(0xFF8CC4FF, 0xFF1466D8, 0xFF0A3A86), PINK(0xFFFF9AD2, 0xFFE0389A, 0xFF8A1459), BROWN(0xFFFFC58A, 0xFFE07B2A, 0xFF8A4312),
    GOLD(0xFFFFE27A, 0xFFF7B500, 0xFFA86A00), SKY(0xFF9BE2FF, 0xFF17A2E6, 0xFF0A5F8F), RED(0xFFFF9A9F, 0xFFE23A45, 0xFF841019),
    ORANGE(0xFFFFC98F, 0xFFFF8A1F, 0xFFA84E00), FIRE(0xFFFFD27A, 0xFFFF6A1F, 0xFF9A2B00), GREEN(0xFFA8F07E, 0xFF3CC24A, 0xFF176B2B);

    val light = Color(light)
    val main = Color(main)
    val edge = Color(edge)
}

/** Raised letters with an ink outline, like Home's STAY LOW. Shrinks to the width it gets. */
@Composable
fun RaisedTitle(text: String, size: Int, tint: TitleTint, modifier: Modifier = Modifier) = BoxWithConstraints(
    modifier.clearAndSetSemantics { this.text = AnnotatedString(text); heading() }, contentAlignment = Alignment.Center,
) {
    val measurer = rememberTextMeasurer()
    val density = LocalDensity.current
    val letters = remember(text, size, density) {
        measurer.measure(text.uppercase(), Type.display(size).copy(letterSpacing = 0.02.em), softWrap = false, maxLines = 1, density = density)
    }
    val unit = with(density) { size.dp.toPx() } * density.fontScale
    val outline = unit * 0.25f
    val depth = unit * 0.16f
    // Room for the outline, without the empty lines above and below capitals.
    val trim = unit * 0.1f
    val width = letters.size.width + outline
    val height = letters.size.height + outline + depth - 2 * trim
    val fit = min(1f, constraints.maxWidth / width)
    Spacer(
        with(density) { Modifier.size((width * fit).toDp(), (height * fit).toDp()) }.drawBehind {
            scale(fit, Offset.Zero) {
                val at = Offset(outline / 2, outline / 2 - trim)
                val stroke = Stroke(outline, join = StrokeJoin.Round)
                for (i in 0..3) drawText(letters, HomeInk, at + Offset(0f, depth * i / 3), drawStyle = stroke)
                var y = depth
                while (y > 0) {
                    drawText(letters, tint.edge, at + Offset(0f, y), drawStyle = Fill)
                    y -= 1.dp.toPx()
                }
                drawText(letters, Brush.verticalGradient(listOf(tint.light, tint.main), letters.size.height * 0.26f, letters.size.height * 0.74f), at, drawStyle = Fill)
            }
        },
    )
}

// MARK: - Bars and switches

private val barFill = Color(0xFFFFC71F)
private val barEdge = Color(0xFFE09A00)

/** The game's bar filled up to [share], along the bottom of the box. */
internal fun DrawScope.ballBar(share: Float, height: Float, colors: Palette) {
    val tall = height.dp.toPx()
    val top = size.height - tall
    fun bar(width: Float, fill: Color, edge: Color) {
        drawRoundRect(edge, Offset(0f, top), Size(width, tall), CornerRadius(tall))
        drawRoundRect(fill, Offset(0f, top), Size(width, tall - 3.5.dp.toPx()), CornerRadius(tall))
    }
    bar(size.width, colors.track, colors.trackEdge)
    if (share > 0) bar(max(tall, size.width * share), barFill, barEdge)
}

/** The game's bar filled up to its ball. */
@Composable
fun BallTrack(share: Float, modifier: Modifier = Modifier, ball: Int = 20, height: Int = 11) {
    val colors = ink
    val part = share.coerceIn(0f, 1f)
    BoxWithConstraints(modifier.height((height + ball - 1).dp).drawBehind { ballBar(part, height.toFloat(), colors) }.clearAndSetSemantics {}) {
        MenuIcon(R.drawable.ic_menu_ball, ball, Modifier.offset(x = (maxWidth - ball.dp) * part))
    }
}

/** Green or grey, with a ball that rolls across. */
@Composable
internal fun BallSwitch(on: Boolean, modifier: Modifier = Modifier) {
    val position by animateFloatAsState(if (on) 1f else 0f, spring(0.75f, 600f), label = "switch")
    Box(
        modifier.size(62.dp, 34.dp).drawBehind {
            menuBox(Color(if (on) 0xFF7FDB4B else 0xFFC6D0DE), Color(if (on) 0xFF3E8F1C else 0xFF97A4B8), 17f, 4f, 0f)
            if (!on) {
                val center = Offset((4 + 12.5f + 28 * position).dp.toPx(), 16.dp.toPx())
                drawCircle(HomeInk, 12.5.dp.toPx(), center)
                drawCircle(Color.White, 10.dp.toPx(), center)
            }
        },
    ) { if (on) MenuIcon(R.drawable.ic_menu_ball, 26, Modifier.offset((4 + 28 * position).dp, 3.dp)) }
}

/** What's on a white or yellow key reads the same at night. */
@Composable
internal fun OnKey(content: @Composable () -> Unit) =
    if (ink.isOutlined) CompositionLocalProvider(LocalInk provides MenuDay, content = content) else content()

/** Colours of Home's keys that menu screens use again: face and lip. */
internal object KeyColor {
    val friends = Color(0xFFFF9433) to Color(0xFFA84E00)
    /** The friends' orange while it can't be tapped yet. */
    val friendsOff = Color(0xFFF3C196) to Color(0xFFB98456)
    val missions = Color(0xFF1466D8) to Color(0xFF0A3A86)
    val ranks = Color(0xFF3D4A86) to Color(0xFF1F2856)
    val arcade = Color(0xFF7A3CF0) to Color(0xFF45199C)
    val done = Color(0xFF7FDB4B) to Color(0xFF3E8F1C)
    val bar = Color(0xFF8CC6E4) to Color(0xFF5E9FC4)
    val off = Color(0xFFE3E9F2) to Color(0xFFA9B4C8)
}
