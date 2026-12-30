package com.mujassir.staylow.engine

import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min

/** A bar that behaves differently from a plain one. Map levels only; Arcade keeps plain bars. */
enum class Hurdle(val title: String, val hint: String) {
    /** Stuck to the left or right wall, leaving one open lane. */
    SIDE("Side bars", "They hug a wall. Cross the screen to the open lane."),

    /** Low friction: the ball keeps sliding after the thumb lets go. */
    ICY("Icy bars", "The ball keeps sliding after you let go."),

    /** Landing throws the ball back up. */
    BOUNCY("Bouncy bars", "Landing throws the ball back up toward the top."),

    /** Slides left and right while rising; the ball rides along. */
    MOVING("Moving bars", "They slide side to side. The ball rides along."),

    /** Breaks a moment after the ball lands. */
    CRUMBLING("Crumbling bars", "They break a moment after you land. Keep dropping."),

    /** The ball moves at half speed on it. */
    STICKY("Sticky bars", "The ball moves at half speed while on them."),

    /** Fades out and back on a steady beat; solid only while shown. */
    BLINKING("Blinking bars", "Solid only while shown. Time your drop."),

    /** Pushes the ball steadily left or right. */
    CONVEYOR("Conveyor bars", "They push the ball to one side.");

    /** "Icy", for the in-game goal chip. */
    val shortName: String get() = title.removeSuffix(" bars")
}

/** One of the map's zones. */
data class MapZone(
    val number: Int,
    val name: String,
    val levels: IntRange,
    /** Brought in by the mid-zone boss; null for Zone 1 and Boss Rush. */
    val hurdle: Hurdle?,
    /** Stars needed from the previous zone to enter; 0 for Zone 1. */
    val starsToEnter: Int,
) {
    val levelCount: Int get() = levels.last - levels.first + 1
    val maxStars: Int get() = levelCount * 3
}

/** One level on the map. Every number comes from [LevelMap], so a level plays the same every time. */
data class MapLevel(
    val number: Int,
    val zone: Int,
    /** Boss number (level 25 is boss 1), or null. */
    val boss: Int?,
    /** Bars to clear before the gold finish bar rises. */
    val goalBars: Int,
    val startSpeed: Double,
    /** Speed gained per second of play. */
    val speedRamp: Double,
    val maxSpeed: Double,
    val minBarWidth: Double,
    val maxBarWidth: Double,
    /** Chance per bar of each hurdle; the rest are plain. */
    val hurdles: Map<Hurdle, Double>,
    /** The hurdle this level brings in, shown on its card. */
    val newHurdle: Hurdle?,
    val magnets: Boolean,
    val slowdowns: Boolean,
    val gems: Boolean,
    val seed: ULong,
    /** Something more ★★★ needs on a few levels, such as a combo; null for most. */
    val starGoal: StarGoal? = null,
    /** Boss Rush: the boss level this one replays, faster and longer. */
    val rematchOf: Int? = null,
    /** Boss Rush: how much faster and how many more bars than the original, as fractions. */
    val extraSpeed: Double = 0.0,
    val extraBars: Double = 0.0,
    /** Boss Rush: share of bars that are saw bars; 0 on every other level. */
    val sawShare: Double = 0.0,
) {
    val isBoss: Boolean get() = boss != null

    /** Bosses: the saw rises in waves. */
    val sawWaves: Boolean get() = isBoss

    /**
     * Whether the bar at [index] is a saw bar. Odd places only, so there is always a bar between two; not among
     * the first bars, and not right before the finish.
     */
    fun hasSaw(index: Int): Boolean =
        sawShare > 0 && index % 2 == 1 && index >= SawBars.FIRST_INDEX && index < goalBars - 1 &&
            Course.rolls(seed, index).pick < sawShare * 2
}

object LevelMap {
    const val LEVEL_COUNT = 116

    /** The last level of the nine main zones; Boss Rush comes after. */
    const val MAIN_LEVEL_COUNT = 100
    const val MAX_STARS = LEVEL_COUNT * 3

    /** From this level on, every level has [BAR_SCALE] times its base bar count. */
    const val BAR_SCALE_FROM = 6
    const val BAR_SCALE = 1.5

    /** Boss Rush: every boss again in order, from level 101. */
    val rematches: List<Int> = (25..100 step 5).toList()

    /** Order the hurdles arrive in: one per zone from Zone 2. */
    val hurdleOrder: List<Hurdle> = Hurdle.entries

