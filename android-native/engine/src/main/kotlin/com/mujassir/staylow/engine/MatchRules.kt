package com.mujassir.staylow.engine

import java.text.NumberFormat
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

enum class ModeGroup(val title: String, val summary: String) {
    SURVIVE("Survive", "Last one standing wins."),
    SPRINT("Sprint", "Best score, or first to the target."),
    TEAM("Team", "Rescue your partner with rings."),
}

/** The kind of match the captain picks. The serial names go over the wire: iPhones use the same ones. */
@Serializable
enum class MatchMode(val group: ModeGroup, val option: String, val title: String, val summary: String) {
    @SerialName("survive")
    SURVIVE(ModeGroup.SURVIVE, "Classic", "Survive · Classic", "Last one standing wins."),

    /** The bars speed up every 10 seconds. */
    @SerialName("suddenDeath")
    SUDDEN_DEATH(ModeGroup.SURVIVE, "Sudden Death", "Survive · Sudden Death", "Last one standing. The bars speed up every 10 seconds."),

    /** Out after 3 seconds in a row in the top third. */
    @SerialName("lowGround")
    LOW_GROUND(ModeGroup.SURVIVE, "Low Ground", "Survive · Low Ground", "Last one standing. 3 seconds in the top third and you’re out."),

    @SerialName("sprint60")
    SPRINT_60(ModeGroup.SPRINT, "60 sec", "Sprint · 60 sec", "Best score in 60 seconds."),

    @SerialName("sprint120")
    SPRINT_120(ModeGroup.SPRINT, "120 sec", "Sprint · 120 sec", "Best score in 120 seconds."),

    @SerialName("rings100")
    RINGS_100(ModeGroup.SPRINT, "100 Rings", "Sprint · 100 Rings", "First to collect 100 rings wins."),

    @SerialName("bars100")
    BARS_100(ModeGroup.SPRINT, "100 Bars", "Sprint · 100 Bars", "First to clear 100 bars wins."),

    @SerialName("score10k")
    SCORE_10K(ModeGroup.SPRINT, "10K Score", "Sprint · 10K Score", "First to 10,000 points wins."),

    @SerialName("tagDuo")
    TAG_DUO(
        ModeGroup.TEAM, "2 Players", "Tag Team · 2 Players",
        "You and a partner on one team. When one of you is down, the other rescues you by collecting rings. Last as long as you can together.",
    ),

    @SerialName("tagTeam")
    TAG_TEAM(
        ModeGroup.TEAM, "2 v 2", "Tag Team 2v2",
        "Two teams of two. When you’re down, your partner rescues you by collecting rings. The team that lasts longer wins.",
    ),
    ;

    /** As sent over the wire and in the nearby list. */
    val wire: String get() = serializer().descriptor.getElementName(ordinal)

    val isTeam: Boolean get() = group == ModeGroup.TEAM

    /** The name iPhones use for this mode, for records shared by both apps. */
    val wireName: String get() = serializer().descriptor.getElementName(ordinal)

    /** Players needed to start; null for any number from 2. */
    val requiredPlayers: Int? get() = when (this) {
        TAG_DUO -> 2
        TAG_TEAM -> 4
        else -> null
    }

    /** Timed Sprints' length in seconds. */
    val timeLimit: Double? get() = when (this) {
        SPRINT_60 -> 60.0
        SPRINT_120 -> 120.0
        else -> null
    }

    /** Race Sprints: what to reach. */
    val target: Int? get() = when (this) {
        RINGS_100, BARS_100 -> 100
        SCORE_10K -> 10_000
        else -> null
    }

    /** The number shown for a player: their score, or rings, bars or points in a race. */
    fun shown(score: Int, progress: Int): String {
        val target = target ?: return NumberFormat.getIntegerInstance().format(score)
        val reached = NumberFormat.getIntegerInstance().format(min(progress, target))
        return if (this == SCORE_10K) "$reached/10K" else "$reached/$target"
    }

