package com.mujassir.staylow.progression

import com.mujassir.staylow.engine.PlayDelta
import java.time.LocalDate
import kotlin.math.max
import kotlin.math.min
import kotlinx.serialization.Serializable

enum class Period(val title: String) { DAILY("Daily"), WEEKLY("Weekly"), OVERALL("Overall") }

/** Sub-groups for Overall missions. */
enum class MissionGroup(val title: String, val spokenTitle: String) {
    LEVELS("Levels", "Levels"),
    TIME("Time", "Play Time"),
    ROUNDS("Rounds", "Play rounds"),
    COLLECT("Collect", "Collections"),
}

enum class Metric(val group: MissionGroup) {
    PLAY_SECONDS(MissionGroup.TIME),
    RINGS(MissionGroup.COLLECT),
    RINGS_IN_ONE_GAME(MissionGroup.COLLECT),
    GEMS(MissionGroup.COLLECT),
    MAGNETS(MissionGroup.COLLECT),
    ROUNDS(MissionGroup.ROUNDS),
    BEST_SCORE(MissionGroup.ROUNDS),
    BEST_LEVEL(MissionGroup.LEVELS),

    /** One level above the player's best at the start of the day. */
    NEXT_MAX_LEVEL(MissionGroup.LEVELS),

    /** Runs that go above the week's starting best. */
    BEAT_MAX_LEVEL(MissionGroup.LEVELS),
    DAYS_IN_A_ROW(MissionGroup.TIME),
    PLAY_DAYS(MissionGroup.TIME),
    DAYS_SINCE_INSTALL(MissionGroup.TIME),
}

data class Mission(
    val id: String,
    val period: Period,
    val title: String,
    val metric: Metric,
    /** [Missions.target] gives the target for "beat your max level". */
    val target: Int,
    val rings: Int = 0,
    val gems: Int = 0,
) {
    companion object {
        val all = listOf(
            Mission("d.play1m", Period.DAILY, "Play for 1 minute", Metric.PLAY_SECONDS, 60, rings = 500),
            Mission("d.rings1000", Period.DAILY, "Collect 1,000 rings in a day", Metric.RINGS, 1_000, gems = 1),
            Mission("d.game500", Period.DAILY, "Collect 500 rings in a single game", Metric.RINGS_IN_ONE_GAME, 500, gems = 1),
            Mission("d.nextMax", Period.DAILY, "Beat your max level", Metric.NEXT_MAX_LEVEL, 0, gems = 2),
            Mission("w.days4", Period.WEEKLY, "Play 4 days in a row", Metric.DAYS_IN_A_ROW, 4, gems = 5),
            Mission("w.play30m", Period.WEEKLY, "Play for 30 minutes", Metric.PLAY_SECONDS, 30 * 60, gems = 3),
            Mission("w.rings3000", Period.WEEKLY, "Collect 3,000 rings in play", Metric.RINGS, 3_000, gems = 3),
            Mission("w.rounds25", Period.WEEKLY, "Play 25 rounds", Metric.ROUNDS, 25, rings = 1_500),
            Mission("w.beatMax2", Period.WEEKLY, "Beat your max level 2 times", Metric.BEAT_MAX_LEVEL, 2, gems = 5),
            Mission("o.level5", Period.OVERALL, "Reach level 5", Metric.BEST_LEVEL, 5, gems = 1),
            Mission("o.level10", Period.OVERALL, "Reach level 10", Metric.BEST_LEVEL, 10, gems = 3),
            Mission("o.level15", Period.OVERALL, "Reach level 15", Metric.BEST_LEVEL, 15, gems = 8),
            Mission("o.level20", Period.OVERALL, "Reach level 20", Metric.BEST_LEVEL, 20, gems = 15),
            Mission("o.level25", Period.OVERALL, "Reach level 25", Metric.BEST_LEVEL, 25, gems = 20),
            Mission("o.level30", Period.OVERALL, "Reach level 30", Metric.BEST_LEVEL, 30, gems = 25),
            Mission("o.level35", Period.OVERALL, "Reach level 35", Metric.BEST_LEVEL, 35, gems = 30),
            Mission("o.level40", Period.OVERALL, "Reach level 40", Metric.BEST_LEVEL, 40, gems = 35),
            Mission("o.level45", Period.OVERALL, "Reach level 45", Metric.BEST_LEVEL, 45, gems = 40),
            Mission("o.level50", Period.OVERALL, "Reach level 50", Metric.BEST_LEVEL, 50, gems = 50),
            Mission("o.installed15", Period.OVERALL, "15 days since you installed", Metric.DAYS_SINCE_INSTALL, 15, gems = 5),
            Mission("o.installed30", Period.OVERALL, "30 days since you installed", Metric.DAYS_SINCE_INSTALL, 30, gems = 10),
            Mission("o.installed60", Period.OVERALL, "60 days since you installed", Metric.DAYS_SINCE_INSTALL, 60, gems = 20),
            Mission("o.installed180", Period.OVERALL, "180 days since you installed", Metric.DAYS_SINCE_INSTALL, 180, gems = 40),
            Mission("o.days30", Period.OVERALL, "Play on 30 days", Metric.PLAY_DAYS, 30, gems = 20),
            Mission("o.play10h", Period.OVERALL, "Play for 10 hours", Metric.PLAY_SECONDS, 10 * 3_600, gems = 20),
            Mission("o.play24h", Period.OVERALL, "Play for 24 hours", Metric.PLAY_SECONDS, 24 * 3_600, gems = 35),
            Mission("o.play100h", Period.OVERALL, "Play for 100 hours", Metric.PLAY_SECONDS, 100 * 3_600, gems = 80),
            Mission("o.rounds100", Period.OVERALL, "Play 100 rounds", Metric.ROUNDS, 100, gems = 5),
            Mission("o.rounds500", Period.OVERALL, "Play 500 rounds", Metric.ROUNDS, 500, gems = 15),
            Mission("o.rounds1000", Period.OVERALL, "Play 1,000 rounds", Metric.ROUNDS, 1_000, gems = 30),
            Mission("o.rounds5000", Period.OVERALL, "Play 5,000 rounds", Metric.ROUNDS, 5_000, gems = 50),
            Mission("o.score100k", Period.OVERALL, "Score 100,000 in a round", Metric.BEST_SCORE, 100_000, gems = 15),
            Mission("o.score1m", Period.OVERALL, "Score 1 million in a round", Metric.BEST_SCORE, 1_000_000, gems = 50),
            Mission("o.rings25k", Period.OVERALL, "Collect 25,000 rings in play", Metric.RINGS, 25_000, gems = 15),
            Mission("o.gems50", Period.OVERALL, "Find 50 gems in play", Metric.GEMS, 50, rings = 10_000),
            Mission("o.magnets50", Period.OVERALL, "Collect 50 magnets", Metric.MAGNETS, 50, gems = 15),
        )

        fun list(period: Period): List<Mission> = all.filter { it.period == period }
        fun list(group: MissionGroup): List<Mission> = list(Period.OVERALL).filter { it.metric.group == group }
    }
}

