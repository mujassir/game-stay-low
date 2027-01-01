package com.mujassir.staylow.engine

import kotlinx.serialization.Serializable

// Arcade hurdles, abilities and ball weights. The same rules as the iPhone app: StayLow/Game/Skills.swift.

/**
 * The seven parts of the career, lowest first. Players see only the career number: each part is three numbers,
 * and entering one asks for more than points. None is ever lost.
 */
@Serializable
enum class CareerTitle {
    NOVICE, ROOKIE, STRIKER, VETERAN, ELITE, MASTER, LEGEND;

    /** The first career number of this part: 1, 4, 7, 10, 13, 16 or 19. */
    val firstNumber: Int get() = ordinal * 3 + 1
    val title: String get() = "Career $firstNumber"

    val next: CareerTitle? get() = entries.getOrNull(ordinal + 1)
}

/** A kind of bar in Arcade. */
@Serializable
enum class BarKind(val title: String, val hint: String, val deathLine: String, val fromLevel: Int, val careerTitle: CareerTitle) {
    PLAIN("Plain", "", "", 1, CareerTitle.NOVICE),
    MOVING("Moving", "It slides. Stay on it", "A moving bar slid away", 4, CareerTitle.ROOKIE),
    CRUMBLING("Crumbling", "Don't wait", "A crumbling bar broke", 8, CareerTitle.STRIKER),
    CONVEYOR("Conveyor", "It pushes you. Steer back", "A conveyor pushed you off", 12, CareerTitle.VETERAN),
    ICE("Ice", "You keep sliding", "You slid off the ice", 12, CareerTitle.VETERAN),
    BOUNCY("Bouncy", "It throws you up", "A bouncy bar threw you up", 18, CareerTitle.ELITE),
    NARROW("Narrow", "Small. Aim well", "You missed a narrow bar", 18, CareerTitle.ELITE),
    HOT("Hot", "It burns. Leave fast", "A hot bar burned you", 25, CareerTitle.MASTER),
    BLINKING("Blinking", "It fades. Time your drop", "A blinking bar faded", 25, CareerTitle.MASTER),

    /** Blades on top: touching them ends the run. Single player only: no match level reaches Legend. */
    SAW("Saw", "Never land on it", "You hit a saw bar", 32, CareerTitle.LEGEND);

    /** The map's hurdle with the same behaviour; null for plain, narrow and hot, which the map doesn't have, and saw, which Boss Rush places itself. */
    val hurdle: Hurdle?
        get() = when (this) {
            PLAIN, NARROW, HOT, SAW -> null
            MOVING -> Hurdle.MOVING
            CRUMBLING -> Hurdle.CRUMBLING
            CONVEYOR -> Hurdle.CONVEYOR
            ICE -> Hurdle.ICY
            BOUNCY -> Hurdle.BOUNCY
            BLINKING -> Hurdle.BLINKING
        }

    /** The match level (1 to 5) from which a multiplayer match has this bar. */
    val matchLevel: Int get() = careerTitle.ordinal

    /** Where it arrives in a match, in steps of 20 bars: 2 is bar 20, 5 is bar 80. */
    val matchStart: Int
        get() = when (this) {
            PLAIN -> 1
            MOVING -> 2
            CRUMBLING, CONVEYOR -> 3
            ICE, BOUNCY -> 4
            NARROW, BLINKING, HOT, SAW -> 5
        }

    companion object {
        val hurdles: List<BarKind> = entries.filter { it != PLAIN }
    }
}

