package com.mujassir.staylow.engine

import kotlin.math.abs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

private const val STEP = 1.0 / 60

/** Lives, and the Life and Shield pickups. The same cases as StayLowTests/LivesTests.swift. */
class LivesTest {
    private val field = FieldSize(402.0, 874.0)

    private class Host(var autoBursts: Int = 0) : RunHost {
        var deaths = 0
        val sounds = mutableListOf<SoundCue>()
        val effects = mutableListOf<Effect>()
        override fun onDeath() { deaths++ }
        override fun sound(cue: SoundCue) { sounds += cue }
        override fun effect(effect: Effect) { effects += effect }
        override fun useAutoBurst() = if (autoBursts > 0) "Save used".also { autoBursts-- } else null
    }

    private val host = Host()
    private val skills = RunSkills(HurdlePlan.arcade, Handling(BallWeight.STANDARD, emptySet()))

    private fun engine(lives: Int = Lives.START, mode: RunMode = RunMode.Arcade(skills = skills, lives = lives), seed: ULong = 11uL) =
        GameEngine(host).also { it.start(mode, field, seed) }

    private fun GameEngine.run(seconds: Double) = repeat((seconds / STEP + 0.5).toInt()) { step(STEP) }

    /** Steps until [done]; fails after a minute of play. */
    private fun GameEngine.runUntil(done: () -> Boolean) {
        repeat(3_600) { if (done()) return else step(STEP) }
        throw AssertionError("never happened")
    }

    private fun course(engine: GameEngine, count: Int): Map<Int, Bar> {
        val seen = HashMap<Int, Bar>()
        fun note(bars: List<Bar>) = bars.forEach { bar -> bar.courseIndex?.let { seen[it] = bar } }
        note(engine.bars)
        engine.testScrollCourse(count, ::note)
        return seen
    }

    // MARK: - Lives

    @Test
    fun aRunEndsAtTheThirdFall() {
        val e = engine()
        assertEquals(3, e.lives)
        for (left in listOf(2, 1)) {
            e.runUntil { e.isAway }
            assertEquals(left, e.lives)
            assertEquals(RunState.PLAY, e.state)
            assertEquals(0, host.deaths)
            e.runUntil { !e.isAway }
        }
        e.runUntil { e.state == RunState.DEAD }
        assertEquals(0, e.lives)
        assertEquals(1, host.deaths)
        assertEquals(listOf(SoundCue.LIFE_LOST, SoundCue.LIFE_LOST, SoundCue.DEATH_TOP), host.sounds)
    }

    @Test
    fun theBallComesBackLowOnABarWithAShortShield() {
        val e = engine()
        e.runUntil { e.isAway }
        val before = e.bars.map { it.id to it.y }.toMap()
        e.run(Lives.AWAY_SECONDS / 2)
        assertTrue("the bars keep rising", e.bars.all { bar -> before[bar.id]?.let { bar.y < it } ?: true })
        e.runUntil { !e.isAway }
        assertTrue(e.testOnBar)
        assertTrue(e.ballY > field.playHeight * 0.6)
        assertEquals(Lives.RETURN_SHIELD, e.shieldRemaining, 1e-9)
        e.run(Lives.RETURN_SHIELD + 0.1)
        assertEquals(0.0, e.shieldRemaining, 0.0)
        assertEquals(RunState.PLAY, e.state)
    }

    @Test
    fun losingALifeKeepsTheScoreAndTheSpeed() {
        val e = engine()
        val bot = Bot(e)
        while (e.score < 1_000 && e.livesLost == 0) { bot.steer(); e.step(STEP) }
        e.setMove(MoveInput.NONE)
        e.runUntil { e.isAway }
        val (score, rings, charge) = Triple(e.score, e.ringsCollected, e.burstCharge)
        val elapsed = e.elapsed
        e.runUntil { !e.isAway }
        assertEquals(score, e.score)
        assertEquals(rings, e.ringsCollected)
        assertEquals(charge, e.burstCharge)
        assertEquals(elapsed + Lives.AWAY_SECONDS, e.elapsed, 0.05)
        assertEquals(DoubleSpeedMode.OFF, e.doubleSpeed)
    }

