package com.mujassir.staylow.game

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RadialGradient
import android.graphics.RectF
import android.graphics.Shader
import androidx.core.graphics.createBitmap
import androidx.core.graphics.withClip
import androidx.core.graphics.withSave
import com.mujassir.staylow.engine.Hurdle
import com.mujassir.staylow.engine.SawBars
import com.mujassir.staylow.engine.Tuning
import com.mujassir.staylow.progression.Look
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.roundToInt
import kotlin.math.sin

/** A colour from the 0–1 values the iPhone game uses. */
internal fun rgb(r: Double, g: Double, b: Double, a: Double = 1.0): Int {
    fun part(v: Double) = (v * 255).roundToInt().coerceIn(0, 255)
    return (part(a) shl 24) or (part(r) shl 16) or (part(g) shl 8) or part(b)
}

internal fun Int.withAlpha(a: Double): Int = (this and 0xFFFFFF) or ((a * 255).roundToInt().coerceIn(0, 255) shl 24)

private fun Int.mixed(other: Int, share: Double): Int {
    fun part(shift: Int) = (((this shr shift and 0xFF) * (1 - share) + (other shr shift and 0xFF) * share).roundToInt()) shl shift
    return (0xFF shl 24) or part(16) or part(8) or part(0)
}

/** The playfield's colours. The game is always light. */
object FieldColors {
    val background = rgb(0.96, 0.96, 0.94)
    val ink = rgb(0.10, 0.10, 0.11)
    val green = rgb(0.18, 0.62, 0.32)
    val danger = rgb(0.78, 0.18, 0.18)
    val gold = rgb(1.0, 0.84, 0.18)
    val shield = rgb(0.18, 0.77, 0.35)
    val shieldEdge = rgb(0.07, 0.44, 0.18)
    val orange = rgb(1.0, 0.56, 0.06)
    val ball = rgb(1.0, 0.55, 0.12)

    /** The dark edge of special bars, so they read on every zone's background. */
    val mapEdge = rgb(0.13, 0.13, 0.18)
    const val WHITE = -1
}

class BarColors(val fill: Int, val edge: Int, val edgeWidth: Float, val shadow: Int)

fun barColors(style: Look, onMap: Boolean): BarColors {
    val (fill, edge) = when (style) {
        Look.NEON -> rgb(0.0, 0.62, 0.56) to rgb(0.0, 0.38, 0.34)
        Look.WOOD -> rgb(0.55, 0.35, 0.18) to rgb(0.35, 0.21, 0.10)
        Look.ICE -> rgb(0.45, 0.72, 0.95) to rgb(0.18, 0.45, 0.75)
        Look.CANDY -> rgb(1.0, 0.42, 0.68) to rgb(0.75, 0.15, 0.42)
        else -> return BarColors(FieldColors.ink, 0, 0f, FieldColors.ink.withAlpha(0.15))
    }
    return if (onMap) mapBar(fill, 0.25) else BarColors(fill, edge, 1.5f, fill.withAlpha(0.15))
}

private fun mapBar(fill: Int, shade: Double) = BarColors(fill, FieldColors.mapEdge, 2.5f, rgb(0.0, 0.0, 0.0, shade))

val finishColors = mapBar(FieldColors.gold, 0.3)

/** Arcade's hot bar: red, and it glows brighter the longer the ball stays. */
val hotColors = mapBar(rgb(0.95, 0.31, 0.32), 0.25)

/** Saw bars: the red of the saw's base. Drawn by [SpriteBrush.sawBar]; the pieces of a broken one use the fill. */
val sawColors = mapBar(rgb(0.84, 0.14, 0.18), 0.25)

val hurdleColors: Map<Hurdle, BarColors> = Hurdle.entries.associateWith {
    mapBar(
        when (it) {
            Hurdle.SIDE -> rgb(0.55, 0.62, 0.82)
            Hurdle.ICY -> rgb(0.5, 0.82, 1.0)
            Hurdle.BOUNCY -> rgb(1.0, 0.42, 0.74)
            Hurdle.MOVING -> rgb(1.0, 0.6, 0.2)
            Hurdle.CRUMBLING -> rgb(0.7, 0.5, 0.32)
            Hurdle.STICKY -> rgb(0.5, 0.56, 0.16)
            Hurdle.BLINKING -> rgb(0.72, 0.52, 1.0)
            Hurdle.CONVEYOR -> rgb(0.2, 0.8, 0.7)
        },
        0.25,
    )
}

