package com.mujassir.staylow.game

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import com.mujassir.staylow.engine.Bar
import com.mujassir.staylow.engine.BarKind
import com.mujassir.staylow.engine.Effect
import com.mujassir.staylow.engine.FieldSize
import com.mujassir.staylow.engine.Lives
import com.mujassir.staylow.engine.PickupKind
import com.mujassir.staylow.engine.PopupTone
import com.mujassir.staylow.engine.Tuning
import com.mujassir.staylow.progression.Look
import com.mujassir.staylow.progression.LookKind
import java.text.NumberFormat
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.random.Random

/** Something that flies, grows and fades by itself. Positions are in game points. */
private sealed class Fx(val z: Int, val delay: Double, val life: Double) {
    var age = 0.0

    /** [t] runs from 0 to 1 over [life]. */
    abstract fun draw(canvas: Canvas, t: Float, fx: Effects)
}

private fun easeOut(t: Float) = 1 - (1 - t) * (1 - t)
private fun mix(a: Float, b: Float, t: Float) = a + (b - a) * t

private enum class Shape { BLOCK, DISC, FLAT_RING, RING }

private class Piece(
    z: Int, delay: Double, life: Double,
    val shape: Shape, val x: Float, val y: Float, val w: Float, val h: Float, val color: Int,
    val dx: Float = 0f, val dy: Float = 0f, val angle: Float = 0f, val turn: Float = 0f,
    val scaleX: Float = 1f, val scaleY: Float = 1f, val corner: Float = 0f, val line: Float = 0f,
    /** Shown still until its [delay] is over, in place of what it is a piece of. */
    val waits: Boolean = false,
    /** Grows with ease-out instead of steadily. */
    val easedScale: Boolean = false,
    val scaleFrom: Float = 1f,
) : Fx(z, delay, life) {
    override fun draw(canvas: Canvas, t: Float, fx: Effects) {
        val moved = easeOut(t)
        val grown = if (easedScale) moved else t
        val p = fx.paint
        p.color = color
        p.alpha = (p.alpha * (1 - t)).roundToInt()
        canvas.save()
        canvas.translate(x + dx * moved, y + dy * moved)
        if (angle != 0f || turn != 0f) canvas.rotate(angle + turn * t)
        canvas.scale(mix(scaleFrom, scaleX, grown), mix(scaleFrom, scaleY, grown))
        when (shape) {
            Shape.BLOCK -> {
                p.style = Paint.Style.FILL
                if (corner > 0) canvas.drawRoundRect(-w / 2, -h / 2, w / 2, h / 2, corner, corner, p)
                else canvas.drawRect(-w / 2, -h / 2, w / 2, h / 2, p)
            }
            Shape.DISC -> {
                p.style = Paint.Style.FILL
                canvas.drawCircle(0f, 0f, w / 2, p)
            }
            Shape.FLAT_RING, Shape.RING -> {
                p.style = Paint.Style.STROKE
                p.strokeWidth = line
                canvas.drawOval(-w / 2, -h / 2, w / 2, h / 2, p)
            }
        }
        canvas.restore()
    }
}

private class Pop(
    z: Int, delay: Double, life: Double,
    val sprite: Bitmap, val x: Float, val y: Float, val side: Float, val scale: Float, val dx: Float = 0f, val dy: Float = 0f,
) : Fx(z, delay, life) {
    override fun draw(canvas: Canvas, t: Float, fx: Effects) =
        fx.brush.draw(canvas, sprite, x + dx * t, y + dy * t, side * mix(1f, scale, t), alpha = 1 - t)
}

/** A ring the magnet pulls into the ball, wherever the ball is by then. */
private class Pulled(delay: Double, val x: Float, val y: Float) : Fx(40, delay, 0.38) {
    override fun draw(canvas: Canvas, t: Float, fx: Effects) {
        val e = t * t * t
        fx.brush.draw(
            canvas, Sprites.ring, mix(x, fx.ballX, e), mix(y, fx.ballY, e), Tuning.RING_SIZE.toFloat() * (1 - 0.65f * e),
            degrees = Math.toDegrees(t * 3.8).toFloat(), alpha = min(1f, (1 - t) / 0.45f),
        )
    }
}

