package com.mujassir.staylow.progression

import com.mujassir.staylow.engine.Ability
import com.mujassir.staylow.engine.BallWeight
import com.mujassir.staylow.engine.BarKind
import com.mujassir.staylow.engine.CareerTitle
import com.mujassir.staylow.engine.RunResult
import com.mujassir.staylow.engine.SkillBook
import com.mujassir.staylow.engine.SkillPoints
import java.time.LocalDate
import java.time.YearMonth
import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder

// Career and season rules. The same numbers as the iPhone app: StayLow/Game/Ladders.swift.
// Pure rules: nothing here saves, draws or reads the clock.

/** Everything a career title is decided from. Bests only grow. */
@Serializable
data class CareerFacts(
    val points: Int = 0,
    val mapLevelsPassed: Int = 0,
    val mapStars: Int = 0,
    val arcadeBestLevel: Int = 0,
    val arcadeBestSeconds: Int = 0,
    /** The level reached before the first Resume of a run. */
    val arcadeBestLevelNoResume: Int = 0,
    val matches: Int = 0,
    val wins: Int = 0,
    val bestWinStreak: Int = 0,
    /** "survive", "sprint", "team". */
    val groupsWon: Set<String> = emptySet(),
    val modesWon: Set<String> = emptySet(),
) {
    fun merged(other: CareerFacts) = CareerFacts(
        points = maxOf(points, other.points),
        mapLevelsPassed = maxOf(mapLevelsPassed, other.mapLevelsPassed),
        mapStars = maxOf(mapStars, other.mapStars),
        arcadeBestLevel = maxOf(arcadeBestLevel, other.arcadeBestLevel),
        arcadeBestSeconds = maxOf(arcadeBestSeconds, other.arcadeBestSeconds),
        arcadeBestLevelNoResume = maxOf(arcadeBestLevelNoResume, other.arcadeBestLevelNoResume),
        matches = maxOf(matches, other.matches),
        wins = maxOf(wins, other.wins),
        bestWinStreak = maxOf(bestWinStreak, other.bestWinStreak),
        groupsWon = groupsWon + other.groupsWon,
        modesWon = modesWon + other.modesWon,
    )
}

enum class CareerColumn(val title: String) { MAP("Map"), ARCADE("Arcade single"), MULTIPLAYER("Multiplayer") }

data class CareerRequirement(
    val points: Int,
    val mapLevel: Int = 0,
    val mapStars: Int = 0,
    val arcadeLevel: Int = 0,
    val arcadeSeconds: Int = 0,
    val arcadeLevelNoResume: Int = 0,
    val matches: Int = 0,
    val wins: Int = 0,
    val winStreak: Int = 0,
    val groupsWon: Int = 0,
    val modesWon: Int = 0,
    val columnsNeeded: Int = 3,
) {
    fun done(column: CareerColumn, f: CareerFacts): Boolean = when (column) {
        CareerColumn.MAP -> f.mapLevelsPassed >= mapLevel && f.mapStars >= mapStars
        CareerColumn.ARCADE -> f.arcadeBestLevel >= arcadeLevel && f.arcadeBestSeconds >= arcadeSeconds &&
            f.arcadeBestLevelNoResume >= arcadeLevelNoResume
        CareerColumn.MULTIPLAYER -> f.matches >= matches && f.wins >= wins && f.bestWinStreak >= winStreak &&
            f.groupsWon.size >= groupsWon && f.modesWon.size >= modesWon
    }

    fun columnsDone(f: CareerFacts): Int = CareerColumn.entries.count { done(it, f) }

    fun isMet(f: CareerFacts): Boolean = f.points >= points && columnsDone(f) >= columnsNeeded
}

data class CareerRank(val title: CareerTitle, val step: Int) : Comparable<CareerRank> {
    /** What players see, 1 to 21. */
    val number: Int get() = SkillPoints.steps(title, step)
    val name: String get() = "Career $number"

    override fun compareTo(other: CareerRank): Int = compareValuesBy(this, other, { it.title }, { it.step })
}

object CareerLadder {
    /** Every mode with an opponent (Tag Team for 2 has none). */
    const val VERSUS_MODES = 9
    const val ALL_MAP_STARS = 348

