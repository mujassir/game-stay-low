package com.mujassir.staylow.progression

import kotlin.math.ceil
import kotlin.math.max
import kotlinx.serialization.Serializable

/** A length of real time sold for gems. The clock runs whether the player plays or not. */
data class TimePass(val durationMs: Long, val gems: Int) {
    val durationText: String get() = durationText(durationMs)

    companion object {
        const val MINUTE = 60_000L
        const val HOUR = 60 * MINUTE
        const val DAY = 24 * HOUR

        /** "30 min", "1 hour", "1 day", "7 days". */
        fun durationText(ms: Long): String {
            val minutes = ms / MINUTE
            if (minutes < 60) return "$minutes min"
            val hours = minutes / 60
            if (hours >= 24 && hours % 24 == 0L) return if (hours == 24L) "1 day" else "${hours / 24} days"
            return if (hours == 1L) "1 hour" else "$hours hours"
        }

        /** "42 min", "23 h 10 min" or "6 d 4 h". */
        fun remainingText(ms: Long): String {
            val minutes = max(1L, ceil(ms / MINUTE.toDouble()).toLong())
            if (minutes < 60) return "$minutes min"
            val hours = minutes / 60
            if (hours >= 24) {
                val rest = hours % 24
                return if (rest == 0L) "${hours / 24} d" else "${hours / 24} d $rest h"
            }
            val rest = minutes % 60
            return if (rest == 0L) "$hours h" else "$hours h $rest min"
        }
    }
}

enum class LookKind(val title: String, day: Int, week: Int) {
    BURST("Burst effect", 6, 20),
    LANDING("Landing effect", 3, 10),
    BAR("Bar style", 8, 25);

    val passes = listOf(TimePass(TimePass.DAY, day), TimePass(7 * TimePass.DAY, week))
    val looks: List<Look> get() = Look.entries.filter { it.kind == this }
    val classic: Look get() = looks.first()
}

/** Every look sold in the Shop. Each kind's first one is free. */
enum class Look(val kind: LookKind, val title: String, val blurb: String) {
    BURST_CLASSIC(LookKind.BURST, "Classic", "Gold and orange."),
    FIREWORKS(LookKind.BURST, "Fireworks", "Bursts of every color."),
    GEM_SHATTER(LookKind.BURST, "Gem Shatter", "Bars break into purple gem pieces."),
    LIGHTNING(LookKind.BURST, "Lightning", "Blue and white flashes."),
    LANDING_CLASSIC(LookKind.LANDING, "Classic", "No effect."),
    DUST(LookKind.LANDING, "Dust", "Puffs at the ball's sides."),
    RIPPLE(LookKind.LANDING, "Ripple", "A ring spreads over the bar."),
    STARS(LookKind.LANDING, "Stars", "Gold sparks."),
    BAR_CLASSIC(LookKind.BAR, "Classic", "Plain bars."),
    NEON(LookKind.BAR, "Neon", "Bright teal with a glowing edge."),
    WOOD(LookKind.BAR, "Wood", "Warm brown planks."),
    ICE(LookKind.BAR, "Ice", "Pale blue with a frosty edge."),
    CANDY(LookKind.BAR, "Candy", "Pink with a white edge.");

    val isClassic: Boolean get() = title == "Classic"
}

enum class Doubler(val title: String, val blurb: String, val packs: List<TimePass>) {
    RINGS(
        "Ring Doubler",
        "Rings you collect in runs count twice. The clock runs whether you play or not.",
        listOf(TimePass(TimePass.HOUR, 5), TimePass(TimePass.DAY, 20)),
    ),

    // No long Gem Doubler: gems that earn more gems could become a loop.
    GEMS(
        "Gem Doubler",
        "Gems you find on bars count twice. The clock runs whether you play or not.",
        listOf(TimePass(30 * TimePass.MINUTE, 15)),
    ),
}

/** Auto Burst for an hour of real time, instead of single saves. */
enum class AutoBurstPass(val label: String, val title: String, val gems: Int) {
    ONCE_PER_RUN("1 hour, 1 per run", "Auto Burst, 1 per run", 12),
    UNLIMITED("1 hour, unlimited", "Auto Burst, unlimited", 30);

    val durationMs: Long get() = TimePass.HOUR
}

/** Auto Burst saves: one is used each time Auto Burst fires. They never expire. */
data class AutoBurstPack(val saves: Int, val gems: Int) {
    val title: String get() = if (saves == 1) "1 save" else "$saves saves"

    companion object {
        val all = listOf(AutoBurstPack(1, 4), AutoBurstPack(3, 10), AutoBurstPack(5, 15))
    }
}

