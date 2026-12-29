package com.mujassir.staylow.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Matrix
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.engine.CareerTitle
import com.mujassir.staylow.progression.CareerRank
import com.mujassir.staylow.progression.SeasonTier
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.sin

// The career shield and the season trophy. The iPhone's are in StayLow/UI/LadderViews.swift, under "Badges".
// Units: the shield's body is 52 tall, around (0, 0).

/** The colours of one badge: the shine on top, the body, the dark inset and the bottom edge. */
private class BadgeInk(
    light: Long, main: Long, inset: Long, shadow: Long,
    rim: Long = 0xFFFFFFFF, mark: Long = 0xFFFFFFFF, wing: Long? = null, wingMid: Long? = null,
) {
    val light = Color(light)
    val main = Color(main)
    val inset = Color(inset)
    val shadow = Color(shadow)
    val rim = Color(rim)
    val mark = Color(mark)
    val wing = wing?.let(::Color) ?: this.light
    val wingMid = wingMid?.let(::Color) ?: this.main
}

/** How far a drawing reaches from (0, 0): half its width, its top and its bottom. */
private class BadgeBox(val half: Float, val top: Float, val bottom: Float) {
    fun width(scale: Float) = half * 2 * scale
    fun height(scale: Float) = (bottom - top) * scale
}

private const val GOLD = 0xFFFFC52E
private val Gold = Color(GOLD)
private val Jewel = Color(0xFFF24F52)

private fun polygon(vararg points: Float) = Path().apply {
    for (index in points.indices step 2) {
        if (index == 0) moveTo(points[0], points[1]) else lineTo(points[index], points[index + 1])
    }
    close()
}

/** A star of [points] tips around ([cx], [cy]). */
private fun star(points: Int, outer: Float, inner: Float, turn: Float = 0f, cx: Float = 0f, cy: Float = 0f): Path {
    val corners = FloatArray(points * 4)
    for (index in 0 until points * 2) {
        val angle = Math.PI * index / points + turn - Math.PI / 2
        val radius = if (index % 2 == 0) outer else inner
        corners[index * 2] = cx + radius * cos(angle).toFloat()
        corners[index * 2 + 1] = cy + radius * sin(angle).toFloat()
    }
    return polygon(*corners)
}

private fun Path.moved(matrix: Matrix) = Path().also { it.addPath(this); it.transform(matrix) }
private fun Path.shifted(dx: Float, dy: Float) = Path().also { it.addPath(this, Offset(dx, dy)) }

/** The path and its mirror image. */
private fun Path.both() = Path().also {
    it.addPath(this)
    it.addPath(moved(Matrix().apply { scale(-1f, 1f) }))
}

/** Wing feathers on the right side, top first. */
private val Feathers = listOf(
    polygon(20f, -16f, 40f, -27f, 36f, -12f, 22f, -4f),
    polygon(21f, -7f, 41f, -10f, 35f, 2f, 22f, 5f),
    polygon(21f, 3f, 36f, 6f, 29f, 15f, 20f, 13f),
)
private val Blade = polygon(22f, -10f, 32f, -17f, 31f, 0f, 23f, 7f)
private val Crown = polygon(-13f, -27f, -15f, -41f, -7f, -34f, 0f, -45f, 7f, -34f, 15f, -41f, 13f, -27f)

/** A filled shape with a rim around it. */
private fun DrawScope.plate(path: Path, fill: Color, rim: Color = Color.White, width: Float) {
    drawPath(path, rim, style = Stroke(width, cap = StrokeCap.Round, join = StrokeJoin.Round))
    drawPath(path, fill)
}

private fun DrawScope.wings(count: Int, tip: Color, mid: Color, dx: Float = 0f, dy: Float = 0f, rim: Float) {
    for (index in count - 1 downTo 0) plate(Feathers[index].shifted(dx, dy).both(), if (index == 1) mid else tip, width = rim)
}

private fun DrawScope.dot(x: Float, y: Float, radius: Float, color: Color) = drawCircle(color, radius, Offset(x, y))

/** Draws in the badge's own units, with (0, 0) at the middle of the body. */
private fun DrawScope.inBadgeUnits(box: BadgeBox, unit: Float, draw: DrawScope.() -> Unit) {
    val scale = unit.dp.toPx()
    withTransform({
        scale(scale, scale, Offset.Zero)
        translate(box.half, -box.top)
    }, draw)
}

// MARK: - The career shield