/** Counters for one period. */
@Serializable
data class MissionStats(
    val seconds: Double = 0.0,
    val rings: Int = 0,
    val gems: Int = 0,
    val magnets: Int = 0,
    val rounds: Int = 0,
    val bestScore: Int = 0,
    val bestLevel: Int = 0,
    val bestGameRings: Int = 0,
    /** Days played in this period (weekly only). */
    val days: Set<String> = emptySet(),
    val claimed: Set<String> = emptySet(),
    /** Best level when the day or week began. */
    val startLevel: Int = 0,
    val levelBeats: Int = 0,
    /** Whether the current run already counted toward [levelBeats]. */
    val runBeatCounted: Boolean = false,
) {
    fun plus(d: PlayDelta) = copy(
        seconds = seconds + d.seconds,
        rings = rings + d.rings,
        gems = gems + d.gems,
        magnets = magnets + d.magnets,
        rounds = rounds + d.rounds,
        bestScore = max(bestScore, d.score),
        bestLevel = max(bestLevel, d.level),
        bestGameRings = max(bestGameRings, d.gameRings),
    )

    /** Counters keep the larger value, so nothing is counted twice; claims are kept from both. */
    fun merged(o: MissionStats) = MissionStats(
        seconds = max(seconds, o.seconds),
        rings = max(rings, o.rings),
        gems = max(gems, o.gems),
        magnets = max(magnets, o.magnets),
        rounds = max(rounds, o.rounds),
        bestScore = max(bestScore, o.bestScore),
        bestLevel = max(bestLevel, o.bestLevel),
        bestGameRings = max(bestGameRings, o.bestGameRings),
        days = days + o.days,
        claimed = claimed + o.claimed,
        // Fixed when the period began: the lower bar is the one set earlier.
        startLevel = min(startLevel, o.startLevel),
        levelBeats = max(levelBeats, o.levelBeats),
        runBeatCounted = runBeatCounted || o.runBeatCounted,
    )
}