/** Which bars a run may use, and how often. */
data class HurdlePlan(
    val allowed: Set<BarKind>,
    val startLevel: Map<BarKind, Int>,
    /** Practice on one bar: this share of bars from the start, whatever the level. */
    val fixedShare: Double? = null,
    /** The most the share grows to, and over how many levels. */
    val maxShare: Double = TOP_SHARE,
    val ramp: Int = RAMP_LEVELS,
) {
    /** Hurdles that may appear at `level`, in a fixed order. */
    fun kinds(level: Int): List<BarKind> = BarKind.hurdles.filter { it in allowed && level >= (startLevel[it] ?: Int.MAX_VALUE) }

    /** Share of bars at `level` that are hurdles. */
    fun share(level: Int): Double {
        val active = kinds(level)
        if (fixedShare != null) return if (active.isEmpty()) 0.0 else fixedShare
        val oldest = active.mapNotNull { startLevel[it] }.minOrNull() ?: return 0.0
        val grown = (level - oldest).toDouble() / ramp
        return minOf(maxShare, FIRST_SHARE + (maxShare - FIRST_SHARE) * grown)
    }

    /** The bar for one spawn. `roll` and `pick` are 0..<1 from the run's generator, so a seed gives the same bars. */
    fun kind(level: Int, roll: Double, pick: Double): BarKind {
        val active = kinds(level)
        if (active.isEmpty() || roll >= share(level)) return BarKind.PLAIN
        // Newly met bars are a little more likely, so the player gets to learn them.
        val newest = active.filter { (startLevel[it] ?: 0) + EASE_LEVELS > level }
        val pool = if (newest.isEmpty()) active else active + newest
        return pool[minOf(pool.size - 1, (pick * pool.size).toInt())]
    }

    /** Level steps of rise speed to take off at `level`, so two kinds of difficulty don't arrive together. */
    fun easedSteps(level: Int): Int =
        if (allowed.mapNotNull { startLevel[it] }.any { level >= it && level < it + EASE_LEVELS }) EASE_STEPS else 0

    companion object {
        const val FIRST_SHARE = 0.10
        const val TOP_SHARE = 0.30
        const val RAMP_LEVELS = 6
        const val EASE_LEVELS = 2
        const val EASE_STEPS = 1

        /** Single-player Arcade: every hurdle, from its own level. */
        val arcade = HurdlePlan(BarKind.hurdles.toSet(), BarKind.hurdles.associateWith { it.fromLevel })

        /** No hurdles: the map, lessons and Home's background game. */
        val none = HurdlePlan(emptySet(), emptyMap())

        /**
         * A multiplayer match at [level] (0 to 5, from [MatchBars.level]): the bars that level allows,
         * arriving by distance, easiest first. Level 0 is plain bars only.
         */
        fun match(level: Int, mode: MatchMode): HurdlePlan {
            val at = level.coerceIn(0, MatchBars.MAX_LEVEL)
            val kinds = BarKind.hurdles.filter {
                it.matchLevel <= at &&
                    // Thrown up in Low Ground is out through no fault of the player.
                    !(mode == MatchMode.LOW_GROUND && it == BarKind.BOUNCY) &&
                    // Sudden Death is hard by its speed: nothing new after bar 60.
                    !(mode == MatchMode.SUDDEN_DEATH && it.matchStart > 4)
            }
            if (kinds.isEmpty()) return none
            return HurdlePlan(
                kinds.toSet(), kinds.associateWith { it.matchStart },
                maxShare = MatchBars.shares[at], ramp = MatchBars.RAMP_LEVELS,
            )
        }
    }
}

/**
 * Special bars in a multiplayer match: nobody picks them. Each player has a bar level from their
 * career title and season tier, and the match takes the average.
 */
object MatchBars {
    const val MAX_LEVEL = 5
    /** The most of a match's bars that are special, by match level. */
    val shares = listOf(0.0, 0.10, 0.14, 0.18, 0.22, 0.25)
    /** Steps of 20 bars over which the share grows. */
    const val RAMP_LEVELS = 3

    /** One player's part, as their title and tier numbers (the lowest are 0). Older versions send none. */
    data class Player(val career: Int, val season: Int) {
        /** Three times the bar level: the career counts double, since the season starts over each month. */
        val thirds: Int get() = 2 * career.coerceIn(0, MAX_LEVEL) + season.coerceIn(0, MAX_LEVEL)
    }

