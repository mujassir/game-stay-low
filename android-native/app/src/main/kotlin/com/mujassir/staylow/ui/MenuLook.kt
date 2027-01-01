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
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Fill
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.lerp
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

// The menus' look, after Home and the level map: white rims, a soft side below, a little shine, and
// the game's ball on every bar and switch. Design: Docs/menu-redesign.md. The shared parts use these
// where `Palette.isOutlined`.

/** Dark words on anything light, day and night. */
internal val MenuText = Color(0xFF1B1440)

/** Thin lines and small shapes in drawings. */
internal val MenuLine = Color(0xFF3A3456)
internal val MenuShadow = Color(0xFF14103C)

/** Around boxes and letters, in dp. */
internal const val RIM = 2f

/** A shadow as soft as a few pale copies can make it: a real blur is slow in a list. */
private fun DrawScope.softShadow(at: Offset, size: Size, corner: Float) {
    val px = 1.dp.toPx()
    for (i in 3 downTo 0) {
        val grow = i * 1.3f * px
        drawRoundRect(
            MenuShadow.copy(alpha = 0.03f), at + Offset(-grow, 2.5f * px - grow / 2), Size(size.width + 2 * grow, size.height + 1.5f * grow), CornerRadius(corner + grow),
        )
    }
}

/**
 * A box with a white [rim] and a side along its bottom, all inside [size] but for its shadow. [sunk]
 * goes from 0 to 1 while pressed. Lengths are in dp. No [shine] for a card, which is flat and plain.
 * Wide, low ones have round ends when [isKey].
 */
internal fun DrawScope.menuBox(
    fill: Color, edge: Color, radius: Float = 18f, depth: Float = 5f, shine: Float = 0.42f, sunk: Float = 0f,
    topLeft: Offset = Offset.Zero, size: Size = this.size, isKey: Boolean = false, rim: Color = Color.White,
) {
    val px = 1.dp.toPx()
    val face = Size(size.width, size.height - depth * px)
    if (face.width <= 2 * RIM * px || face.height <= 2 * RIM * px) return
    val round = isKey && face.height <= 76 * px && face.width >= face.height * 1.5f
    val corner = min(if (round) face.height / 2 else radius * px, face.minDimension / 2)
    // Its colour runs into the side, so the side is never too dark.
    val side = topLeft + Offset(0f, depth * 0.8f * px)
    softShadow(side, face, corner)
    drawRoundRect(lerp(edge, fill, 0.3f), side, face, CornerRadius(corner))
    val at = topLeft + Offset(0f, (depth - 1).coerceAtLeast(0f) * sunk * px)
    drawRoundRect(rim, at, face, CornerRadius(corner))
    val inside = at + Offset(RIM * px, RIM * px)
    val room = Size(face.width - 2 * RIM * px, face.height - 2 * RIM * px)
    val inner = CornerRadius(max(2 * px, corner - RIM * px))
    drawRoundRect(fill, inside, room, inner)
    if (shine > 0) drawRoundRect(
        Brush.verticalGradient(0f to Color.White.copy(alpha = shine * 0.7f), 0.6f to Color.White.copy(alpha = 0f), startY = inside.y, endY = inside.y + room.height),
        inside, room, inner,
    )
}

internal fun Modifier.menuBox(
    fill: Color, edge: Color, radius: Int = 18, depth: Int = 5, shine: Float = 0.42f, isKey: Boolean = false, rim: Color = Color.White,
) = drawBehind { menuBox(fill, edge, radius.toFloat(), depth.toFloat(), shine, isKey = isKey, rim = rim) }

/** A bank's pill: its side hangs below. */
internal fun Modifier.menuPill(fill: Color, rim: Color) = drawBehind {
    menuBox(fill, MenuDay.keyEdge, 20f, 3f, 0f, size = size.copy(height = size.height + 3.dp.toPx()), isKey = true, rim = rim)
}

/** One of the menus' drawn icons: Docs/menu-redesign/icons, or Home's. */
@Composable
fun MenuIcon(@DrawableRes icon: Int, size: Int, modifier: Modifier = Modifier) = Image(painterResource(icon), null, modifier.size(size.dp))

// MARK: - Titles

