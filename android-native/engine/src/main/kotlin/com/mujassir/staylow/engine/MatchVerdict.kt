package com.mujassir.staylow.engine

import java.text.NumberFormat

/** The one thing a game is about, and so the only number its results show. */
enum class MatchMeasure(val title: String) {
    TIME("Time"),
    SCORE("Score"),
    RINGS("Rings"),
    BARS("Bars"),
    ;

    /** In a sentence: "The rings didn't decide it". */
    val noun: String get() = title.lowercase()
}

val MatchMode.measure: MatchMeasure
    get() = when (this) {
        MatchMode.RINGS_100 -> MatchMeasure.RINGS
        MatchMode.BARS_100 -> MatchMeasure.BARS
        MatchMode.SPRINT_60, MatchMode.SPRINT_120, MatchMode.SCORE_10K -> MatchMeasure.SCORE
        else -> MatchMeasure.TIME
    }

/**
 * Why a match went the way it did, and what to show for each player. Worked out from the same
 * results as the winner, with the same words on iPhone and Android.
 * [players]: this phone's player first.
 */
class MatchVerdict(private val mode: MatchMode, private val players: List<Player>) {
    enum class Reason {
        /** Everyone else left the game. */
        OTHERS_LEFT,

        /** Still in when everyone else was out. */
        LAST_STANDING,
        REACHED_TARGET,
        BEST_SCORE,

        /** Everyone was out before the target: the most rings, bars or points. */
        FURTHEST,

        /** Level on what the game is about, so the score decided it. */
        TIE_BREAK,
        NOBODY_SCORED,
        LEVEL,

        /** Tag Team for two: no one to beat. */
        TOGETHER,
    }

    data class Player(val name: String, val team: Int, val result: MatchRunResult)

    /**
     * [place] is null when places mean nothing: two players together, or nobody scored.
     * [status] is "Still in", "Out", "Out early" or "Left"; null when there's nothing to add.
     * [value] is the time, score, rings or bars.
     */
    data class Line(val place: Int?, val status: String?, val value: String)

    private val results = players.map { it.result }

    /**
     * Phones start a moment apart, so the last one in can report a shorter time than the player
     * they outlasted. They never show less.
     */
    private val times = results.map { result ->
        if (result.finished) results.filter { !it.forfeit }.maxOf { it.elapsed } else result.elapsed
    }
    private val clocks = clocks()
    private val places: List<Int>
    private val winner: Int?

    init {
        when (mode) {
            MatchMode.TAG_TEAM -> {
                val outcomes = players.map { player ->
                    val (us, them) = players.partition { it.team == player.team }
                    MatchRules.teamOutcome(us.map { it.result }, them.map { it.result })
                }
                places = outcomes.map { if (it == MatchOutcome.LOSE) 2 else 1 }
                winner = outcomes.indexOf(MatchOutcome.WIN).takeIf { it >= 0 }
            }
            else -> {
                places = results.indices.map { MatchRules.place(mode, results[it], others(it)) }
                winner = if (mode == MatchMode.TAG_DUO) null else {
                    results.indices.firstOrNull { MatchRules.outcome(mode, results[it], others(it)) == MatchOutcome.WIN }
                }
            }
        }
    }

    private val rivals = players.indices.filter { winner != null && it != winner && (mode != MatchMode.TAG_TEAM || players[it].team != players[winner].team) }

    /** The best of the others who stayed. */
    private val next = (rivals.filter { !results[it].forfeit }.minByOrNull { places[it] } ?: rivals.firstOrNull())?.let(results::get)

    val reason: Reason = reason()

    /** Short: "Last One Standing". */
    val title: String = title()

    /** One sentence that explains it; empty when the title says it all. */
    val detail: String = if (winner == null) noWinner() else if (mode == MatchMode.TAG_TEAM) teamDetail(winner) else detail(winner)

    /** In the players' order. */
    val lines: List<Line> = results.mapIndexed { i, result ->
        Line(
            places[i].takeIf { reason != Reason.TOGETHER && reason != Reason.NOBODY_SCORED },
            status(i),
            when {
                mode.measure != MatchMeasure.TIME -> mode.shown(result.score, result.progress)
                result.forfeit -> "–"
                else -> clocks[i]
            },
        )
    }

    /** Nobody finished below this phone's player: "You Lose" rather than "2nd Place". */
    val isLast: Boolean = lines.first().place?.let { mine -> lines.none { (it.place ?: 0) > mine } } ?: false

    private fun others(i: Int) = results.filterIndexed { other, _ -> other != i }

    private fun reason(): Reason {
        if (mode == MatchMode.TAG_DUO) return Reason.TOGETHER
        if (winner == null || next == null) return if (results.all { it.score == 0 || it.forfeit }) Reason.NOBODY_SCORED else Reason.LEVEL
        val best = results[winner]
        val target = mode.target
        return when {
            next.forfeit -> Reason.OTHERS_LEFT
            mode == MatchMode.TAG_TEAM -> if (longest(true) - longest(false) >= MatchRules.SAME_TIME) Reason.LAST_STANDING else Reason.TIE_BREAK
            target != null && best.finished -> if (best.progress >= target) Reason.REACHED_TARGET else Reason.LAST_STANDING
            target != null -> if (best.progress > next.progress) Reason.FURTHEST else Reason.TIE_BREAK
            best.finished -> Reason.LAST_STANDING
            mode.timeLimit != null -> Reason.BEST_SCORE
            best.elapsed - next.elapsed >= MatchRules.SAME_TIME -> Reason.LAST_STANDING
            else -> Reason.TIE_BREAK
        }
    }