/** Mission progress. The day is always passed in. Weeks start on Monday. */
@Serializable
data class Missions(
    val installDay: String,
    val day: String,
    val week: String,
    val daily: MissionStats = MissionStats(),
    val weekly: MissionStats = MissionStats(),
    val overall: MissionStats = MissionStats(),
    val playDays: Int = 0,
    val lastPlayDay: String = "",
) {
    constructor(today: LocalDate) : this(today.toString(), today.toString(), Days.week(today))

    /**
     * Starts a new day or week when one has begun. A clock moved back changes nothing, so claimed rewards
     * can't be reopened that way.
     */
    fun rolled(today: LocalDate): Missions {
        val newDay = today.toString()
        val newWeek = Days.week(today)
        var result = this
        // The start level is fixed for the period, so a new best completes the mission instead of moving it.
        if (newDay > day) result = result.copy(day = newDay, daily = MissionStats(startLevel = overall.bestLevel))
        if (newWeek > week) result = result.copy(week = newWeek, weekly = MissionStats(startLevel = overall.bestLevel))
        return result
    }

    fun recorded(delta: PlayDelta, today: LocalDate): Missions {
        val start = rolled(today)
        var weekly = start.weekly.plus(delta)
        var playDays = start.playDays
        var lastPlayDay = start.lastPlayDay
        val key = today.toString()
        if (delta.seconds > 0 && key > lastPlayDay) {
            lastPlayDay = key
            playDays += 1
        }
        if (delta.seconds > 0) weekly = weekly.copy(days = weekly.days + key)
        // A run's first delta carries its round; later ones must not count the run again.
        if (delta.rounds > 0) weekly = weekly.copy(runBeatCounted = false)
        if (delta.level > weekly.startLevel && !weekly.runBeatCounted) {
            weekly = weekly.copy(levelBeats = weekly.levelBeats + 1, runBeatCounted = true)
        }
        return start.copy(
            daily = start.daily.plus(delta),
            weekly = weekly,
            overall = start.overall.plus(delta),
            playDays = playDays,
            lastPlayDay = lastPlayDay,
        )
    }

    fun stats(period: Period): MissionStats = when (period) {
        Period.DAILY -> daily
        Period.WEEKLY -> weekly
        Period.OVERALL -> overall
    }

    /** The player's highest Arcade level ever. */
    val maxLevel: Int get() = max(1, overall.bestLevel)

    fun target(m: Mission): Int = if (m.metric == Metric.NEXT_MAX_LEVEL) max(1, daily.startLevel) + 1 else m.target

    /** Progress, capped at the target. */
    fun value(m: Mission, today: LocalDate): Int {
        val s = stats(m.period)
        val raw = when (m.metric) {
            Metric.PLAY_SECONDS -> s.seconds.toInt()
            Metric.RINGS -> s.rings
            Metric.RINGS_IN_ONE_GAME -> s.bestGameRings
            Metric.GEMS -> s.gems
            Metric.MAGNETS -> s.magnets
            Metric.ROUNDS -> s.rounds
            Metric.BEST_SCORE -> s.bestScore
            Metric.BEST_LEVEL, Metric.NEXT_MAX_LEVEL -> s.bestLevel
            Metric.BEAT_MAX_LEVEL -> s.levelBeats
            Metric.DAYS_IN_A_ROW -> longestRun(s.days)
            Metric.PLAY_DAYS -> playDays
            Metric.DAYS_SINCE_INSTALL -> Days.between(installDay, today.toString()) ?: 0
        }
        return raw.coerceIn(0, target(m))
    }

    fun isClaimed(m: Mission): Boolean = m.id in stats(m.period).claimed
    fun isComplete(m: Mission, today: LocalDate): Boolean = value(m, today) >= target(m)
    fun canClaim(m: Mission, today: LocalDate): Boolean = !isClaimed(m) && isComplete(m, today)

    /** With the mission claimed, or null if it can't be. */
    fun claimed(m: Mission, today: LocalDate): Missions? {
        val now = rolled(today)
        if (!now.canClaim(m, today)) return null
        return when (m.period) {
            Period.DAILY -> now.copy(daily = now.daily.copy(claimed = now.daily.claimed + m.id))
            Period.WEEKLY -> now.copy(weekly = now.weekly.copy(claimed = now.weekly.claimed + m.id))
            Period.OVERALL -> now.copy(overall = now.overall.copy(claimed = now.overall.claimed + m.id))
        }
    }

    /** The newer day or week wins; the same period is combined. */
    fun merged(o: Missions) = Missions(
        installDay = minOf(installDay, o.installDay),
        day = maxOf(day, o.day),
        week = maxOf(week, o.week),
        daily = if (day == o.day) daily.merged(o.daily) else if (day > o.day) daily else o.daily,
        weekly = if (week == o.week) weekly.merged(o.weekly) else if (week > o.week) weekly else o.weekly,
        overall = overall.merged(o.overall),
        playDays = max(playDays, o.playDays),
        lastPlayDay = maxOf(lastPlayDay, o.lastPlayDay),
    )

    companion object {
        fun longestRun(days: Set<String>): Int {
            var best = 0
            var run = 0
            var previous: String? = null
            for (day in days.sorted()) {
                run = if (previous != null && Days.between(previous, day) == 1) run + 1 else 1
                best = max(best, run)
                previous = day
            }
            return best
        }
    }
}
