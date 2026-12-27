package com.mujassir.staylow.progression

import com.mujassir.staylow.engine.Board

/** Every achievement is read from a board value, so the same rule covers a fresh run and old bests. In unlock order. */
enum class Achievement(
    val title: String,
    val detail: String,
    val board: Board,
    val target: Int,
    /** Counts up over many runs, so it is incremental on Play Games. */
    val incremental: Boolean = false,
) {
    SURVIVE_30("Survive 30 seconds", "Survive 30 seconds in one game.", Board.SURVIVAL, 30),
    GAMES_10("Warming Up", "Play 10 games.", Board.GAMES_PLAYED, 10, incremental = true),
    CHAIN_5("Leap of Faith", "Skip 5 bars in one drop.", Board.CHAIN_LEAP, 5),
    DROP_3000("Big Drop", "Score 3,000 points in one landing.", Board.BIGGEST_DROP, 3_000),
    SURVIVE_60("Survive 60 seconds", "Survive 60 seconds in one game.", Board.SURVIVAL, 60),
    SPRINT_25K("Fast Start", "Score 25,000 points in the first 60 seconds of a game.", Board.SPRINT_60, 25_000),
    SCORE_100K("Six Figures", "Score 100,000 points in one game.", Board.HIGH_SCORE, 100_000),
    RINGS_500("Ring Collector", "Collect 500 rings in one game.", Board.RINGS_RUN, 500),
    GAMES_100("Regular", "Play 100 games.", Board.GAMES_PLAYED, 100, incremental = true),
    CHAIN_10("Free Fall", "Skip 10 bars in one drop.", Board.CHAIN_LEAP, 10),
    DROP_10000("Sky Dive", "Score 10,000 points in one landing.", Board.BIGGEST_DROP, 10_000),
    SURVIVE_120("Survive 120 seconds", "Survive 120 seconds in one game.", Board.SURVIVAL, 120),
    ONELIFE_250K("No Second Chances", "Score 250,000 points in one game without using a resume.", Board.ONE_LIFE, 250_000),
    RINGS_1000("Ring Hoard", "Collect 1,000 rings in one game.", Board.RINGS_RUN, 1_000),
    SCORE_1M("Millionaire", "Score 1,000,000 points in one game.", Board.HIGH_SCORE, 1_000_000),
    GAMES_1000("Devoted", "Play 1,000 games.", Board.GAMES_PLAYED, 1_000, incremental = true),
    ;

    fun isEarned(values: Map<Board, Int>): Boolean = (values[board] ?: 0) >= target

    companion object {
        fun earned(values: Map<Board, Int>): List<Achievement> = entries.filter { it.isEarned(values) }
    }
}