    /**
     * The match's level, 0 to 5: the average of the players' bar levels, rounded down, and never more
     * than one above the lowest player. 0 (plain bars) when any player's version sends no level.
     */
    fun level(players: List<Player?>): Int {
        val known = players.filterNotNull()
        if (known.isEmpty() || known.size != players.size) return 0
        val thirds = known.map { it.thirds }
        val average = thirds.sum() / (3 * thirds.size)
        val guarded = (thirds.min() + 3) / 3
        return minOf(MAX_LEVEL, average, guarded)
    }

    /** The bars a match at [level] has, for the lobby: "Moving, Crumbling"; null for plain bars only. */
    fun summary(level: Int, mode: MatchMode): String? {
        val plan = HurdlePlan.match(level, mode)
        return BarKind.hurdles.filter { it in plan.allowed }.map { it.title }.takeIf { it.isNotEmpty() }?.joinToString(", ")
    }
}

/**
 * What the player builds up with Skill points: each ability has levels 1 to 10 and acts on a hurdle.
 * The ball already starts and stops at once on a plain bar, and that feel never changes.
 */
@Serializable
enum class Ability(val title: String, val summary: String, val masteryBar: BarKind, val helps: List<BarKind>) {
    BRAKE("Brake", "Moving bars slow down while you ride them", BarKind.MOVING, listOf(BarKind.MOVING)),
    LIGHT_FEET("Light feet", "Crumbling bars hold longer. Hot bars burn slower", BarKind.CRUMBLING, listOf(BarKind.CRUMBLING, BarKind.HOT)),
    GRIP("Grip", "Conveyors push less. Ice slides less", BarKind.CONVEYOR, listOf(BarKind.CONVEYOR, BarKind.ICE)),
    SOFT_LANDING("Soft landing", "Bouncy bars throw you less", BarKind.BOUNCY, listOf(BarKind.BOUNCY)),
    FAST_BURST("Fast Burst", "Burst needs fewer rings", BarKind.HOT, emptyList());

    /** What [level] does, in a few words. */
    fun effect(level: Int): String {
        if (level <= 0) return "Not unlocked"
        val handling = Handling(levels = mapOf(this to level))
        val plain = Handling()
        fun percent(share: Double) = "${Math.round(share * 100)}%"
        return when (this) {
            BRAKE -> "Moving bars ${percent(1 - handling.movingRideFactor)} slower"
            LIGHT_FEET -> String.format(java.util.Locale.US, "Crumbling holds %.2f s, hot %.2f s", handling.crumbleTime, handling.hotTime)
            GRIP -> "Conveyors push ${percent(1 - handling.conveyorPush / plain.conveyorPush)} less"
            SOFT_LANDING ->
                if (level >= MAX_LEVEL) "No bounce if you land without steering"
                else "Bounce ${percent(1 - handling.bounceSpeed / plain.bounceSpeed)} lower"
            FAST_BURST -> "Burst costs ${percent(1 - handling.burstCost)} less"
        }
    }

    companion object {
        const val MAX_LEVEL = 10
        /** Levels of one ability that gems may buy, ever. */
        const val GEM_LEVEL_LIMIT = 2
        /** The day's free taste: this many levels higher for one run. */
        const val TASTE_LEVELS = 2
        /** "Try it" in practice plays at least at this level. */
        const val TRY_LEVEL = 5
        /** Gems for a reset after the first, which is free. */
        const val RESET_GEMS = 20

        fun helping(bar: BarKind): Ability? = entries.firstOrNull { bar in it.helps }

        /** Skill points for reaching [level]: 1, 1, 2, 2, 3, 3, 4, 4, 5, 5. */
        fun pointPrice(level: Int): Int = (maxOf(1, level) + 1) / 2

        /** Gems for reaching [level] with a gem level. */
        fun gemPrice(level: Int): Int = 10 * maxOf(1, level)

        /** The highest level a title allows. */
        fun cap(title: CareerTitle): Int = when (title) {
            CareerTitle.NOVICE -> 2
            CareerTitle.ROOKIE -> 3
            CareerTitle.STRIKER -> 5
            CareerTitle.VETERAN -> 6
            CareerTitle.ELITE -> 8
            CareerTitle.MASTER -> 9
            CareerTitle.LEGEND -> 10
        }
    }
}