    @Test
    fun nothingWorksWhileTheBallIsAway() {
        val e = engine()
        e.runUntil { e.isAway }
        e.tapDoubleSpeed()
        assertEquals(DoubleSpeedMode.OFF, e.doubleSpeed)
        assertFalse(e.burst())
        assertFalse(e.inDanger)
        assertTrue(e.pause())
        e.run(5.0)
        assertTrue("a pause holds it", e.isAway)
    }

    @Test
    fun aResumeGivesOneLife() {
        val e = engine()
        e.runUntil { e.state == RunState.DEAD }
        val levelThen = e.levelBeforeResume
        assertTrue(e.resumeAfterDeath())
        assertEquals(1, e.lives)
        e.runUntil { e.state == RunState.DEAD }
        assertEquals(2, host.deaths)
        assertEquals(levelThen, e.levelBeforeResume)
    }

    @Test
    fun oneLifeStopsAtTheFirstLifeLost() {
        val e = engine()
        val bot = Bot(e)
        repeat(600) { bot.steer(); e.step(STEP) }
        e.setMove(MoveInput.NONE)
        if (e.livesLost == 0) e.runUntil { e.isAway }
        val atFirst = e.result.oneLife
        repeat(1_200) { bot.steer(); e.step(STEP) }
        assertTrue(e.score > atFirst)
        assertEquals(atFirst, e.result.oneLife)
    }

    @Test
    fun matchesLevelsAndPracticeHaveNoLives() {
        for (mode in listOf(RunMode.Level(LevelMap.level(1)), RunMode.Match(5uL, MatchMode.SURVIVE, 0.0), RunMode.Practice(PracticeOptions()))) {
            val e = engine(mode = mode)
            assertEquals(0, e.lives)
            assertFalse(e.hasLives)
        }
    }

    // MARK: - Shield

    private fun shielded(kind: BarKind = BarKind.PLAIN, falling: Boolean = false): GameEngine {
        val e = engine()
        e.testPut(kind, falling)
        e.testShield(Lives.SHIELD_SECONDS)
        return e
    }

    @Test
    fun theSawBreaksAShieldAndThrowsTheBallUp() {
        val e = shielded()
        e.setMove(MoveInput.LEFT)
        e.runUntil { e.shieldRemaining == 0.0 }
        assertEquals(3, e.lives)
        assertTrue(e.testBallVY < 0)
        assertTrue(host.effects.any { it is Effect.ShieldBroke })
        val low = e.ballY
        var top = low
        e.setMove(MoveInput.NONE)
        repeat(36) { e.step(STEP); top = minOf(top, e.ballY) }
        assertTrue("about two bars up", low - top > 100)
        e.runUntil { e.isAway }
        assertEquals("the second hit costs a life", 2, e.lives)
    }

    @Test
    fun theTopLineBreaksAShieldAndTheBallDropsThroughItsBar() {
        val e = engine()
        e.testShield(60.0)
        val first = e.bars[0]
        e.runUntil { e.shieldRemaining == 0.0 }
        assertTrue(first.passed)
        assertFalse(e.testOnBar)
        val score = e.score
        assertEquals(3, e.lives)
        e.run(0.2)
        assertTrue("under its old bar", e.ballY > first.y)
        assertEquals(score, e.score)
        assertEquals(3, e.lives)
    }

    @Test
    fun aHotBarBurnsTheShieldFirst() {
        val e = shielded(BarKind.HOT)
        e.runUntil { e.shieldRemaining == 0.0 }
        assertEquals(3, e.lives)
        assertTrue(e.testOnBar)
        e.runUntil { e.isAway }
        assertEquals(2, e.lives)
    }

    @Test
    fun aShieldRunsOutAndWaitsInAPause() {
        val e = engine()
        e.testShield(5.0)
        e.run(1.0)
        e.pause()
        e.run(10.0)
        assertEquals(4.0, e.shieldRemaining, 0.02)
        e.unpause()
        e.runUntil { e.shieldRemaining == 0.0 }
        assertFalse(host.effects.any { it is Effect.ShieldBroke })
    }

