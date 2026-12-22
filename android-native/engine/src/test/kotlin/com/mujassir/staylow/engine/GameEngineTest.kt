package com.mujassir.staylow.engine

import kotlin.math.abs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

private const val DT = 1.0 / 60

private class Host(
    override var ringDoublerActive: Boolean = false,
    override var gemDoublerActive: Boolean = false,
    var autoBursts: Int = 0,
) : RunHost {
    var gems = 0
    var deaths = 0
    var clears = 0
    val plays = mutableListOf<PlayDelta>()
    val effects = mutableListOf<Effect>()
    override fun useAutoBurst() = if (autoBursts > 0) "Save used".also { autoBursts-- } else null
    override fun onGems(count: Int) { gems += count }
    override fun onPlay(delta: PlayDelta) { plays += delta }
    override fun onDeath() { deaths++ }
    override fun onLevelCleared() { clears++ }
    override fun effect(effect: Effect) { effects += effect }
}

/**
 * Plays by itself: rides a bar until the ball is fairly high, then walks off the end that has the
 * easiest bar below. It is far from perfect; it is there to exercise every rule.
 */
private class Bot(private val engine: GameEngine, private val dropAt: Double = 0.62) {
    /** The bar it last rode: it must not climb back on. */
    private var left: Bar? = null

    fun steer() {
        val bar = engine.bars.lastOrNull { abs(it.y - Tuning.BALL_RADIUS - engine.ballY) < 0.01 && engine.ballX in it.x - 2..it.x + it.w + 2 }
        val playHeight = engine.field.playHeight
        if (bar != null) {
            left = bar
            val under = engine.bars.filter { it.y > bar.y + 1 && it.y < playHeight - 30 - engine.sawRaise }.minByOrNull { it.y }
            if (under == null || (bar.y > playHeight * dropAt && !bar.isFinish)) {
                aim(bar.x + bar.w / 2)
                return
            }
            val leftEnd = bar.x - 16
            val rightEnd = bar.x + bar.w + 16
            fun cost(x: Double) = when {
                x < 17 || x > engine.field.width - 17 -> 10_000.0
                else -> abs(under.x + under.w / 2 - x) + abs(engine.ballX - x) * 0.3
            }
            aim(if (cost(leftEnd) <= cost(rightEnd)) leftEnd else rightEnd)
        } else {
            // Clear of the bar it left, or it lands on it again.
            val last = left
            if (last != null && last.y + 4 >= engine.ballY + Tuning.BALL_RADIUS) {
                aim(if (engine.ballX > last.x + last.w / 2) last.x + last.w + 16 else last.x - 16)
                return
            }
            // In the air: get over the nearest bar below.
            val under = engine.bars.filter { it !== left && it.solid && it.y > engine.ballY && it.y < playHeight - 30 - engine.sawRaise }
                .minByOrNull { it.y - engine.ballY + maxOf(0.0, it.x - engine.ballX, engine.ballX - it.x - it.w) * 2 }
            if (under != null) aim(engine.ballX.coerceIn(under.x + 10, under.x + under.w - 10)) else engine.setMove(MoveInput.NONE)
        }
    }

    private fun aim(x: Double) {
        engine.setMove(
            when {
                x < engine.ballX - 3 -> MoveInput.LEFT
                x > engine.ballX + 3 -> MoveInput.RIGHT
                else -> MoveInput.NONE
            },
        )
    }
}

class GameEngineTest {
    private val field = FieldSize(393.0, 852.0)
    private val host = Host()
    private val engine = GameEngine(host)

    private fun run(seconds: Double, each: () -> Unit = {}) = repeat((seconds / DT).toInt()) {
        each()
        engine.step(DT)
    }

    private fun arcade(seed: ULong = 7uL, gentle: Boolean = false, headStart: Int? = null) =
        engine.start(RunMode.Arcade(gentle, headStart), field, seed)