/** "3x Combo": pops in, settles, then rises and fades. */
private class Rising(val text: String, val size: Float, val color: Int, val x: Float, val y: Float) : Fx(80, 0.0, 0.95) {
    override fun draw(canvas: Canvas, t: Float, fx: Effects) {
        val s = t * life.toFloat()
        val scale = if (s < 0.1f) mix(0.45f, 1.28f, s / 0.1f) else if (s < 0.2f) mix(1.28f, 1f, (s - 0.1f) / 0.1f) else 1f
        val after = max(0f, s - 0.2f)
        val alpha = if (s < 0.08f) s / 0.08f else 1 - ((after - 0.3f) / 0.35f).coerceIn(0f, 1f)
        canvas.save()
        canvas.translate(x, y - 58 * easeOut(after / 0.75f))
        canvas.scale(scale, scale)
        fx.text.draw(canvas, text, 0f, 0f, size, color, alpha, outline = FieldColors.WHITE)
        canvas.restore()
    }
}

private class BurstTitle(val x: Float, val y: Float, val points: Int, val note: String?) : Fx(90, 0.0, 1.14) {
    override fun draw(canvas: Canvas, t: Float, fx: Effects) {
        val s = t * life.toFloat()
        val scale = if (s < 0.14f) mix(0.3f, 1.15f, s / 0.14f) else mix(1.15f, 1f, ((s - 0.14f) / 0.1f).coerceIn(0f, 1f))
        val out = ((s - 0.84f) / 0.3f).coerceIn(0f, 1f)
        val alpha = min(1f, s / 0.08f) * (1 - out)
        canvas.save()
        canvas.translate(x, y - 40 * out)
        canvas.scale(scale, scale)
        val brown = rgb(0.55, 0.24, 0.0)
        val score = "+${NumberFormat.getIntegerInstance().format(points)}"
        fun line(text: String, size: Float, color: Int, drop: Int, y: Float) {
            fx.text.draw(canvas, text, 0f, y + size * 0.07f, size, drop, alpha)
            fx.text.draw(canvas, text, 0f, y, size, color, alpha)
        }
        if (note != null) {
            line("AUTO BURST!", 40f, FieldColors.gold, brown, 0f)
            line(score, 26f, FieldColors.ink, FieldColors.WHITE, 42f)
            line(note, 18f, FieldColors.ink, FieldColors.WHITE, 74f)
        } else {
            line("BURST!", 50f, FieldColors.gold, brown, 0f)
            line(score, 26f, FieldColors.ink, FieldColors.WHITE, 46f)
        }
        canvas.restore()
    }
}

/** Text in the game's wide face, centred on a point. */
class FieldText(typeface: android.graphics.Typeface) {
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG).apply {
        this.typeface = typeface
        textAlign = Paint.Align.CENTER
        strokeJoin = Paint.Join.ROUND
    }

    fun width(text: String, size: Float): Float {
        paint.textSize = size
        return paint.measureText(text)
    }

    fun draw(canvas: Canvas, text: String, x: Float, y: Float, size: Float, color: Int, alpha: Float = 1f, outline: Int? = null, outlineWidth: Float = size * 0.12f) {
        paint.textSize = size
        val baseline = y - (paint.ascent() + paint.descent()) / 2
        if (outline != null) {
            paint.style = Paint.Style.STROKE
            paint.strokeWidth = outlineWidth
            paint.color = outline
            paint.alpha = (alpha * 255).roundToInt().coerceIn(0, 255)
            canvas.drawText(text, x, baseline, paint)
        }
        paint.style = Paint.Style.FILL
        paint.color = color
        paint.alpha = (paint.alpha * alpha).roundToInt().coerceIn(0, 255)
        canvas.drawText(text, x, baseline, paint)
    }
}

