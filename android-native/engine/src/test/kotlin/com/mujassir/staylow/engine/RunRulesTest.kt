package com.mujassir.staylow.engine

import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class RunRulesTest {
    @Test
    fun sprintKeepsTheScoreAtSixtySeconds() {
        val stats = RunStats()
        stats.noteTime(59.9, 4_000)
        assertNull(stats.sprintScore)
        stats.noteTime(60.0, 4_200)
        stats.noteTime(75.0, 9_000)
        assertEquals(4_200, stats.sprint(12_000))
        assertEquals(3_100, RunStats().sprint(3_100))
    }

    @Test
    fun dropsKeepTheLongestAndTheLargest() {
        val stats = RunStats()
        stats.noteBankedDrop(500, 2)
        stats.noteBankedDrop(2_800, 4)
        stats.noteBankedDrop(1_200, 5)
        assertEquals(2_800, stats.biggestDrop)
        assertEquals(5, stats.longestChain)
    }

    @Test
    fun oneLifeIgnoresWhatComesAfterAResume() {
        val stats = RunStats()
        stats.noteDeath(5_000)
        stats.noteDeath(11_000)
        assertEquals(5_000, stats.oneLife(11_000))
        assertEquals(7_500, RunStats().oneLife(7_500))
    }

    @Test
    fun boardScoresLeaveOutZeros() {
        val stats = RunStats().apply { noteDeath(800) }
        val scores = RunResult(12, 800, 0, stats).boardScores
        assertEquals(
            mapOf(Board.SURVIVAL to 12, Board.HIGH_SCORE to 800, Board.SPRINT_60 to 800, Board.ONE_LIFE to 800),
            scores,
        )
    }

    @Test
    fun savedRunRoundTrips() {
        val run = RunResult(95, 9_000, 31, RunStats().apply { noteBankedDrop(1_400, 4) })
        assertEquals(run, Json.decodeFromString<RunResult>(Json.encodeToString(run)))
    }

    @Test
    fun shortRunsDoNotCountAsGames() {
        assertFalse(RunResult(seconds = 4).countsAsGame)
        assertTrue(RunResult(seconds = 5).countsAsGame)
    }

    @Test
    fun firstThreeRunsAreGentle() {
        assertTrue(NewPlayerHelp.isGentle(0))
        assertTrue(NewPlayerHelp.isGentle(2))
        assertFalse(NewPlayerHelp.isGentle(3))
        assertEquals(NewPlayerHelp.Tip.DROP, NewPlayerHelp.tip(diedAtBottom = false))
        assertEquals(NewPlayerHelp.Tip.LAND, NewPlayerHelp.tip(diedAtBottom = true))
    }

    @Test
    fun helpAfterThreeQuickDeathsOnceADay() {
        var tracker = QuickDeathTracker()
        fun die(at: Double, day: String = "2026-12-09"): Boolean {
            val (next, help) = tracker.afterDeath(at, day)
            tracker = next
            return help
        }
        assertFalse(die(5.0))
        assertFalse(die(12.0))
        assertTrue(die(19.0))
        assertEquals(0, tracker.streak)
        repeat(3) { assertFalse(die(3.0)) }
        assertTrue(die(3.0, "2026-12-10"))
        assertFalse(die(5.0, "2026-12-11"))
        assertFalse(die(45.0, "2026-12-11"))
        assertFalse(die(5.0, "2026-12-11"))
    }

    @Test
    fun oldPracticeOptionsStillLoad() {
        val options = Json.decodeFromString<PracticeOptions>("""{"startLevel":10,"manyRings":true,"magnetOften":true}""")
        assertEquals(PracticeOptions(startLevel = 10, manyRings = true, magnetOften = true), options)
    }
}
