package com.mujassir.staylow.engine

import kotlin.math.abs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

private const val FRAME = 1.0 / 60

/** Saw bars: blades on top, so a landing ends the run. Arcade from level 32, and Boss Rush. */
class SawBarTest {
    private val field = FieldSize(393.0, 852.0)
    private val sawsOnly = RunSkills(HurdlePlan(setOf(BarKind.SAW), mapOf(BarKind.SAW to 1), fixedShare = 0.6))

    private class Host : RunHost {
        val seen = mutableListOf<BarKind>()
        override fun onBarSeen(kind: BarKind) { seen += kind }
    }

    private fun arcade(seed: ULong = 11uL, skills: RunSkills = RunSkills(HurdlePlan.arcade)) =
        GameEngine(Host()).also { it.start(RunMode.Arcade(skills = skills), field, seed) }

    private fun level(number: Int, field: FieldSize = this.field) =
        GameEngine(Host()).also { it.start(RunMode.Level(LevelMap.level(number)), field) }

    private fun course(engine: GameEngine, count: Int): List<Bar> {
        val seen = sortedMapOf<Int, Bar>()
        fun note(bars: List<Bar>) = bars.forEach { bar -> bar.courseIndex?.let { seen[it] = bar } }
        note(engine.bars)
        engine.testScrollCourse(count, ::note)
        return seen.values.toList()
    }

    /** Every saw bar in [bars] can be passed by dropping straight off the bar above, onto the bar below. */
    private fun assertFair(bars: List<Bar>, width: Double, name: String): Int {
        var saws = 0
        bars.forEachIndexed { i, saw ->
            // The last bar laid so far has nothing under it yet.
            if (saw.kind != BarKind.SAW || i == bars.lastIndex) return@forEachIndexed
            saws++
            val at = "$name bar ${saw.courseIndex}"
            assertTrue(at, saw.rings.isEmpty() && saw.w >= 60 && saw.x >= 0 && saw.x + saw.w <= width)
            for (next in listOf(bars[i - 1], bars[i + 1])) {
                assertEquals(at, BarKind.PLAIN, next.kind)
                assertNull(at, next.hurdle)
            }
            val above = bars[i - 1]
            val below = bars[i + 1]
            val drop = if (saw.opensRight) above.x + above.w + 1 else above.x - 1
            val clear = if (saw.opensRight) drop - saw.x - saw.w else saw.x - drop
            assertTrue("$at clears the blades", clear > Tuning.BALL_RADIUS * 2)
            assertTrue("$at has room for the ball", drop > Tuning.BALL_RADIUS && drop < width - Tuning.BALL_RADIUS)
            assertTrue("$at has a bar to land on", drop > below.x && drop < below.x + below.w)
        }
        return saws
    }

    @Test
    fun arcadeHasThemFromLevel32() {
        for (seed in 1uL..8uL) {
            val bars = course(arcade(seed), 1_200)
            assertTrue(bars.filter { it.kind == BarKind.SAW }.all { it.courseIndex!! / 20 + 1 >= 32 })
            assertTrue("seed $seed", assertFair(bars, field.width, "seed $seed") > 5)
        }
    }

    @Test
    fun practiceOnThemIsFair() {
        for (width in listOf(320.0, 393.0, 600.0, 800.0, 1280.0)) {
            val engine = GameEngine(Host())
            engine.start(RunMode.Practice(PracticeOptions(), sawsOnly), FieldSize(width, 852.0), 3uL)
            assertTrue(assertFair(course(engine, 300), width, "$width wide") > 60)
        }
    }

    @Test
    fun onlyBossRushHasThemOnTheMap() {
        for (number in 1..100) assertTrue("level $number", course(level(number), 200).none { it.kind == BarKind.SAW })
        var saws = 0
        var all = 0
        for (number in 101..116) {
            for (width in listOf(320.0, 393.0, 600.0, 800.0, 1280.0)) assertFair(course(level(number, FieldSize(width, 852.0)), 300), width, "level $number")
            val bars = course(level(number), 300)
            val here = bars.filter { it.kind == BarKind.SAW }.map { it.courseIndex!! }
            assertTrue("level $number", here.isNotEmpty() && here.all { it >= 5 && it < LevelMap.level(number).goalBars - 1 })
            saws += here.size
            all += bars.size
        }
        assertEquals(0.115, saws.toDouble() / all, 0.035)
    }

