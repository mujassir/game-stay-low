package com.mujassir.staylow.game

import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import com.mujassir.staylow.engine.Bar
import com.mujassir.staylow.engine.GameEngine
import com.mujassir.staylow.engine.BarKind
import com.mujassir.staylow.engine.Hurdle
import com.mujassir.staylow.engine.LessonPhase
import com.mujassir.staylow.engine.LessonStep
import com.mujassir.staylow.engine.Lives
import com.mujassir.staylow.engine.Tuning
import com.mujassir.staylow.progression.Look
import com.mujassir.staylow.progression.LookKind
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.random.Random

/** Draws a run. Reads the engine only while drawing, and allocates nothing per frame. Units are game points. */
class Playfield(private val engine: GameEngine, private val effects: Effects, private val text: FieldText, private val showsOthers: () -> Boolean = { true }) {
    private companion object {
        const val HALF_PAYS = "2x points"
    }

    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val brush = SpriteBrush()
    private val random = Random(7)
    private val house = Path()
    private var plain = barColors(Look.BAR_CLASSIC, onMap = false)

    fun newRun(looks: Map<LookKind, Look>) {
        plain = barColors(looks[LookKind.BAR] ?: Look.BAR_CLASSIC, engine.mapLevel != null)
    }

    /** [part]: how far between the last two steps to draw, 0 to 1. */
    fun draw(canvas: Canvas, part: Double) {
        val field = engine.field
        val width = field.width.toFloat()
        canvas.save()
        val shake = effects.shake
        if (shake > 0) canvas.translate(random.nextFloat() * 2 * shake - shake, random.nextFloat() * 2 * shake - shake)

        drawGreenHalf(canvas)
        val bars = engine.bars
        for (i in bars.indices) drawBar(canvas, bars[i], part)
        fill(FieldColors.danger, 0.08f)
        canvas.drawRect(0f, 0f, width, 36f, paint)
        fill(FieldColors.danger, 0.5f)
        canvas.drawRect(0f, 0f, width, 3f, paint)
        for (i in bars.indices) drawPickups(canvas, bars[i], part)
        effects.draw(canvas, 0..9)

        val ghosts = engine.ghosts
        // Hidden by choice; while watching there's nothing else to see.
        if (ghosts.isNotEmpty() && (engine.isSpectating || showsOthers())) for (i in ghosts.indices) {
            val ghost = ghosts[i]
            if (!ghost.isShown) continue
            brush.draw(canvas, Sprites.playerBall(ghost.colorIndex), engine.ghostX(ghost).toFloat(), engine.ghostY(ghost, part).toFloat(), Tuning.BALL_RADIUS.toFloat() * 2)
        }

        engine.lessonGuide?.let { guide ->
            // Reduced motion: only where the ball should end up.
            val still = effects.reduceMotion
            val seconds = engine.animTime - guide.since
            brush.draw(
                canvas, Sprites.ball, (if (still) guide.endX else guide.x(seconds)).toFloat(), (if (still) guide.endY else guide.y(seconds)).toFloat(),
                Tuning.BALL_RADIUS.toFloat() * 2, alpha = if (still) 0.45f else guide.alpha(seconds).toFloat(),
            )
        }

        val x = mix(engine.prevBallX, engine.ballX, part)
        val y = mix(engine.prevBallY, engine.ballY, part)
        if (!engine.isAway) {
            val ball = if (engine.magnetRemaining > 0) Sprites.magnetBall else Sprites.ball
            drawBubble(canvas, x, y)
            brush.draw(canvas, ball, x, y, Tuning.BALL_RADIUS.toFloat() * 2)
        }

        val bottom = field.playHeight.toFloat()
        val raise = mix(engine.prevSawRaise, engine.sawRaise, part)
        if (raise > 0) {
            fill(rgb(0.56, 0.06, 0.11), 1f)
            canvas.drawRect(0f, bottom - raise - 1, width, bottom, paint)
        }
        brush.saw(canvas, width, bottom - Tuning.SAW_HEIGHT.toFloat() - raise, bottom - raise, engine.animTime, !effects.reduceMotion)
        effects.draw(canvas, 10..100)
        canvas.restore()

        if (effects.flash > 0) {
            fill(effects.flashColor, effects.flash * 0.3f)
            canvas.drawRect(0f, 0f, width, field.height.toFloat(), paint)
        }
    }

    private fun mix(a: Double, b: Double, part: Double) = (a + (b - a) * part).toFloat()

    private fun fill(color: Int, alpha: Float) {
        paint.style = Paint.Style.FILL
        paint.color = color
        paint.alpha = (paint.alpha * alpha).roundToInt()
    }

