package com.mujassir.staylow.engine

import com.mujassir.staylow.engine.MatchOutcome.DRAW
import com.mujassir.staylow.engine.MatchOutcome.LOSE
import com.mujassir.staylow.engine.MatchOutcome.WIN
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

private const val DT = 1.0 / 60

/** The same cases as the iPhone's MatchRulesTests: both apps must give the same winner. */
class MatchRulesTest {
    private fun result(score: Int, elapsed: Double, forfeit: Boolean = false, progress: Int = 0, finished: Boolean = false) =
        MatchRunResult(score, elapsed, false, forfeit, progress, finished)

    private val versus = MatchMode.entries.filter { !it.isTeam }

    @Test
    fun surviveLastAliveWinsWhateverTheScore() {
        assertEquals(WIN, MatchRules.outcome(MatchMode.SURVIVE, result(100, 40.0), result(9_000, 30.0)))
        assertEquals(LOSE, MatchRules.outcome(MatchMode.SURVIVE, result(9_000, 30.0), result(100, 40.0)))
        assertEquals(WIN, MatchRules.outcome(MatchMode.LOW_GROUND, result(100, 40.0), result(9_000, 30.0)))
    }

    @Test
    fun lastOneInWinsEveryVersusGame() {
        val last = result(100, 30.1, finished = true)
        for (mode in versus) {
            assertEquals(WIN, MatchRules.outcome(mode, last, listOf(result(9_000, 30.0), result(5_000, 12.0))))
            assertEquals(LOSE, MatchRules.outcome(mode, result(9_000, 30.0), last))
        }
    }

    @Test
    fun nearlySameTimeGoesToScore() {
        assertEquals(WIN, MatchRules.outcome(MatchMode.SURVIVE, result(500, 30.2), result(400, 30.0)))
        assertEquals(LOSE, MatchRules.outcome(MatchMode.SURVIVE, result(400, 30.2), result(500, 30.0)))
        assertEquals(DRAW, MatchRules.outcome(MatchMode.SURVIVE, result(500, 30.2), result(500, 30.0)))
    }

    @Test
    fun bothPhonesAgree() {
        val a = result(1_200, 51.3)
        val b = result(1_900, 47.0)
        for (mode in MatchMode.entries) {
            val mirrored = mapOf(WIN to LOSE, LOSE to WIN, DRAW to DRAW)
            assertEquals(mirrored[MatchRules.outcome(mode, a, b)], MatchRules.outcome(mode, b, a))
        }
    }

    @Test
    fun sprintIsBestScore() {
        assertEquals(WIN, MatchRules.outcome(MatchMode.SPRINT_60, result(3_000, 60.0), result(2_000, 60.0)))
        assertEquals(WIN, MatchRules.outcome(MatchMode.SPRINT_60, result(3_000, 20.0), result(2_000, 60.0)))
        assertEquals(DRAW, MatchRules.outcome(MatchMode.SPRINT_60, result(2_000, 60.0), result(2_000, 60.0)))
    }

    @Test
    fun raceFirstToTargetWins() {
        for (mode in listOf(MatchMode.RINGS_100, MatchMode.BARS_100)) {
            fun check(expected: MatchOutcome, me: MatchRunResult, them: MatchRunResult) = assertEquals(expected, MatchRules.outcome(mode, me, them))
            check(WIN, result(10, 50.0, progress = 100, finished = true), result(9_000, 50.0, progress = 99))
            check(LOSE, result(10, 50.0, progress = 100, finished = true), result(9_000, 48.0, progress = 100, finished = true))
            check(WIN, result(10, 20.0, progress = 40), result(9_000, 60.0, progress = 39))
            check(LOSE, result(10, 20.0, progress = 40), result(20, 60.0, progress = 40))
        }
    }

    @Test
    fun options() {
        assertEquals("4,500/10K", MatchMode.SCORE_10K.shown(4_500, 4_500))
        assertEquals("37/100", MatchMode.BARS_100.shown(5_000, 37))
        assertEquals("score10k", MatchMode.SCORE_10K.wire)
        assertEquals(MatchMode.TAG_DUO, MatchMode.of("tagDuo"))
        assertNull(MatchMode.of("nope"))
        assertEquals(1.0, MatchMode.SUDDEN_DEATH.riseFactor(9.9), 0.0)
        assertEquals(1.15, MatchMode.SUDDEN_DEATH.riseFactor(10.0), 1e-9)
        assertEquals(1.45, MatchMode.SUDDEN_DEATH.riseFactor(35.0), 1e-9)
        assertEquals(1.0, MatchMode.SURVIVE.riseFactor(35.0), 0.0)
    }