    @Test
    fun startLayout() {
        arcade()
        assertEquals(RunState.PLAY, engine.state)
        assertEquals(11, engine.bars.size)
        assertEquals(852 * 0.75, engine.bars[0].y, 1e-9)
        engine.bars.forEachIndexed { i, bar -> assertEquals(852 * 0.75 + i * 78, bar.y, 1e-9) }
        assertTrue(engine.bars[0].rings.isEmpty())
        assertTrue(engine.bars.drop(1).all { it.w in 100.0..190.0 && it.x >= 20 && it.x + it.w <= 373.0001 })
        assertEquals(engine.bars[0].y - Tuning.BALL_RADIUS, engine.ballY, 1e-9)
    }

    @Test
    fun sameSeedAndInputGiveTheSameRun() {
        fun play(): List<Any> {
            val e = GameEngine(Host())
            e.start(RunMode.Arcade(), field, 99uL)
            val bot = Bot(e)
            repeat(3000) { bot.steer(); e.step(DT) }
            return listOf(e.score, e.ringsCollected, e.elapsed, e.ballX, e.ballY, e.state)
        }
        assertEquals(play(), play())
    }

    @Test
    fun ridingTheStartBarUpEndsAtTheTop() {
        arcade()
        run(20.0)
        assertEquals(RunState.DEAD, engine.state)
        assertFalse(engine.diedAtBottom)
        assertEquals(1, host.deaths)
        // 70/s + 1.8/s²: from 638.9 − 24.2 down to the line at 8.
        assertEquals(7.9, engine.elapsed, 0.2)
    }

    @Test
    fun riseSpeedFollowsTheRunsKind() {
        arcade()
        engine.step(DT)
        assertEquals(70 + DT * 1.8, engine.riseSpeed, 1e-9)
        arcade(gentle = true)
        engine.step(DT)
        assertEquals((70 + DT * 1.8) * 0.8, engine.riseSpeed, 1e-9)
        assertEquals(1, engine.level)
        arcade(gentle = true, headStart = 5)
        engine.step(DT)
        assertEquals(150 + DT * 1.8, engine.riseSpeed, 1e-9)
        assertEquals(5, engine.level)
        engine.start(RunMode.Level(LevelMap.level(50)), field)
        engine.step(DT)
        val level = LevelMap.level(50)
        assertEquals(level.startSpeed + DT * level.speedRamp, engine.riseSpeed, 1e-9)
    }

    @Test
    fun walkingOffAnEdgeFallsAndSkips() {
        arcade()
        engine.setMove(MoveInput.LEFT)
        val first = engine.bars[1]
        while (!first.scored && engine.state == RunState.PLAY) engine.step(DT)
        assertTrue("dropped past or onto the next bar", engine.barsCleared == 1)
    }

    @Test
    fun slideTurnsRoundAfterThreePoints() {
        arcade()
        engine.beginSlide()
        engine.slide(40.0)
        engine.step(DT)
        val x = engine.ballX
        assertEquals(field.width / 2 + 260 * DT, x, 1e-9)
        engine.slide(-2.0)
        engine.step(DT)
        assertTrue("a small turn is ignored", engine.ballX > x)
        engine.slide(-2.0)
        val turn = engine.ballX
        engine.step(DT)
        assertTrue("then it turns at once", engine.ballX < turn)
    }

    @Test
    fun slideStopsOnItsTarget() {
        arcade()
        engine.beginSlide()
        engine.slide(10.0)
        run(0.5)
        assertEquals(field.width / 2 + 20, engine.ballX, 1e-6)
    }

    @Test
    fun pauseFreezesAndResumesThroughACountdown() {
        arcade()
        run(1.0)
        val y = engine.ballY
        assertTrue(engine.pause())
        run(5.0)
        assertEquals(y, engine.ballY, 0.0)
        engine.unpause()
        assertEquals(RunState.COUNTDOWN, engine.state)
        run(2.9)
        assertEquals(RunState.COUNTDOWN, engine.state)
        assertEquals(y, engine.ballY, 1e-9)
        run(0.2)
        assertEquals(RunState.PLAY, engine.state)
        assertEquals("a round and its time went to the missions at the pause", 1, host.plays.first().rounds)
    }