    fun requirement(title: CareerTitle): CareerRequirement = when (title) {
        CareerTitle.NOVICE -> CareerRequirement(points = 0, columnsNeeded = 0)
        CareerTitle.ROOKIE -> CareerRequirement(points = 2_500, mapLevel = 20, arcadeLevel = 5, matches = 5, columnsNeeded = 1)
        CareerTitle.STRIKER -> CareerRequirement(
            points = 10_000, mapLevel = 40, mapStars = 90, arcadeLevel = 10, arcadeSeconds = 120,
            matches = 20, wins = 5, columnsNeeded = 2,
        )
        CareerTitle.VETERAN -> CareerRequirement(
            points = 25_000, mapLevel = 70, mapStars = 170, arcadeLevel = 20, arcadeLevelNoResume = 10,
            matches = 60, wins = 15, groupsWon = 3,
        )
        CareerTitle.ELITE -> CareerRequirement(
            points = 55_000, mapLevel = 100, mapStars = 250, arcadeLevel = 30, arcadeLevelNoResume = 15,
            matches = 150, wins = 40, winStreak = 3,
        )
        CareerTitle.MASTER -> CareerRequirement(
            points = 115_000, mapLevel = 116, mapStars = 310, arcadeLevel = 40, arcadeLevelNoResume = 20,
            matches = 300, wins = 100, winStreak = 5,
        )
        CareerTitle.LEGEND -> CareerRequirement(
            points = 225_000, mapLevel = 116, mapStars = ALL_MAP_STARS, arcadeLevel = 50, arcadeLevelNoResume = 30,
            matches = 500, wins = 200, modesWon = VERSUS_MODES,
        )
    }

    /** Points where steps I, II and III of a title begin. */
    fun stepPoints(title: CareerTitle): List<Int> = when (title) {
        CareerTitle.NOVICE -> listOf(0, 500, 1_200)
        CareerTitle.ROOKIE -> listOf(2_500, 4_500, 7_000)
        CareerTitle.STRIKER -> listOf(10_000, 14_000, 19_000)
        CareerTitle.VETERAN -> listOf(25_000, 33_000, 42_000)
        CareerTitle.ELITE -> listOf(55_000, 70_000, 90_000)
        CareerTitle.MASTER -> listOf(115_000, 145_000, 180_000)
        CareerTitle.LEGEND -> listOf(225_000, 300_000, 400_000)
    }

    /** The highest title whose needs, and those of every title below it, are met. */
    fun title(facts: CareerFacts): CareerTitle {
        var result = CareerTitle.NOVICE
        for (title in CareerTitle.entries.drop(1)) {
            if (!requirement(title).isMet(facts)) break
            result = title
        }
        return result
    }

    fun rank(facts: CareerFacts): CareerRank {
        val title = title(facts)
        return CareerRank(title, maxOf(1, stepPoints(title).count { facts.points >= it }))
    }

    /** Points for the next step or title, and how far along the player is (0…1). */
    fun progress(facts: CareerFacts): Pair<Int, Double> {
        val rank = rank(facts)
        val steps = stepPoints(rank.title)
        val from = steps[rank.step - 1]
        val target = if (rank.step < 3) steps[rank.step] else rank.title.next?.let { requirement(it).points } ?: return from to 1.0
        return target to ((facts.points - from).toDouble() / maxOf(1, target - from)).coerceIn(0.0, 1.0)
    }
}

object CareerPoints {
    const val PER_LEVEL = 10
    const val RUN_LIMIT = 300
    const val NEW_BEST_LEVEL = 100
    const val MAP_STAR = 20
    const val MATCH_FINISHED = 40
    const val MATCH_WON = 60
    const val START_PER_BEST_LEVEL = 100
    const val START_PER_GAME = 20
    /** Runs shorter than this count for nothing. */
    const val MIN_RUN_SECONDS = 5

    fun arcadeRun(level: Int, seconds: Int): Int =
        if (seconds < MIN_RUN_SECONDS) 0 else minOf(RUN_LIMIT, maxOf(0, level) * PER_LEVEL)

    fun seasonEnd(tier: SeasonTier): Int = when (tier) {
        SeasonTier.SILVER -> 100
        SeasonTier.GOLD -> 250
        SeasonTier.PLATINUM -> 500
        SeasonTier.DIAMOND -> 800
        SeasonTier.ACE -> 1_200
        SeasonTier.MASTER -> 1_600
        SeasonTier.LEGEND -> 2_000
    }

