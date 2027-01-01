package com.mujassir.staylow.progression

/**
 * How often the pictures are drawn: smoother, or easier on the battery. The rules of a run, and what it
 * shows, are the same with each. As Graphics.swift on iPhone.
 */
enum class Graphics(
    val title: String,
    val note: String,
    /** Frames a second in a run. Never under 60: the ball would answer the thumbs later. */
    val runFrames: Int,
    /** For Home's game and the menus' moving pictures. */
    val pictureFrames: Int,
    /** Short, and too fast for 30 a second. */
    val confettiFrames: Int,
    /** The light that crosses a rank's shield once. */
    val shineFrames: Int,
) {
    SAVER("Battery saver", "Saves the most battery. Home stands still.", 60, 30, 30, 30),
    BALANCED("Balanced", "The full look, easy on the battery.", 60, 30, 60, 60),
    BEST("Best", "The smoothest picture. Uses more battery.", 120, 60, 60, 60);

    val homeMoves: Boolean get() = this != SAVER

    /** The phone's battery saver counts, whatever the player chose. */
    fun inUse(isSavingPower: Boolean): Graphics = if (isSavingPower) SAVER else this
}
