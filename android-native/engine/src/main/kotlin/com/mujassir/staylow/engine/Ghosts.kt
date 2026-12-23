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

/** Another player's ball: drawn a little behind live, the way [GhostTrack] says. */
class Ghost internal constructor(val id: String, val colorIndex: Int) {
    internal val track = GhostTrack()

    /** Their bar isn't on this screen: how many bars on the one standing in for it is. */
    internal var standIn: Int? = null

    /**
     * How far to one side of its place on their screen it is here: screens of different widths have
     * their bars a little apart. By the bar it was measured at; none while it sits on one.
     */
    private class Shift(val bar: Int?, val x: Double, val y: Double)

    private var shift: Shift? = null

    /** The shift it left the last bar with, to go from on the way down. */
    private var shiftStart: Shift? = null

    /**
     * Between two bars the ball goes from one bar's shift to the next one's bit by bit, rather than
     * jump sideways as the next bar becomes the one it's measured from. [plain]: its place going by
     * their screen; [end]: how far down the next bar holds it.
     */
    internal fun evenOut(x: Double, y: Double, plain: Double, resting: Boolean, bar: Int, end: Double): Double {
        var by = x - plain
        val from = shift
        if (!resting && from != null) {
            if (from.bar != bar) shiftStart = from
            val start = shiftStart ?: from
            by = start.x + (by - start.x) * ((y - start.y) / maxOf(1.0, end - start.y)).coerceIn(0.0, 1.0)
        } else {
            shiftStart = null
        }
        shift = Shift(if (resting) null else bar, by, y)
        return plain + by
    }

    val isShown: Boolean get() = track.isShown

    internal fun forget() {
        track.reset()
        standIn = null
        shift = null
        shiftStart = null
    }
}