    /** Given once to a player who already had progress when ranks arrived. */
    fun starting(mapStars: Int, bestLevel: Int, gamesPlayed: Int): Int =
        mapStars * MAP_STAR + bestLevel * START_PER_BEST_LEVEL + gamesPlayed * START_PER_GAME
}

/** One finished multiplayer match, as the ladders see it. */
data class LadderMatch(
    val mode: String,
    /** "survive", "sprint" or "team". */
    val group: String,
    val seconds: Int,
    val won: Boolean,
    /** Through the relay. Wi-Fi matches never count as wins. */
    val online: Boolean,
    /** The mode has an opponent (Tag Team for 2 has none). */
    val versus: Boolean,
    val opponents: List<String> = emptyList(),
) {
    val counts: Boolean get() = seconds >= MIN_SECONDS
    val winCanCount: Boolean get() = counts && won && online && versus

    companion object {
        const val MIN_SECONDS = 30
        const val PAID_WINS_PER_OPPONENT = 3
    }
}

/**
 * Season ranks, lowest first: the player's main rank, new each month. [stepPoints] is where steps I, II and III
 * begin; Legend has no steps. The wins and the Arcade level are this season's. The wins are low on purpose until
 * matches are easy to find.
 */
@Serializable
enum class SeasonTier(val title: String, val stepPoints: List<Int>, val winsNeeded: Int = 0, val levelNeeded: Int = 0) {
    SILVER("Silver", listOf(0, 200, 400)),
    GOLD("Gold", listOf(600, 1_000, 1_500)),
    PLATINUM("Platinum", listOf(2_000, 3_000, 4_000)),
    DIAMOND("Diamond", listOf(5_000, 5_800, 6_600)),
    ACE("Ace", listOf(7_500, 8_300, 9_100)),
    MASTER("Master", listOf(10_000, 11_000, 12_000), winsNeeded = 5),
    LEGEND("Legend", listOf(13_000), winsNeeded = 10, levelNeeded = 25);

    val points: Int get() = stepPoints[0]

    companion object {
        /** The highest rank these reach; each one below has to be reached too. */
        fun reached(points: Int, wins: Int, bestLevel: Int): SeasonTier {
            var result = SILVER
            for (tier in entries.drop(1)) {
                if (points < tier.points || wins < tier.winsNeeded || bestLevel < tier.levelNeeded) break
                result = tier
            }
            return result
        }
    }
}

/** A season rank with its step, 1 to 3: Silver I up to Master III, then Legend, whose step is always 1. */
data class SeasonRank(val tier: SeasonTier, val step: Int = 1) : Comparable<SeasonRank> {
    val hasSteps: Boolean get() = tier.stepPoints.size > 1
    val name: String get() = if (hasSteps) "${tier.title} ${listOf("I", "II", "III")[step - 1]}" else tier.title
    val points: Int get() = tier.stepPoints[step - 1]
    /** Steps up from Silver I: 0 to 18. */
    val place: Int get() = tier.ordinal * 3 + step - 1
    val next: SeasonRank? get() = all.getOrNull(place + 1)

    override fun compareTo(other: SeasonRank): Int = place.compareTo(other.place)

    companion object {
        /** Every rank, lowest first: 19 in all. */
        val all: List<SeasonRank> = SeasonTier.entries.flatMap { tier -> tier.stepPoints.indices.map { SeasonRank(tier, it + 1) } }

        /** The step [points] reach inside [tier]. */
        fun at(tier: SeasonTier, points: Int) = SeasonRank(tier, maxOf(1, tier.stepPoints.count { points >= it }))
    }
}

/** A finished season, kept forever on the rank page. */
@Serializable(with = SeasonMedalSerializer::class)
data class SeasonMedal(
    /** "2027-01", by UTC. */
    val month: String,
    val tier: SeasonTier,
    val points: Int,
    val wins: Int,
    val bestLevel: Int,
    val daysPlayed: Int,
) {
    val rank: SeasonRank get() = SeasonRank.at(tier, points)
}

/** A medal as it is saved. */
@Serializable
private class SavedMedal(
    val month: String,
    val points: Int,
    val wins: Int,
    val bestLevel: Int,
    val daysPlayed: Int,
    /** Null in a medal from before the ranks had steps. */
    val rank: SeasonTier? = null,
    /** How older versions saved it. They can't read a player's save without it. */
    val tier: String = "",
)

