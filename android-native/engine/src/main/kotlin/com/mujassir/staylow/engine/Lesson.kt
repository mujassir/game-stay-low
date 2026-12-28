package com.mujassir.staylow.engine

import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

/**
 * One step of Learn by playing: the real play screen, with bars set out for one move.
 * Nothing is banked or recorded, and the ball comes back after a fall. iPhone: Game/Lesson.swift.
 */
enum class LessonStep(private val hold: String, private val slide: String, val praise: String, val praiseSeconds: Double) {
    ROLL("Hold the right side. The ball rolls right.", "Slide your thumb. The ball follows.", "That’s it!", 0.7),
    DROP("Roll off the edge to drop.", "Nice! Every landing scores.", 1.1),
    RINGS("Drop, then roll through all the rings.", "All of them! That’s a Sweep: +100.", 1.5),
    COMBO("Now fall past three bars in one drop.", "3x Combo! +900.", 1.8),
    BURST("Burst is full. Tap it to clear all bars.", "Boom! Rings fill it again.", 1.5),
    RISE("Now the bars rise. Keep dropping and stay low.", "You’ve got it!", 0.8);

    constructor(text: String, praise: String, praiseSeconds: Double) : this(text, text, praise, praiseSeconds)

    /** What to do. One thumb slides; two thumbs hold a side. */
    fun text(slides: Boolean) = if (slides) slide else hold

    companion object {
        /** Bars to pass in the last step. */
        const val BARS_TO_PASS = 5

        /** Bars to fall past in one drop. */
        const val BARS_TO_SKIP = 3
    }
}

enum class LessonPhase { DOING, PRAISE, FINISHED }

/** Where a lesson is, for the words over the play screen. */
data class LessonProgress(val steps: List<LessonStep>, val index: Int = 0, val phase: LessonPhase = LessonPhase.DOING) {
    val step: LessonStep get() = steps[min(index, steps.lastIndex)]

    /** Steps already done. */
    val done: Int get() = if (phase == LessonPhase.DOING) index else min(index + 1, steps.size)
}

/** A lesson being played. Its bars stand still while the player tries each move. */
internal class LessonRunState(var progress: LessonProgress) {
    /** Praise showing for this much longer. */
    var praiseLeft = 0.0

    /** Where the ball was when the step began. */
    var startX = 0.0

    /** Bars fallen past in the drop that just ended; null until one does. */
    var landed: Int? = null
    var hasBurst = false

    /** Bars cleared when the step began. */
    var barsAtStart = 0

    /** The bar with the rings to take. */
    var ringBar: Bar? = null

    /** Seconds without a thumb down, before the pale ball shows the move. */
    var idle = 0.0
    var move: Move? = null

    /** New bars come from below, as in a run. */
    val flows get() = hasBurst || progress.step == LessonStep.RISE

    /** Where the pale ball drops off, how far it falls, and where it rolls to. */
    class Move(val exit: Double, val fall: Double, val end: Double)

    companion object {
        const val RISE_SPEED = 55.0
    }
}

/** A pale ball that makes the move, over and over, until the player does. Times are since [since] on the engine's clock. */
class LessonGuide internal constructor(private val startX: Double, private val startY: Double, private val move: LessonRunState.Move, val since: Double) {
    private val offAt = FADE_IN + abs(move.exit - startX) / SPEED
    private val fallTime = sqrt(max(0.0, move.fall) / 520)
    private val downAt = offAt + fallTime
    private val endAt = downAt + abs(move.end - move.exit) / SPEED
    private val loop = endAt + 0.85

    val endX: Double get() = move.end
    val endY: Double get() = startY + move.fall

    private fun time(seconds: Double) = seconds % loop

    fun x(seconds: Double): Double {
        val t = time(seconds)
        return if (t < downAt) between(startX, move.exit, (t - FADE_IN) / (offAt - FADE_IN)) else between(move.exit, move.end, (t - downAt) / (endAt - downAt))
    }

    fun y(seconds: Double): Double {
        val t = time(seconds)
        if (t <= offAt || fallTime == 0.0) return startY
        val share = min(1.0, (t - offAt) / fallTime)
        return startY + move.fall * share * share
    }

    fun alpha(seconds: Double): Double {
        val t = time(seconds)
        return 0.5 * if (t < FADE_IN) t / FADE_IN else (1 - (t - endAt - 0.25) / 0.25).coerceIn(0.0, 1.0)
    }

    /** All of the way when there is no way to go. */
    private fun between(a: Double, b: Double, share: Double) = if (share.isFinite()) a + (b - a) * share.coerceIn(0.0, 1.0) else b

    private companion object {
        const val FADE_IN = 0.2
        const val SPEED = 170.0
    }
}