    @Test
    fun aShieldGoesBeforeAutoBurstAndAutoBurstBeforeALife() {
        host.autoBursts = 1
        val e = engine(mode = RunMode.Arcade(lives = Lives.START))
        e.testCharge()
        e.testShield(60.0)
        e.runUntil { e.shieldRemaining == 0.0 }
        assertEquals(1, host.autoBursts)
        e.runUntil { host.autoBursts == 0 }
        assertEquals(3, e.lives)
        e.runUntil { e.isAway }
        assertEquals(2, e.lives)
    }

    // MARK: - Pickups

    private fun GameEngine.give(life: Boolean) = testPut(BarKind.PLAIN).testGive(life)

    @Test
    fun aLifeAddsOneUpToFiveThenPaysPoints() {
        val e = engine()
        for (expected in listOf(4, 5)) {
            e.give(life = true)
            e.step(STEP)
            assertEquals(expected, e.lives)
        }
        val score = e.score
        e.give(life = true)
        e.step(STEP)
        assertEquals(5, e.lives)
        assertEquals(score + Lives.FULL_POINTS, e.score)
    }

    @Test
    fun aSecondShieldStartsTheTimeAgain() {
        val e = engine()
        e.give(life = false)
        e.step(STEP)
        assertEquals(20.0, e.shieldRemaining, 1e-9)
        e.run(3.0)
        e.give(life = false)
        e.step(STEP)
        assertEquals(20.0, e.shieldRemaining, 1e-9)
    }

    @Test
    fun oneLifeAndOneShieldInEveryStretch() {
        for (seed in 1uL..40uL) {
            val lives = (0 until 1_100).filter { Lives.hasLife(seed, it) }
            assertEquals(5, lives.size)
            lives.forEachIndexed { i, index -> assertTrue(index % 2 == 1 && index in 100 + i * 200 until 300 + i * 200) }
            val shields = (0 until 1_060).filter { Lives.hasShield(seed, it) }
            assertEquals(10, shields.size)
            shields.forEachIndexed { i, index -> assertTrue(index % 2 == 0 && index in 60 + i * 100 until 160 + i * 100) }
        }
        assertNotEquals((0..300).filter { Lives.hasLife(1uL, it) }, (0..300).filter { Lives.hasLife(2uL, it) })
    }

    /** The iPhone test holds the same bars: both games must put them in the same place. */
    @Test
    fun theSamePlacesAsOnTheIPhone() {
        assertEquals(LIFE_PLACES, (0 until 900).filter { Lives.hasLife(7uL, it) })
        assertEquals(SHIELD_PLACES, (0 until 460).filter { Lives.hasShield(7uL, it) })
    }

    @Test
    fun theCourseHasThemOnItsBarsAndNothingElseMoves() {
        val with = course(engine(), 520)
        val without = course(engine(lives = 1), 520)
        assertEquals((0 until 500).filter { Lives.hasLife(11uL, it) }, with.filterValues { it.hasLife }.keys.filter { it < 500 }.sorted())
        assertEquals((0 until 500).filter { Lives.hasShield(11uL, it) }, with.filterValues { it.hasShield }.keys.filter { it < 500 }.sorted())
        assertTrue(without.values.none { it.hasLife || it.hasShield })
        for ((index, bar) in without) {
            val same = with[index] ?: continue
            assertTrue(abs(bar.w - same.w) < 1e-9 && bar.kind == same.kind)
        }
        for (bar in with.values.filter { it.hasLife || it.hasShield }) assertTrue(bar.rings.all { abs(it.localX - bar.savingLocalX) >= Tuning.COVER_DISTANCE })
    }

    @Test
    fun practiceHasShieldsButNoLives() {
        val e = engine(mode = RunMode.Practice(PracticeOptions(shieldOften = true)))
        val bars = course(e, 200)
        assertTrue(bars.values.any { it.hasShield })
        assertTrue(bars.values.none { it.hasLife })
    }

    private companion object {
        val LIFE_PLACES = listOf(299, 377, 665, 793)
        val SHIELD_PLACES = listOf(90, 240, 336, 374)
    }
}
