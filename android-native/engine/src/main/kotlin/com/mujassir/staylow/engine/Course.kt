package com.mujassir.staylow.engine

import kotlin.math.max
import kotlin.math.min
import kotlin.random.Random

/**
 * Small, fast, seedable generator. The same seed gives the same numbers on every device.
 *
 * Don't replace it with a library SplitMix64: the first multiplier here is `…1CE5E9B9`, where the
 * standard one is `…1CE4E5B9`. The iPhone game shipped with this value, so every map level and every
 * shared match course depends on it.
 */
class CourseRandom(seed: ULong) {
    private var state = seed

    fun next(): ULong {
        state += 0x9E3779B97F4A7C15uL
        var z = state
        z = (z xor (z shr 30)) * 0xBF58476D1CE5E9B9uL
        z = (z xor (z shr 27)) * 0x94D049BB133111EBuL
        return z xor (z shr 31)
    }

    /** A number in 0..<1. */
    fun unit(): Double = (next() shr 11).toLong().toDouble() * UNIT

    private companion object {
        /** 2⁻⁵³ */
        const val UNIT = 1.0 / (1L shl 53).toDouble()
    }
}

/** The random choices for one bar of a course, each in 0..<1. */
data class BarRolls(
    val width: Double,
    val x: Double,
    val gap: Double,
    val rings: Double,
    val gem: Double,
    val magnet: Double,
    val slowdown: Double,
    /** Map levels: which hurdle the bar is, and its side or direction. */
    val hurdle: Double = 1.0,
    val side: Double = 0.5,
    /** Arcade hurdles: which of the allowed bars this one is. Drawn last, so the rolls above stay as they were. */
    val pick: Double = 0.5,
) {
    companion object {
        /**
         * For bars made without rolls. No gem, magnet or slowdown spawns, but `rings` = 1 reads as
         * four rings on a wide bar: the Burst bar carries them on iPhone, so it does here too.
         */
        val NONE = BarRolls(width = 0.5, x = 0.5, gap = 0.5, rings = 1.0, gem = 1.0, magnet = 1.0, slowdown = 1.0)
    }
}

/** The steel rooms behind Arcade, Practice and matches (#99). The order is shared with iPhone: it decides which room a match gets. */
enum class ArcadeRoom {
    STEEL_PANELS, FACTORY_HALL, PIPE_ROOM, GEAR_WORKS, VAULT;

    companion object {
        /** Playing alone. */
        val solo = GEAR_WORKS

        /** A random room for each match. It comes from the course's seed, so every player sees the same one. */
        fun match(seed: ULong): ArcadeRoom = entries[(seed % entries.size.toULong()).toInt()]
    }
}

object Course {
    /** Bars made at the start of a run, before any rise. */
    const val START_BARS = 10

    /** About how many bars rise in the first minute; match difficulty is full after them. */
    const val BARS_TO_FULL_DIFFICULTY = 93.0

    /** A seed that survives JSON as a whole number (below 2^53). */
    fun newSeed(random: Random = Random.Default): ULong = random.nextLong(1L shl 53).toULong()

    /** One generator per bar, so a bar never depends on how many rolls came before it. */
    fun rolls(seed: ULong, barIndex: Int): BarRolls {
        val rng = CourseRandom(seed xor (barIndex.toULong() * 0xD6E8FEB86659FD93uL))
        return BarRolls(
            width = rng.unit(),
            x = rng.unit(),
            gap = rng.unit(),
            rings = rng.unit(),
            gem = rng.unit(),
            magnet = rng.unit(),
            slowdown = rng.unit(),
            hurdle = rng.unit(),
            side = rng.unit(),
            pick = rng.unit(),
        )
    }

    /** Matches: difficulty by the bar's place in the course, so bar N has the same size on both phones. */
    fun matchDifficulty(barIndex: Int): Double =
        min(1.0, max(0.0, (barIndex - START_BARS) / BARS_TO_FULL_DIFFICULTY))
}