private val CareerTitle.ink: BadgeInk
    get() = when (this) {
        CareerTitle.NOVICE -> BadgeInk(0xFFC9D3EA, 0xFF8E9BBD, 0xFF5F6C8F, 0xFF47526F)
        CareerTitle.ROOKIE -> BadgeInk(0xFF8FE89B, 0xFF3CB85A, 0xFF1F7A36, 0xFF145A27)
        CareerTitle.STRIKER -> BadgeInk(0xFF7CCBFF, 0xFF2F93EE, 0xFF1B5FA8, 0xFF134680)
        CareerTitle.VETERAN -> BadgeInk(0xFFFF9EA0, 0xFFF24F52, 0xFFA8262A, 0xFF7D171B)
        CareerTitle.ELITE -> BadgeInk(0xFFC4A4FF, 0xFF7A3CF0, 0xFF45199C, 0xFF2F0F70)
        CareerTitle.MASTER -> BadgeInk(0xFFFFF0A8, 0xFFFFCB2E, 0xFF9A5B00, 0xFF7A4600, mark = 0xFFFFE27A, wing = 0xFFFFE27A, wingMid = 0xFFFFB400)
        CareerTitle.LEGEND -> BadgeInk(0xFF5A4DA8, 0xFF2A2060, 0xFF0F0A2E, 0xFF05030F, rim = GOLD, mark = GOLD, wing = GOLD, wingMid = GOLD)
    }

private val CareerTitle.box: BadgeBox
    get() = when (this) {
        CareerTitle.NOVICE -> BadgeBox(19f, -21f, 28f)
        CareerTitle.ROOKIE -> BadgeBox(23f, -29f, 33f)
        CareerTitle.STRIKER -> BadgeBox(28f, -30f, 33f)
        CareerTitle.VETERAN -> BadgeBox(35f, -30f, 33f)
        CareerTitle.ELITE -> BadgeBox(43f, -30f, 33f)
        CareerTitle.MASTER -> BadgeBox(44f, -45f, 33f)
        CareerTitle.LEGEND -> BadgeBox(44f, -48f, 33f)
    }

/** The shield's own outline: it gains points, blades and wings with the title. */
private fun CareerTitle.body() = Path().apply {
    when (this@body) {
        CareerTitle.NOVICE -> {
            moveTo(-16f, -18f); lineTo(16f, -18f); lineTo(16f, 0f)
            quadraticTo(16f, 14f, 0f, 21f); quadraticTo(-16f, 14f, -16f, 0f)
        }
        CareerTitle.ROOKIE -> {
            moveTo(0f, -26f); lineTo(20f, -19f); lineTo(20f, -2f)
            quadraticTo(20f, 16f, 0f, 26f); quadraticTo(-20f, 16f, -20f, -2f); lineTo(-20f, -19f)
        }
        else -> {
            moveTo(0f, -26f); lineTo(14f, -20f); lineTo(25f, -27f); lineTo(22f, -2f)
            quadraticTo(20f, 16f, 0f, 26f); quadraticTo(-20f, 16f, -22f, -2f); lineTo(-25f, -27f); lineTo(-14f, -20f)
        }
    }
    close()
}

/** The lighter band across the top of the body. */
private fun CareerTitle.shine() = Path().apply {
    when (this@shine) {
        CareerTitle.NOVICE -> {
            moveTo(-16f, -18f); lineTo(16f, -18f); lineTo(16f, -9f); quadraticTo(0f, -14f, -16f, -9f)
        }
        CareerTitle.ROOKIE -> {
            moveTo(0f, -26f); lineTo(20f, -19f); lineTo(20f, -10f); quadraticTo(0f, -16f, -20f, -10f); lineTo(-20f, -19f)
        }
        else -> {
            moveTo(0f, -26f); lineTo(14f, -20f); lineTo(25f, -27f); lineTo(24f, -12f)
            quadraticTo(0f, -18f, -24f, -12f); lineTo(-25f, -27f); lineTo(-14f, -20f)
        }
    }
    close()
}

/** How wide the shield of [title] is at [size], in dp. */
fun rankShieldWidth(title: CareerTitle, size: Int): Float = title.box.width(size / 62f)

/**
 * The career shield: its shape and colour are the title, its chevrons the step. [size] is the height of a plain
 * shield; wings, a star or a crown reach beyond it.
 */
@Composable
fun RankShield(rank: CareerRank, size: Int, modifier: Modifier = Modifier) {
    val box = rank.title.box
    val unit = size / 62f
    Canvas(modifier.size(box.width(unit).dp, box.height(unit).dp).clearAndSetSemantics { contentDescription = rank.name }) {
        inBadgeUnits(box, unit) { shield(rank, detail = size >= 28, rim = max(4f, 2f / unit)) }
    }
}