internal object SeasonMedalSerializer : KSerializer<SeasonMedal> {
    /** The old tiers, lowest first. Most names are also a new rank's, but not at the same place. */
    private val oldTiers = listOf("BRONZE", "SILVER", "GOLD", "DIAMOND", "PLATINUM", "ACE")

    override val descriptor: SerialDescriptor = SavedMedal.serializer().descriptor

    override fun serialize(encoder: Encoder, value: SeasonMedal) = encoder.encodeSerializableValue(
        SavedMedal.serializer(),
        SavedMedal(value.month, value.points, value.wins, value.bestLevel, value.daysPlayed, value.tier, oldTiers[minOf(value.tier.ordinal, oldTiers.lastIndex)]),
    )

    override fun deserialize(decoder: Decoder): SeasonMedal {
        val saved = decoder.decodeSerializableValue(SavedMedal.serializer())
        // An old medal gets the rank its points reach now: never a lower place than it had.
        val tier = saved.rank ?: SeasonTier.reached(saved.points, saved.wins, saved.bestLevel)
        return SeasonMedal(saved.month, tier, saved.points, saved.wins, saved.bestLevel, saved.daysPlayed)
    }
}

/** One month's season. Every change gives a new copy. `day` is the UTC day, passed in. */
@Serializable
data class Season(
    val month: String,
    val points: Int = 0,
    val wins: Int = 0,
    val bestLevel: Int = 0,
    val played: Boolean = false,
    val daysPlayed: Int = 0,
    /** Rewards already claimed, 1…18; null in a save from before the steps (see [claimed]). */
    val rewardsClaimed: Set<Int>? = null,
    /** Older versions: 30 reward steps, five in each of six tiers. Only read. */
    val stepsClaimed: Set<Int> = emptySet(),
    /** The highest tier already paid in Skill points this month; null until the season is first seen. "tierPaid" was the old tiers' name. */
    @SerialName("rankPaid") val tierPaid: SeasonTier? = null,
    val day: String = "",
    val singleToday: Int = 0,
    val matchToday: Int = 0,
    val firstRunPaid: Boolean = false,
    val firstMatchPaid: Boolean = false,
    val missionsPaid: Boolean = false,
    val winsToday: Map<String, Int> = emptyMap(),
) {
    val tier: SeasonTier get() = SeasonTier.reached(points, wins, bestLevel)
    val rank: SeasonRank get() = SeasonRank.at(tier, points)

    /** Points toward the next step, 0…1; 1 at Legend, and while only wins or a level are missing. */
    val fraction: Double
        get() {
            val from = rank
            val next = from.next ?: return 1.0
            return ((points - from.points).toDouble() / (next.points - from.points)).coerceIn(0.0, 1.0)
        }

    /** Rewards reached so far, 0…18: one for each step up. */
    val rewardsReached: Int get() = rank.place

    /** Rewards already claimed. Old reward steps count for every new one up to the same points. */
    val claimed: Set<Int>
        get() {
            rewardsClaimed?.let { return it }
            val top = stepsClaimed.maxOrNull() ?: return emptySet()
            val starts = listOf(0, 600, 2_000, 5_000, 9_000, 13_000, 18_000)
            val tier = ((top - 1) / 5).coerceIn(0, 5)
            val paidTo = starts[tier] + (starts[tier + 1] - starts[tier]) * ((top - 1) % 5 + 1) / 5
            return (1..REWARD_COUNT).filterTo(LinkedHashSet()) { SeasonRank.all[it].points <= paidTo }
        }

    val medal: SeasonMedal get() = SeasonMedal(month, tier, points, wins, bestLevel, daysPlayed)

    private fun opened(today: LocalDate): Season {
        val name = today.toString()
        if (name == day) return this
        return copy(
            day = name, singleToday = 0, matchToday = 0, firstRunPaid = false, firstMatchPaid = false,
            missionsPaid = false, winsToday = emptyMap(), daysPlayed = daysPlayed + 1,
        )
    }

    /** A finished Arcade single run: the season after it, and the points given. */
    fun withRun(level: Int, seconds: Int, today: LocalDate): Pair<Season, Int> {
        if (seconds < CareerPoints.MIN_RUN_SECONDS) return this to 0
        val open = opened(today)
        val raw = minOf(RUN_LIMIT, maxOf(0, level) * PER_LEVEL)
        val gained = limited(raw, open.singleToday, SINGLE_DAILY_LIMIT) + if (open.firstRunPaid) 0 else FIRST_RUN_OF_DAY
        return open.copy(
            played = true, bestLevel = maxOf(open.bestLevel, level), singleToday = open.singleToday + raw,
            firstRunPaid = true, points = open.points + gained,
        ) to gained
    }

    /** Whether this win is paid: online, with an opponent, and not the 4th today against the same players. */
    fun winIsPaid(match: LadderMatch): Boolean =
        match.winCanCount && match.opponents.none { (winsToday[it] ?: 0) >= LadderMatch.PAID_WINS_PER_OPPONENT }

    data class MatchPay(val season: Season, val points: Int, val winCounted: Boolean)

    /** A finished multiplayer match. */
    fun withMatch(match: LadderMatch, today: LocalDate): MatchPay {
        if (!match.counts) return MatchPay(this, 0, false)
        val open = opened(today)
        val winCounted = open.winIsPaid(match)
        val raw = MATCH_FINISHED + if (winCounted) MATCH_WON else 0
        val gained = limited(raw, open.matchToday, MATCH_DAILY_LIMIT) + if (open.firstMatchPaid) 0 else FIRST_MATCH_OF_DAY
        val wins = if (winCounted) open.winsToday + match.opponents.associateWith { (open.winsToday[it] ?: 0) + 1 } else open.winsToday
        return MatchPay(
            open.copy(
                played = true, matchToday = open.matchToday + raw, firstMatchPaid = true,
                wins = open.wins + if (winCounted) 1 else 0, winsToday = wins, points = open.points + gained,
            ),
            gained, winCounted,
        )
    }

    /** The day's missions claimed. Paid once a day. */
    fun withDailyMissions(today: LocalDate): Season {
        val open = opened(today)
        return if (open.missionsPaid) open else open.copy(missionsPaid = true, points = open.points + ALL_DAILY_MISSIONS)
    }

    fun withWeeklyMission(): Season = copy(points = points + WEEKLY_MISSION)

    companion object {
        const val SINGLE_DAILY_LIMIT = 120
        const val MATCH_DAILY_LIMIT = 300
        /** After a daily limit, points count for this share. */
        const val OVER_LIMIT_DIVISOR = 4
        const val PER_LEVEL = 2
        const val RUN_LIMIT = 40
        const val MATCH_FINISHED = 30
        const val MATCH_WON = 30
        const val FIRST_MATCH_OF_DAY = 40
        const val FIRST_RUN_OF_DAY = 20
        const val ALL_DAILY_MISSIONS = 20
        const val WEEKLY_MISSION = 15
        /** One reward for each step up, Silver II to Legend. */
        val REWARD_COUNT = SeasonRank.all.size - 1

        fun month(day: LocalDate): String = YearMonth.from(day).toString()

        fun monthBefore(month: String): String = runCatching { YearMonth.parse(month).minusMonths(1).toString() }.getOrDefault("")

        /** Whole days left in the month, today included. */
        fun daysLeft(day: LocalDate): Int = day.lengthOfMonth() - day.dayOfMonth + 1

        /** Full value up to the daily limit, then a quarter. */
        fun limited(raw: Int, used: Int, limit: Int): Int {
            val full = minOf(raw, maxOf(0, limit - used))
            return full + (raw - full) / OVER_LIMIT_DIVISOR
        }

        /** What the [reward]-th step up pays, as rings and gems: gems for a new rank, rings for a step inside one. */
        fun reward(reward: Int): Pair<Int, Int> {
            val rank = SeasonRank.all[reward.coerceIn(1, REWARD_COUNT)]
            return if (rank.step == 1) 0 to rank.tier.ordinal else 400 + 200 * rank.tier.ordinal to 0
        }

        fun starting(month: String, tier: SeasonTier = SeasonTier.SILVER) = Season(month = month, points = tier.points)

        /**
         * The season for `today` (UTC). When the month has changed, also the medal of the one that ended
         * (null if nothing was played in it). A new season starts two ranks down, and at Silver after a
         * month with no play. A clock moved back never reopens an older month.
         */
        fun current(old: Season?, today: LocalDate): Pair<Season, SeasonMedal?> {
            val now = month(today)
            if (old == null) return starting(now) to null
            if (now <= old.month) return old to null
            if (!old.played) return starting(now) to null
            val start = if (monthBefore(now) == old.month) SeasonTier.entries[maxOf(0, old.tier.ordinal - 2)] else SeasonTier.SILVER
            return starting(now, start) to old.medal
        }
    }
}

