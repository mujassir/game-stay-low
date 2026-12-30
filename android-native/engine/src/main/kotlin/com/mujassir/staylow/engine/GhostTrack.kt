package com.mujassir.staylow.engine

import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/**
 * Where to draw another player's ball, from the places their phone sent. Late messages must not
 * show: the ball is played back by the sender's own clock, a little behind live, and further
 * behind on an uneven connection. It moves only the way a ball can: along its bar, off the edge,
 * then down, or up when a bar or the Shield throws it. When that would take much more than a
 * ball's speed it goes out of sight and comes back at the next right place, never flying there.
 *
 * Points across the course, and down it (the bars' own rise is not in it).
 */
class GhostTrack {
    /** One message: [time] is seconds since GO on the sender's phone; [barLeft] to [barRight] is the bar it sits on, when it does. */
    private class Sample(val time: Double, val x: Double, val y: Double, val barLeft: Double, val barRight: Double) {
        val resting get() = !barLeft.isNaN()
    }

    private val samples = ArrayDeque<Sample>()

    /** How late each of the last messages was: arrival less the time in it. */
    private val lateness = ArrayDeque<Double>()
    private var quickest = 0.0

    /** How far behind the quickest message to play: enough for nearly all to be here in time. */
    private var behind = 0.1
    private var playing = Double.NaN
    private var lastNow = 0.0
    private var hiddenUntil = 0.0

    /** Whether the ball is in sight, and where. */
    var isShown = false
        private set
    var x = 0.0
        private set
    var y = 0.0
        private set
    private var resting = false
    private var rising = false

    // What `way` found.
    private var wayX = 0.0
    private var wayY = 0.0
    private var wayResting = false
    private var wayRising = false

    fun reset() {
        samples.clear()
        lateness.clear()
        playing = Double.NaN
        lastNow = 0.0
        hiddenUntil = 0.0
        isShown = false
    }

    /** [barLeft] and [barRight]: the ends of the bar it sits on; none in the air. */
    fun add(time: Double, x: Double, y: Double, now: Double, barLeft: Double = Double.NaN, barRight: Double = Double.NaN) {
        // Back in the run after a rescue, or a new run: their clock moved.
        val last = samples.lastOrNull()
        if (last != null && time <= last.time) {
            if (time >= last.time - 1) return
            reset()
        }
        samples.addLast(Sample(time, x, y, barLeft, barRight))
        if (samples.size > 60) samples.removeFirst()
        lateness.addLast(now - time)
        if (lateness.size > 45) lateness.removeFirst()
        val sorted = lateness.sorted()
        quickest = sorted.first()
        behind = (sorted[((sorted.size - 1) * 0.96).toInt()] - quickest + 0.09).coerceIn(0.1, 0.4)
    }

    /** Moves the ball to its place now. False while it's out of sight. */
    fun update(now: Double): Boolean {
        val step = (now - lastNow).coerceIn(0.0, 0.1)
        lastNow = now
        val newest = samples.lastOrNull() ?: return false
        val target = now - quickest - behind
        playing = if (abs(target - playing) < 0.4) playing + step * (1 + (target - playing) * 2).coerceIn(0.75, 1.25) else target
        if (playing - newest.time >= HOLD_TIME || !findWay(playing)) return hide()
        if (isShown) {
            val most = MOST_ACROSS * step
            if (resting && wayResting && abs(y - wayY) < 0.5) {
                // On the same bar: roll there, no faster than a ball can.
                if (abs(wayX - x) > TOP_SPEED * 0.3) return hide(now + HIDE_TIME)
            } else if (
                abs(wayX - x) > most + SLIDE || wayY - y > MOST_FALL * step + 2 ||
                y - wayY > (if (wayRising || rising) MOST_RISE * step else 0.0) + 2
            ) {
                return hide(now + HIDE_TIME)
            }
            x = wayX.coerceIn(x - most, x + most)
        } else if (now < hiddenUntil) {
            return false
        } else {
            x = wayX
        }
        y = wayY
        resting = wayResting
        rising = wayRising
        isShown = true
        return true
    }

    /** Out of sight for a moment: something is in its way on this screen. */
    fun hideForNow(now: Double) {
        hide(now + HIDE_TIME)
    }

    private fun hide(until: Double = 0.0): Boolean {
        isShown = false
        hiddenUntil = max(hiddenUntil, until)
        return false
    }