    /** Learn by playing: the lower half, lit while the goal is to land in it, with what it pays. */
    private fun drawGreenHalf(canvas: Canvas) {
        val lesson = engine.lesson ?: return
        if (lesson.step != LessonStep.LAND_LOW || lesson.phase == LessonPhase.FINISHED) return
        val width = engine.field.width.toFloat()
        val bottom = engine.field.playHeight.toFloat()
        val edge = bottom / 2
        fill(FieldColors.green, 0.26f)
        canvas.drawRect(0f, edge, width, bottom, paint)
        fill(FieldColors.green, 1f)
        var x = 0f
        while (x < width) {
            canvas.drawRect(x, edge - 1.5f, x + 12, edge + 1.5f, paint)
            x += 21
        }
        text.draw(canvas, HALF_PAYS, 14 + text.width(HALF_PAYS, 16f) / 2, edge + 20, 16f, FieldColors.ink)
    }

    /** A lesson's new bars fade in. */
    private fun shown(bar: Bar) = bar.appearsAt?.let { ((engine.animTime - it) / 0.25).coerceIn(0.0, 1.0).toFloat() } ?: 1f

    private fun drawBar(canvas: Canvas, bar: Bar, part: Double) {
        val hurdle = bar.hurdle
        val colors = when {
            bar.isFinish -> finishColors
            hurdle != null -> hurdleColors.getValue(hurdle)
            bar.kind == BarKind.HOT -> hotColors
            bar.kind == BarKind.SAW -> sawColors
            else -> plain
        }
        val height = Tuning.BAR_HEIGHT.toFloat()
        val x = mix(bar.prevX, bar.x, part)
        val y = mix(bar.prevY, bar.y, part)
        val right = x + bar.w.toFloat()
        // Blinking bars fade to a ghost, and show at half strength just before they come back.
        val shown = shown(bar)
        val alpha = shown * if (bar.solid) 1f else if (bar.returning) 0.45f else 0.18f
        if (bar.solid) {
            fill(colors.shadow, shown)
            canvas.drawRoundRect(x, y + 2.5f, right, y + height + 2.5f, height / 2, height / 2, paint)
        }
        if (bar.kind == BarKind.SAW) {
            brush.sawBar(canvas, x, y, bar.w.toFloat(), engine.animTime, !effects.reduceMotion)
            return
        }
        val hotLeft = bar.hotLeft
        val jitter = if ((bar.crumbleLeft != null || hotLeft != null) && !effects.reduceMotion) random.nextFloat() * 3 - 1.5f else 0f
        fill(colors.fill, alpha)
        canvas.drawRoundRect(x + jitter, y, right + jitter, y + height, height / 2, height / 2, paint)
        if (hotLeft != null) {
            // Heating up under the ball: yellow shows through as the time runs out.
            val heat = (1 - hotLeft / engine.skills.handling.hotTime).coerceIn(0.0, 1.0).toFloat()
            fill(FieldColors.gold, alpha * heat * 0.85f)
            canvas.drawRoundRect(x + jitter, y, right + jitter, y + height, height / 2, height / 2, paint)
        }
        if (colors.edgeWidth > 0) {
            paint.style = Paint.Style.STROKE
            paint.strokeWidth = colors.edgeWidth
            paint.color = colors.edge
            paint.alpha = (alpha * 255).roundToInt()
            canvas.drawRoundRect(x + jitter, y, right + jitter, y + height, height / 2, height / 2, paint)
        }
        if (hurdle == Hurdle.CONVEYOR) {
            text.draw(canvas, if (bar.direction < 0) "‹ ‹ ‹" else "› › ›", (x + right) / 2, y + height / 2 - 1, 13f, rgb(0.1, 0.1, 0.1), 0.75f)
        }
        if (bar.isFinish) drawFinish(canvas, x, y, right)
    }