/** Everything short-lived in the playfield: pops, pop-ups, shattering bars, screen shake and flash. */
class Effects(internal val text: FieldText, private val random: Random = Random.Default) {
    private val live = ArrayList<Fx>()
    internal val brush = SpriteBrush()
    internal val paint = Paint(Paint.ANTI_ALIAS_FLAG)

    /** The phone's "Remove animations" setting. */
    var reduceMotion = false
    var looks: Map<LookKind, Look> = emptyMap()
    var field = FieldSize(393.0, 852.0)
    internal var ballX = 0f
        private set
    internal var ballY = 0f
        private set

    var shake = 0f
        private set
    var flash = 0f
        private set
    var flashColor = FieldColors.ink
        private set

    val isActive: Boolean get() = live.isNotEmpty() || shake > 0 || flash > 0

    fun clear() {
        live.clear()
        shake = 0f
        flash = 0f
    }

    fun update(dt: Double, ballX: Double, ballY: Double) {
        this.ballX = ballX.toFloat()
        this.ballY = ballY.toFloat()
        shake = max(0f, shake - (dt * 30).toFloat())
        flash = max(0f, flash - (dt * 1.5).toFloat())
        for (i in live.indices.reversed()) {
            val fx = live[i]
            fx.age += dt
            if (fx.age >= fx.delay + fx.life) live.removeAt(i)
        }
    }

    /** Draws what sits at [z] from one of [layers]. */
    fun draw(canvas: Canvas, layers: IntRange) {
        for (i in live.indices) {
            val fx = live[i]
            if (fx.z !in layers) continue
            val t = ((fx.age - fx.delay) / fx.life).toFloat()
            if (t < 0 && !(fx is Piece && fx.waits) && fx !is Pulled) continue
            fx.draw(canvas, t.coerceIn(0f, 1f), this)
        }
    }

    private fun add(fx: Fx) {
        // Kept in z order.
        var i = live.size
        while (i > 0 && live[i - 1].z > fx.z) i--
        live.add(i, fx)
    }

    private fun between(a: Double, b: Double): Float = random.nextDouble(a, b).toFloat()

    fun play(effect: Effect) {
        when (effect) {
            is Effect.Landing -> land(effect.x.toFloat(), effect.y.toFloat())
            is Effect.RingPop -> add(Pop(8, 0.0, 0.12, Sprites.ring, effect.x.toFloat(), effect.y.toFloat(), Tuning.RING_SIZE.toFloat(), 1.55f))
            is Effect.RingsPulled -> effect.points.forEachIndexed { i, (x, y) -> add(Pulled(i * 0.045, x.toFloat(), y.toFloat())) }
            is Effect.PickupPop -> pop(effect.kind, effect.x.toFloat(), effect.y.toFloat())
            is Effect.Popup -> popup(effect)
            is Effect.Burst -> burst(effect)
            is Effect.Death -> die(effect.x.toFloat(), effect.y.toFloat())
            is Effect.ShieldBroke -> breakShield(effect.x.toFloat(), effect.y.toFloat())
            is Effect.BarBroke -> if (!reduceMotion) {
                val bar = effect.bar
                shatter(bar, bar.x + bar.w / 2, bar.y + Tuning.BAR_HEIGHT / 2 - 40, 0.0, null)
            }
            is Effect.Cleared -> {
                flash = 1f
                flashColor = FieldColors.gold
                if (!reduceMotion) {
                    wave(effect.x.toFloat(), effect.y.toFloat(), FieldColors.gold, 12f, 0.0)
                    rays(effect.x.toFloat(), effect.y.toFloat(), intArrayOf(FieldColors.gold, FieldColors.green, FieldColors.ink))
                }
            }
        }
    }

