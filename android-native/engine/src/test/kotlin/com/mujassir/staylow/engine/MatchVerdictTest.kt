package com.mujassir.staylow.engine

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** The same cases as the iPhone's MatchRulesTests: both apps must give the same reason in the same words. */
class MatchVerdictTest {
    private fun run(score: Int, elapsed: Double, progress: Int = 0, finished: Boolean = false, left: Boolean = false) =
        MatchRunResult(score, elapsed, atBottom = false, forfeit = left, progress = progress, finished = finished)

    private fun verdict(mode: MatchMode, vararg results: MatchRunResult) = MatchVerdict(
        mode,
        results.mapIndexed { i, result -> MatchVerdict.Player(listOf("You", "Ana", "Bo", "Cy")[i], MatchRules.team(i, mode), result) },
    )

    /** Title, detail, then "place status value" for each player. */
    private fun check(verdict: MatchVerdict, title: String, detail: String, vararg lines: String) {
        assertEquals(title, verdict.title)
        assertEquals(detail, verdict.detail)
        assertEquals(lines.toList(), verdict.lines.map { "${it.place ?: "-"} ${it.status ?: "-"} ${it.value}" })
    }

    @Test
    fun surviveShowsTimesOnly() {
        check(verdict(MatchMode.SURVIVE, run(100, 84.2, finished = true), run(9_000, 62.0)),
              "Last One Standing", "You lasted the longest: 1:24.", "1 Still in 1:24", "2 Out 1:02")
        check(verdict(MatchMode.SUDDEN_DEATH, run(9_000, 62.0), run(100, 84.2, finished = true), run(50, 20.0)),
              "Last One Standing", "Ana lasted the longest: 1:24.", "2 Out 1:02", "1 Still in 1:24", "3 Out 0:20")
    }

    @Test
    fun surviveTimesNeverContradictTheResult() {
        // The winner's phone started a moment later: it shows no less than the one it outlasted.
        check(verdict(MatchMode.SURVIVE, run(100, 61.9, finished = true), run(9_000, 62.1)),
              "Last One Standing", "You lasted the longest: 1:02.", "1 Still in 1:02", "2 Out 1:02")
        // The same second: tenths tell them apart.
        check(verdict(MatchMode.SURVIVE, run(100, 62.9), run(9_000, 62.1)),
              "Last One Standing", "You lasted the longest: 1:02.9.", "1 Still in 1:02.9", "2 Out 1:02.1")
    }

    @Test
    fun outTogetherIsDecidedByScore() {
        check(verdict(MatchMode.SURVIVE, run(1_240, 30.0), run(980, 30.2)),
              "Decided by Score", "The last two went out together, so the score decided it: 1,240 to 980.", "1 Out 0:30.0", "2 Out 0:30.2")
    }

    @Test
    fun racesShowOnlyRingsOrBars() {
        check(verdict(MatchMode.RINGS_100, run(5_000, 70.0, progress = 100, finished = true), run(9_000, 70.1, progress = 87), run(400, 12.0, progress = 9)),
              "First to 100 Rings", "You got there in 1:10.", "1 - 100/100", "2 - 87/100", "3 Out early 9/100")
        check(verdict(MatchMode.BARS_100, run(9_000, 70.0, progress = 87), run(5_000, 70.0, progress = 100, finished = true)),
              "First to 100 Bars", "Ana got there in 1:10.", "2 - 87/100", "1 - 100/100")
    }

    @Test
    fun lastOneInWinsARaceWithFewerRings() {
        check(verdict(MatchMode.RINGS_100, run(500, 40.0, progress = 31, finished = true), run(9_000, 39.0, progress = 62)),
              "Last One Standing", "Everyone else was out, so you win. The rings didn’t decide it.", "1 Still in 31/100", "2 Out 62/100")
        check(verdict(MatchMode.BARS_100, run(9_000, 39.0, progress = 62), run(500, 40.0, progress = 31, finished = true)),
              "Last One Standing", "Everyone else was out, so Ana wins. The bars didn’t decide it.", "2 Out 62/100", "1 Still in 31/100")
    }

