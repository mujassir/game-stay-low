package com.mujassir.staylow.engine

import kotlin.math.max
import kotlinx.serialization.Serializable

/** The eight score boards. The app maps each one to its Play Games leaderboard. */
enum class Board { SURVIVAL, HIGH_SCORE, RINGS_RUN, GAMES_PLAYED, SPRINT_60, CHAIN_LEAP, ONE_LIFE, BIGGEST_DROP }

/** Per-run bests for the boards that score, time and rings don't already give. */
class RunStats {
    /** Banked score when the run reached 60 s; null before then. */
    var sprintScore: Int? = null
        private set

    /** Most bars skipped in one drop that ended in a safe landing. */
    var longestChain = 0
        private set

    /** Score at the run's first death; null until it dies once. */
    var oneLifeScore: Int? = null
        private set

    /** Largest skip bonus banked in one landing, multipliers included. */
    var biggestDrop = 0
        private set

    fun noteTime(elapsed: Double, bankedScore: Int) {
        if (sprintScore == null && elapsed >= SPRINT_SECONDS) sprintScore = bankedScore
    }

    /** A drop that ends in death is never banked, so it never counts. */
    fun noteBankedDrop(points: Int, barsSkipped: Int) {
        longestChain = max(longestChain, barsSkipped)
        biggestDrop = max(biggestDrop, points)
    }

    /** Only the first death is kept, so a resume can't raise One Life. */
    fun noteDeath(bankedScore: Int) {
        if (oneLifeScore == null) oneLifeScore = bankedScore
    }

    fun sprint(finalScore: Int): Int = sprintScore ?: finalScore

    fun oneLife(finalScore: Int): Int = oneLifeScore ?: finalScore

    companion object {
        const val SPRINT_SECONDS = 60.0
    }
}

/** One finished run, as sent to the boards. Also saved while a run is unfinished. */
@Serializable
data class RunResult(
    val seconds: Int = 0,
    val score: Int = 0,
    val rings: Int = 0,
    /** Lifetime games played after this run; 0 when the run was too short to count. */
    val gamesPlayed: Int = 0,
    val sprint60: Int = 0,
    val chainLeap: Int = 0,
    val oneLife: Int = 0,
    val biggestDrop: Int = 0,
) {
    constructor(seconds: Int, score: Int, rings: Int, stats: RunStats) : this(
        seconds = seconds,
        score = score,
        rings = rings,
        sprint60 = stats.sprint(score),
        chainLeap = stats.longestChain,
        oneLife = stats.oneLife(score),
        biggestDrop = stats.biggestDrop,
    )

    val countsAsGame: Boolean get() = seconds >= MINIMUM_COUNTED_SECONDS

    /** Value for each board, leaving out zeros. */
    val boardScores: Map<Board, Int>
        get() = mapOf(
            Board.SURVIVAL to seconds,
            Board.HIGH_SCORE to score,
            Board.RINGS_RUN to rings,
            Board.GAMES_PLAYED to gamesPlayed,
            Board.SPRINT_60 to sprint60,
            Board.CHAIN_LEAP to chainLeap,
            Board.ONE_LIFE to oneLife,
            Board.BIGGEST_DROP to biggestDrop,
        ).filterValues { it > 0 }

    companion object {
        /** Runs shorter than this don't add to Games Played, so quick deaths can't pump it. */
        const val MINIMUM_COUNTED_SECONDS = 5
    }
}

/** Gentler first runs, and a free resume with a tip after a few quick deaths in a row. */
object NewPlayerHelp {
    const val GENTLE_RUNS = 3
    const val GENTLE_RISE_FACTOR = 0.8

    /** Gentle runs: level 2 comes after 10 bars instead of 20. */
    const val GENTLE_LEVEL_BONUS_BARS = 10
    const val QUICK_DEATH_SECONDS = 20.0
    const val QUICK_DEATHS_FOR_HELP = 3

    fun isGentle(roundsPlayed: Int): Boolean = roundsPlayed < GENTLE_RUNS

    fun tip(diedAtBottom: Boolean): Tip = if (diedAtBottom) Tip.LAND else Tip.DROP

    /** [step]: the goal of Learn by playing that practises it. */
    enum class Tip(val title: String, val text: String, val step: LessonStep) {
        /** Touched the top: drop off a bar instead of riding it up. */
        DROP("Red line trouble?", "Roll off the edge sooner.", LessonStep.STAY_LOW),

        /** Fell to the saw: land on a bar on the way down. */
        LAND("Saw trouble?", "Wait for a bar below, then drop.", LessonStep.LAND_LOW),
    }
}

/** Counts quick deaths in a row and offers help at most once a day. */
@Serializable
data class QuickDeathTracker(
    val streak: Int = 0,
    /** Day the help was last offered (yyyy-MM-dd). */
    val lastHelpDay: String? = null,
) {
    /** The tracker after a death, and whether this Game Over should offer the help. */
    fun afterDeath(elapsed: Double, today: String): Pair<QuickDeathTracker, Boolean> {
        if (elapsed >= NewPlayerHelp.QUICK_DEATH_SECONDS) return copy(streak = 0) to false
        val next = streak + 1
        if (next < NewPlayerHelp.QUICK_DEATHS_FOR_HELP || lastHelpDay == today) return copy(streak = next) to false
        return QuickDeathTracker(streak = 0, lastHelpDay = today) to true
    }
}

/** Practice settings, remembered between practices. */
@Serializable
data class PracticeOptions(
    val startLevel: Int = 1,
    val manyRings: Boolean = false,
    val gemsOften: Boolean = false,
    val magnetOften: Boolean = false,
    val slowdownOften: Boolean = false,
    val shieldOften: Boolean = false,
    val burstAlwaysFull: Boolean = false,
    /** A full Burst fires by itself instead of a death. Free; Shop saves are never used. */
    val autoBurst: Boolean = false,
) {
    companion object {
        val START_LEVELS = listOf(1, 3, 5, 10, 15, 20)

        /** "Often": a fixed chance per bar, with level limits and wait times removed. */
        const val OFTEN_CHANCE = 0.30
    }
}

/** Play that hasn't reached the missions yet. */
data class PlayDelta(
    val seconds: Double = 0.0,
    val rounds: Int = 0,
    val rings: Int = 0,
    val gems: Int = 0,
    val magnets: Int = 0,
    /** Best score and speed level so far in the run; 0 where they don't count (map levels). */
    val score: Int = 0,
    val level: Int = 0,
    /** Rings collected so far in this run. */
    val gameRings: Int = 0,
)