    @Test
    fun practiceBankNothingAndCountsNothing() {
        engine.start(RunMode.Practice(PracticeOptions(startLevel = 5, manyRings = true, gemsOften = true, magnetOften = true)), field, 3uL)
        assertEquals(5, engine.level)
        val bot = Bot(engine)
        run(40.0) {
            if (engine.state == RunState.DEAD) engine.resumeAfterDeath()
            bot.steer()
        }
        assertTrue(engine.ringsCollected > 20)
        assertEquals(0, engine.takeUnbankedRings())
        assertEquals(0, host.gems)
        assertTrue(host.plays.isEmpty())
    }

    @Test
    fun practiceAutoBurstSavesADeathForFree() {
        host.autoBursts = 1
        engine.start(RunMode.Practice(PracticeOptions(burstAlwaysFull = true, autoBurst = true)), field)
        run(9.0)
        assertEquals(RunState.PLAY, engine.state)
        assertEquals(1, host.autoBursts)
        assertTrue(host.effects.any { it is Effect.Burst && it.note == "Practice" })
        engine.start(RunMode.Practice(PracticeOptions(burstAlwaysFull = true)), field)
        run(9.0)
        assertEquals(RunState.DEAD, engine.state)
    }

    @Test
    fun burstClearsTheScreenAndSeatsTheBall() {
        engine.start(RunMode.Practice(PracticeOptions(burstAlwaysFull = true)), field)
        val bars = engine.bars.size
        assertTrue(engine.burst())
        // 200 a bar, and the landing on the new one in the lower half.
        assertEquals(bars * 200 + 200, engine.score)
        assertEquals(1, engine.barsCleared)
        val seat = engine.bars.first()
        assertEquals(field.playHeight - 52, seat.y, 0.0)
        assertEquals(160.0, seat.w, 0.0)
        assertEquals("the iPhone's Burst bar carries four rings", 4, seat.rings.size)
        assertEquals(seat.y - Tuning.BALL_RADIUS, engine.ballY, 0.0)
        run(0.5)
        assertEquals(RunState.PLAY, engine.state)
    }

    @Test
    fun burstCostsStepUp() {
        val options = PracticeOptions(burstAlwaysFull = true)
        engine.start(RunMode.Practice(options), field)
        val costs = mutableListOf(engine.burstCost)
        repeat(3) {
            engine.burst()
            costs += engine.burstCost
        }
        assertEquals(listOf(50, 100, 150, 150), costs)
    }

    @Test
    fun noBurstWithoutCharge() {
        arcade()
        assertFalse(engine.burst())
        engine.start(RunMode.Level(LevelMap.level(10)), field)
        assertFalse(engine.burst())
    }

    @Test
    fun resumeSeatsTheBallOnARescueBar() {
        arcade()
        run(20.0)
        val score = engine.score
        assertTrue(engine.resumeAfterDeath())
        assertEquals(RunState.COUNTDOWN, engine.state)
        val target = field.playHeight * 0.72
        assertTrue(abs(engine.ballY + Tuning.BALL_RADIUS - target) <= 78)
        run(4.0)
        assertEquals(RunState.PLAY, engine.state)
        assertEquals("nothing above it pays as a skip", score, engine.score)
        val ys = engine.bars.map { it.y }.sorted()
        ys.zipWithNext { a, b -> assertTrue("bars never overlap", b - a > 70) }
    }