    @Test
    fun rescueCosts() {
        assertEquals(listOf(10, 50, 100, 200, 200, 200), listOf(0, 1, 2, 3, 4, 9).map(MatchRules::rescueCost))
    }

    @Test
    fun nobodyWinsOnZeroPoints() {
        assertEquals(DRAW, MatchRules.outcome(MatchMode.SURVIVE, result(0, 30.0), listOf(result(0, 9.0))))
        assertEquals(1, MatchRules.place(MatchMode.SURVIVE, result(0, 9.0), listOf(result(0, 30.0))))
        assertEquals(DRAW, MatchRules.teamOutcome(listOf(result(0, 30.0), result(0, 9.0)), listOf(result(0, 20.0), result(0, 5.0))))
        assertEquals(WIN, MatchRules.outcome(MatchMode.SURVIVE, result(1, 30.0), result(0, 9.0)))
    }

    @Test
    fun teams() {
        assertEquals(listOf(0, 1, 0, 1), (0..3).map { MatchRules.team(it, MatchMode.TAG_TEAM) })
        assertEquals(listOf(0, 0), (0..1).map { MatchRules.team(it, MatchMode.TAG_DUO) })
        assertEquals(WIN, MatchRules.teamOutcome(listOf(result(10, 20.0), result(10, 61.0)), listOf(result(9_000, 60.0), result(9_000, 59.0))))
        assertEquals(WIN, MatchRules.teamOutcome(listOf(result(100, 30.0), result(50, 60.0)), listOf(result(120, 60.2), result(10, 10.0))))
        assertEquals(
            LOSE,
            MatchRules.teamOutcome(listOf(result(0, 0.0, forfeit = true), result(0, 0.0, forfeit = true)), listOf(result(1, 1.0), result(1, 1.0))),
        )
    }

    @Test
    fun nobodyDrawsAlone() {
        fun outcomes(all: List<MatchRunResult>) = all.map { me -> MatchRules.outcome(MatchMode.SURVIVE, me, all.filter { it !== me }) }
        // The first ties the second, and beats the third, who beats the second.
        assertEquals(listOf(WIN, LOSE, LOSE), outcomes(listOf(result(500, 31.0), result(500, 30.6), result(600, 30.4))))
        assertEquals(listOf(LOSE, DRAW, DRAW), outcomes(listOf(result(500, 30.0), result(500, 30.4), result(500, 30.8))))
        // Each beats the next, in a circle.
        assertEquals(listOf(DRAW, DRAW, DRAW), outcomes(listOf(result(500, 31.0), result(700, 30.4), result(600, 30.7))))
    }

    @Test
    fun forfeitLosesAndAGroupAgrees() {
        assertEquals(LOSE, MatchRules.outcome(MatchMode.SURVIVE, result(0, 5.0, forfeit = true), result(10, 2.0)))
        val results = listOf(result(1_200, 51.3), result(1_900, 47.0), result(800, 51.1), result(50, 10.0, forfeit = true))
        for (mode in MatchMode.entries) {
            val outcomes = results.map { me -> MatchRules.outcome(mode, me, results.filter { it !== me }) }
            assertTrue(outcomes.count { it == WIN } <= 1)
            assertEquals(LOSE, outcomes[3])
        }
        assertEquals(WIN, MatchRules.outcome(MatchMode.SURVIVE, results[0], results.drop(1)))
        assertEquals(3, MatchRules.place(MatchMode.SURVIVE, results[1], results.filter { it !== results[1] }))
        assertEquals(WIN, MatchRules.outcome(MatchMode.SPRINT_60, results[1], results.filter { it !== results[1] }))
    }
}

class MatchRunTest {
    private class Host : RunHost {
        val ended = mutableListOf<MatchRunResult>()
        val popups = mutableListOf<String>()
        val assists = mutableListOf<MatchAssist>()
        var down = false
        var deaths = 0
        var bursts = 0
        var steps = 0
        var autoBursts = 0
        override fun useAutoBurst() = "saved".also { autoBursts++ }
        override fun onDeath() { deaths++ }
        override fun effect(effect: Effect) { if (effect is Effect.Popup) popups += effect.text }
        override fun onMatchStep() { steps++ }
        override fun onMatchDown(result: MatchRunResult) = down
        override fun onMatchRunEnded(result: MatchRunResult) { ended += result }
        override fun onMatchBurst() { bursts++ }
        override fun onMatchAssist(assist: MatchAssist, seconds: Double) { assists += assist }
    }

