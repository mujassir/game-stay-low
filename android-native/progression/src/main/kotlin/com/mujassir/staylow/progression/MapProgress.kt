package com.mujassir.staylow.progression

import com.mujassir.staylow.engine.LevelMap
import com.mujassir.staylow.engine.MapZone
import kotlin.math.max
import kotlin.math.min
import kotlinx.serialization.Serializable

@Serializable
data class LevelRecord(val stars: Int = 0, val bestRingShare: Double = 0.0, val passes: Int = 0)

enum class MapTitle {
    /** Every level passed. */
    CHAMPION,

    /** Every level passed with all three stars. */
    LEGEND,
}

/** Each level's best result, and the boss bonuses already paid. Merging never loses a star. */
@Serializable
data class MapProgress(
    val records: Map<Int, LevelRecord> = emptyMap(),
    val bonusPaid: Set<Int> = emptySet(),
) {
    fun record(level: Int): LevelRecord = records[level] ?: LevelRecord()
    fun stars(level: Int): Int = record(level).stars
    fun passed(level: Int): Boolean = stars(level) > 0
    val totalStars: Int get() = records.values.sumOf { it.stars }
    val levelsPassed: Int get() = records.values.count { it.stars > 0 }

    fun zoneStars(zone: MapZone): Int = zone.levels.sumOf { stars(it) }
    fun zonePassed(zone: MapZone): Boolean = zone.levels.all { passed(it) }

    /** Opens when every level of the zone before has a star and that zone holds enough stars. */
    fun isZoneOpen(number: Int): Boolean {
        for (n in 2..number) {
            val before = LevelMap.zone(n - 1)
            if (!zonePassed(before) || zoneStars(before) < LevelMap.zone(n).starsToEnter) return false
        }
        return true
    }

    fun isUnlocked(level: Int): Boolean {
        val zone = LevelMap.zone(LevelMap.zoneNumber(level))
        return isZoneOpen(zone.number) && (level == zone.levels.first || passed(level - 1))
    }

    /** The first open level not passed yet, else the last open one. */
    val currentLevel: Int
        get() {
            var lastOpen = 1
            for (zone in LevelMap.zones) {
                if (!isZoneOpen(zone.number)) break
                zone.levels.firstOrNull { !passed(it) }?.let { return it }
                lastOpen = zone.levels.last
            }
            return lastOpen
        }

    val title: MapTitle?
        get() = when {
            levelsPassed < LevelMap.LEVEL_COUNT -> null
            totalStars >= LevelMap.MAX_STARS -> MapTitle.LEGEND
            else -> MapTitle.CHAMPION
        }

    fun withPass(level: Int, stars: Int, ringShare: Double, paidBonus: Boolean): MapProgress {
        val old = record(level)
        val new = LevelRecord(max(old.stars, stars), max(old.bestRingShare, ringShare), old.passes + 1)
        return MapProgress(records + (level to new), if (paidBonus) bonusPaid + level else bonusPaid)
    }

    fun merged(other: MapProgress): MapProgress = MapProgress(
        records = records.mergedWith(other.records) { a, b ->
            LevelRecord(max(a.stars, b.stars), max(a.bestRingShare, b.bestRingShare), max(a.passes, b.passes))
        },
        bonusPaid = bonusPaid + other.bonusPaid,
    )
}

internal fun <K, V> Map<K, V>.mergedWith(other: Map<K, V>, combine: (V, V) -> V): Map<K, V> {
    val result = toMutableMap()
    for ((key, value) in other) result[key] = result[key]?.let { combine(it, value) } ?: value
    return result
}

/**
 * Hearts for map levels: a try at a level not yet passed, from Zone 2 on, costs one, and they come back over
 * time. Worked out from timestamps (ms), so it stays right after the app is killed. Never synced: merging two
 * devices' hearts would hand out extra ones.
 */
@Serializable
data class Hearts(
    val count: Int = MAX,
    /** When the next missing heart began refilling; null while full. */
    val refillStart: Long? = null,
) {
    val isFull: Boolean get() = count >= MAX

    /** Adds the hearts that came back by [now]. A clock moved back gives nothing. */
    fun settled(now: Long): Hearts {
        val start = refillStart
        if (isFull || start == null) return Hearts(min(count, MAX), null)
        if (now < start) {
            // The timer keeps its start, so moving the clock forward again gives nothing either. A start more
            // than one refill ahead (the clock was wrong when it was set) moves to now.
            return if (start - now > REFILL_MS) copy(refillStart = now) else this
        }
        val gained = ((now - start) / REFILL_MS).toInt().coerceIn(0, MAX)
        if (gained == 0) return this
        val total = min(MAX, count + gained)
        return Hearts(total, if (total >= MAX) null else start + gained * REFILL_MS)
    }

    /** One heart less, or null with none left. */
    fun spent(now: Long): Hearts? {
        val current = settled(now)
        if (current.count <= 0) return null
        return Hearts(current.count - 1, if (current.isFull) now else current.refillStart ?: now)
    }

    /** One heart back, never above the max. The refill timer keeps its progress. */
    fun refunded(now: Long): Hearts {
        val current = settled(now)
        if (current.isFull) return current
        val total = current.count + 1
        return Hearts(total, if (total >= MAX) null else current.refillStart)
    }

    /** Milliseconds until the next heart, or null while full. */
    fun untilNext(now: Long): Long? = settled(now).refillStart?.let { it + REFILL_MS - now }

    /** When every heart is back; null while full. */
    fun fullAt(now: Long): Long? = settled(now).run { refillStart?.let { it + (MAX - count) * REFILL_MS } }

    companion object {
        const val MAX = 5
        const val REFILL_MS = 20 * 60 * 1000L
        const val REFILL_GEMS = 15

        fun costs(level: Int, map: MapProgress): Boolean = LevelMap.zoneNumber(level) > 1 && !map.passed(level)
    }
}
