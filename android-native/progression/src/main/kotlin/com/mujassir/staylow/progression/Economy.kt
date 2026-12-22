package com.mujassir.staylow.progression

import java.time.LocalDate
import java.time.temporal.ChronoUnit
import kotlin.math.max
import kotlin.math.min
import kotlinx.serialization.Serializable

/**
 * Rings and gems one install has earned and spent. Totals only grow, so two devices can combine them:
 * balance = everything earned - everything spent.
 */
@Serializable
data class Wallet(
    val ringsEarned: Int = 0,
    val ringsSpent: Int = 0,
    val gemsEarned: Int = 0,
    val gemsSpent: Int = 0,
) {
    fun merged(other: Wallet) = Wallet(
        max(ringsEarned, other.ringsEarned),
        max(ringsSpent, other.ringsSpent),
        max(gemsEarned, other.gemsEarned),
        max(gemsSpent, other.gemsSpent),
    )
}

enum class ResumeTier { RINGS, INTRO_GEMS, GEMS }

data class ResumePrice(val tier: ResumeTier, val cost: Int) {
    val usesRings: Boolean get() = tier == ResumeTier.RINGS
}

/** What resumes cost and what the Forge pays. */
object Economy {
    const val RING_RESUMES = 5
    const val INTRO_GEM_RESUMES = 2
    const val RESUME_BASE_RINGS = 250
    const val INTRO_GEM_COST = 5
    const val RESUME_BASE_GEMS = 10

    const val FORGE_RINGS = 1_000
    const val HOT_FORGE_GEMS = 10
    const val FORGE_GEMS = 5

    const val WELCOME_RINGS = 500
    const val WELCOME_GEMS = 10

    /**
     * [resumesEver]: resumes paid for across all runs. [paidInRun]: resumes in this run already paid at the
     * doubling price of the current tier.
     */
    fun resumePrice(resumesEver: Int, paidInRun: Int): ResumePrice {
        // Capped only so the price can't overflow.
        val shift = min(paidInRun, 20)
        return when {
            resumesEver < RING_RESUMES -> ResumePrice(ResumeTier.RINGS, RESUME_BASE_RINGS shl shift)
            resumesEver < RING_RESUMES + INTRO_GEM_RESUMES -> ResumePrice(ResumeTier.INTRO_GEMS, INTRO_GEM_COST)
            else -> ResumePrice(ResumeTier.GEMS, RESUME_BASE_GEMS shl shift)
        }
    }

    /** Gems for a batch; only its first forge can be hot. */
    fun forgeGems(times: Int, hot: Boolean): Int = when {
        times <= 0 -> 0
        hot -> HOT_FORGE_GEMS + (times - 1) * FORGE_GEMS
        else -> times * FORGE_GEMS
    }

    /** How many ring resumes a balance covers within one run (250, then 500, then 1,000…). */
    fun ringResumes(rings: Int, resumesEver: Int): Int {
        var left = rings
        var cost = RESUME_BASE_RINGS
        var count = 0
        while (left >= cost && resumesEver + count < RING_RESUMES) {
            left -= cost
            cost *= 2
            count += 1
        }
        return count
    }
}

/** The 7-day daily gift. Missing a day breaks the streak, unless the player keeps it with gems. */
object DailyStreak {
    val REWARDS = listOf(250, 250, 250, 300, 300, 350, 1_250)
    const val FINAL_DAY_BONUS = 1_000
    const val KEEP_GEMS_PER_DAY = 5
    const val MAX_MISSED_DAYS = 2
    val LENGTH = REWARDS.size

    fun rings(day: Int): Int = REWARDS[day.coerceIn(1, LENGTH) - 1]

    /**
     * What can be claimed now, or null if today's gift is taken. [lastDay]: the day last claimed (1-7), 0 for none.
     * [daysSince]: calendar days since then, or null if there was no claim; 0 or less (clock moved back) gives nothing.
     */
    fun nextClaim(lastDay: Int, daysSince: Int?): DailyClaim? {
        if (daysSince == null) return DailyClaim(1)
        if (daysSince <= 0) return null
        if (lastDay !in 1 until LENGTH) return DailyClaim(1)
        val missed = daysSince - 1
        return if (missed <= MAX_MISSED_DAYS) DailyClaim(lastDay + 1, missed) else DailyClaim(1)
    }
}

data class DailyClaim(
    val day: Int,
    /** Above 0, the claim keeps the streak only if the player pays [keepGems]. */
    val missedDays: Int = 0,
) {
    val rings: Int get() = DailyStreak.rings(day)
    val isFinalDay: Boolean get() = day == DailyStreak.LENGTH
    val needsKeeping: Boolean get() = missedDays > 0
    val keepGems: Int get() = missedDays * DailyStreak.KEEP_GEMS_PER_DAY
}

/** Local calendar days as `yyyy-MM-dd`, which also sort as text. */
internal object Days {
    fun between(from: String, to: String): Int? {
        val a = parse(from) ?: return null
        val b = parse(to) ?: return null
        return ChronoUnit.DAYS.between(a, b).toInt()
    }

    fun week(day: LocalDate): String = day.minusDays((day.dayOfWeek.value - 1).toLong()).toString()

    private fun parse(text: String) = runCatching { LocalDate.parse(text) }.getOrNull()
}