    private fun found(x: Double, y: Double, resting: Boolean, rising: Boolean = false): Boolean {
        wayX = x
        wayY = y
        wayResting = resting
        wayRising = rising
        return true
    }

    private fun findWay(time: Double): Boolean {
        val after = samples.indexOfFirst { it.time > time }
        if (after < 0) {
            // Waiting for news: a ball on a bar rides it; one in the air can't hang there.
            val last = samples.last()
            return if (last.resting) found(last.x, last.y, true) else fall(last, time)
        }
        if (after == 0) return false
        val a = samples[after - 1]
        val b = samples[after]
        val span = b.time - a.time
        if (span > LONGEST_GAP) return a.resting && found(a.x, a.y, true)
        val share = (time - a.time) / span
        val x = a.x + (b.x - a.x) * share
        // Higher up on a bar isn't a throw: a ball only lands on its way down.
        if (!a.resting) return found(x, a.y + (b.y - a.y) * share, false, rising = isThrow(a, b))
        if (b.resting && abs(b.y - a.y) < 1) return found(x, a.y, true)
        // Thrown up off its bar.
        if (isThrow(a, b)) return found(x, a.y + (b.y - a.y) * share, false, rising = true)
        // Off its bar: over the edge first, then down.
        if (b.y <= a.y) return false
        if (b.x in a.barLeft..a.barRight) {
            // Their bar ends a little sooner than this screen's: it did go over the nearer edge.
            val edge = if (a.barRight - b.x < b.x - a.barLeft) a.barRight else a.barLeft
            if (abs(edge - b.x) >= EDGE_SLACK) return false
            // As long to the edge as a ball takes, with some time left to fall.
            val leaves = (abs(edge - a.x) / (TOP_SPEED * span)).coerceIn(0.25, 0.75)
            if (share < leaves) return found(a.x + (edge - a.x) * share / leaves, a.y, true)
            return found(edge, a.y + (b.y - a.y) * (share - leaves) / (1 - leaves), false)
        }
        val edge = if (b.x > a.barRight) a.barRight else a.barLeft
        val leaves = if (b.x == a.x) 0.0 else ((edge - a.x) / (b.x - a.x)).coerceIn(0.0, 1.0)
        if (share <= leaves) return found(x, a.y, true)
        return found(x, a.y + (b.y - a.y) * (share - leaves) / max(0.001, 1 - leaves), false)
    }

    /** Up no faster than the Shield throws. A faster hop up is a Burst's bar, which only they have. */
    private fun isThrow(a: Sample, b: Sample) = !b.resting && b.y < a.y && a.y - b.y < TOP_THROW * (b.time - a.time)

    /** In the air with no news: on as it was going, for a moment. */
    private fun fall(last: Sample, time: Double): Boolean {
        val ahead = time - last.time
        if (ahead >= FALL_TIME || samples.size < 2) return false
        val before = samples[samples.size - 2]
        val step = last.time - before.time
        if (before.resting || step <= 0 || step >= 0.2) return false
        val speed = min(TOP_FALL, (last.y - before.y) / step + Tuning.GRAVITY * step / 2)
        val later = min(TOP_FALL, speed + Tuning.GRAVITY * ahead)
        return found(last.x + (last.x - before.x) / step * ahead, last.y + (speed + later) / 2 * ahead, false, rising = speed < 0)
    }

    companion object {
        const val TOP_SPEED = 260.0
        const val TOP_FALL = 780.0

        /** The Shield's throw, and a little for rounding. */
        private const val TOP_THROW = 720.0

        /** The fastest it's drawn, to catch up: faster than a real ball. Past these it hides. */
        const val MOST_ACROSS = 395.0
        const val MOST_FALL = 1_075.0

        /** Thrown up, at most 700 (the Shield) on their phone. */
        const val MOST_RISE = 965.0
        const val HIDE_TIME = 0.05

        /** No news of a ball in the air: it falls on by itself this long. */
        const val FALL_TIME = 0.15

        /** Off its bar and still within its ends on this screen: at most this far from one. */
        private const val EDGE_SLACK = 25.0

        /** A step sideways this much too long is slid over a few frames, no faster than a ball can. */
        private const val SLIDE = 8.0

        /** Longer without a place than this and the way between isn't known. */
        private const val LONGEST_GAP = 0.25

        /** Nothing heard: a ball on a bar stays there this long. */
        private const val HOLD_TIME = 1.5
    }
}