    val zones: List<MapZone> = buildList {
        val names = listOf("Sky", "Edges", "Frost", "Spring", "Drift", "Crumble", "Mud", "Flicker", "Current")
        add(MapZone(1, names[0], 1..20, hurdle = null, starsToEnter = 0))
        for (z in 2..9) {
            val first = 21 + (z - 2) * 10
            // About 75% of the previous zone's stars: 45 of 60, then 23 of 30.
            add(MapZone(z, names[z - 1], first..first + 9, hurdleOrder[z - 2], if (z == 2) 45 else 23))
        }
        add(MapZone(10, "Boss Rush", 101..100 + rematches.size, hurdle = null, starsToEnter = 23))
    }

    /**
     * Levels whose ★★★ needs something more. Zone 1 builds up combos; the level before each boss
     * trains for it.
     */
    val starGoals: Map<Int, StarGoal> = mapOf(
        5 to StarGoal.Combos(listOf(2)),
        10 to StarGoal.Combos(listOf(3)),
        15 to StarGoal.Combos(listOf(4)),
        20 to StarGoal.Combos(listOf(5, 3)),
        24 to StarGoal.Combos(listOf(3)),
        29 to StarGoal.LandOn(Hurdle.SIDE, 5),
        34 to StarGoal.FullBars(4),
        39 to StarGoal.LandOn(Hurdle.ICY, 5),
        44 to StarGoal.LowCombo(3),
        49 to StarGoal.LandOn(Hurdle.BOUNCY, 5),
        54 to StarGoal.CombosOf(count = 3, size = 2),
        59 to StarGoal.LandOn(Hurdle.MOVING, 6),
        64 to StarGoal.Combos(listOf(5)),
        69 to StarGoal.LandOn(Hurdle.CRUMBLING, 6),
        74 to StarGoal.FullBars(6),
        79 to StarGoal.LandOn(Hurdle.STICKY, 6),
        84 to StarGoal.LowCombo(4),
        89 to StarGoal.LandOn(Hurdle.BLINKING, 7),
        94 to StarGoal.StayLow,
        99 to StarGoal.LandOn(null, 8),
    )

    val levels: List<MapLevel> = (1..LEVEL_COUNT).map(::makeLevel)

    fun level(number: Int): MapLevel = levels[number.coerceIn(1, LEVEL_COUNT) - 1]

    fun zone(number: Int): MapZone = zones[number.coerceIn(1, zones.size) - 1]

    fun zoneNumber(level: Int): Int = when {
        level > MAIN_LEVEL_COUNT -> 10
        level <= 20 -> 1
        else -> 2 + (level - 21) / 10
    }

    fun isBoss(n: Int): Boolean = n > MAIN_LEVEL_COUNT || (n >= 25 && n % 5 == 0)

    /** Boss bonus for a 3-star first pass: 5 gems for the first boss, 2 more for each after. */
    fun bonusGems(boss: Int): Int = 5 + 2 * (boss - 1)

    fun goalBars(n: Int): Int {
        val base = baseGoal(n)
        return if (n >= BAR_SCALE_FROM) rounded(base * BAR_SCALE) else base
    }

    /** The bar count before [BAR_SCALE]. */
    fun baseGoal(n: Int): Int {
        if (n > MAIN_LEVEL_COUNT) {
            val i = n - MAIN_LEVEL_COUNT - 1
            val bars = 0.3 + 0.01 * i
            return rounded(baseGoal(rematches[i]) * (1 + bars))
        }
        return if (isBoss(n)) rounded(regularGoal(n - 1) * 1.5) else regularGoal(n)
    }

    private fun regularGoal(n: Int): Int = when {
        n <= 5 -> 15 + (n - 1) * 5 / 4
        n <= 20 -> 20 + (n - 6) * 15 / 14
        else -> 30 + (n - 21) * 20 / 79
    }

    /** Boss Rush: 20% faster and 30% more bars at level 101, and 1% more of each for every level after. */
    private fun makeRematch(n: Int): MapLevel {
        val i = n - MAIN_LEVEL_COUNT - 1
        val original = makeLevel(rematches[i])
        val speed = 0.2 + 0.01 * i
        val s = 1 + speed
        return original.copy(
            number = n,
            zone = 10,
            boss = rematches.size + i + 1,
            goalBars = goalBars(n),
            startSpeed = original.startSpeed * s,
            speedRamp = original.speedRamp * s,
            maxSpeed = original.maxSpeed * s,
            newHurdle = null,
            starGoal = null,
            rematchOf = original.number,
            extraSpeed = speed,
            extraBars = 0.3 + 0.01 * i,
            sawShare = SawBars.share(i),
        )
    }