    @Test
    fun timedSprints() {
        check(verdict(MatchMode.SPRINT_60, run(3_000, 60.0), run(2_000, 41.0)),
              "Best Score", "You had the most points when time was up.", "1 - 3,000", "2 Out early 2,000")
        check(verdict(MatchMode.SPRINT_60, run(2_000, 41.0), run(900, 42.0, finished = true)),
              "Last One Standing", "Everyone else was out, so Ana wins. The score didn’t decide it.", "2 Out early 2,000", "1 Still in 900")
    }

    @Test
    fun teams() {
        check(verdict(MatchMode.TAG_TEAM, run(100, 130.0), run(9_000, 100.0), run(100, 90.0), run(9_000, 115.0)),
              "Lasted Longer", "Your team lasted 2:10, the other team 1:55.", "1 - 2:10", "2 - 1:40", "1 - 1:30", "2 - 1:55")
        check(verdict(MatchMode.TAG_TEAM, run(300, 100.0), run(100, 100.2), run(300, 90.0), run(100, 80.0)),
              "Decided by Score", "Both teams went out together, so the team score decided it: 600 to 200.",
              "1 - 1:40.0", "2 - 1:40.2", "1 - 1:30.0", "2 - 1:20.0")
        check(verdict(MatchMode.TAG_DUO, run(300, 134.0), run(100, 120.0)), "You Lasted 2:14", "", "- - 2:14", "- - 2:00")
    }

    @Test
    fun leavingAndTies() {
        check(verdict(MatchMode.SURVIVE, run(300, 30.0, finished = true), run(100, 0.0, left = true)),
              "Ana Left", "There was no one left to beat.", "1 - 0:30", "2 Left –")
        check(verdict(MatchMode.SURVIVE, run(0, 3.0), run(0, 3.0)), "Nobody Scored", "No one got a point, so no one wins.", "- Out 0:03", "- Out 0:03")
        check(verdict(MatchMode.SPRINT_60, run(500, 60.0), run(500, 60.0)), "Too Close to Call", "First place is a tie.", "1 - 500", "1 - 500")
    }

    @Test
    fun onlyTheLastPlayerLoses() {
        val first = run(9, 80.0, finished = true)
        val second = run(9, 60.0)
        val third = run(9, 40.0)
        val fourth = run(9, 20.0)
        assertFalse(verdict(MatchMode.SURVIVE, second, first, third, fourth).isLast)
        assertFalse(verdict(MatchMode.SURVIVE, third, first, second, fourth).isLast)
        assertTrue(verdict(MatchMode.SURVIVE, fourth, first, second, third).isLast)
        assertTrue(verdict(MatchMode.SURVIVE, second, first).isLast)
    }

    @Test
    fun theReasonAlwaysMatchesTheWinner() {
        val results = listOf(
            run(0, 5.0), run(400, 30.0, progress = 40), run(900, 30.3, progress = 40), run(200, 31.0, progress = 20, finished = true),
            run(700, 60.0, progress = 100, finished = true), run(700, 0.0, progress = 10, left = true),
        )
        for (mode in MatchMode.entries.filter { !it.isTeam }) for (a in results) for (b in results) for (c in results) {
            val story = verdict(mode, a, b, c)
            val someoneWon = MatchOutcome.WIN in listOf(
                MatchRules.outcome(mode, a, listOf(b, c)), MatchRules.outcome(mode, b, listOf(a, c)), MatchRules.outcome(mode, c, listOf(a, b)),
            )
            assertEquals("$mode $a $b $c", someoneWon, story.reason != MatchVerdict.Reason.LEVEL && story.reason != MatchVerdict.Reason.NOBODY_SCORED)
            assertTrue(story.title.isNotEmpty())
        }
    }
}