private fun DrawScope.shield(rank: CareerRank, detail: Boolean, rim: Float) {
    val title = rank.title
    val ink = title.ink
    val body = title.body()

    when (title) {
        CareerTitle.VETERAN -> plate(Blade.both(), ink.light, width = rim)
        CareerTitle.ELITE -> wings(2, ink.light, ink.main, rim = rim)
        CareerTitle.MASTER, CareerTitle.LEGEND -> wings(3, ink.wing, ink.wingMid, rim = rim)
        else -> {}
    }

    plate(body.shifted(0f, 4f), ink.shadow, ink.shadow, rim)
    plate(body, ink.main, ink.rim, rim)
    drawPath(title.shine(), ink.light)

    if (detail) {
        if (title == CareerTitle.MASTER) {
            drawPath(body.moved(Matrix().apply { scale(0.9f, 0.9f) }), Color(0xFFE09A00), style = Stroke(1.4f, join = StrokeJoin.Round))
        }
        val lift = if (title == CareerTitle.NOVICE) 0f else -1f
        val inset = body.moved(Matrix().apply { translate(0f, lift); scale(0.68f, 0.68f) })
        drawPath(inset, ink.inset)
        drawPath(inset, ink.light, style = Stroke(1.5f, join = StrokeJoin.Round))

        // One chevron for each step.
        val steps = rank.step.coerceIn(1, 3)
        val top = floatArrayOf(-3.5f, -7f, -10.5f)[steps - 1] + if (title == CareerTitle.NOVICE) 1f else 0f
        val chevrons = Path()
        for (index in 0 until steps) {
            val y = top + index * 7
            chevrons.moveTo(-7f, y + 5); chevrons.lineTo(0f, y); chevrons.lineTo(7f, y + 5)
        }
        drawPath(chevrons, ink.mark, style = Stroke(3.2f, cap = StrokeCap.Round, join = StrokeJoin.Round))

        if (title == CareerTitle.VETERAN) {
            dot(-17f, -19f, 1.8f, Color.White)
            dot(17f, -19f, 1.8f, Color.White)
        }
    }

    if (title == CareerTitle.MASTER) plate(star(5, 9.6f, 4.6f, cy = -32.5f), ink.light, width = rim)
    if (title == CareerTitle.LEGEND) {
        plate(Crown, Gold, width = rim)
        if (detail) dot(0f, -32f, 2.2f, Jewel)
    }
}

// MARK: - The season trophy

private val SeasonTier.ink: BadgeInk
    get() = when (this) {
        SeasonTier.BRONZE -> BadgeInk(0xFFF0BE90, 0xFFC9803E, 0xFF8A5220, 0xFF633A14)
        SeasonTier.SILVER -> BadgeInk(0xFFF1F4FA, 0xFFB8C2D6, 0xFF7C879F, 0xFF59637A)
        SeasonTier.GOLD -> BadgeInk(0xFFFFF0A8, 0xFFFFCB2E, 0xFFB87400, 0xFF7A4600)
        SeasonTier.DIAMOND -> BadgeInk(0xFFC2EEFF, 0xFF4FC8FF, 0xFF1C81B5, 0xFF125E86)
        SeasonTier.PLATINUM -> BadgeInk(0xFFDDF8F3, 0xFF8FDCCF, 0xFF3E9E90, 0xFF2A7468)
        // The top tier wears the top title's navy and gold.
        SeasonTier.ACE -> BadgeInk(GOLD, 0xFF2A2060, 0xFF0F0A2E, 0xFF05030F, rim = GOLD, mark = GOLD)
    }

private val SeasonTier.box: BadgeBox
    get() = when (this) {
        SeasonTier.BRONZE -> BadgeBox(24f, -33f, 29f)
        SeasonTier.SILVER -> BadgeBox(34f, -33f, 29f)
        SeasonTier.GOLD -> BadgeBox(34f, -33f, 36f)
        SeasonTier.DIAMOND -> BadgeBox(34f, -49f, 36f)
        SeasonTier.PLATINUM -> BadgeBox(40f, -49f, 36f)
        SeasonTier.ACE -> BadgeBox(40f, -56f, 36f)
    }

/**
 * The season trophy: the cup gains handles, a star, a lid and wings with the tier. [size] is the height of a plain
 * cup; a lid or a crown reaches beyond it.
 */
@Composable
fun SeasonTrophy(tier: SeasonTier, size: Int, modifier: Modifier = Modifier) {
    val box = tier.box
    val unit = size / 64f
    Canvas(modifier.size(box.width(unit).dp, box.height(unit).dp).clearAndSetSemantics { contentDescription = tier.title }) {
        inBadgeUnits(box, unit) { trophy(tier, detail = size >= 28, rim = max(5.5f, 2.4f / unit)) }
    }
}