/** [pieces] null: broken bars keep their own colour. */
class BurstPalette(val firstWave: Int, val secondWave: Int, val rays: IntArray, val pieces: IntArray?, val flash: Int)

fun burstPalette(style: Look): BurstPalette = when (style) {
    Look.FIREWORKS -> {
        val red = rgb(1.0, 0.27, 0.35)
        val blue = rgb(0.25, 0.65, 1.0)
        val all = intArrayOf(red, FieldColors.gold, rgb(0.30, 0.85, 0.40), blue, rgb(0.80, 0.45, 1.0))
        BurstPalette(red, blue, all, all, FieldColors.WHITE)
    }
    Look.GEM_SHATTER -> {
        val deep = rgb(0.50, 0.05, 0.86)
        val light = rgb(0.87, 0.58, 1.0)
        val all = intArrayOf(rgb(0.70, 0.18, 1.0), light, deep)
        BurstPalette(deep, light, all, all, rgb(0.80, 0.51, 1.0))
    }
    Look.LIGHTNING -> {
        val blue = rgb(0.20, 0.55, 1.0)
        BurstPalette(
            blue, FieldColors.WHITE, intArrayOf(FieldColors.WHITE, rgb(0.55, 0.85, 1.0), blue), null, rgb(0.70, 0.90, 1.0),
        )
    }
    else -> BurstPalette(
        FieldColors.orange, FieldColors.gold, intArrayOf(FieldColors.gold, FieldColors.orange), null, FieldColors.gold,
    )
}

/** Every picture in the playfield, drawn in code once and kept as a bitmap. */
object Sprites {
    private const val PIXELS = 192

    val ring by lazy { picture(96) { drawRing(it) } }
    val gem by lazy { picture(PIXELS) { drawGem(it) } }
    val magnet by lazy { picture(PIXELS) { drawMagnet(it) } }
    val slowdown by lazy { picture(PIXELS) { drawSlowdown(it) } }
    val ball by lazy { picture(PIXELS) { drawBall(it, FieldColors.ball) } }
    val magnetBall by lazy { picture(PIXELS) { drawMagnetBall(it) } }
    val life by lazy { picture(PIXELS) { drawLife(it) } }
    val shield by lazy { picture(PIXELS) { drawShield(it) } }
    val bubble by lazy { picture(PIXELS) { drawBubble(it) } }
    val blade by lazy { picture(PIXELS) { drawBlade(it) } }
    private val bases = HashMap<Int, Bitmap>()

    /** Other players' balls, by place in the game: pink, blue, purple and cyan. None is the player's own orange. */
    val playerColors = intArrayOf(rgb(1.0, 0.30, 0.66), rgb(0.16, 0.42, 0.98), rgb(0.58, 0.26, 0.92), rgb(0.0, 0.76, 0.86))
    private val players by lazy { playerColors.map { color -> picture(PIXELS) { drawBall(it, color) } } }
    fun playerBall(place: Int): Bitmap = players[place.mod(players.size)]

    const val BLADE_SIDE = 46f
    const val BLADE_SPACING = 30f
    const val BASE_HEIGHT = 14f

    /** The saw's striped base, [width] points wide. */
    fun sawBase(width: Float): Bitmap = bases.getOrPut(width.roundToInt()) {
        val scale = 3f
        createBitmap(max(1, (width * scale).roundToInt()), (BASE_HEIGHT * scale).roundToInt()).also {
            Canvas(it).apply { scale(scale, scale); drawBase(width, BASE_HEIGHT) }
        }
    }

    /** The last few: saw bars come in any width. */
    private val barBases = object : LinkedHashMap<Int, Bitmap>(16, 0.75f, true) {
        override fun removeEldestEntry(eldest: Map.Entry<Int, Bitmap>) = size > 12
    }