/** Start the next run at a higher level. Bought as single uses. */
enum class HeadStart(val level: Int, val gems: Int) {
    LEVEL_5(5, 5),
    LEVEL_10(10, 12);

    val title: String get() = "Level $level"

    /** Only up to half the player's best level. */
    val requiredLevel: Int get() = level * 2
}

/** Counters each install keeps; each only grows. */
@Serializable
enum class ShopCounter {
    AUTO_BURST_BOUGHT, AUTO_BURST_USED,
    HEAD_START_5_BOUGHT, HEAD_START_5_USED,
    HEAD_START_10_BOUGHT, HEAD_START_10_USED,
    DOUBLE_SPEED_BOUGHT;

    companion object {
        fun bought(h: HeadStart) = if (h == HeadStart.LEVEL_5) HEAD_START_5_BOUGHT else HEAD_START_10_BOUGHT
        fun used(h: HeadStart) = if (h == HeadStart.LEVEL_5) HEAD_START_5_USED else HEAD_START_10_USED
    }
}

/** Choices in Inventory. The most recent change wins across devices. */
@Serializable
data class ShopChoices(
    val autoBurst: Boolean = true,
    val worn: Map<LookKind, Look> = emptyMap(),
    val nextHeadStart: HeadStart? = null,
    override val updatedAt: Long = 0,
    override val updatedBy: String = "",
) : Stamped

/** Something the newest change wins for; the install id breaks ties the same way on every device. */
interface Stamped {
    val updatedAt: Long
    val updatedBy: String
}

internal fun <T : Stamped> newer(a: T, b: T): T =
    if (compareValuesBy(a, b, { it.updatedAt }, { it.updatedBy }) >= 0) a else b

@Serializable
data class ShopState(
    val counters: Map<String, Map<ShopCounter, Int>> = emptyMap(),
    /** When each timed item runs out (ms). An entry stays after it runs out. */
    val lookEnds: Map<Look, Long> = emptyMap(),
    val doublerEnds: Map<Doubler, Long> = emptyMap(),
    val passEnds: Map<AutoBurstPass, Long> = emptyMap(),
    val choices: ShopChoices = ShopChoices(),
) {
    private fun total(counter: ShopCounter) = counters.values.sumOf { it[counter] ?: 0 }

    val autoBurstSaves: Int get() = max(0, total(ShopCounter.AUTO_BURST_BOUGHT) - total(ShopCounter.AUTO_BURST_USED))
    fun uses(h: HeadStart): Int = max(0, total(ShopCounter.bought(h)) - total(ShopCounter.used(h)))
    val ownsDoubleSpeed: Boolean get() = total(ShopCounter.DOUBLE_SPEED_BOUGHT) > 0

    fun remaining(look: Look, now: Long): Long = max(0, (lookEnds[look] ?: 0) - now)
    fun remaining(doubler: Doubler, now: Long): Long = max(0, (doublerEnds[doubler] ?: 0) - now)
    fun remaining(pass: AutoBurstPass, now: Long): Long = max(0, (passEnds[pass] ?: 0) - now)

    fun owns(look: Look, now: Long): Boolean = look.isClassic || remaining(look, now) > 0
    fun everBought(look: Look): Boolean = look in lookEnds

    /** The style picked in Inventory, even if its time ran out. */
    fun picked(kind: LookKind): Look = choices.worn[kind] ?: kind.classic

    /** The picked style while its time lasts, else Classic. */
    fun worn(kind: LookKind, now: Long): Look = picked(kind).takeIf { owns(it, now) } ?: kind.classic

    fun counted(install: String, counter: ShopCounter, by: Int = 1): ShopState {
        val mine = counters[install].orEmpty()
        return copy(counters = counters + (install to (mine + (counter to (mine[counter] ?: 0) + by))))
    }

    fun merged(other: ShopState) = ShopState(
        counters = counters.mergedWith(other.counters) { a, b -> a.mergedWith(b, ::max) },
        lookEnds = lookEnds.mergedWith(other.lookEnds, ::max),
        doublerEnds = doublerEnds.mergedWith(other.doublerEnds, ::max),
        passEnds = passEnds.mergedWith(other.passEnds, ::max),
        choices = newer(choices, other.choices),
    )

    companion object {
        const val DOUBLE_SPEED_LEVEL = 10
        const val DOUBLE_SPEED_GEMS = 5

        /** The cheapest thing in the Shop. */
        val cheapest: Int = (
            AutoBurstPack.all.map { it.gems } + AutoBurstPass.entries.map { it.gems } +
                Doubler.entries.flatMap { d -> d.packs.map { it.gems } } + HeadStart.entries.map { it.gems } +
                LookKind.entries.flatMap { k -> k.passes.map { it.gems } } + DOUBLE_SPEED_GEMS
            ).min()
    }
}