    private fun makeLevel(n: Int): MapLevel {
        if (n > MAIN_LEVEL_COUNT) return makeRematch(n)
        val boss = if (isBoss(n)) (n - 20) / 5 else null
        // 0 at level 1, 1 at level 100.
        val d = (n - 1) / 99.0
        var start = 70 + (n - 1) * 1.4
        var ramp = 1.8 + d * 0.8
        var cap = min(400.0, start + 110 + d * 60)
        if (boss != null) {
            start += 10
            ramp *= 1.3
            cap = min(400.0, cap + 30)
        }
        var minW = 110 - d * 35
        var maxW = 200 - d * 60
        // Zone 1's last levels: shorter bars before the hurdles start.
        if (n in 12..20) {
            minW -= 8
            maxW -= 16
        }
        val (mix, newHurdle) = hurdleMix(n)
        return MapLevel(
            number = n,
            zone = zoneNumber(n),
            boss = boss,
            goalBars = goalBars(n),
            startSpeed = start,
            speedRamp = ramp,
            maxSpeed = cap,
            minBarWidth = minW,
            maxBarWidth = maxW,
            hurdles = mix,
            newHurdle = newHurdle,
            magnets = n >= 6,
            // No slowdowns on the map: a level's speed is part of its challenge.
            slowdowns = false,
            gems = n >= 21,
            seed = 0x5EED0000uL + n.toULong() * 0x9E3779B9uL,
            starGoal = starGoals[n],
        )
    }

    /** Which hurdles a level uses: its zone's new one, with older ones at low weight. */
    fun hurdleMix(n: Int): Pair<Map<Hurdle, Double>, Hurdle?> {
        val zone = zoneNumber(n)
        if (zone < 2) return emptyMap<Hurdle, Double>() to null
        if (n > MAIN_LEVEL_COUNT) return hurdleMix(rematches[n - MAIN_LEVEL_COUNT - 1]).first to null
        if (n == 100) return hurdleOrder.associateWith { 0.1 } to null
        val current = hurdleOrder[zone - 2]
        val older = hurdleOrder.subList(0, zone - 2)
        val mix = sortedMapOf<Hurdle, Double>()
        var newHurdle: Hurdle? = null
        when (val place = (n - 21) % 10) {
            in 0..3 -> older.forEach { mix[it] = 0.06 }
            4 -> {
                newHurdle = current
                mix[current] = 0.35
                older.forEach { mix[it] = 0.05 }
            }
            in 5..8 -> {
                mix[current] = 0.2 + (place - 5) * 0.1
                older.forEach { mix[it] = 0.06 }
            }
            else -> {
                mix[current] = 0.4
                older.reversed().forEachIndexed { i, h ->
                    mix[h] = when (i) {
                        0 -> 0.2
                        1 -> 0.1
                        else -> 0.04
                    }
                }
            }
        }
        // Never more than 85% special bars. Summed in a fixed order, so the mix is always exactly the same.
        val total = hurdleOrder.fold(0.0) { sum, h -> sum + (mix[h] ?: 0.0) }
        if (total > 0.85) {
            for (key in hurdleOrder) mix[key]?.let { mix[key] = it * (0.85 / total) }
        }
        return mix to newHurdle
    }

    /** Picks a bar's hurdle from a roll in 0..<1; null means a plain bar. */
    fun pick(mix: Map<Hurdle, Double>, roll: Double): Hurdle? {
        if (mix.isEmpty()) return null
        var edge = 0.0
        for (hurdle in hurdleOrder) {
            val chance = mix[hurdle] ?: continue
            if (chance <= 0) continue
            edge += chance
            if (roll < edge) return hurdle
        }
        return null
    }

    internal fun rounded(value: Double): Int = floor(value + 0.5).toInt()
}

/** Stars for a passed level: 1 for passing, 2 with half the rings, 3 with 60–75% (by level) and no help. */
object StarRating {
    const val TWO_STAR_SHARE = 0.5

    /** A skipped bar's rings count at this share: skipping isn't punished, but collecting pays more. */
    const val SKIP_CREDIT = 0.5

    fun threeStarShare(level: Int): Double = when {
        level <= 5 -> 0.6
        level <= 10 -> 0.65
        level <= 20 -> 0.7
        else -> 0.75
    }

    fun threeStarPercent(level: Int): Int = LevelMap.rounded(threeStarShare(level) * 100)

