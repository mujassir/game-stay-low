package com.mujassir.staylow.engine

import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

/**
 * One goal of Learn by playing: a guided practice on the real play screen, where a fall costs nothing and
 * says what went wrong. Nothing is banked or recorded. Design: Docs/how-to-play.md. iPhone: Game/Lesson.swift.
 *
 * [target] is how many times, or bars, it takes; free play counts seconds instead. [title] is on the goal card,
 * [praise] is said once it's done, and [learned] is what it taught, at the end.
 */
enum class LessonStep(val target: Int, val title: String, val praise: String, val learned: String?) {
    DROP(2, "Drop to a lower bar", "Nice drops!", "Roll off the edge to drop"),
    STAY_LOW(5, "Stay below the red line", "You’re staying low!", "Drop before the red line"),
    LAND_LOW(3, "Land in the green half", "Low pays double!", "Land low for double points"),
    COMBO(1, "Skip 2 bars in one drop", "That’s a combo!", "Skip bars for a combo"),
    BURST(1, "Tap Burst", "Boom!", "Tap Burst when it’s full"),
    FREE_PLAY(0, "Now try it all", "You’ve got it!", null);

    /** Under the title. One thumb slides; two thumbs hold a side. */
    fun hint(slides: Boolean, rollsRight: Boolean) = when (this) {
        DROP -> if (slides) "Slide your thumb to roll" else if (rollsRight) "Hold the right side to roll" else "Now hold the left side"
        STAY_LOW -> "Bars rise. Keep dropping"
        LAND_LOW -> "Low landings pay double"
        COMBO -> "Look for a wide gap"
        BURST -> "It clears every bar. Rings refill it"
        FREE_PLAY -> "No hints. Falling is free"
    }

    /** How long the praise stays. */
    val praiseSeconds get() = if (this == DROP) 1.0 else 1.5

    companion object {
        const val FREE_PLAY_SECONDS = 20

        /** Bars to skip in one drop: the fewest that make a combo. */
        const val BARS_TO_SKIP = 2
    }
}

enum class LessonPhase {
    DOING, PRAISE,

    /** Two thumbs or One thumb? Asked once the player has dropped. */
    CONTROLS,

    /** Touched the red line, or the saw: what went wrong, until Continue. */
    TOO_HIGH, TOO_LOW,
    FINISHED;

    val isFall get() = this == TOO_HIGH || this == TOO_LOW
}

/** Where a lesson is, for the words over the play screen. */
data class LessonProgress(
    val steps: List<LessonStep>,
    val index: Int = 0,
    val phase: LessonPhase = LessonPhase.DOING,
    /** Asks for the controls after the first goal. */
    val asksControls: Boolean = false,
    /** Done so far toward the goal. */
    val count: Int = 0,
    /** Falls on this goal; each makes it easier. */
    val falls: Int = 0,
    val secondsLeft: Int = LessonStep.FREE_PLAY_SECONDS,
    /** The way off the bar the ball is on. */
    val rollsRight: Boolean = true,
) {
    val step: LessonStep get() = steps[min(index, steps.lastIndex)]

    /** Goals already done. */
    val done: Int
        get() = when (phase) {
            LessonPhase.DOING, LessonPhase.TOO_HIGH, LessonPhase.TOO_LOW -> index
            LessonPhase.PRAISE, LessonPhase.CONTROLS -> min(index + 1, steps.size)
            LessonPhase.FINISHED -> steps.size
        }

    /** The game goes on; it stands still behind a card. */
    val isMoving: Boolean get() = phase == LessonPhase.DOING || phase == LessonPhase.PRAISE

    companion object {
        /** Bars rise slower after a fall. */
        fun speedFactor(falls: Int): Double = when (falls) {
            0 -> 1.0
            1 -> 0.7
            else -> 0.5
        }
    }
}

/** A lesson being played. Its bars stand still for the first goal, then rise as in a run. */
internal class LessonRunState(var progress: LessonProgress) {
    /** Praise showing for this much longer. */
    var praiseLeft = 0.0

    /** Bars cleared when the goal began, less those already counted. */
    var barsAtStart = 0

    /** Seconds the ball has stood still on its bar, before the pale ball shows the move. */
    var idle = 0.0
    var timeLeft = LessonStep.FREE_PLAY_SECONDS.toDouble()

    /** Done by chance before their goal came up. */
    var lowLandings = 0
    var hasCombo = false

    /**
     * Skip goal: two short bars then a wide one, over and over. The ends of the bar they are dropped off,
     * which end is open, and the place in the three.
     */
    var comboLeft = 0.0
    var comboRight = 0.0
    var comboGoesRight = true
    var comboPlace = 0

    /** New bars come from below, as in a run. */
    val flows get() = progress.step != LessonStep.DROP

    /** Where the ball can drop off its bar, and how far it then falls. */
    class Move(val exit: Double, val fall: Double)
}

/** A pale ball that makes the move, over and over, until the player does. Times are since [since] on the engine's clock. */
class LessonGuide internal constructor(private val startX: Double, private val startY: Double, private val move: LessonRunState.Move, val since: Double) {
    private val offAt = FADE_IN + abs(move.exit - startX) / SPEED
    private val fallTime = sqrt(max(0.0, move.fall) / 520)
    private val downAt = offAt + fallTime
    private val loop = downAt + 0.85

    /** How far the bars have come up since: it keeps its place among them. */
    internal var risen = 0.0

    val endX: Double get() = move.exit
    val endY: Double get() = startY + move.fall - risen

    private fun time(seconds: Double) = seconds % loop

    fun x(seconds: Double) = startX + (move.exit - startX) * ((time(seconds) - FADE_IN) / (offAt - FADE_IN)).coerceIn(0.0, 1.0)

    fun y(seconds: Double): Double {
        val share = ((time(seconds) - offAt) / fallTime).coerceIn(0.0, 1.0)
        return startY - risen + move.fall * share * share
    }

    fun alpha(seconds: Double): Double {
        val t = time(seconds)
        return 0.5 * if (t < FADE_IN) t / FADE_IN else (1 - (t - downAt - 0.25) / 0.25).coerceIn(0.0, 1.0)
    }

    private companion object {
        const val FADE_IN = 0.2
        const val SPEED = 170.0
    }
}
