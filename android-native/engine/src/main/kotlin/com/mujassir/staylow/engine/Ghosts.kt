package com.mujassir.staylow.engine

/** Where a player's ball is, in a form every screen can place on its own copy of the course. */
data class MatchBall(
    /** With [bar]: a share of that bar's width. Without: a share of the bars' track. */
    val x: Double,
    /** With [bar]: points from its top. Without: points down the course. */
    val y: Double,
    /** The bar's place in the course; -1 is the start bar. */
    val bar: Int?,
    /** The ball on the sender's screen, as shares of the track and the play height. */
    val screenX: Double?,
    val screenY: Double?,
)

/** Another player's ball: drawn a little behind live, and smoothed between messages. */
class Ghost internal constructor(val id: String, val colorIndex: Int) {
    private class Sample(val time: Double, val x: Double, val y: Double)

    private val samples = ArrayDeque<Sample>()
    var isShown = false
        private set

    /** A share of the bars' track. */
    var trackX = 0.0
        private set

    /** Points down the course from its start. */
    var courseY = 0.0
        private set

    internal fun add(now: Double, x: Double, y: Double) {
        samples.addLast(Sample(now, x.coerceIn(-0.2, 1.2), y))
        if (samples.size > KEPT) samples.removeFirst()
    }

    internal fun hide() {
        samples.clear()
        isShown = false
    }

    internal fun update(now: Double) {
        val time = now - DELAY
        val newest = samples.lastOrNull()
        // Nothing heard for a while: hide it rather than leave it frozen.
        isShown = newest != null && time - newest.time < SILENCE
        if (newest == null || !isShown) return
        val after = samples.indexOfFirst { it.time >= time }
        if (after <= 0) {
            trackX = newest.x
            courseY = newest.y
            return
        }
        val a = samples[after - 1]
        val b = samples[after]
        val span = b.time - a.time
        val part = if (span > 0) (time - a.time) / span else 1.0
        trackX = a.x + (b.x - a.x) * part
        courseY = a.y + (b.y - a.y) * part
    }

    private companion object {
        const val KEPT = 12
        const val DELAY = 0.1
        const val SILENCE = 1.5
    }
}