    /** A saw bar's striped body, [width] points wide. */
    fun sawBarBase(width: Float): Bitmap = barBases.getOrPut(width.roundToInt()) {
        val scale = 3f
        val height = Tuning.BAR_HEIGHT.toFloat()
        createBitmap(max(1, (width * scale).roundToInt()), (height * scale).roundToInt()).also {
            Canvas(it).apply {
                scale(scale, scale)
                val body = Path().apply { addRoundRect(0f, 0f, width, height, height / 2, height / 2, Path.Direction.CW) }
                withClip(body) { drawBase(width, height) }
                drawRoundRect(
                    0.75f, 0.75f, width - 0.75f, height - 0.75f, height / 2 - 0.75f, height / 2 - 0.75f,
                    Paint(Paint.ANTI_ALIAS_FLAG).stroke(FieldColors.mapEdge, 1.5f),
                )
            }
        }
    }

    fun bladeCount(width: Float): Int = max(1, (width / BLADE_SPACING).roundToInt())

    /** Draws in a 1 × 1 square. */
    private fun picture(pixels: Int, draw: Canvas.(Paint) -> Unit): Bitmap = createBitmap(pixels, pixels).also {
        Canvas(it).apply {
            scale(pixels.toFloat(), pixels.toFloat())
            draw(Paint(Paint.ANTI_ALIAS_FLAG))
        }
    }

    private fun Paint.fill(color: Int) = apply { shader = null; style = Paint.Style.FILL; this.color = color }

    private fun Paint.stroke(color: Int, width: Float, round: Boolean = false) = apply {
        shader = null
        style = Paint.Style.STROKE
        this.color = color
        strokeWidth = width
        strokeCap = if (round) Paint.Cap.ROUND else Paint.Cap.BUTT
        strokeJoin = Paint.Join.ROUND
    }

    private fun Canvas.drawGloss(p: Paint) {
        p.fill(FieldColors.WHITE.withAlpha(0.55))
        drawOval(0.22f, 0.15f, 0.56f, 0.38f, p)
        p.fill(FieldColors.WHITE.withAlpha(0.95))
        drawOval(0.28f, 0.19f, 0.43f, 0.31f, p)
    }

    private fun Canvas.drawBall(p: Paint, color: Int) {
        val black = 0xFF shl 24
        p.fill(color.mixed(black, 0.45))
        drawCircle(0.5f, 0.5f, 0.5f, p)
        p.fill(color)
        p.shader = RadialGradient(
            0.42f, 0.40f, 0.6f,
            intArrayOf(color.mixed(FieldColors.WHITE, 0.5), color, color.mixed(black, 0.28)),
            floatArrayOf(0f, 0.5f, 1f), Shader.TileMode.CLAMP,
        )
        drawCircle(0.5f, 0.5f, 0.44f, p)
        drawGloss(p)
    }

    private fun Canvas.drawMagnetBall(p: Paint) {
        val disc = Path().apply { addCircle(0.5f, 0.5f, 0.5f, Path.Direction.CW) }
        withClip(disc) {
            drawRect(0f, 0f, 0.5f, 1f, p.fill(rgb(0.90, 0.18, 0.20)))
            drawRect(0.5f, 0f, 1f, 1f, p.fill(rgb(0.18, 0.42, 0.92)))
            drawRect(0.47f, 0f, 0.53f, 1f, p.fill(rgb(0.86, 0.86, 0.86)))
            p.fill(0xFF shl 24)
            p.shader = RadialGradient(
                0.5f, 0.5f, 0.5f, intArrayOf(0, 0, rgb(0.0, 0.0, 0.0, 0.35)), floatArrayOf(0f, 0.45f, 1f), Shader.TileMode.CLAMP,
            )
            drawRect(0f, 0f, 1f, 1f, p)
        }
        drawGloss(p)
    }

    private fun Canvas.drawRing(p: Paint) {
        fun band(outer: Float, inner: Float) = Path().apply {
            fillType = Path.FillType.EVEN_ODD
            addCircle(0.5f, 0.5f, 0.5f - outer, Path.Direction.CW)
            addCircle(0.5f, 0.5f, 0.5f - inner, Path.Direction.CW)
        }
        drawPath(band(0f, 0.25f), p.fill(rgb(0.66, 0.40, 0.02)))
        p.fill(FieldColors.gold)
        p.shader = LinearGradient(
            0.2f, 0f, 0.8f, 1f,
            intArrayOf(rgb(1.0, 0.96, 0.56), FieldColors.gold, rgb(0.95, 0.62, 0.04)), floatArrayOf(0f, 0.5f, 1f), Shader.TileMode.CLAMP,
        )
        drawPath(band(0.045f, 0.205f), p)
        drawArc(0.125f, 0.125f, 0.875f, 0.875f, 189f, 81f, false, p.stroke(FieldColors.WHITE.withAlpha(0.9), 0.07f, round = true))
    }