    fun stars(level: Int, ringShare: Double, usedResume: Boolean, goalMet: Boolean = true): Int = when {
        ringShare >= threeStarShare(level) - 1e-9 && !usedResume && goalMet -> 3
        ringShare >= TWO_STAR_SHARE -> 2
        else -> 1
    }

    /** Rings collected out of rings that appeared, plus half of those left on skipped bars. */
    fun share(collected: Int, appeared: Int, skipped: Int = 0): Double =
        if (appeared <= 0) 1.0 else min(1.0, (collected + skipped * SKIP_CREDIT) / appeared)

    /** The next star's first thing to do differently. [text] goes after "Next time: ". */
    sealed interface Missing {
        val text: String

        data class Rings(val percent: Int) : Missing {
            override val text get() = "$percent% of the rings"
        }
        data object NoResume : Missing {
            override val text get() = "no resume"
        }
        data class Goal(val goal: StarGoal) : Missing {
            override val text get() = goal.short
        }
    }

    /** Null when all three stars were earned. */
    fun missing(level: Int, ringShare: Double, usedResume: Boolean, goal: StarGoal? = null, feats: LevelFeats = LevelFeats()): Missing? = when {
        ringShare < TWO_STAR_SHARE -> Missing.Rings(LevelMap.rounded(TWO_STAR_SHARE * 100))
        ringShare < threeStarShare(level) - 1e-9 -> Missing.Rings(threeStarPercent(level))
        usedResume -> Missing.NoResume
        goal != null && !goal.isMet(feats) -> Missing.Goal(goal)
        else -> null
    }

    /** Why a star was missed, read aloud on the result screen; null when all three were earned. */
    fun missedReason(
        level: Int,
        ringShare: Double,
        usedResume: Boolean,
        goal: StarGoal? = null,
        feats: LevelFeats = LevelFeats(),
    ): String? {
        val percent = floor(ringShare * 100).toInt()
        return when {
            ringShare < TWO_STAR_SHARE -> "★★ needs 50% of the rings: you got $percent%"
            ringShare < threeStarShare(level) - 1e-9 ->
                "★★★ needs ${threeStarPercent(level)}% of the rings: you got $percent%"
            usedResume -> "★★★ needs no resume: you resumed"
            goal != null && !goal.isMet(feats) -> "★★★ needs ${goal.text}: ${goal.shortfall(feats)}"
            else -> null
        }
    }
}

/** What a level pass pays on top of the rings and gems already banked during the run. */
data class LevelReward(
    /** Bosses with 2 stars or more: the run's rings again. */
    val extraRings: Int = 0,
    /** Bosses with 2 stars or more: the run's gems again. */
    val extraGems: Int = 0,
    /** Bosses, 3 stars on the first pass. */
    val bonusGems: Int = 0,
    /** Rings for stars earned for the first time on this level. */
    val newStarRings: Int = 0,
) {
    val doubled: Boolean get() = extraRings > 0 || extraGems > 0

    companion object {
        const val RINGS_PER_NEW_STAR = 10

        fun compute(
            level: MapLevel,
            stars: Int,
            previousStars: Int,
            firstPass: Boolean,
            runRings: Int,
            runGems: Int,
        ): LevelReward {
            val reward = LevelReward(newStarRings = max(0, stars - previousStars) * RINGS_PER_NEW_STAR)
            val boss = level.boss ?: return reward
            return reward.copy(
                extraRings = if (stars >= 2) runRings else 0,
                extraGems = if (stars >= 2) runGems else 0,
                bonusGems = if (stars == 3 && firstPass) LevelMap.bonusGems(boss) else 0,
            )
        }
    }
}

/** The end of a map level, for the result screen and the map's pass animation. */
data class LevelResult(
    val level: Int,
    val stars: Int,
    val previousStars: Int,
    val firstPass: Boolean,
    val ringShare: Double,
    val runRings: Int,
    val runGems: Int,
    val usedResume: Boolean,
    val feats: LevelFeats = LevelFeats(),
    val starGoal: StarGoal? = null,
    val reward: LevelReward = LevelReward(),
    /** A new zone opened with this pass. */
    val unlockedZone: Int? = null,
)

/** What a map level run did that a ★★★ goal can ask for. */
data class LevelFeats(
    /** Every combo landed (2x and up), and those from a drop that started in the lower half. */
    val combos: List<Int> = emptyList(),
    val lowCombos: List<Int> = emptyList(),
    /** Bars whose rings were all collected. */
    val fullBars: Int = 0,
    /** Safe landings on special bars, each bar counted once. */
    val landings: Map<Hurdle, Int> = emptyMap(),
    /** The ball went into the top quarter of the screen. */
    val wentHigh: Boolean = false,
) {
    fun landedOn(hurdle: Hurdle?): Int = if (hurdle == null) landings.values.sum() else landings[hurdle] ?: 0
}