    private fun pop(kind: PickupKind, x: Float, y: Float) = add(
        when (kind) {
            PickupKind.GEM -> Pop(9, 0.0, 0.2, Sprites.gem, x, y, Tuning.GEM_SIZE.toFloat(), 1.8f)
            PickupKind.MAGNET -> Pop(9, 0.0, 0.16, Sprites.magnet, x, y, Tuning.MAGNET_SIZE.toFloat(), 1.6f)
            PickupKind.SLOWDOWN -> Pop(9, 0.0, 0.16, Sprites.slowdown, x, y, Tuning.SLOWDOWN_SIZE.toFloat(), 1.6f)
            PickupKind.LIFE -> Pop(9, 0.0, 0.2, Sprites.life, x, y, Lives.LIFE_SIZE.toFloat(), 1.8f)
            PickupKind.SHIELD -> Pop(9, 0.0, 0.2, Sprites.shield, x, y, Lives.SHIELD_SIZE.toFloat(), 1.6f)
        },
    )

    /** The bubble pops off the ball. */
    private fun breakShield(x: Float, y: Float) {
        val size = Lives.BUBBLE_SIZE.toFloat()
        add(Pop(24, 0.0, 0.25, Sprites.bubble, x, y, size, if (reduceMotion) 1f else 1.7f))
        if (!reduceMotion) rays(x, y, intArrayOf(FieldColors.shield, FieldColors.WHITE, FieldColors.shieldEdge))
    }

    private fun popup(effect: Effect.Popup) {
        val color = when (effect.tone) {
            PopupTone.INK -> FieldColors.ink
            PopupTone.GREEN -> FieldColors.green
            PopupTone.DANGER -> FieldColors.danger
        }
        // On screen at the top of the pop, and clear of the Burst and 2× buttons.
        val half = text.width(effect.text, effect.size.toFloat()) * 0.64f
        val low = half + 64
        val x = effect.x.toFloat().coerceIn(low, max(low, field.width.toFloat() - half - 8))
        add(Rising(effect.text, effect.size.toFloat(), color, x, effect.y.toFloat() - 22))
    }

    private fun die(x: Float, y: Float) {
        shake = 12f
        flash = 0.45f
        flashColor = FieldColors.ink
        repeat(24) {
            val angle = between(0.0, 2 * PI)
            val life = random.nextDouble(0.2, 0.5)
            val reach = between(40.0, 180.0) * life.toFloat()
            add(Piece(20, 0.0, life, Shape.BLOCK, x, y, 3f, 3f, FieldColors.ink, dx = cos(angle) * reach, dy = sin(angle) * reach))
        }
    }

    private fun land(x: Float, y: Float) {
        if (reduceMotion) return
        when (looks[LookKind.LANDING]) {
            Look.DUST -> for (side in intArrayOf(-1, 1)) repeat(3) {
                add(
                    Piece(
                        9, 0.0, 0.35, Shape.DISC, x + side * 8, y - 4, between(6.0, 10.0), 0f, FieldColors.ink.withAlpha(0.35),
                        dx = side * between(14.0, 26.0), dy = -between(4.0, 12.0), scaleX = 1.8f, scaleY = 1.8f,
                    ),
                )
            }
            Look.RIPPLE -> add(
                Piece(
                    9, 0.0, 0.4, Shape.FLAT_RING, x, y, 24f, 8f, FieldColors.ink.withAlpha(0.6),
                    scaleX = 4f, scaleY = 4f, line = 2f, easedScale = true,
                ),
            )
            Look.STARS -> repeat(6) {
                add(
                    Piece(
                        9, 0.0, 0.45, Shape.BLOCK, x + between(-10.0, 10.0), y - 2, 5f, 5f, FieldColors.gold,
                        dx = between(-30.0, 30.0), dy = -between(14.0, 34.0), angle = 45f, turn = -180f, scaleX = 0.4f, scaleY = 0.4f, corner = 1f,
                    ),
                )
            }
            else -> Unit
        }
    }

