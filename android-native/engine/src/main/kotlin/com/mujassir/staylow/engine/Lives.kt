package com.mujassir.staylow.engine

/** Lives in a run, and the Life and Shield pickups. Every number is a first guess to tune after test play. */
object Lives {
    /** Lives at the start of an Arcade run, and the most a run can hold. */
    const val START = 3
    const val MOST = 5

    /** Points for a Life picked up with [MOST] lives already. */
    const val FULL_POINTS = 500

    /** After losing a life: how long the ball is away, and the Shield it comes back with. */
    const val AWAY_SECONDS = 1.0
    const val RETURN_SHIELD = 2.0

    /** A Shield lasts this long, or until its first hit. */
    const val SHIELD_SECONDS = 20.0

    /** The bubble blinks for its last seconds. */
    const val SHIELD_WARNING = 3.0

    /** Upward speed off the saw when the Shield takes the hit: about two bars high. */
    const val SHIELD_BOUNCE = 700.0

    const val LIFE_SIZE = 24.0
    const val SHIELD_SIZE = 30.0
    const val BUBBLE_SIZE = 40.0

    /** One Life in every stretch of this many bars, from the first bar on. */
    const val LIFE_FIRST_BAR = 100
    const val LIFE_EVERY = 200
    const val SHIELD_FIRST_BAR = 60
    const val SHIELD_EVERY = 100

    private const val LIFE_SALT = 0x4C494645uL
    private const val SHIELD_SALT = 0x534849454C44uL

    /** Whether bar [index] of the course has a Life. Odd bars, which are the ones that can be hurdles. */
    fun hasLife(seed: ULong, index: Int): Boolean = index % 2 == 1 && isPlace(seed, index, LIFE_FIRST_BAR, LIFE_EVERY, LIFE_SALT)

    /** Whether bar [index] of the course has a Shield. Even bars, which are always plain. */
    fun hasShield(seed: ULong, index: Int): Boolean = index % 2 == 0 && isPlace(seed, index, SHIELD_FIRST_BAR, SHIELD_EVERY, SHIELD_SALT)

    /** Each stretch picks one of its pairs of bars, from the course's seed alone. */
    private fun isPlace(seed: ULong, index: Int, first: Int, every: Int, salt: ULong): Boolean {
        if (index < first) return false
        val stretch = (index - first) / every
        val roll = CourseRandom(seed xor salt xor (stretch.toULong() * 0xD6E8FEB86659FD93uL)).unit()
        return (index - first) % every / 2 == (roll * (every / 2)).toInt()
    }
}