    /** The FINISH plate, a chequered flag at each end, and home below the line. */
    private fun drawFinish(canvas: Canvas, left: Float, top: Float, right: Float) {
        val height = Tuning.BAR_HEIGHT.toFloat()
        val middle = (left + right) / 2
        fill(FieldColors.WHITE, 0.7f)
        canvas.drawRoundRect(left + 8, top + 2.25f, right - 8, top + 4.75f, 1.25f, 1.25f, paint)
        drawFlag(canvas, left + 22, top, 1f)
        drawFlag(canvas, right - 22, top, -1f)

        val plateTop = top + height / 2 - 13
        fill(FieldColors.WHITE, 1f)
        canvas.drawRoundRect(middle - 47, plateTop + 1, middle + 47, plateTop + 25, 7f, 7f, paint)
        paint.style = Paint.Style.STROKE
        paint.strokeWidth = 2f
        paint.color = FieldColors.mapEdge
        canvas.drawRoundRect(middle - 47, plateTop + 1, middle + 47, plateTop + 25, 7f, 7f, paint)
        text.draw(canvas, "FINISH", middle, top + height / 2, 14f, FieldColors.mapEdge)

        val ground = top + height / 2 + 100
        drawFlag(canvas, middle - 58, ground, -1f)
        drawFlag(canvas, middle + 58, ground, 1f)
        house.rewind()
        house.moveTo(middle, ground - 46)
        house.lineTo(middle + 27, ground - 22)
        house.lineTo(middle + 20, ground - 22)
        house.lineTo(middle + 20, ground)
        house.lineTo(middle + 6, ground)
        house.lineTo(middle + 6, ground - 15)
        house.lineTo(middle - 6, ground - 15)
        house.lineTo(middle - 6, ground)
        house.lineTo(middle - 20, ground)
        house.lineTo(middle - 20, ground - 22)
        house.lineTo(middle - 27, ground - 22)
        house.close()
        paint.strokeWidth = 5f
        paint.strokeJoin = Paint.Join.ROUND
        paint.color = FieldColors.mapEdge
        canvas.drawPath(house, paint)
        fill(FieldColors.gold, 1f)
        canvas.drawPath(house, paint)
    }

    /** A chequered flag standing at ([x], [ground]), flying to the right when [side] is 1. */
    private fun drawFlag(canvas: Canvas, x: Float, ground: Float, side: Float) {
        fill(FieldColors.ink, 1f)
        canvas.drawRoundRect(x - 1.25f, ground - 27, x + 1.25f, ground, 1.25f, 1.25f, paint)
        val near = x + side * 1.25f
        val far = near + side * 20
        fill(FieldColors.WHITE, 1f)
        canvas.drawRect(minOf(near, far), ground - 26, maxOf(near, far), ground - 13, paint)
        fill(FieldColors.ink, 1f)
        val cell = 13f / 3
        for (row in 0..2) for (column in 0..3) {
            if ((row + column) % 2 != 0) continue
            val a = near + side * column * 5
            val b = a + side * 5
            canvas.drawRect(minOf(a, b), ground - 26 + row * cell, maxOf(a, b), ground - 26 + (row + 1) * cell, paint)
        }
    }

    /** The Shield around the ball, behind it so the ball keeps its colour. It blinks when it is about to run out; without motion it only turns fainter. */
    private fun drawBubble(canvas: Canvas, x: Float, y: Float) {
        val left = engine.shieldRemaining
        if (left <= 0) return
        val ending = left < Lives.SHIELD_WARNING
        val alpha = if (!ending) 1f else if (effects.reduceMotion) 0.55f else if (left % 0.4 < 0.2) 0.3f else 1f
        brush.draw(canvas, Sprites.bubble, x, y, Lives.BUBBLE_SIZE.toFloat(), alpha = alpha)
    }

    private fun drawPickups(canvas: Canvas, bar: Bar, part: Double) {
        val time = engine.animTime
        val x = mix(bar.prevX, bar.x, part)
        val y = mix(bar.prevY, bar.y, part)
        // So neighbouring bars don't bob together.
        val phase = bar.id * 2.4
        fun bob(speed: Double, offset: Double, size: Double) = (sin(time * speed + phase + offset) * size).toFloat()
        val row = y - Tuning.RING_HOVER.toFloat()
        for (i in bar.rings.indices) {
            val ring = bar.rings[i]
            brush.draw(canvas, Sprites.ring, x + ring.localX.toFloat(), row - bob(4.2, ring.slot * 0.7, 3.0), Tuning.RING_SIZE.toFloat(), alpha = shown(bar))
        }
        if (bar.hasMagnet) {
            brush.draw(canvas, Sprites.magnet, x + bar.magnetLocalX.toFloat(), row - bob(3.6, 1.3, 2.5), Tuning.MAGNET_SIZE.toFloat())
        }
        if (bar.hasLife) {
            brush.draw(canvas, Sprites.life, x + bar.savingLocalX.toFloat(), row - bob(3.8, 0.9, 3.0), Lives.LIFE_SIZE.toFloat())
        }
        if (bar.hasShield) {
            brush.draw(canvas, Sprites.shield, x + bar.savingLocalX.toFloat(), row - bob(3.4, 1.7, 2.5), Lives.SHIELD_SIZE.toFloat())
        }
        if (bar.hasGem) {
            brush.draw(canvas, Sprites.gem, x + bar.gemLocalX.toFloat(), row - bob(3.8, 0.5, 3.0), Tuning.GEM_SIZE.toFloat())
        }
        if (bar.hasSlowdown) {
            brush.draw(
                canvas, Sprites.slowdown, x + bar.slowdownLocalX.toFloat(), y - bar.slowdownHover.toFloat() - bob(3.4, 2.1, 2.5),
                Tuning.SLOWDOWN_SIZE.toFloat(),
            )
        }
    }
}
