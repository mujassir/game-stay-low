package com.mujassir.staylow.ui

import android.content.res.Resources
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import androidx.annotation.DrawableRes
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.FloatState
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.asAndroidPath
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.R
import com.mujassir.staylow.progression.SeasonRank
import com.mujassir.staylow.progression.SeasonTier
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlinx.coroutines.delay

// The season shield and the career number. The iPhone's are in StayLow/UI/LadderViews.swift, under "Badges".
// Units: the shield's body is 52 tall, around (0, 0).

/** How far a drawing reaches from (0, 0): half its width, its top and its bottom. */
private class BadgeBox(val half: Float, val top: Float, val bottom: Float) {
    fun width(scale: Float) = half * 2 * scale
    fun height(scale: Float) = (bottom - top) * scale
}

private val SeasonTier.box: BadgeBox
    get() = when (this) {
        SeasonTier.SILVER -> BadgeBox(19f, -21f, 28f)
        SeasonTier.GOLD -> BadgeBox(23f, -29f, 33f)
        SeasonTier.PLATINUM -> BadgeBox(28f, -30f, 33f)
        SeasonTier.DIAMOND -> BadgeBox(35f, -30f, 33f)
        SeasonTier.ACE -> BadgeBox(44f, -30f, 33f)
        SeasonTier.MASTER -> BadgeBox(44f, -45f, 33f)
        SeasonTier.LEGEND -> BadgeBox(44f, -49f, 33f)
    }

/** The 3D picture, made by `Docs/season-shields/render.py`. It fills [box]. */
private val SeasonTier.picture: Int
    @DrawableRes get() = when (this) {
        SeasonTier.SILVER -> R.drawable.rank_silver
        SeasonTier.GOLD -> R.drawable.rank_gold
        SeasonTier.PLATINUM -> R.drawable.rank_platinum
        SeasonTier.DIAMOND -> R.drawable.rank_diamond
        SeasonTier.ACE -> R.drawable.rank_ace
        SeasonTier.MASTER -> R.drawable.rank_master
        SeasonTier.LEGEND -> R.drawable.rank_legend
    }

private val chevrons = intArrayOf(R.drawable.rank_step_1, R.drawable.rank_step_2, R.drawable.rank_step_3)