    private fun Canvas.drawGem(p: Paint) {
        fun shape(color: Int, vararg points: Float) {
            val path = Path()
            path.moveTo(points[0], points[1])
            for (i in 2 until points.size step 2) path.lineTo(points[i], points[i + 1])
            path.close()
            drawPath(path, p.fill(color))
        }
        val light = rgb(0.87, 0.58, 1.0)
        val deep = rgb(0.50, 0.05, 0.86)
        shape(rgb(0.70, 0.18, 1.0), 0.27f, 0.13f, 0.73f, 0.13f, 0.96f, 0.40f, 0.50f, 0.94f, 0.04f, 0.40f)
        shape(light, 0.27f, 0.13f, 0.04f, 0.40f, 0.34f, 0.40f)
        shape(light, 0.50f, 0.13f, 0.34f, 0.40f, 0.66f, 0.40f)
        shape(deep, 0.73f, 0.13f, 0.96f, 0.40f, 0.66f, 0.40f)
        shape(deep, 0.96f, 0.40f, 0.66f, 0.40f, 0.50f, 0.94f)
        shape(rgb(0.78, 0.36, 1.0), 0.04f, 0.40f, 0.34f, 0.40f, 0.50f, 0.94f)
    }

    /** A horseshoe opening to the right. */
    private fun Canvas.drawMagnet(p: Paint) = withSave {
        rotate(-90f, 0.5f, 0.5f)
        val stroke = 0.22f
        val left = 0.12f + stroke / 2
        val right = 0.88f - stroke / 2
        val top = 0.12f + stroke / 2
        val bottom = 0.88f - stroke * 0.15f
        val middle = top + (bottom - top) * 0.55f
        val radius = (right - left) / 2
        val path = Path().apply {
            moveTo(left, bottom)
            lineTo(left, middle)
            arcTo(left, middle - radius, right, middle + radius, 180f, 180f, false)
            lineTo(right, bottom)
        }
        drawPath(path, p.stroke(rgb(0.72, 0.74, 0.78), stroke, round = true))
        drawPath(path, p.stroke(rgb(0.48, 0.50, 0.54, 0.35), stroke * 0.35f, round = true))
        val height = 0.22f
        val width = stroke * 0.92f
        val tipTop = bottom - height * 1.15f
        for ((x, color) in listOf(left to rgb(0.90, 0.18, 0.20), right to rgb(0.18, 0.42, 0.92))) {
            val tip = RectF(x - width / 2, tipTop, x + width / 2, tipTop + height)
            drawRoundRect(tip, width * 0.22f, width * 0.22f, p.fill(color))
            drawRoundRect(
                tip.left + width * 0.18f, tip.top + height * 0.12f, tip.left + width * 0.46f, tip.top + height * 0.47f,
                0.03f, 0.03f, p.fill(FieldColors.WHITE.withAlpha(0.35)),
            )
        }
    }

    private fun Canvas.drawSlowdown(p: Paint) {
        val ink = rgb(0.05, 0.18, 0.22)
        val cream = rgb(1.0, 0.98, 0.94)
        fun egg(l: Float, t: Float, w: Float, h: Float, line: Float) {
            drawOval(l, t, l + w, t + h, p.fill(cream))
            drawOval(l, t, l + w, t + h, p.stroke(ink, line))
        }
        drawCircle(0.5f, 0.5f, 0.46f, p.fill(rgb(0.10, 0.85, 0.92)))
        drawCircle(0.5f, 0.5f, 0.44f, p.stroke(rgb(0.02, 0.55, 0.62), 0.07f))
        egg(0.20f, 0.30f, 0.50f, 0.36f, 0.035f)
        p.stroke(ink.withAlpha(0.55), 0.03f)
        drawLine(0.45f, 0.35f, 0.45f, 0.61f, p)
        drawLine(0.28f, 0.48f, 0.62f, 0.48f, p)
        egg(0.62f, 0.34f, 0.18f, 0.16f, 0.03f)
        drawOval(0.72f, 0.38f, 0.765f, 0.425f, p.fill(ink))
        for (x in floatArrayOf(0.24f, 0.38f, 0.50f)) egg(x, 0.58f, 0.10f, 0.08f, 0.025f)
        p.stroke(ink, 0.045f, round = true)
        for (x in floatArrayOf(0.14f, 0.085f)) {
            drawPath(Path().apply { moveTo(x + 0.07f, 0.38f); lineTo(x, 0.48f); lineTo(x + 0.07f, 0.58f) }, p)
        }
    }

