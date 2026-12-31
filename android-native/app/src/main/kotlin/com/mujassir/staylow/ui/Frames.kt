package com.mujassir.staylow.ui

import androidx.compose.animation.core.withInfiniteAnimationFrameNanos
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.withFrameNanos

/**
 * Picks which of the screen's frames to draw for [fps] a second, evenly apart. One is left out only if the
 * next still comes in time, so it's never slower than asked: for 60, a 120 Hz screen draws every other
 * frame and a 90 Hz one all of them.
 */
class FramePace(fps: Int) {
    private val wait = 1.05e9 / fps
    private var drawn = 0L
    private var last = 0L

    fun draws(now: Long): Boolean {
        val next = now + (now - last)
        val isFirst = last == 0L
        last = now
        if (!isFirst && next - drawn <= wait) return false
        drawn = now
        return true
    }
}

/** Calls [frame] with the time, up to [fps] times a second, while [goes]. */
suspend fun eachFrame(fps: Int, goes: () -> Boolean = { true }, frame: (Long) -> Unit) {
    val pace = FramePace(fps)
    while (goes()) withFrameNanos { if (pace.draws(it)) frame(it) }
}

/** 0 to 1 over and over, at the pace of Graphics; [still] with reduced motion. Read it only while drawing. */
@Composable
fun rememberLoop(millis: Int, still: Float): State<Float> {
    val game = LocalGame.current
    val stands = game.reduceMotion
    val fps = game.graphics.pictureFrames
    val share = remember(stands) { mutableFloatStateOf(if (stands) still else 0f) }
    LaunchedEffect(share, fps, millis) {
        if (stands) return@LaunchedEffect
        val pace = FramePace(fps)
        var start = 0L
        while (true) withInfiniteAnimationFrameNanos {
            if (start == 0L) start = it - (share.floatValue * millis * 1e6).toLong()
            if (pace.draws(it)) share.floatValue = ((it - start) / 1e6 / millis % 1).toFloat()
        }
    }
    return share
}