/** The shield's own outline, for the light that crosses it. */
private fun SeasonTier.body() = Path().apply {
    when (this@body) {
        SeasonTier.SILVER -> {
            moveTo(-16f, -18f); lineTo(16f, -18f); lineTo(16f, 0f)
            quadraticTo(16f, 14f, 0f, 21f); quadraticTo(-16f, 14f, -16f, 0f)
        }
        SeasonTier.GOLD -> {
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

/** A star of [points] tips around ([cx], [cy]). */
private fun star(points: Int, outer: Float, inner: Float, turn: Float, cx: Float, cy: Float) = Path().apply {
    for (index in 0 until points * 2) {
        val angle = Math.PI * index / points + turn - Math.PI / 2
        val radius = if (index % 2 == 0) outer else inner
        val x = cx + radius * cos(angle).toFloat()
        val y = cy + radius * sin(angle).toFloat()
        if (index == 0) moveTo(x, y) else lineTo(x, y)
    }
    close()
}

/** The ten shield pictures, once shown. Only used while composing, on the main thread. */
private val loaded = HashMap<Int, ImageBitmap>()

private fun shieldPicture(resources: Resources, @DrawableRes id: Int): ImageBitmap = loaded.getOrPut(id) {
    // Mipmaps keep it smooth on Home and in lists, a fraction of its size.
    BitmapFactory.decodeResource(resources, id).apply { setHasMipMap(true) }.asImageBitmap()
}

/** A shield for drawing on a picture, with its chevrons. Units: see the top of this file. Off the main thread. */
internal class ShieldArt(resources: Resources, rank: SeasonRank) {
    private val box = rank.tier.box
    val half = box.half
    val top = box.top
    val bottom = box.bottom

    /** The light stays inside it. */
    val body: android.graphics.Path = rank.tier.body().asAndroidPath()
    val picture: Bitmap = BitmapFactory.decodeResource(resources, rank.tier.picture, BitmapFactory.Options().apply { inMutable = true; inScaled = false })

    init {
        if (rank.hasSteps) {
            val step = BitmapFactory.decodeResource(resources, chevrons[rank.step - 1])
            val unit = picture.width / (half * 2)
            val x = (half - 12) * unit
            val y = (-top - 15) * unit
            android.graphics.Canvas(picture).drawBitmap(step, null, android.graphics.RectF(x, y, x + 24 * unit, y + 30 * unit), android.graphics.Paint(android.graphics.Paint.FILTER_BITMAP_FLAG))
            step.recycle()
        }
    }
}

/** How wide the shield of [tier] is at [size], in dp. */
fun rankShieldWidth(tier: SeasonTier, size: Int): Float = tier.box.width(size / 62f)

/**
 * The season shield: its shape and colour are the rank, its chevrons the step. [size] is the height of a plain
 * shield; wings, a star or a crown reach beyond it. [shine] is light that crosses it once, each time it appears.
 */
@Composable
fun RankShield(rank: SeasonRank, size: Int, modifier: Modifier = Modifier, shine: ShieldShine.Kind? = null) {
    val box = rank.tier.box
    val unit = size / 62f
    val resources = LocalResources.current
    val picture = remember(rank.tier) { shieldPicture(resources, rank.tier.picture) }
    // Where they are big enough to read.
    val step = if (rank.hasSteps && size >= 28) remember(rank.step) { shieldPicture(resources, chevrons[rank.step - 1]) } else null
    val seconds = if (shine == null) null else rememberShine(shine)
    val body = remember(rank.tier) { rank.tier.body() }
    Canvas(modifier.size(box.width(unit).dp, box.height(unit).dp).clearAndSetSemantics { contentDescription = rank.name }) {
        val scale = unit.dp.toPx()
        picture(picture, 0f, 0f, this.size.width, this.size.height)
        // The chevrons are 24 by 30, around the middle of the body.
        if (step != null) picture(step, (box.half - 12) * scale, (-box.top - 15) * scale, 24 * scale, 30 * scale)
        val time = seconds?.floatValue ?: return@Canvas
        if (shine == null || time < 0) return@Canvas
        withTransform({
            scale(scale, scale, Offset.Zero)
            translate(box.half, -box.top)
        }) { light(body, shine, time) }
    }
}

private fun DrawScope.picture(image: ImageBitmap, x: Float, y: Float, width: Float, height: Float) = drawImage(
    image, dstOffset = IntOffset(x.roundToInt(), y.roundToInt()), dstSize = IntSize(width.roundToInt(), height.roundToInt()),
    filterQuality = FilterQuality.Medium,
)

/**
 * A slow band of light from left to right across a shield's body, and for a new rank a sparkle where it
 * leaves. Once only; not at all with reduced motion. Nothing is drawn before or after it.
 */
object ShieldShine {
    enum class Kind { SWEEP, SPARKLE }

    /** Seconds for the light to cross. */
    const val TIME = 2.6f
    private const val SPARKLE_START = TIME * 0.75f

    fun length(kind: Kind): Float = if (kind == Kind.SPARKLE) SPARKLE_START + 0.9f else TIME

    /** How far the light has come, 0 to 1: slow at both ends. */
    fun sweep(seconds: Float): Float {
        val part = (seconds / TIME).coerceIn(0f, 1f)
        return part * part * (3 - 2 * part)
    }

    /** The sparkle's size: up, a moment, and away. */
    fun sparkle(seconds: Float): Float {
        val since = seconds - SPARKLE_START
        val size = min(min(since / 0.35f, (0.9f - since) / 0.5f), 1f)
        return if (size <= 0) 0f else size * (2 - size)
    }
}

/** Seconds since the light set off; below 0 while there is nothing to draw. Read it only while drawing. */
@Composable
private fun rememberShine(kind: ShieldShine.Kind): FloatState {
    val game = LocalGame.current
    val seconds = remember { mutableFloatStateOf(-1f) }
    LaunchedEffect(kind) {
        if (game.reduceMotion) return@LaunchedEffect
        delay(600)
        try {
            var start = 0L
            val length = ShieldShine.length(kind)
            eachFrame(game.graphics.shineFrames, { seconds.floatValue < length }) {
                if (start == 0L) start = it
                seconds.floatValue = (it - start) / 1e9f
            }
        } finally {
            seconds.floatValue = -1f
        }
    }
    return seconds
}

private fun DrawScope.light(body: Path, kind: ShieldShine.Kind, seconds: Float) {
    // Across the band, which leans to the right.
    val middle = -43 + 86 * ShieldShine.sweep(seconds)
    val clear = Color.White.copy(alpha = 0f)
    drawPath(body, Brush.linearGradient(listOf(clear, Color.White.copy(alpha = 0.75f), clear), Offset(middle - 9, -1.6f), Offset(middle + 9, 1.6f)))
    val size = if (kind == ShieldShine.Kind.SPARKLE) ShieldShine.sparkle(seconds) else 0f
    // At the shield's top right corner, turning as it grows.
    if (size > 0.01f) drawPath(star(4, 13 * size, 3.4f * size, (size * Math.PI / 2).toFloat(), 24f, -25f), Color.White)
}

/** The career number on a plain round badge, so it never looks like a second rank. */
@Composable
fun CareerBadge(number: Int, size: Int, modifier: Modifier = Modifier) = Box(
    modifier.size(size.dp).background(Color(0xFF2B3768), CircleShape).border(max(1.5f, size * 0.07f).dp, Color.White, CircleShape)
        .clearAndSetSemantics { contentDescription = "Career $number" },
    contentAlignment = Alignment.Center,
) { Label("$number", Type.label((size * 0.5f).roundToInt()), color = Color.White, lines = 1) }