/** Something more a level's ★★★ needs, on top of the ring share and no resume. */
sealed interface StarGoal {
    fun isMet(feats: LevelFeats): Boolean

    /** For the level card and the result: "a 3x combo", "landing on 5 icy bars". */
    val text: String

    /** A few words, beside a picture: "5x + 3x combos", "land on 5 icy bars". */
    val short: String

    /** The in-game chip: "4x", "Icy 3/5", "Full 2/4". */
    fun chip(feats: LevelFeats): String

    /** What the run got, after a missed goal: "your best was 2x". */
    fun shortfall(feats: LevelFeats): String

    /** Can no longer be met this run. */
    fun isLost(feats: LevelFeats): Boolean = false

    /** Combos at least these big, each from its own drop. */
    data class Combos(val sizes: List<Int>) : StarGoal {
        private val biggestFirst = sizes.sortedDescending()

        override fun isMet(feats: LevelFeats): Boolean {
            val combos = feats.combos.sortedDescending()
            return combos.size >= biggestFirst.size && biggestFirst.zip(combos).all { (goal, got) -> got >= goal }
        }

        override val short get() = biggestFirst.joinToString(" + ") { "${it}x" } + if (sizes.size == 1) " combo" else " combos"
        override val text get() = biggestFirst.joinToString(" and ") { "a ${it}x combo" }
        override fun chip(feats: LevelFeats) = biggestFirst.joinToString(" + ") { "${it}x" }
        override fun shortfall(feats: LevelFeats) = best(feats.combos)
    }

    /** A combo this big from a drop that started in the lower half (the double-score one). */
    data class LowCombo(val size: Int) : StarGoal {
        override fun isMet(feats: LevelFeats) = (feats.lowCombos.maxOrNull() ?: 0) >= size
        override val short get() = "${size}x combo from low down"
        override val text get() = "a ${size}x combo from the lower half"
        override fun chip(feats: LevelFeats) = "Low ${size}x"
        override fun shortfall(feats: LevelFeats) = best(feats.lowCombos)
    }

    /** Several combos, each at least [size]. */
    data class CombosOf(val count: Int, val size: Int) : StarGoal {
        private fun landed(feats: LevelFeats) = feats.combos.count { it >= size }
        override fun isMet(feats: LevelFeats) = landed(feats) >= count
        override val short get() = "$count combos of ${size}x"
        override val text get() = "$count combos of ${size}x or more"
        override fun chip(feats: LevelFeats) = "${size}x+ ${min(count, landed(feats))}/$count"
        override fun shortfall(feats: LevelFeats) = "you landed ${landed(feats)}"
    }

    /** Collect every ring on this many bars. */
    data class FullBars(val count: Int) : StarGoal {
        override fun isMet(feats: LevelFeats) = feats.fullBars >= count
        override val short get() = "all rings on $count bars"
        override val text get() = "every ring on $count bars"
        override fun chip(feats: LevelFeats) = "Full ${min(count, feats.fullBars)}/$count"
        override fun shortfall(feats: LevelFeats) = "you cleared ${feats.fullBars}"
    }

    /** Land on this many bars of one type; null means any special bar. */
    data class LandOn(val hurdle: Hurdle?, val count: Int) : StarGoal {
        override fun isMet(feats: LevelFeats) = feats.landedOn(hurdle) >= count
        override val short get() = "land on $count ${hurdle?.title?.lowercase() ?: "special bars"}"
        override val text get() = "landing on $count ${hurdle?.title?.lowercase() ?: "special bars"}"
        override fun chip(feats: LevelFeats) =
            "${hurdle?.shortName ?: "Special"} ${min(count, feats.landedOn(hurdle))}/$count"
        override fun shortfall(feats: LevelFeats) = "you landed on ${feats.landedOn(hurdle)}"
    }

    /** Never go into the top quarter of the screen. */
    data object StayLow : StarGoal {
        override fun isMet(feats: LevelFeats) = !feats.wentHigh
        override fun isLost(feats: LevelFeats) = feats.wentHigh
        override val short get() = "keep out of the top"
        override val text get() = "staying out of the top quarter"
        override fun chip(feats: LevelFeats) = "Stay low"
        override fun shortfall(feats: LevelFeats) = "you went too high"
    }
}

private fun best(combos: List<Int>) = combos.maxOrNull()?.let { "your best was ${it}x" } ?: "you landed none"