/** Where Skill points come from. They are earned by play only. */
object SkillPoints {
    /** For each career number, the first included: 21 in all. */
    const val PER_CAREER_STEP = 3
    const val PER_SEASON_TIER = 2
    const val LANDINGS_PER_POINT = 100
    const val DAILY_MISSIONS = 1

    /** The career number, 1 to 21. */
    fun steps(title: CareerTitle, step: Int): Int = title.ordinal * 3 + step.coerceIn(1, 3)
}

/** Ball weights: a choice with a weakness each. */
@Serializable
enum class BallWeight(val title: String, val summary: String, val careerTitle: CareerTitle, val speedFactor: Double, val holdFactor: Double) {
    STANDARD("Standard", "Good on everything", CareerTitle.NOVICE, 1.0, 1.0),
    LIGHT("Light", "Faster. Slips more on ice and conveyors", CareerTitle.STRIKER, 1.10, 0.7),
    HEAVY("Heavy", "Slower. Holds on ice and conveyors, bounces lower", CareerTitle.VETERAN, 0.90, 1.7),
}

/** How the ball handles in one run. `Handling()` gives exactly the numbers the game had before abilities. */
data class Handling(
    val weight: BallWeight = BallWeight.STANDARD,
    /** Level of each ability in this run; missing is 0. */
    val levels: Map<Ability, Int> = emptyMap(),
) {
    /** Each of [abilities] at the top level. */
    constructor(weight: BallWeight, abilities: Set<Ability>) : this(weight, abilities.associateWith { Ability.MAX_LEVEL })

    fun level(ability: Ability): Int = (levels[ability] ?: 0).coerceIn(0, Ability.MAX_LEVEL)
    private fun steps(ability: Ability): Double = level(ability).toDouble()

    /** Abilities in play, at any level. */
    val abilities: Set<Ability> get() = Ability.entries.filter { level(it) > 0 }.toSet()

    val speedFactor: Double get() = weight.speedFactor
    /** How fast a moving bar swings while the ball rides it (1 is full speed): 6% slower a level. */
    val movingRideFactor: Double get() = 1 - 0.06 * steps(Ability.BRAKE)
    /** Seconds a crumbling bar holds after the ball lands: 0.05 s more a level. */
    val crumbleTime: Double get() = 0.6 + 0.05 * steps(Ability.LIGHT_FEET)
    /** Seconds the ball may stay on a hot bar: 0.15 s more a level. */
    val hotTime: Double get() = 2.0 + 0.15 * steps(Ability.LIGHT_FEET)
    /** Sideways push of a conveyor: 6% less a level. */
    val conveyorPush: Double get() = 85.0 * (1 - 0.06 * steps(Ability.GRIP)) / weight.holdFactor
    val iceFriction: Double get() = 0.6 * (1 + 0.15 * steps(Ability.GRIP)) * weight.holdFactor
    val iceAnswer: Double get() = 520.0 * (1 + 0.06 * steps(Ability.GRIP)) * weight.holdFactor
    /** Upward speed a bouncy bar gives the ball: 6% less a level. */
    val bounceSpeed: Double get() = (if (weight == BallWeight.HEAVY) 380.0 else 470.0) * (1 - 0.06 * steps(Ability.SOFT_LANDING))
    /** Multiplies the rings Burst needs: 3% less a level. */
    val burstCost: Double get() = 1 - 0.03 * steps(Ability.FAST_BURST)

    /** A bouncy bar throws the ball up, unless Soft landing is at the top level and it lands without steering. */
    fun bounces(steering: Boolean): Boolean = !(level(Ability.SOFT_LANDING) >= Ability.MAX_LEVEL && !steering)
}

/** How one of an ability's ten levels stands, for the level bar. */
enum class LevelStep { POINTS, GEMS, WAITING_GEMS, OPEN, LOCKED }