    @Test
    fun theRestOfBossRushKeepsItsLayout() {
        val rematch = LevelMap.level(101)
        val bars = course(level(101), 300).associateBy { it.courseIndex!! }
        for ((index, bar) in bars) {
            if (bar.isFinish || index == 0 || (index - 1..index + 1).any(rematch::hasSaw)) continue
            assertEquals("bar $index", LevelMap.pick(rematch.hurdles, Course.rolls(rematch.seed, index).hurdle), bar.hurdle)
        }
    }

    @Test
    fun landingOnItEndsTheRun() {
        val host = Host()
        val engine = GameEngine(host)
        engine.start(RunMode.Arcade(skills = RunSkills(HurdlePlan.arcade)), field, 11uL)
        engine.testPut(BarKind.SAW, falling = true)
        repeat(30) { engine.step(FRAME) }
        assertEquals(RunState.DEAD, engine.state)
        assertEquals(BarKind.SAW, engine.deathBar)
        assertFalse(engine.diedAtBottom)
        assertEquals(listOf(BarKind.SAW), host.seen)
    }

    @Test
    fun fallingPastItIsSafe() {
        val engine = arcade()
        val saw = engine.testPut(BarKind.SAW, falling = true)
        engine.testPlaceBall(saw.x + saw.w + 3, saw.y - 40)
        repeat(12) { engine.step(FRAME) }
        assertEquals(RunState.PLAY, engine.state)
        assertTrue(engine.ballY > saw.y)
        // Under it, the ball may move back in.
        engine.testPlaceBall(saw.x + saw.w / 2, saw.y + 30)
        engine.step(FRAME)
        assertEquals(RunState.PLAY, engine.state)
    }

    @Test
    fun resumeNeverPutsOneUnderTheBall() {
        var cleared = 0
        for (seed in 1uL..40uL) {
            val engine = arcade(seed, sawsOnly)
            engine.setMove(if (seed % 2uL == 0uL) MoveInput.LEFT else MoveInput.RIGHT)
            repeat(60 * 60) { if (engine.state != RunState.DEAD) engine.step(FRAME) }
            assertEquals(RunState.DEAD, engine.state)
            val before = engine.bars.filter { it.kind == BarKind.SAW }.map { it.courseIndex }
            assertTrue(engine.resumeAfterDeath())
            val under = engine.bars.filter { it.y > engine.ballY + 20 }.minBy { it.y }
            assertNotEquals("seed $seed", BarKind.SAW, under.kind)
            if (under.courseIndex in before) {
                cleared++
                assertTrue(under.rings.isEmpty())
            }
        }
        assertTrue("the case under test", cleared > 0)
    }

    @Test
    fun theOpenSideIsAlwaysSafeInPlay() {
        for (number in listOf(101, 108, 116)) {
            val engine = level(number)
            val bot = Bot(engine)
            val met = HashSet<Int>()
            var rode: Int? = null
            repeat(60 * 400) {
                if (engine.state == RunState.DEAD) {
                    // The bot can miss a bar higher up and fall on one; never from the bar right above it.
                    if (engine.deathBar == BarKind.SAW) {
                        val saw = engine.bars.filter { it.kind == BarKind.SAW }.minBy { abs(it.y - engine.ballY) }
                        assertNotEquals("level $number", saw.courseIndex!! - 1, rode)
                    }
                    engine.resumeAfterDeath()
                }
                if (engine.testOnBar) rode = engine.bars.minBy { abs(it.y - Tuning.BALL_RADIUS - engine.ballY) }.courseIndex ?: rode
                engine.bars.filter { it.kind == BarKind.SAW && it.y < engine.ballY }.forEach { met += it.courseIndex!! }
                if (engine.state != RunState.CLEARED) {
                    bot.steer()
                    engine.step(FRAME)
                }
            }
            assertEquals("level $number", RunState.CLEARED, engine.state)
            assertTrue("level $number met ${met.size}", met.size >= 3)
        }
    }
}