    private val phone = FieldSize(393.0, 852.0)
    private val tablet = FieldSize(480.0, 1000.0)
    private val host = Host()
    private val engine = GameEngine(host)

    private fun begin(mode: MatchMode, seed: ULong = 5uL) = engine.start(RunMode.Match(seed, mode, 3.0), phone)

    private fun GameEngine.run(seconds: Double, bot: Boolean = false, until: () -> Boolean = { false }) {
        val steering = if (bot) Bot(this) else null
        repeat((seconds / DT).toInt()) {
            if (until()) return
            steering?.steer()
            step(DT)
        }
    }

    @Test
    fun countsDownThenRunsWithoutPausingOrHelp() {
        begin(MatchMode.SURVIVE)
        assertEquals(RunState.COUNTDOWN, engine.state)
        engine.run(2.9)
        assertEquals(RunState.COUNTDOWN, engine.state)
        engine.run(0.2)
        assertEquals(RunState.PLAY, engine.state)
        assertFalse(engine.pause())
        // Standing still rides the start bar up into the top edge.
        engine.run(60.0) { host.ended.isNotEmpty() }
        assertEquals(1, host.ended.size)
        assertEquals(0, host.deaths)
        assertEquals(0, host.autoBursts)
        assertFalse(engine.resumeAfterDeath())
    }

    /** The same check in Arcade, so it would notice gems. */
    @Test
    fun noGemsOnTheBarsInAMatch() {
        fun gems(start: (Int) -> RunMode) = (1..60).sumOf { seed ->
            GameEngine(Host()).also { it.start(start(seed), phone) }.bars.count { it.hasGem }
        }
        assertEquals(0, gems { RunMode.Match(it.toULong(), MatchMode.SURVIVE, 3.0) })
        assertTrue(gems { RunMode.Arcade() } > 0)
    }

    /** Two phones of different sizes get the same bars, at the same place in the course and time. */
    @Test
    fun everyoneRacesTheSameCourse() {
        val other = GameEngine(Host())
        begin(MatchMode.SURVIVE, 77uL)
        other.start(RunMode.Match(77uL, MatchMode.SURVIVE, 3.0), tablet)
        repeat(900) {
            engine.step(DT)
            other.step(DT)
        }
        val mine = engine.bars.associateBy { it.courseIndex }
        val shared = other.bars.filter { it.courseIndex in mine }
        assertTrue(shared.size > 5)
        for (bar in shared) {
            val same = mine.getValue(bar.courseIndex)
            assertEquals(same.rings.size, bar.rings.size)
        }
    }

    @Test
    fun anotherBallSitsOnThisPhonesCopyOfItsBar() {
        val other = GameEngine(Host())
        begin(MatchMode.SURVIVE, 77uL)
        other.start(RunMode.Match(77uL, MatchMode.SURVIVE, 3.0), tablet)
        engine.prepareGhosts(listOf("b" to 1))
        val ghost = engine.ghosts.single()
        repeat(300) { i ->
            engine.step(DT)
            other.step(DT)
            // Sent only in play, as the app does.
            if (i % 4 == 0 && other.state == RunState.PLAY) engine.receiveGhost("b", other.elapsed, other.matchBall(), 10 + i * DT)
            engine.updateGhosts(10 + i * DT)
        }
        assertTrue(ghost.isShown)
        val bar = engine.bars.single { it.courseIndex == other.matchBall().bar }
        assertEquals(bar.y - Tuning.BALL_RADIUS, engine.ghostY(ghost), 1e-6)
        // Nothing heard: it rides its bar a little longer, then goes.
        engine.updateGhosts(10 + 300 * DT + 1)
        assertTrue(ghost.isShown)
        engine.updateGhosts(10 + 300 * DT + 2)
        assertFalse(ghost.isShown)
        // On a bar only the other phone has, or on none: not drawn.
        engine.hideGhost("b")
        for (i in 0..9) engine.receiveGhost("b", 20 + i / 15.0, MatchBall(0.5, -200.0, null, 0.5, 0.5), 20 + i / 15.0)
        engine.updateGhosts(20.5)
        assertFalse(ghost.isShown)
    }

    @Test
    fun timedSprintEndsOnTime() {
        begin(MatchMode.SPRINT_60)
        engine.run(200.0, bot = true) { host.ended.isNotEmpty() }
        val result = host.ended.single()
        assertTrue(result.elapsed <= 60.0)
        // A run that lasted ends exactly on the minute.
        if (!engine.diedAtBottom && result.elapsed > 59.9) assertEquals(60.0, result.elapsed, 0.0)
    }