    @Test
    fun doubleSpeedModes() {
        arcade()
        engine.tapDoubleSpeed()
        assertEquals(DoubleSpeedMode.MANUAL, engine.doubleSpeed)
        engine.step(DT)
        assertEquals((70 + DT * 1.8) * 2, engine.riseSpeed, 1e-9)
        while (engine.ballY > field.playHeight * 0.25) engine.step(DT)
        engine.step(DT)
        assertEquals(DoubleSpeedMode.OFF, engine.doubleSpeed)
        engine.tapDoubleSpeed()
        assertEquals("needs the lower 75%", DoubleSpeedMode.OFF, engine.doubleSpeed)
        engine.armDoubleSpeed()
        assertEquals(DoubleSpeedMode.AUTO, engine.doubleSpeed)
        assertFalse(engine.doubleSpeedActive)
        engine.start(RunMode.Level(LevelMap.level(3)), field)
        engine.tapDoubleSpeed()
        assertEquals("never on the map", DoubleSpeedMode.OFF, engine.doubleSpeed)
    }

    @Test
    fun ringDoublerPaysTheBankOnly() {
        host.ringDoublerActive = true
        arcade()
        val bot = Bot(engine)
        run(15.0, bot::steer)
        assertTrue(engine.ringsCollected > 0)
        assertEquals(engine.ringsCollected * 2, engine.ringsEarned)
        assertEquals(engine.ringsEarned, engine.takeUnbankedRings())
        assertEquals(0, engine.takeUnbankedRings())
        assertEquals(engine.ringsCollected, engine.result.rings)
    }

    @Test
    fun giftSlotStaysClearOfRings() {
        assertEquals(60.0, GameEngine.giftSlot(120.0, emptyList()), 0.0)
        for (w in 85..200 step 5) for (count in 1..4) {
            val first = w * 0.5 - (count - 1) * 10
            val rings = (0 until count).map { Ring(first + it * 20, it) }
            val x = GameEngine.giftSlot(w.toDouble(), rings)
            assertTrue(x in 12.0..w - 12.0)
            if (w >= 170) assertTrue("w=$w count=$count x=$x", rings.all { abs(it.localX - x) >= 28 })
        }
    }

    @Test
    fun aLongArcadeRunKeepsItsRules() {
        var bursts = 0
        var bestTime = 0.0
        for (seed in 1uL..12uL) {
            val h = Host(autoBursts = 2)
            val e = GameEngine(h)
            e.start(RunMode.Arcade(), field, seed)
            val bot = Bot(e)
            var last = 0
            repeat(60 * 180) {
                bot.steer()
                e.step(DT)
                assertTrue("score never falls", e.score >= last)
                last = e.score
                assertTrue(e.burstCharge <= e.burstCost)
                assertTrue(e.bars.count { it.hasGem } <= 1 && e.bars.count { it.hasMagnet } <= 1 && e.bars.count { it.hasSlowdown } <= 1)
                if (e.state == RunState.PLAY) {
                    assertTrue("bars reach below the screen", e.bars.maxOf { it.y } > field.height)
                    assertTrue(e.ballX in 16.0..field.width - 16)
                }
                if (e.state == RunState.DEAD) e.resumeAfterDeath()
            }
            bestTime = maxOf(bestTime, e.elapsed)
            bursts += h.effects.count { it is Effect.Burst }
            assertEquals("missions get every ring", e.ringsCollected, h.plays.sumOf { it.rings } + unflushed(e, h))
            assertTrue(e.barsCleared > 20)
        }
        assertTrue(bursts > 0)
        assertTrue(bestTime > 60)
    }

    /** Rings collected since the last flush. */
    private fun unflushed(e: GameEngine, h: Host): Int {
        val before = h.plays.sumOf { it.rings }
        e.pause()
        return h.plays.sumOf { it.rings } - before
    }

    // Map levels

    /** Plays a level, resuming after deaths. Returns the engine once it is cleared, or null. */
    private fun playLevel(number: Int, h: Host, maxSeconds: Int = 400): GameEngine? {
        val e = GameEngine(h)
        e.start(RunMode.Level(LevelMap.level(number)), field)
        val bot = Bot(e)
        repeat(60 * maxSeconds) {
            bot.steer()
            e.step(DT)
            if (e.state == RunState.CLEARED) return e
            if (e.state == RunState.DEAD) e.resumeAfterDeath()
        }
        return null
    }