/** What one finished run or match gave, for Game Over and the result screens. */
data class LadderReward(
    val careerPoints: Int = 0,
    val seasonPoints: Int = 0,
    val rankBefore: CareerRank = CareerRank(CareerTitle.NOVICE, 1),
    val rankAfter: CareerRank = CareerRank(CareerTitle.NOVICE, 1),
    val seasonBefore: SeasonRank = SeasonRank(SeasonTier.SILVER),
    val seasonAfter: SeasonRank = SeasonRank(SeasonTier.SILVER),
    val newBestLevel: Boolean = false,
    /** The win counted for the ladders (online, with an opponent, within the daily limit). */
    val winCounted: Boolean = false,
    /** The hurdle that ended the run, if one did. */
    val deathBar: BarKind? = null,
    /** Skill points this run earned, and ball weights it unlocked. */
    val skillPoints: Int = 0,
    val unlockedWeights: List<BallWeight> = emptyList(),
    /** How far along each ladder's bar is once this is counted. */
    val careerFraction: Double = 0.0,
    val seasonFraction: Double = 0.0,
) {
    val rankedUp: Boolean get() = rankAfter != rankBefore
    val newTitle: Boolean get() = rankAfter.title != rankBefore.title
    val seasonUp: Boolean get() = seasonAfter > seasonBefore
}

