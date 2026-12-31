package com.mujassir.staylow.game

import com.mujassir.staylow.engine.CourseRandom
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min
import kotlin.random.Random

/**
 * The game that plays itself behind Home: a ball that rolls off each bar, drops to the next and
 * picks up rings. Only a picture: no score, bank, sound or real run. Units are Home's dp.
 */
class HomeGame(
    private val lane: ClosedFloatingPointRange<Float>,
    private val height: Float,
    /** Bars rise this high before the ball rolls off. */
    private val target: Float,
    seed: ULong = Random.nextLong().toULong(),
) {
    class Ring(val x: Float) {
        var isTaken = false
    }

    /** [side] is the way the ball rolls off: -1 or 1. */
    class Bar(val x: Float, var y: Float, val width: Float, val side: Int, landing: Float) {
        /** Where the ball's centre is once it is clear of the bar. */
        val exit = x + side * (width / 2 + BALL_RADIUS)

        /** Up to three rings between where the ball lands and where it rolls off. */
        val rings: List<Ring> = run {
            val end = x + side * width / 2
            val direction = if (end < landing) -1 else 1
            List(min(3, (abs(end - landing) / 24).toInt())) { Ring(landing + direction * ((it + 1) * 24 - 2)) }
        }
    }

    class Popup(val text: String, val x: Float, var y: Float) {
        var alpha = 1f
    }

    private val random = CourseRandom(seed)
    private val allBars = ArrayDeque<Bar>()
    private val allPopups = mutableListOf<Popup>()
    val bars: List<Bar> get() = allBars
    val popups: List<Popup> get() = allPopups

    var ballX = 0f
        private set
    var ballY = 0f
        private set

    /** 1 on landing, then down to 0. */
    var squash = 0f
        private set
    var seconds = 0f
        private set

    private var current = 0
    private var isOnBar = true
    private var rollSpeed = 0f
    private var fallSpeed = 0f
    private var fallX = 0f

    init {
        val middle = (lane.start + lane.endInclusive) / 2
        ballX = middle - 20
        ballY = target - BALL_RADIUS
        allBars += Bar(middle, target, MIN_WIDTH + 20, 1, ballX)
        addBars()
        // Open mid-game, with the ball on its way down.
        repeat(150) { step(0.02f) }
    }

    /** Moves on by the time since the last frame. After a long break it goes on where it was. */
    fun advance(time: Float) {
        // In steps of a 60th at most: the ball rolls and lands the same however often Home is drawn.
        val whole = time.coerceIn(0f, 0.04f)
        val steps = ceil(whole * 60 - 0.01f).toInt().coerceAtLeast(1)
        repeat(steps) { step(whole / steps) }
    }

    private fun step(dt: Float) {
        seconds += dt
        for (bar in allBars) bar.y -= SPEED * dt
        while (current > 0 && allBars.first().y < -20) {
            allBars.removeFirst()
            current--
        }
        addBars()

        squash = max(0f, squash - dt * 5)
        if (isOnBar) roll(dt) else fall(dt)

        for (popup in allPopups) {
            popup.y -= 34 * dt
            popup.alpha -= 1.1f * dt
        }
        allPopups.removeAll { it.alpha <= 0 }
    }

    private fun roll(dt: Float) {
        val bar = allBars[current]
        ballY = bar.y - BALL_RADIUS
        val wanted = if (bar.y < target) bar.side * 135f else 0f
        rollSpeed += (wanted - rollSpeed) * min(1f, dt * 6)
        ballX += rollSpeed * dt
        for (ring in bar.rings) if (!ring.isTaken && abs(ring.x - ballX) < 12) {
            ring.isTaken = true
            allPopups += Popup("+25", ring.x, bar.y - 34)
        }
        if ((ballX - bar.x) * bar.side > bar.width / 2) {
            isOnBar = false
            fallSpeed = 0f
            fallX = bar.exit
            current++
        }
    }

    private fun fall(dt: Float) {
        fallSpeed += 1000 * dt
        ballY += fallSpeed * dt
        ballX += (fallX - ballX) * min(1f, dt * 10)
        val bar = allBars[current]
        if (ballY < bar.y - BALL_RADIUS) return
        ballY = bar.y - BALL_RADIUS
        isOnBar = true
        squash = 1f
        rollSpeed = 0f
        allPopups += Popup("+100", ballX, bar.y - 40)
    }

    private fun addBars() {
        while (allBars.last().y < height + GAP) allBars += next(allBars.last())
    }

    /** A bar under the one before, wherever the ball drops off it. */
    private fun next(last: Bar): Bar {
        val width = MIN_WIDTH + random.unit().toFloat() * (MAX_WIDTH - MIN_WIDTH)
        val x = (last.exit + (random.unit().toFloat() - 0.5f) * 0.7f * width).coerceIn(lane.start + width / 2, lane.endInclusive - width / 2)
        var side = if (last.exit > x) -1 else 1
        // Room for the ball beside the bar, inside the lane.
        if (side > 0 && x + width / 2 + 2 * BALL_RADIUS > lane.endInclusive) side = -1
        if (side < 0 && x - width / 2 - 2 * BALL_RADIUS < lane.start) side = 1
        return Bar(x, last.y + GAP, width, side, last.exit)
    }

    companion object {
        const val BALL_RADIUS = 11f
        const val BAR_HEIGHT = 12f

        /** A ring's centre above its bar. */
        const val RING_LIFT = 13f
        private const val GAP = 100f
        private const val SPEED = 40f
        private const val MIN_WIDTH = 84f
        private const val MAX_WIDTH = 128f
    }
}