    @Test
    fun everyLevelCanBeFinished() {
        for (level in LevelMap.levels) {
            val h = Host()
            val e = playLevel(level.number, h)
            assertNotNull("level ${level.number} never finished", e)
            checkNotNull(e)
            assertEquals(1, h.clears)
            if (h.deaths == 0) assertEquals("level ${level.number}: every bar passed", level.goalBars, e.levelBarsPassed)
            assertTrue(e.levelRingShare in 0.0..1.0)
            assertTrue(e.ringsCollected + e.levelRingsSkipped <= e.levelRingsAppeared)
            assertEquals(h.deaths > 0, e.levelUsedResume)
            assertTrue(h.plays.all { it.score == 0 && it.level == 0 })
        }
    }

    @Test
    fun resumeNearTheEndKeepsTheFinishBelowTheBall() {
        // Ride the last bars to the top, so the finish bar is already high up at the death.
        engine.start(RunMode.Level(LevelMap.level(1)), field)
        val bot = Bot(engine)
        while (engine.levelBarsPassed < 12) {
            if (engine.state == RunState.DEAD) engine.resumeAfterDeath()
            bot.steer()
            engine.step(DT)
        }
        engine.setMove(MoveInput.NONE)
        while (engine.state == RunState.PLAY) engine.step(DT)
        assertFalse(engine.diedAtBottom)
        assertTrue("the case under test", engine.bars.single { it.isFinish }.y + 78 < field.playHeight * 0.72 - 78)
        engine.resumeAfterDeath()
        assertTrue(engine.bars.single { it.isFinish }.y >= engine.ballY + 78)
    }

    @Test
    fun levelsUseTheirCourse() {
        for (number in listOf(1, 25, 60, 100)) {
            val level = LevelMap.level(number)
            engine.start(RunMode.Level(level), field)
            for (bar in engine.bars.drop(1)) {
                assertEquals(LevelMap.pick(level.hurdles, Course.rolls(level.seed, bar.courseIndex!!).hurdle), bar.hurdle)
                if (bar.hurdle == Hurdle.SIDE) {
                    assertTrue(bar.x == 0.0 || abs(bar.x + bar.w - field.width) < 1e-9)
                } else {
                    assertTrue(bar.w in level.minBarWidth..level.maxBarWidth)
                }
            }
        }
    }

    @Test
    fun hurdlesWaitThroughAPause() {
        engine.start(RunMode.Level(LevelMap.level(65)), field)
        run(1.0)
        val before = engine.bars.map { it.x to it.solid }
        engine.pause()
        run(3.7)
        engine.unpause()
        run(2.0)
        assertEquals(before, engine.bars.map { it.x to it.solid })
    }

    @Test
    fun bossSawRisesAndSinks() {
        engine.start(RunMode.Level(LevelMap.level(25)), field)
        val bot = Bot(engine)
        var highest = 0.0
        run(20.0) {
            if (engine.state == RunState.DEAD) engine.resumeAfterDeath()
            bot.steer()
            if (engine.elapsed < 8.9) assertEquals(0.0, engine.sawRaise, 0.0)
            highest = maxOf(highest, engine.sawRaise)
        }
        assertEquals(70.0, highest, 0.0)
        assertTrue(host.effects.any { it is Effect.Popup && it.text == "Saw rising!" })
    }

    @Test
    fun theThumbStripRaisesTheSaw() {
        engine.start(RunMode.Arcade(), FieldSize(393.0, 852.0, bottomInset = 146.0), 5uL)
        assertEquals(minOf(706 - 110.0, 706 * 0.75), engine.bars[0].y, 1e-9)
        engine.setMove(MoveInput.LEFT)
        run(1.0)
        engine.setMove(MoveInput.NONE)
        run(30.0)
        assertEquals(RunState.DEAD, engine.state)
    }

    @Test
    fun titleClearsTheRun() {
        arcade()
        run(2.0)
        engine.returnToTitle()
        assertEquals(RunState.TITLE, engine.state)
        assertTrue(engine.bars.isEmpty())
        assertNull(engine.mapLevel)
    }
}