    /** Sudden Death: how much faster the bars rise by now. 1 otherwise. */
    fun riseFactor(elapsed: Double): Double =
        if (this != SUDDEN_DEATH) 1.0 else 1 + 0.15 * (max(0.0, elapsed) / MatchRules.SUDDEN_DEATH_STEP).toInt()

    companion object {
        fun of(wire: String?): MatchMode? = entries.firstOrNull { it.wire == wire }
    }
}

/** Sent by a full Burst in a match: a short warning on the target's screen, then the effect. */
@Serializable
enum class MatchAttack(val title: String) {
    /** Their bars rise faster for a few seconds. */
    @SerialName("speedSpike")
    SPEED_SPIKE("Speed spike"),

    /** No rings on their next few bars. */
    @SerialName("coldBars")
    COLD_BARS("Cold bars"),

    /** Their saw rises for a few seconds. */
    @SerialName("sawCreep")
    SAW_CREEP("Saw creep"),
    ;

    companion object {
        const val WARNING = 1.5
        const val SECONDS = 3.0
        const val SPEED_FACTOR = 1.5
        const val COLD_BAR_COUNT = 3
    }
}

/** Tag Team: a pickup that also goes to the partner, at half its time. */
@Serializable
enum class MatchAssist(val title: String) {
    @SerialName("magnet")
    MAGNET("Magnet"),

    @SerialName("slowdown")
    SLOWDOWN("Slowdown"),
    ;

    companion object {
        const val SHARE = 0.5
    }
}

/** How one player's run ended. */
@Serializable
data class MatchRunResult(
    val score: Int,
    /** Seconds survived from GO. */
    val elapsed: Double,
    val atBottom: Boolean,
    /** Left, lost the connection or stayed away for too long. */
    val forfeit: Boolean = false,
    /** Races: rings or bars so far. */
    val progress: Int = 0,
    /** Races: reached the target. Survive: the last one left in. */
    val finished: Boolean = false,
)

enum class MatchOutcome { WIN, LOSE, DRAW }

/** A player in a game, captain first; the order picks each one's colour and team. */
@Serializable
data class MatchPlayer(
    val id: String,
    val name: String,
    /** Their public player ID, to add them as a friend. Older versions don't send it. */
    val profile: String? = null,
    /** Their picked avatar. Older versions don't send it. */
    val avatar: String? = null,
    /**
     * Their career title and season tier as numbers (Novice and Bronze are 0), for the match's bars.
     * Older versions don't send them, and a match with one of those has plain bars.
     */
    val career: Int? = null,
    val season: Int? = null,
) {
    val bars: MatchBars.Player? get() = if (career != null && season != null) MatchBars.Player(career, season) else null
}

/** Every phone works out the same result from the same runs, so nobody has to decide it. */
object MatchRules {
    /** Deaths closer than this count as at the same time; then the score decides. */
    const val SAME_TIME = 0.5
    private const val SAME_FINISH = 0.05
    const val WINNER_GEMS = 3

    /** Bars the winner must clear in their own run to earn the win gems. */
    const val WIN_GEM_MIN_BARS = 15

    /** Away from the game or silent for longer than this: that player loses. */
    const val FORFEIT_AFTER = 5.0
    const val RECONNECTING_AFTER = 2.0
    const val MAX_PLAYERS = 4
    const val SUDDEN_DEATH_STEP = 10.0
    const val LOW_GROUND_LIMIT = 3.0
    const val LOW_GROUND_ZONE = 1.0 / 3

    /** Tag Team: points count this much more while both partners are in. */
    const val BOTH_IN_BONUS = 1.2
    private const val TEAM_GEM_STEP = 5_000
    private const val TEAM_GEM_CAP = 5
    private val rescueCosts = listOf(10, 50, 100, 200)
    private val rescueGems = listOf(1, 2, 5)

    fun winnerGems(bars: Int): Int = if (bars >= WIN_GEM_MIN_BARS) WINNER_GEMS else 0
    fun teamGems(teamScore: Int): Int = min(TEAM_GEM_CAP, max(0, teamScore) / TEAM_GEM_STEP)