/**
 * Everything the ladders keep. Saved with the rest of the player's progress. Every change gives a new copy,
 * so working out what a run would give never touches what is saved.
 */
@Serializable
data class LadderState(
    val facts: CareerFacts = CareerFacts(),
    val book: SkillBook = SkillBook(),
    val season: Season? = null,
    val medals: List<SeasonMedal> = emptyList(),
    /** Starting points were given to a player who had the game before ranks. */
    val seeded: Boolean = false,
    /** Map stars already paid in career points. */
    val starsPaid: Int = 0,
) {
    val rank: CareerRank get() = CareerLadder.rank(facts)
    /** Abilities with at least one level. */
    val abilities: Set<Ability> get() = Ability.entries.filter { book.level(it) > 0 }.toSet()
    private val careerSteps: Int get() = rank.let { SkillPoints.steps(it.title, it.step) }
    /** Skill points left to spend, and all earned so far. */
    val skillPoints: Int get() = book.balance(careerSteps)
    val skillPointsEarned: Int get() = book.earned(careerSteps)
    /** The highest ability level the title allows. */
    val levelCap: Int get() = Ability.cap(rank.title)

    /**
     * Skill points owed by what just changed: a new season tier this month pays once, and a save
     * from before levels turns its abilities into levels.
     */
    fun settled(): LadderState {
        val adopted = book.adopted(rank.title)
        val current = season ?: return if (adopted == book) this else copy(book = adopted)
        val tier = current.tier
        val paid = current.tierPaid
        // A season starts paid up to the tier it opens in.
        if (paid != null && tier <= paid) return if (adopted == book) this else copy(book = adopted)
        val owed = if (paid == null) 0 else (tier.ordinal - paid.ordinal) * SkillPoints.PER_SEASON_TIER
        return copy(book = adopted.copy(bonusPoints = adopted.bonusPoints + owed), season = current.copy(tierPaid = tier))
    }

    /** The next level of [ability] bought with Skill points; null at the cap or without enough points. */
    fun withUpgrade(ability: Ability): LadderState? = book.upgraded(ability, rank.title, careerSteps)?.let { copy(book = it) }

    /** Gems for the next level of [ability]; null when gems can't buy it. */
    fun gemPrice(ability: Ability): Int? = book.gemPrice(ability, rank.title)

    fun withGemLevel(ability: Ability): LadderState = copy(book = book.withGemLevel(ability))

    fun seasonOn(today: LocalDate): Season = season ?: Season.starting(Season.month(today))

    /** Gives the same result from either side. */
    fun merged(o: LadderState): LadderState {
        val a = season
        val b = o.season
        // The later month wins; in the same month, the one further along.
        val both = when {
            a == null -> b
            b == null -> a
            a.month != b.month -> if (a.month > b.month) a else b
            else -> {
                val best = if (compareValuesBy(a, b, { it.points }, { it.day }, { it.singleToday + it.matchToday }) >= 0) a else b
                best.copy(
                    wins = maxOf(a.wins, b.wins), bestLevel = maxOf(a.bestLevel, b.bestLevel),
                    played = a.played || b.played, daysPlayed = maxOf(a.daysPlayed, b.daysPlayed),
                    rewardsClaimed = if (a.rewardsClaimed == null && b.rewardsClaimed == null) null else a.claimed + b.claimed,
                    stepsClaimed = a.stepsClaimed + b.stepsClaimed,
                    tierPaid = listOfNotNull(a.tierPaid, b.tierPaid).maxOrNull(),
                )
            }
        }
        val byMonth = HashMap<String, SeasonMedal>()
        for (medal in medals + o.medals) {
            val old = byMonth[medal.month]
            if (old == null || compareValuesBy(medal, old, { it.points }, { it.wins }, { it.bestLevel }, { it.daysPlayed }) > 0) {
                byMonth[medal.month] = medal
            }
        }
        return LadderState(
            facts = facts.merged(o.facts),
            book = book.merged(o.book),
            season = both,
            medals = byMonth.values.sortedBy { it.month },
            seeded = seeded || o.seeded,
            starsPaid = maxOf(starsPaid, o.starsPaid),
        )
    }

    /**
     * This month's season opened. When a month has ended: its medal kept and its career points paid;
     * the medal comes back too, for the recap.
     */
    fun refreshed(today: LocalDate): Pair<LadderState, SeasonMedal?> {
        val (now, ended) = Season.current(season, today)
        val next = (if (now == season) this else copy(season = now)).settled()
        if (ended == null || medals.any { it.month == ended.month }) return next to null
        return next.copy(
            medals = medals + ended,
            facts = facts.copy(points = facts.points + CareerPoints.seasonEnd(ended.tier)),
        ) to ended
    }

    /** Starting points and bests for a player who had the game before ranks, once. */
    fun seededFrom(mapStars: Int, mapLevelsPassed: Int, bestLevel: Int, gamesPlayed: Int): LadderState {
        // Nothing yet: a new player, or one whose cloud save hasn't arrived. Asked again until the first run is recorded.
        if (seeded || (mapStars <= 0 && bestLevel <= 0 && gamesPlayed <= 0)) return this
        return copy(
            seeded = true,
            starsPaid = maxOf(starsPaid, mapStars),
            facts = facts.copy(
                // Stars already paid as they were won aren't paid again.
                points = facts.points + CareerPoints.starting(maxOf(0, mapStars - starsPaid), bestLevel, gamesPlayed),
                mapStars = maxOf(facts.mapStars, mapStars),
                mapLevelsPassed = maxOf(facts.mapLevelsPassed, mapLevelsPassed),
                arcadeBestLevel = maxOf(facts.arcadeBestLevel, bestLevel),
            ),
        )
    }

    private fun withLandings(landings: Map<BarKind, Int>): SkillBook {
        val added = landings.filter { (bar, count) -> bar != BarKind.PLAIN && count > 0 }
        if (added.isEmpty()) return book
        return book.copy(landings = book.landings + added.mapValues { (bar, count) -> (book.landings[bar] ?: 0) + count })
    }

    private fun reward(after: LadderState, today: LocalDate, career: Int, season: Int): LadderReward {
        val before = rank
        val now = after.rank
        return LadderReward(
            careerPoints = career,
            seasonPoints = season,
            rankBefore = before,
            rankAfter = now,
            seasonBefore = seasonOn(today).rank,
            seasonAfter = after.seasonOn(today).rank,
            skillPoints = maxOf(0, after.skillPointsEarned - skillPointsEarned),
            unlockedWeights = BallWeight.entries.filter { it.careerTitle > before.title && it.careerTitle <= now.title },
            careerFraction = CareerLadder.progress(after.facts).second,
            seasonFraction = after.seasonOn(today).fraction,
        )
    }

    /** A finished Arcade single run. Call on a state that is [refreshed]. */
    fun withArcadeRun(
        level: Int,
        seconds: Int,
        levelBeforeResume: Int,
        landings: Map<BarKind, Int>,
        deathBar: BarKind?,
        today: LocalDate,
    ): Pair<LadderState, LadderReward> {
        var career = CareerPoints.arcadeRun(level, seconds)
        val counted = seconds >= RunResult.MINIMUM_COUNTED_SECONDS
        val newBest = counted && level > facts.arcadeBestLevel
        // A first run's level 1 is not a best worth paying for.
        if (newBest && (facts.arcadeBestLevel > 0 || level > 1)) career += CareerPoints.NEW_BEST_LEVEL
        val (season, gained) = seasonOn(today).withRun(level, seconds, today)
        val after = copy(
            seeded = true,
            facts = facts.copy(
                points = facts.points + career,
                arcadeBestLevel = if (newBest) level else facts.arcadeBestLevel,
                arcadeBestSeconds = if (counted) maxOf(facts.arcadeBestSeconds, seconds) else facts.arcadeBestSeconds,
                arcadeBestLevelNoResume = if (counted) maxOf(facts.arcadeBestLevelNoResume, levelBeforeResume) else facts.arcadeBestLevelNoResume,
            ),
            season = season,
            book = withLandings(landings),
        ).settled()
        return after to reward(after, today, career, gained).copy(newBestLevel = newBest, deathBar = deathBar)
    }

    data class MatchResult(val state: LadderState, val reward: LadderReward, val winStreak: Int)

    /** A finished multiplayer match. [winStreak] is the wins in a row before it; a loss in a versus match ends it. */
    fun withMatch(match: LadderMatch, winStreak: Int, today: LocalDate, landings: Map<BarKind, Int> = emptyMap()): MatchResult {
        val paid = seasonOn(today).withMatch(match, today)
        var streak = winStreak
        var career = 0
        var f = facts
        if (match.counts) {
            career = CareerPoints.MATCH_FINISHED + if (paid.winCounted) CareerPoints.MATCH_WON else 0
            f = f.copy(matches = f.matches + 1)
            if (paid.winCounted) {
                streak += 1
                f = f.copy(
                    wins = f.wins + 1, bestWinStreak = maxOf(f.bestWinStreak, streak),
                    groupsWon = f.groupsWon + match.group, modesWon = f.modesWon + match.mode,
                )
            } else if (match.versus && !match.won) {
                streak = 0
            }
            f = f.copy(points = f.points + career)
        }
        val after = copy(facts = f, season = paid.season, book = withLandings(landings)).settled()
        return MatchResult(after, reward(after, today, career, paid.points).copy(winCounted = paid.winCounted), streak)
    }

    /** Map progress after a level is passed: new stars pay career points. */
    fun withMap(stars: Int, levelsPassed: Int): LadderState {
        val newStars = maxOf(0, stars - starsPaid)
        if (newStars == 0 && levelsPassed <= facts.mapLevelsPassed && stars <= facts.mapStars) return this
        return copy(
            // From here on the stars are paid as they come, so there is nothing to start this player with.
            seeded = true,
            starsPaid = maxOf(starsPaid, stars),
            facts = facts.copy(
                points = facts.points + newStars * CareerPoints.MAP_STAR,
                mapStars = maxOf(facts.mapStars, stars),
                mapLevelsPassed = maxOf(facts.mapLevelsPassed, levelsPassed),
            ),
        )
    }

    /** All of the day's missions done: season points, and a Skill point, once a day. */
    fun withDailyMissions(today: LocalDate): LadderState {
        val before = seasonOn(today)
        val after = before.withDailyMissions(today)
        if (after == before) return this
        return copy(season = after, book = book.copy(bonusPoints = book.bonusPoints + SkillPoints.DAILY_MISSIONS)).settled()
    }

    fun withWeeklyMission(today: LocalDate): LadderState = copy(season = seasonOn(today).withWeeklyMission()).settled()

    /** A reward claimed; null when it isn't reached yet or was claimed before. */
    fun withRewardClaimed(reward: Int, today: LocalDate): LadderState? {
        val current = seasonOn(today)
        if (reward < 1 || reward > current.rewardsReached || reward in current.claimed) return null
        return copy(season = current.copy(rewardsClaimed = current.claimed + reward))
    }
}