/** The player's ability levels, landings and Skill points. */
@Serializable
data class SkillBook(
    /** Safe landings by bar kind. */
    val landings: Map<BarKind, Int> = emptyMap(),
    /** Bars the player has met, so the "new bar" card shows once each. */
    val met: Set<BarKind> = emptySet(),
    val weight: BallWeight = BallWeight.STANDARD,
    /** Day (UTC) the daily taste was last used. */
    val tasteDay: String = "",
    /** How many levels Skill points bought. */
    val pointLevels: Map<Ability, Int> = emptyMap(),
    /** The levels gems bought: at most two for each ability, and they keep their place. */
    val gemSlots: Map<Ability, List<Int>> = emptyMap(),
    /** Skill points from season tiers and daily missions, which can't be counted back from other numbers. */
    val bonusPoints: Int = 0,
    val resets: Int = 0,
    /** False in a save from before levels: abilities owned then are turned into levels once. */
    val leveled: Boolean = false,
) {
    fun owns(weight: BallWeight, title: CareerTitle): Boolean = title >= weight.careerTitle

    fun landings(bar: BarKind): Int = landings[bar] ?: 0
    fun pointLevels(ability: Ability): Int = pointLevels[ability] ?: 0
    fun gemSlots(ability: Ability): List<Int> = gemSlots[ability] ?: emptyList()

    /**
     * Levels 1…10 of an ability with who paid for each: Skill points fill the levels gems didn't buy,
     * from the bottom. A gem level counts once every level under it is filled.
     */
    private fun ladder(ability: Ability): Pair<Int, List<Int>> {
        var left = pointLevels(ability)
        if (left <= 0) return 0 to emptyList()
        val gems = gemSlots(ability).toSet()
        var level = 0
        val paid = ArrayList<Int>()
        for (step in 1..Ability.MAX_LEVEL) {
            if (step in gems) {
                level = step
            } else if (left > 0) {
                left -= 1
                level = step
                paid += step
            } else {
                break
            }
        }
        return level to paid
    }

    /** The ability's level; 0 until Skill points buy its first. */
    fun level(ability: Ability): Int = ladder(ability).first

    val levels: Map<Ability, Int> get() = Ability.entries.associateWith { level(it) }

    fun steps(ability: Ability, title: CareerTitle): List<LevelStep> {
        val level = level(ability)
        val gems = gemSlots(ability).toSet()
        val cap = Ability.cap(title)
        return (1..Ability.MAX_LEVEL).map { step ->
            when {
                step in gems -> if (step <= level) LevelStep.GEMS else LevelStep.WAITING_GEMS
                step <= level -> LevelStep.POINTS
                step <= cap -> LevelStep.OPEN
                else -> LevelStep.LOCKED
            }
        }
    }

    /** Every Skill point earned so far; [careerSteps] from [SkillPoints.steps]. */
    fun earned(careerSteps: Int): Int =
        careerSteps * SkillPoints.PER_CAREER_STEP +
            BarKind.hurdles.sumOf { landings(it) / SkillPoints.LANDINGS_PER_POINT } + bonusPoints

    /** Skill points in the levels held now. */
    val spent: Int get() = Ability.entries.sumOf { ability -> ladder(ability).second.sumOf { Ability.pointPrice(it) } }

    /** Skill points left to spend. */
    fun balance(careerSteps: Int): Int = maxOf(0, earned(careerSteps) - spent)

    /** Skill points for the next level, or null at the title's cap. */
    fun pointPrice(ability: Ability, title: CareerTitle): Int? {
        val next = level(ability) + 1
        return if (next <= Ability.cap(title)) Ability.pointPrice(next) else null
    }

    /** The next level bought with Skill points; null at the cap or without enough points. */
    fun upgraded(ability: Ability, title: CareerTitle, careerSteps: Int): SkillBook? {
        val price = pointPrice(ability, title) ?: return null
        if (balance(careerSteps) < price) return null
        return copy(pointLevels = pointLevels + (ability to pointLevels(ability) + 1))
    }

    /** Gem levels this ability can still take. */
    fun gemLevelsLeft(ability: Ability): Int = maxOf(0, Ability.GEM_LEVEL_LIMIT - gemSlots(ability).size)

    /** Gems for the next level, or null: not unlocked with points yet, both gem levels used, or at the cap. */
    fun gemPrice(ability: Ability, title: CareerTitle): Int? {
        val current = level(ability)
        if (current <= 0 || gemLevelsLeft(ability) <= 0 || current + 1 > Ability.cap(title)) return null
        return Ability.gemPrice(current + 1)
    }

    /** The next level made a gem level; the caller takes the gems. */
    fun withGemLevel(ability: Ability): SkillBook = copy(gemSlots = gemSlots + (ability to gemSlots(ability) + (level(ability) + 1)))

    /** Gems a reset costs now: the first is free. */
    val resetPrice: Int get() = if (resets == 0) 0 else Ability.RESET_GEMS

    /** Every spent Skill point given back. Gem levels keep their place and count again as the levels under them are bought back. */
    fun reset(): SkillBook = copy(pointLevels = emptyMap(), resets = resets + 1)

    /** The ability that plays higher for one run on [day]; null once the day's taste is used, or with everything at the top. */
    fun taste(day: String): Ability? {
        if (tasteDay == day) return null
        val open = Ability.entries.filter { level(it) < Ability.MAX_LEVEL }
        if (open.isEmpty()) return null
        return open[day.sumOf { it.code } % open.size]
    }

    /** Levels for a run starting on [day]: the player's own, with the day's taste two levels higher. */
    fun runLevels(day: String): Pair<Map<Ability, Int>, Ability?> {
        val taste = taste(day) ?: return levels to null
        return (levels + (taste to minOf(Ability.MAX_LEVEL, level(taste) + Ability.TASTE_LEVELS))) to taste
    }

    /**
     * A save from before levels: each ability owned then (by title, or by 150 landings) starts at
     * level 5, or the title's cap, with the Skill points for it given.
     */
    fun adopted(title: CareerTitle): SkillBook {
        if (leveled) return this
        val old = listOf(
            Ability.BRAKE to CareerTitle.ROOKIE, Ability.LIGHT_FEET to CareerTitle.STRIKER, Ability.GRIP to CareerTitle.VETERAN,
            Ability.SOFT_LANDING to CareerTitle.ELITE, Ability.FAST_BURST to CareerTitle.MASTER,
        )
        var points = pointLevels
        var bonus = bonusPoints
        for ((ability, needed) in old) {
            if (title < needed && landings(ability.masteryBar) < 150) continue
            val target = minOf(5, Ability.cap(title))
            val have = pointLevels(ability)
            if (target <= have) continue
            bonus += (have + 1..target).sumOf { Ability.pointPrice(it) }
            points = points + (ability to target)
        }
        return copy(pointLevels = points, bonusPoints = bonus, leveled = true)
    }

    fun merged(o: SkillBook): SkillBook = SkillBook(
        landings = (landings.keys + o.landings.keys).associateWith { maxOf(landings(it), o.landings(it)) },
        met = met + o.met,
        weight = maxOf(weight, o.weight),
        tasteDay = maxOf(tasteDay, o.tasteDay),
        pointLevels = (pointLevels.keys + o.pointLevels.keys).associateWith { maxOf(pointLevels(it), o.pointLevels(it)) },
        gemSlots = (gemSlots.keys + o.gemSlots.keys).associateWith {
            (gemSlots(it) + o.gemSlots(it)).distinct().sorted().takeLast(Ability.GEM_LEVEL_LIMIT)
        },
        bonusPoints = maxOf(bonusPoints, o.bonusPoints),
        resets = maxOf(resets, o.resets),
        leveled = leveled || o.leveled,
    )
}

/** What a run starts with: which hurdles it may use and how the ball handles. */
data class RunSkills(
    val plan: HurdlePlan = HurdlePlan.none,
    val handling: Handling = Handling(),
    /** An ability that plays higher for this run only (the day's free taste, or "Try it"). */
    val taste: Ability? = null,
) {
    companion object {
        val NONE = RunSkills()
    }
}