    /** Gems for a rescuer's [nth] revive, 1 for the first. */
    fun rescueGems(nth: Int): Int = rescueGems[nth.coerceIn(1, rescueGems.size) - 1]

    /** Rings the partner needs to bring back a player already rescued [rescues] times. */
    fun rescueCost(rescues: Int): Int = rescueCosts[min(rescues, rescueCosts.lastIndex)]

    /** 1st and 3rd against 2nd and 4th. Two players are one team. */
    fun team(index: Int, mode: MatchMode): Int = if (mode == MatchMode.TAG_DUO) 0 else index % 2

    fun outcome(mode: MatchMode, me: MatchRunResult, them: MatchRunResult): MatchOutcome {
        if (me.forfeit != them.forfeit) return if (me.forfeit) MatchOutcome.LOSE else MatchOutcome.WIN
        if (me.forfeit) return MatchOutcome.DRAW
        // Nobody scored a point: nobody wins.
        if (me.score == 0 && them.score == 0) return MatchOutcome.DRAW
        // Reached the target, or the last one still in.
        if (me.finished != them.finished) return if (me.finished) MatchOutcome.WIN else MatchOutcome.LOSE
        val gap = me.elapsed - them.elapsed
        return when {
            mode.timeLimit != null -> compare(me.score, them.score)
            mode.target != null -> when {
                me.finished && abs(gap) >= SAME_FINISH -> if (gap < 0) MatchOutcome.WIN else MatchOutcome.LOSE
                me.progress != them.progress -> compare(me.progress, them.progress)
                else -> compare(me.score, them.score)
            }
            abs(gap) >= SAME_TIME -> if (gap > 0) MatchOutcome.WIN else MatchOutcome.LOSE
            else -> compare(me.score, them.score)
        }
    }

    /** Against everyone. At most one player wins, never one draws alone, and every phone works out the same. */
    fun outcome(mode: MatchMode, me: MatchRunResult, others: List<MatchRunResult>): MatchOutcome {
        val all = listOf(me) + others
        // Close times and equal scores don't always line up: A can tie B while C beats only B.
        val unbeaten = all.indices.filter { i -> all.indices.none { it != i && outcome(mode, all[i], all[it]) == MatchOutcome.LOSE } }
        return when {
            // They beat each other in a circle: nobody is best.
            unbeaten.isEmpty() -> MatchOutcome.DRAW
            0 !in unbeaten -> MatchOutcome.LOSE
            unbeaten.size == 1 -> MatchOutcome.WIN
            else -> MatchOutcome.DRAW
        }
    }

    /** 1 for first: one more than the players who beat this one. */
    fun place(mode: MatchMode, result: MatchRunResult, others: List<MatchRunResult>): Int =
        1 + others.count { outcome(mode, result, it) == MatchOutcome.LOSE }

    /** The team whose last player stayed in longer wins, then the higher team score. */
    fun teamOutcome(us: List<MatchRunResult>, them: List<MatchRunResult>): MatchOutcome {
        if ((us + them).all { it.score == 0 }) return MatchOutcome.DRAW
        val weLeft = us.all { it.forfeit }
        val theyLeft = them.all { it.forfeit }
        if (weLeft != theyLeft) return if (weLeft) MatchOutcome.LOSE else MatchOutcome.WIN
        val gap = lasted(us) - lasted(them)
        if (abs(gap) >= SAME_TIME) return if (gap > 0) MatchOutcome.WIN else MatchOutcome.LOSE
        return compare(us.sumOf { it.score }, them.sumOf { it.score })
    }

    private fun lasted(team: List<MatchRunResult>) = team.filter { !it.forfeit }.maxOfOrNull { it.elapsed } ?: 0.0

    private fun compare(mine: Int, theirs: Int) =
        if (mine == theirs) MatchOutcome.DRAW else if (mine > theirs) MatchOutcome.WIN else MatchOutcome.LOSE
}