private fun bar(x: Float, y: Float, width: Float, height: Float, radius: Float) = Path().apply {
    addRoundRect(RoundRect(Rect(x, y, x + width, y + height), CornerRadius(radius)))
}

private fun DrawScope.trophy(tier: SeasonTier, detail: Boolean, rim: Float) {
    val ink = tier.ink
    val level = tier.ordinal
    val isAce = tier == SeasonTier.ACE
    val thin = rim * 0.4f
    val lidded = tier == SeasonTier.DIAMOND || tier == SeasonTier.PLATINUM

    if (isAce) plate(star(8, 37f, 23f, (Math.PI / 8).toFloat(), cy = -8f), Color(0xFF5A4DA8), Gold, thin * 2)
    if (level >= 4) {
        wings(3, if (isAce) Gold else ink.light, if (isAce) Color(0xFFFFE27A) else ink.main, -4f, -5f, thin * 2)
    } else if (level >= 1) {
        val handles = Path().apply {
            moveTo(16f, -20f); quadraticTo(32f, -21f, 28f, -7f); quadraticTo(25f, 2f, 10f, 0f)
            moveTo(-16f, -20f); quadraticTo(-32f, -21f, -28f, -7f); quadraticTo(-25f, 2f, -10f, 0f)
        }
        drawPath(handles, Color.White, style = Stroke(4.5f + thin * 2, cap = StrokeCap.Round))
        drawPath(handles, ink.inset, style = Stroke(4.5f, cap = StrokeCap.Round))
    }

    // From the base up, so each part covers the one below.
    val parts = mutableListOf<Pair<Path, Color>>()
    if (level >= 2) {
        parts += bar(-17f, 24f, 34f, 8f, 2f) to ink.shadow
        parts += bar(-17f, 20f, 34f, 8f, 2f) to ink.inset
    } else {
        parts += bar(-12f, 18f, 24f, 7f, 2f) to ink.shadow
    }
    parts += bar(-12f, 14f, 24f, 7f, 2f) to ink.main
    parts += polygon(-4f, 5f, 4f, 5f, 5f, 15f, -5f, 15f) to ink.inset
    parts += Path().apply { addOval(Rect(-7f, 6.7f, 7f, 12.3f)) } to ink.main
    if (lidded) parts += Path().apply { moveTo(-14f, -27f); quadraticTo(0f, -41f, 14f, -27f); close() } to ink.main
    parts += Path().apply {
        moveTo(-18f, -24f); lineTo(18f, -24f); quadraticTo(17f, -2f, 5f, 6f); lineTo(-5f, 6f); quadraticTo(-17f, -2f, -18f, -24f)
        close()
    } to ink.main
    parts += bar(-20f, -29f, 40f, 6.5f, 3.2f) to ink.light

    for ((path, _) in parts) plate(path, ink.rim, ink.rim, rim)
    for ((path, color) in parts) drawPath(path, color)

    // The lower half of the bowl is in shade.
    drawPath(
        Path().apply {
            moveTo(-15.6f, -9f); quadraticTo(0f, -3f, 15.6f, -9f); quadraticTo(12f, 2f, 5f, 6f); lineTo(-5f, 6f)
            quadraticTo(-12f, 2f, -15.6f, -9f); close()
        },
        ink.inset,
    )

    if (detail) {
        val gloss = Path().apply { moveTo(-13f, -19f); quadraticTo(-13f, -8f, -8f, -2f) }
        drawPath(gloss, if (isAce) Color(0xFF8F84D8) else Color.White.copy(alpha = 0.75f), style = Stroke(2.6f, cap = StrokeCap.Round))
        if (level >= 2) drawPath(bar(-7f, 22f, 14f, 3.6f, 1.8f), ink.light)
    }
    if (lidded) plate(polygon(0f, -45f, 6f, -39f, 0f, -31f, -6f, -39f), ink.light, width = thin * 2)
    if (isAce) {
        plate(Crown.shifted(0f, -8f), Gold, width = thin * 2)
        if (detail) {
            dot(0f, -40f, 2.2f, Jewel)
            // An "A" on the bowl.
            val letter = Path().apply {
                moveTo(-5.5f, -4f); lineTo(0f, -17f); lineTo(5.5f, -4f)
                moveTo(-3.4f, -9f); lineTo(3.4f, -9f)
            }
            drawPath(letter, Gold, style = Stroke(2.8f, cap = StrokeCap.Round, join = StrokeJoin.Round))
        }
    } else if (level >= 2 && detail) {
        drawPath(star(5, 7.65f, 3.74f, cy = -11f), Color.White)
    }
}