    private fun title() = when (reason) {
        Reason.OTHERS_LEFT -> when {
            mode == MatchMode.TAG_TEAM -> if (results[0].forfeit) "Your Team Left" else "The Other Team Left"
            results[0].forfeit -> "You Left"
            players.size == 2 -> "${players[1].name} Left"
            else -> "Everyone Else Left"
        }
        Reason.LAST_STANDING -> if (mode == MatchMode.TAG_TEAM) "Lasted Longer" else "Last One Standing"
        Reason.REACHED_TARGET -> if (mode == MatchMode.SCORE_10K) "First to 10,000" else "First to 100 ${mode.measure.title}"
        Reason.BEST_SCORE -> "Best Score"
        Reason.FURTHEST -> if (mode.measure == MatchMeasure.SCORE) "Best Score" else "Most ${mode.measure.title}"
        Reason.TIE_BREAK -> "Decided by Score"
        Reason.NOBODY_SCORED -> "Nobody Scored"
        Reason.LEVEL -> "Too Close to Call"
        Reason.TOGETHER -> "You Lasted ${clock(times.max())}"
    }

    private fun noWinner() = when (reason) {
        Reason.NOBODY_SCORED -> "No one got a point, so no one wins."
        Reason.LEVEL -> "First place is a tie."
        else -> ""
    }

    private fun detail(winner: Int): String {
        val isMe = winner == 0
        val who = if (isMe) "You" else players[winner].name
        val best = results[winner]
        val counted = if (mode.measure == MatchMeasure.SCORE) "points" else mode.measure.noun
        return when (reason) {
            Reason.OTHERS_LEFT -> if (results[0].forfeit) "So $who wins." else "There was no one left to beat."
            Reason.LAST_STANDING ->
                if (mode.measure == MatchMeasure.TIME) "$who lasted the longest: ${clocks[winner]}."
                else "Everyone else was out, so ${if (isMe) "you win" else "$who wins"}. The ${mode.measure.noun} didn’t decide it."
            Reason.REACHED_TARGET -> "$who got there in ${clock(best.elapsed)}."
            Reason.BEST_SCORE -> "$who had the most points when time was up."
            Reason.FURTHEST -> "Nobody reached the target. $who had the most $counted."
            else -> {
                val level = if (mode.measure == MatchMeasure.TIME) "The last two went out together" else "The top two were level on $counted"
                "$level, so the score decided it: ${number(best.score)} to ${number(next?.score ?: 0)}."
            }
        }
    }

    private fun teamDetail(winner: Int): String {
        val team = players[winner].team
        val won = team == players[0].team
        if (reason == Reason.OTHERS_LEFT) return if (won) "There was no one left to beat." else "So the other team wins."
        if (reason == Reason.TIE_BREAK) {
            val (ours, theirs) = players.partition { it.team == team }.toList().map { side -> number(side.sumOf { it.result.score }) }
            return "Both teams went out together, so the team score decided it: $ours to $theirs."
        }
        val long = clock(longest(true))
        val short = clock(longest(false))
        return when {
            // Less than a second apart.
            long == short -> "${if (won) "Your" else "The other"} team stayed in a moment longer."
            won -> "Your team lasted $long, the other team $short."
            else -> "The other team lasted $long, your team $short."
        }
    }

    /** How long the winners' last player stayed in, or the others'. */
    private fun longest(winners: Boolean) = players
        .filter { (it.team == players[winner!!].team) == winners && !it.result.forfeit }
        .maxOfOrNull { it.result.elapsed } ?: 0.0

    private fun status(i: Int): String? {
        val result = results[i]
        val limit = mode.timeLimit
        fun early(end: Double) = if (result.elapsed < end - MatchRules.SAME_TIME) "Out early" else null
        return when {
            result.forfeit -> "Left"
            // Everyone goes out in the end: the times say it all.
            mode.isTeam -> null
            i == winner && reason == Reason.LAST_STANDING -> "Still in"
            i == winner && reason == Reason.OTHERS_LEFT -> null
            mode.measure == MatchMeasure.TIME -> "Out"
            limit != null -> early(limit)
            // The others stop when someone gets there, so an earlier end was a fall.
            reason == Reason.REACHED_TARGET -> if (i == winner) null else early(results[winner!!].elapsed)
            else -> "Out"
        }
    }

    /** "1:24", with tenths when two players would otherwise show the same time. */
    private fun clocks(): List<String> {
        val whole = times.map(::clock)
        val tenths = times.map { "${clock(it)}.${(it * 10).toInt() % 10}" }
        val staying = results.indices.filter { !results[it].forfeit }
        fun distinct(shown: List<String>) = staying.map { shown[it] }.toSet().size
        return if (distinct(whole) < staying.size && distinct(tenths) > distinct(whole)) tenths else whole
    }

    companion object {
        fun clock(seconds: Double): String = "%d:%02d".format(seconds.toInt() / 60, seconds.toInt() % 60)

        private fun number(value: Int) = NumberFormat.getIntegerInstance().format(value)
    }
}