    @Test
    fun raceEndsAtTheTargetAndForTheOthers() {
        begin(MatchMode.BARS_100)
        engine.run(3.1)
        engine.endRace()
        assertFalse(host.ended.single().finished)
        assertEquals(RunState.DEAD, engine.state)
        engine.endRace()
        assertEquals(1, host.ended.size)
    }

    @Test
    fun lastStandingWinsWhilePlaying() {
        begin(MatchMode.SURVIVE)
        engine.run(4.0)
        engine.endLastStanding()
        assertTrue(host.ended.single().finished)
        assertTrue("Last one standing!" in host.popups)
    }

    @Test
    fun attacksWarnThenBiteThenEnd() {
        begin(MatchMode.SURVIVE)
        engine.run(3.1)
        val before = engine.currentRiseSpeed()
        engine.receiveAttack(MatchAttack.SPEED_SPIKE)
        engine.run(1.0)
        assertEquals(MatchAttack.SPEED_SPIKE, engine.incomingAttack)
        assertTrue(engine.currentRiseSpeed() < before * 1.2)
        engine.run(0.6)
        assertNull(engine.incomingAttack)
        assertTrue(engine.currentRiseSpeed() > before * 1.45)
        engine.run(3.1)
        assertTrue(engine.currentRiseSpeed() < before * 1.2)
        begin(MatchMode.SURVIVE)
        engine.run(3.1)
        engine.receiveAttack(MatchAttack.SAW_CREEP)
        engine.run(2.2)
        assertTrue(engine.sawRaise > 60)
    }

    @Test
    fun lowGroundEndsAfterThreeSecondsUpHigh() {
        begin(MatchMode.LOW_GROUND)
        engine.run(60.0) { host.ended.isNotEmpty() }
        // Riding the start bar up: out before the top edge.
        assertFalse(host.ended.single().atBottom)
        assertTrue(engine.ballY > 40)
    }

    @Test
    fun suddenDeathGetsFaster() {
        begin(MatchMode.SUDDEN_DEATH)
        engine.run(40.0, bot = true) { host.ended.isNotEmpty() || engine.elapsed > 10.5 }
        if (host.ended.isEmpty()) assertTrue("Faster!" in host.popups)
    }

    @Test
    fun aDownedPartnerComesBackAtTheSharedPace() {
        host.down = true
        begin(MatchMode.TAG_DUO)
        engine.run(60.0) { engine.state == RunState.DEAD }
        val diedAt = engine.elapsed
        assertTrue(host.ended.isEmpty())
        assertTrue(engine.isSpectating)
        engine.run(5.0)
        engine.reviveInMatch()
        assertEquals(RunState.COUNTDOWN, engine.state)
        assertEquals(diedAt + 5, engine.elapsed, 0.05)
        engine.run(3.2)
        assertEquals(RunState.PLAY, engine.state)
        engine.forfeitMatch()
        assertTrue(host.ended.single().forfeit)
    }

    @Test
    fun bothInBonusRoundsLikeTheIPhone() {
        begin(MatchMode.TAG_DUO)
        engine.teamBonus = true
        engine.run(3.05)
        val solo = GameEngine(Host())
        solo.start(RunMode.Match(5uL, MatchMode.TAG_DUO, 3.0), phone)
        solo.run(3.05)
        val a = Bot(engine)
        val b = Bot(solo)
        repeat(1200) {
            a.steer(); engine.step(DT)
            b.steer(); solo.step(DT)
        }
        assertTrue(engine.score > solo.score)
    }

    @Test
    fun ballReportsAreFromTheNamedBar() {
        begin(MatchMode.SURVIVE)
        engine.run(3.5)
        val ball = engine.matchBall()
        // On the start bar.
        assertEquals(-1, ball.bar)
        assertEquals(0.5, ball.x, 0.05)
        assertEquals(-12.1, ball.y, 0.2)
        assertTrue(host.steps > 10)
    }

    @Test
    fun noDoubleSpeedInAMatch() {
        val engine = GameEngine(object : RunHost {
            override fun useAutoBurst(): String? = null
        })
        engine.start(RunMode.Match(1uL, MatchMode.SURVIVE, 0.0), FieldSize(393.0, 852.0))
        repeat(30) { engine.step(1.0 / 60) }
        assertEquals(RunState.PLAY, engine.state)
        engine.armDoubleSpeed()
        engine.tapDoubleSpeed()
        assertEquals(DoubleSpeedMode.OFF, engine.doubleSpeed)
    }
}