    /** The player's own ball with a plus: one more of it. */
    private fun Canvas.drawLife(p: Paint) {
        drawBall(p, FieldColors.ball)
        for ((color, width) in listOf(rgb(0.45, 0.20, 0.0) to 0.27f, FieldColors.WHITE to 0.16f)) {
            p.stroke(color, width, round = true)
            drawLine(0.5f, 0.28f, 0.5f, 0.72f, p)
            drawLine(0.28f, 0.5f, 0.72f, 0.5f, p)
        }
    }

    /** A shield badge inside the bubble it puts around the ball. */
    private fun Canvas.drawShield(p: Paint) {
        drawBubble(p)
        val badge = Path().apply {
            moveTo(0.5f, 0.19f)
            lineTo(0.75f, 0.28f)
            lineTo(0.75f, 0.47f)
            cubicTo(0.75f, 0.64f, 0.64f, 0.75f, 0.5f, 0.81f)
            cubicTo(0.36f, 0.75f, 0.25f, 0.64f, 0.25f, 0.47f)
            lineTo(0.25f, 0.28f)
            close()
        }
        drawPath(badge, p.fill(FieldColors.shield))
        drawPath(badge, p.stroke(FieldColors.shieldEdge, 0.06f))
        p.stroke(FieldColors.WHITE, 0.08f, round = true)
        drawPath(Path().apply { moveTo(0.38f, 0.49f); lineTo(0.47f, 0.58f); lineTo(0.63f, 0.40f) }, p)
    }

    private fun Canvas.drawBubble(p: Paint) {
        drawCircle(0.5f, 0.5f, 0.47f, p.fill(rgb(0.27, 0.88, 0.48, 0.25)))
        drawCircle(0.5f, 0.5f, 0.465f, p.stroke(rgb(0.12, 0.66, 0.29), 0.055f))
        drawArc(0.13f, 0.13f, 0.87f, 0.87f, 195f, 60f, false, p.stroke(FieldColors.WHITE.withAlpha(0.9), 0.05f, round = true))
    }

    private fun Canvas.drawBlade(p: Paint) {
        val tip = 0.5f - 1 / BLADE_SIDE
        val root = tip * 0.74f
        val teeth = 12
        val step = 2 * PI / teeth
        fun x(angle: Double, radius: Float) = 0.5f + (cos(angle) * radius).toFloat()
        fun y(angle: Double, radius: Float) = 0.5f + (sin(angle) * radius).toFloat()
        val path = Path().apply {
            moveTo(x(0.0, root), y(0.0, root))
            for (i in 0 until teeth) {
                val a = i * step
                quadTo(x(a + step * 0.36, tip * 0.94f), y(a + step * 0.36, tip * 0.94f), x(a + step * 0.86, tip), y(a + step * 0.86, tip))
                lineTo(x(a + step, root), y(a + step, root))
            }
            close()
        }
        p.fill(FieldColors.WHITE)
        p.shader = RadialGradient(
            0.5f, 0.5f, tip, intArrayOf(rgb(0.60, 0.60, 0.60), rgb(0.80, 0.82, 0.87), rgb(0.95, 0.96, 0.99)),
            floatArrayOf(0.2f, 0.7f, 1f), Shader.TileMode.CLAMP,
        )
        drawPath(path, p)
        drawCircle(0.5f, 0.5f, tip * 0.52f, p.stroke(rgb(0.42, 0.44, 0.52), 1.2f / BLADE_SIDE))
        drawPath(path, p.stroke(FieldColors.mapEdge, 1.6f / BLADE_SIDE, round = true))
    }