/** A title's light top, main colour and side. */
enum class TitleTint(light: Long, main: Long, edge: Long) {
    BLUE(0xFF5F9FF8, 0xFF2F7BEC, 0xFF1F58B8), PINK(0xFFF77FC2, 0xFFE850A4, 0xFFB5307C), BROWN(0xFFEDAE74, 0xFFD98540, 0xFF9C5520),
    GOLD(0xFFFFDA6A, 0xFFFFC52E, 0xFFD9950F), SKY(0xFF7DD3F7, 0xFF3FB4EC, 0xFF1C81B5), RED(0xFFFA8285, 0xFFF04B50, 0xFFBC2C36),
    ORANGE(0xFFFFB061, 0xFFFF9433, 0xFFCC6410), FIRE(0xFFFFB25C, 0xFFFF7F38, 0xFFC24A10), GREEN(0xFF7DDC6E, 0xFF48BD57, 0xFF23853A),
    SILVER(0xFFE2E8F4, 0xFFB8C2D6, 0xFF7C879F), PLATINUM(0xFFC9F3EC, 0xFF8FDCCF, 0xFF3E9E90), DIAMOND(0xFF9BE2FF, 0xFF4FC8FF, 0xFF1C81B5),
    PURPLE(0xFFA97BFA, 0xFF7A3CF0, 0xFF45199C);

    val light = Color(light)
    val main = Color(main)
    val edge = Color(edge)
}

/** Raised letters with a white rim, like Home's STAY LOW. Shrinks to the width it gets. */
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
    val outline = unit * 0.115f
    val depth = unit * 0.11f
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
                var y = depth
                while (y > 0) {
                    drawText(letters, tint.edge, at + Offset(0f, y), drawStyle = stroke)
                    drawText(letters, tint.edge, at + Offset(0f, y), drawStyle = Fill)
                    y -= 1.dp.toPx()
                }
                drawText(letters, Color.White, at, drawStyle = stroke)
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
    val px = 1.dp.toPx()
    val tall = height * px
    val top = size.height - tall
    val round = CornerRadius(tall)
    drawRoundRect(colors.roadEdge, Offset(0f, top), Size(size.width, tall), round)
    drawRoundRect(colors.road, Offset(px, top + 1.5f * px), Size(size.width - 2 * px, tall - 2.5f * px), round)
    var x = 8 * px
    while (x < size.width - 6 * px) {
        drawCircle(colors.roadLine, 0.8f * px, Offset(x, top + tall / 2 + 0.25f * px))
        x += 5 * px
    }
    if (share <= 0) return
    val paved = Size(max(tall, size.width * share) - 3 * px, tall - 3.5f * px)
    val at = Offset(1.5f * px, top + 2 * px)
    drawRoundRect(barEdge, at, paved, round)
    drawRoundRect(barFill, at, paved.copy(height = paved.height - 1.5f * px), round)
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
            menuBox(Color(if (on) 0xFF4FC45E else 0xFFC6D0DE), Color(if (on) 0xFF1F7A34 else 0xFF97A4B8), 17f, 4f, 0f, isKey = true)
            if (!on) {
                val center = Offset((4 + 12.5f + 28 * position).dp.toPx(), 15.dp.toPx())
                drawCircle(MenuShadow.copy(alpha = 0.14f), 12.5.dp.toPx(), center + Offset(0f, 1.5.dp.toPx()))
                drawCircle(Color.White, 12.dp.toPx(), center)
            }
        },
    ) { if (on) MenuIcon(R.drawable.ic_menu_ball, 26, Modifier.offset((4 + 28 * position).dp, 2.dp)) }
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
    val done = Color(0xFF4FC45E) to Color(0xFF1F7A34)
    val bar = Color(0xFF40B6ED) to Color(0xFF157FB6)
    val off = Color(0xFFE3E9F2) to Color(0xFFA9B4C8)
}

/** Something round and low to stand on: an icon's plate or a player's place. Fills its size. */
internal fun DrawScope.plate(fill: Color, edge: Color) {
    val lip = 3.dp.toPx()
    val face = Size(size.width, size.height - lip)
    drawOval(edge, Offset(0f, lip), face)
    drawOval(fill, size = face)
}
