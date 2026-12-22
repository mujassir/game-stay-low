package com.mujassir.staylow.ui

import com.mujassir.staylow.engine.FieldSize
import kotlin.math.max
import kotlin.math.min

/**
 * The screen in dp, and how much larger tablets draw each layer. Phones always use 1.
 *
 * On a tablet the phone's layout is scaled up instead of rearranged, so a run plays the same everywhere.
 */
data class ScreenSize(val width: Float, val height: Float, val safeBottom: Float) {
    private val isTablet = min(width, height) >= 600

    /** The in-run HUD, its buttons and the thumb strip. */
    val hudScale: Float = if (isTablet) max(1f, min(width / 390, height / 500)) else 1f

    /** Menus and panels. */
    val menuScale: Float = if (isTablet) max(1f, min(width / 640, height / 860)) else 1f

    /** Height of the thumb strip in dp, without the safe area below it. */
    private val strip = (if (isTablet) 56 else 112) * hudScale
    val stripHeight: Float get() = strip + safeBottom

    /** Screen dp per game point. A tablet's playfield above the strip is 700 points tall, about a phone's. */
    private val worldScale: Float = if (isTablet) max(1f, (height - stripHeight) / 700) else 1f

    fun field(hasThumbStrip: Boolean) = FieldSize(
        width = (width / worldScale).toDouble(),
        height = (height / worldScale).toDouble(),
        bottomInset = if (hasThumbStrip) (stripHeight / worldScale).toDouble() else 0.0,
    )
}