    private fun Canvas.drawBase(width: Float, height: Float) {
        val p = Paint(Paint.ANTI_ALIAS_FLAG)
        p.shader = LinearGradient(
            0f, 0f, 0f, height, intArrayOf(rgb(1.0, 0.36, 0.36), rgb(0.84, 0.14, 0.18), rgb(0.56, 0.06, 0.11)),
            floatArrayOf(0f, 0.45f, 1f), Shader.TileMode.CLAMP,
        )
        drawRect(0f, 0f, width, height, p)
        p.fill(rgb(0.0, 0.0, 0.0, 0.22))
        var x = -height
        while (x < width) {
            drawPath(
                Path().apply { moveTo(x, height); lineTo(x + height, 0f); lineTo(x + height + 10, 0f); lineTo(x + 10, height); close() }, p,
            )
            x += 20
        }
        drawRect(0f, 1.6f, width, 3.2f, p.fill(FieldColors.WHITE.withAlpha(0.45)))
        drawRect(0f, 0f, width, 1.6f, p.fill(FieldColors.mapEdge))
    }
}

/** Draws sprites and the saw at any size without allocating. Units are the canvas's own. */
class SpriteBrush {
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
    private val matrix = Matrix()

    fun draw(canvas: Canvas, sprite: Bitmap, x: Float, y: Float, side: Float, degrees: Float = 0f, alpha: Float = 1f, mirrored: Boolean = false) {
        val s = side / sprite.width
        matrix.setTranslate(-sprite.width / 2f, -sprite.height / 2f)
        matrix.postScale(if (mirrored) -s else s, s)
        if (degrees != 0f) matrix.postRotate(degrees)
        matrix.postTranslate(x, y)
        paint.alpha = (alpha * 255).roundToInt().coerceIn(0, 255)
        canvas.drawBitmap(sprite, matrix, paint)
    }

    /** The saw across [width], its teeth reaching up to [top] and its base ending at [bottom]. */
    fun saw(canvas: Canvas, width: Float, top: Float, bottom: Float, seconds: Double, spins: Boolean) {
        val count = Sprites.bladeCount(width)
        for (i in 0..count) {
            val facing = if (i % 2 == 0) 1f else -1f
            val angle = if (spins) (seconds / 5 * 360 % 360).toFloat() * facing else 0f
            draw(canvas, Sprites.blade, width / count * i, top + Sprites.BLADE_SIDE / 2, Sprites.BLADE_SIDE, angle, mirrored = facing < 0)
        }
        paint.alpha = 255
        val base = Sprites.sawBase(width)
        matrix.setScale(width / base.width, Sprites.BASE_HEIGHT / base.height)
        matrix.postTranslate(0f, bottom - Sprites.BASE_HEIGHT)
        canvas.drawBitmap(base, matrix, paint)
    }

    /** A saw bar: a small copy of the saw, its body's top at [top] and the blades standing half out of it. */
    fun sawBar(canvas: Canvas, left: Float, top: Float, width: Float, seconds: Double, spins: Boolean) {
        val side = SawBars.BLADE_SIDE.toFloat()
        val run = max(0f, width - side)
        val gaps = max(1, (run / SawBars.BLADE_SPACING.toFloat()).roundToInt())
        for (i in 0..gaps) {
            val facing = if (i % 2 == 0) 1f else -1f
            val angle = if (spins) (seconds / 5 * 360 % 360).toFloat() * facing else 0f
            draw(canvas, Sprites.blade, left + side / 2 + run / gaps * i, top, side, angle, mirrored = facing < 0)
        }
        paint.alpha = 255
        val base = Sprites.sawBarBase(width)
        matrix.setScale(width / base.width, Tuning.BAR_HEIGHT.toFloat() / base.height)
        matrix.postTranslate(left, top)
        canvas.drawBitmap(base, matrix, paint)
    }
}

/** Points on the Burst star: eleven tips, the first straight up. */
fun burstStar(centerX: Float, centerY: Float, radius: Float): Path = Path().apply {
    val count = 22
    for (i in 0 until count) {
        val r = if (i % 2 == 0) radius else radius * 0.62f
        val angle = i * 2 * PI / count - PI / 2
        val x = centerX + (cos(angle) * r).toFloat()
        val y = centerY + (sin(angle) * r).toFloat()
        if (i == 0) moveTo(x, y) else lineTo(x, y)
    }
    close()
}