    private fun burst(effect: Effect.Burst) {
        val palette = burstPalette(looks[LookKind.BURST] ?: Look.BURST_CLASSIC)
        shake = if (reduceMotion) 0f else 16f
        flash = 1f
        flashColor = palette.flash
        val x = effect.x.toFloat()
        val y = effect.y.toFloat()
        if (!reduceMotion) {
            wave(x, y, palette.firstWave, 16f, 0.0)
            wave(x, y, palette.secondWave, 8f, 0.09)
            rays(x, y, palette.rays)
            for (bar in effect.bars) {
                val middle = bar.y + Tuning.BAR_HEIGHT / 2
                if (middle < -20 || middle > field.height + 20) continue
                shatter(bar, effect.x, effect.y, hypot(bar.x + bar.w / 2 - effect.x, middle - effect.y) / 1500, palette.pieces)
            }
        }
        add(BurstTitle(field.width.toFloat() / 2, field.height.toFloat() * 0.42f, effect.points, effect.note))
    }

    /** A circle that grows until it leaves the screen. */
    private fun wave(x: Float, y: Float, color: Int, width: Float, delay: Double) {
        val end = field.height.toFloat() / 100
        add(
            Piece(
                25, delay, 0.6, Shape.RING, x, y, 200f, 200f, color,
                scaleX = end, scaleY = end, line = width, easedScale = true, scaleFrom = 0.1f,
            ),
        )
    }

    private fun rays(x: Float, y: Float, colors: IntArray) = repeat(18) { i ->
        val angle = i / 18f * 2 * PI.toFloat()
        val reach = between(130.0, 230.0)
        add(
            Piece(
                26, 0.0, 0.45, Shape.BLOCK, x, y, 30f, 5f, colors[i % colors.size],
                dx = cos(angle) * reach, dy = sin(angle) * reach, angle = Math.toDegrees(angle.toDouble()).toFloat(), scaleX = 0.2f, corner = 2.5f,
            ),
        )
    }

    /** Pieces stand in for the bar until [delay], then fly away from the origin and tumble. */
    private fun shatter(bar: Bar, originX: Double, originY: Double, delay: Double, colors: IntArray?) {
        val own = when {
            bar.isFinish -> finishColors
            bar.hurdle != null -> hurdleColors.getValue(bar.hurdle!!)
            bar.kind == BarKind.SAW -> sawColors
            else -> barColors(looks[LookKind.BAR] ?: Look.BAR_CLASSIC, onMap = false)
        }.fill
        val count = max(3, (bar.w / 24).toInt())
        val width = bar.w / count
        val y = bar.y + Tuning.BAR_HEIGHT / 2
        for (i in 0 until count) {
            val x = bar.x + width * (i + 0.5)
            val length = max(1.0, hypot(x - originX, y - originY))
            val push = random.nextDouble(70.0, 160.0)
            add(
                Piece(
                    20, delay, random.nextDouble(0.45, 0.7), Shape.BLOCK, x.toFloat(), y.toFloat(), width.toFloat(), Tuning.BAR_HEIGHT.toFloat(),
                    colors?.let { it[i % it.size] } ?: own,
                    dx = ((x - originX) / length * push).toFloat() + between(-40.0, 40.0),
                    dy = ((y - originY) / length * push).toFloat() + between(-40.0, 40.0),
                    turn = between(-286.0, 286.0), scaleX = 0.2f, scaleY = 0.2f, waits = true,
                ),
            )
        }
        for (ring in bar.rings) {
            add(
                Pop(
                    21, delay, 0.5, Sprites.ring, (bar.x + ring.localX).toFloat(), (bar.y - Tuning.RING_HOVER).toFloat(), 14f, 0.1f,
                    dx = between(-60.0, 60.0), dy = -between(20.0, 90.0),
                ),
            )
        }
    }
}
