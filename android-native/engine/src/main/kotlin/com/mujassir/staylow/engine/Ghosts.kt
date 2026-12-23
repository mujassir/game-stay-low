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
    val isShown: Boolean get() = track.isShown

    internal fun forget() {
        track.reset()
        standIn = null
    }
}
