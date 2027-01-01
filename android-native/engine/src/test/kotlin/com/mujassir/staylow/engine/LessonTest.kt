package com.mujassir.staylow.engine

import kotlin.math.abs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Learn by playing can be finished on every screen, and a fall never ends it, and it counts toward nothing. */
class LessonTest {
    private val screens = listOf(
        FieldSize(320.0, 568.0), FieldSize(360.0, 640.0, 112.0), FieldSize(393.0, 852.0), FieldSize(411.0, 914.0, 136.0), FieldSize(640.0, 880.0),
    )

    private class Host : RunHost {
        var plays = 0
        var deaths = 0
        override fun onPlay(delta: PlayDelta) { plays++ }
        override fun onDeath() { deaths++ }
    }

    private val host = Host()

    private fun lesson(field: FieldSize, steps: List<LessonStep> = LessonStep.entries, asksControls: Boolean = false) = GameEngine(host).apply {
        start(RunMode.Practice(PracticeOptions()), field, seed = 7uL)
        startLesson(steps, asksControls)
    }

    private val phone = screens[2]
    private val GameEngine.phase get() = lesson!!.phase

    private fun GameEngine.hold(x: Double) = setMove(if (x < ballX - 4) MoveInput.LEFT else if (x > ballX + 4) MoveInput.RIGHT else MoveInput.NONE)

    /** Just off it still counts as on it: steering back at once would land on it again, all the way up to the top. */
    private val GameEngine.riding get() = bars.firstOrNull { it.y - ballY - Tuning.BALL_RADIUS in -6.0..1.0 }

    /** Plays the goal as its card asks. */
    private fun GameEngine.play(step: LessonStep) {
        when (step) {
            LessonStep.DROP, LessonStep.COMBO -> {
                // Off the end the pale ball shows, and straight down.
                val move = lessonMove()
                if (move != null && ballY < field.playHeight * 0.5) hold(move.exit)
                else if (step == LessonStep.COMBO && testOnBar && ballY < field.playHeight * 0.4) playOn()
                else setMove(MoveInput.NONE)
            }
            LessonStep.BURST -> {
                setMove(MoveInput.NONE)
                burst()
            }
            LessonStep.STAY_LOW, LessonStep.LAND_LOW, LessonStep.FREE_PLAY -> playOn()
        }
    }

    /** Down to the next bar, as in a run. */
    private fun GameEngine.playOn() {
        val riding = riding
        val next = bars.filter { it.y > ballY + 13 }.minByOrNull { it.y } ?: return
        // Low already: ride up first, or the saw is next. A bar still behind it catches nothing.
        if (riding != null && ballY > field.playHeight * 0.6) return setMove(MoveInput.NONE)
        // Over the next bar, off the near end of this one.
        hold(
            if (riding == null || next.x >= riding.x + riding.w || next.x + next.w <= riding.x) next.x + next.w / 2
            else if (next.x < riding.x - 6) riding.x - 20 else riding.x + riding.w + 20,
        )
    }

    private fun GameEngine.run(seconds: Double = 40.0, input: GameEngine.() -> Unit = {}) {
        repeat((seconds * 60).toInt()) {
            if (phase != LessonPhase.DOING) return
            input()
            step(1.0 / 60)
        }
    }

    private fun GameEngine.wait(seconds: Double) = repeat((seconds * 60).toInt()) { step(1.0 / 60) }

    private fun finish(field: FieldSize, steps: List<LessonStep>) {
        val engine = lesson(field, steps)
        val done = mutableListOf<LessonStep>()
        var falls = 0
        for (i in 0 until 60 * 150) {
            val lesson = engine.lesson!!
            if (lesson.phase == LessonPhase.FINISHED) break
            if (done.lastOrNull() != lesson.step) done += lesson.step
            when {
                lesson.phase == LessonPhase.DOING -> engine.play(lesson.step)
                lesson.phase.isFall -> {
                    falls++
                    engine.continueLesson()
                }
                else -> engine.setMove(MoveInput.NONE)
            }
            engine.step(1.0 / 60)
            assertEquals(RunState.PLAY, engine.state)
        }
        assertEquals("$field, stuck at ${engine.lesson}", LessonPhase.FINISHED, engine.phase)
        assertEquals("$field", steps, done)
        assertEquals(steps.size, engine.lesson?.done)
        assertTrue("$field: playing as asked should rarely fall, not $falls times", falls < 4)
        engine.returnToTitle()
        assertNull(engine.lesson)
    }

    @Test
    fun theWholeLessonCanBePlayed() {
        for (field in screens) finish(field, LessonStep.entries)
        assertEquals("A lesson counts toward nothing", 0 to 0, host.plays to host.deaths)
    }

    /** Each goal alone, as from Try It and Game Over. */
    @Test
    fun eachGoalCanBePractised() {
        for (field in screens) for (step in LessonStep.entries) finish(field, listOf(step))
        for (tip in NewPlayerHelp.Tip.entries) assertTrue(tip.step.target > 0)
    }

    /** Either side of the first bar lands, with the thumb held all the way down. */
    @Test
    fun eitherWayOffLands() {
        for (field in screens) for (side in listOf(MoveInput.LEFT, MoveInput.RIGHT)) {
            val engine = lesson(field, listOf(LessonStep.DROP))
            engine.run(2.0) { if (lesson?.count == 0) setMove(side) }
            assertEquals("Landed the first time: $field $side", 1, engine.lesson?.count)
        }
    }

    /** With the ball standing still, the pale ball makes the whole move: it starts on the ball and ends on a bar. */
    @Test
    fun thePaleBallShowsTheMove() {
        for (field in screens) for (step in listOf(LessonStep.DROP, LessonStep.COMBO)) {
            val engine = lesson(field, listOf(step))
            // The long way down may not be on the screen yet.
            for (i in 0 until 60 * 20) if (engine.lessonGuide == null) engine.step(1.0 / 60)
            val guide = engine.lessonGuide ?: error("No guide: $field $step")
            assertEquals(engine.ballX, guide.x(0.0), 0.01)
            assertEquals("It rises with the bars", engine.ballY, guide.y(0.0), 0.01)
            assertTrue(
                "$field $step", engine.bars.any { abs(it.y - guide.endY - Tuning.BALL_RADIUS) < 0.01 && guide.endX > it.x && guide.endX < it.x + it.w },
            )
            // Falls only: never back up within a round.
            var low = 0.0
            for (i in 0..400) {
                val seconds = i / 100.0
                assertTrue(guide.x(seconds).isFinite() && guide.alpha(seconds) in 0.0..0.5)
                val y = guide.y(seconds)
                val isShown = guide.alpha(seconds) > 0
                if (isShown) assertTrue("$step", y >= low)
                low = if (isShown) y else 0.0
            }
            engine.setMove(MoveInput.RIGHT)
            engine.step(1.0 / 60)
            assertNull(engine.lessonGuide)
        }
    }

    @Test
    fun nothingRisesBeforeTheFirstDrops() {
        val engine = lesson(phone)
        val before = engine.bars.map { it.y }
        engine.wait(8.0)
        assertEquals(before, engine.bars.map { it.y })
        assertEquals(LessonProgress(LessonStep.entries), engine.lesson)
    }

    /** Back onto the bar it left is no drop. */
    @Test
    fun onlyALowerBarCounts() {
        val engine = lesson(phone, listOf(LessonStep.DROP))
        engine.testPlaceBall(engine.ballX, engine.ballY - 20)
        engine.wait(0.5)
        assertTrue(engine.testOnBar)
        assertEquals(0, engine.lesson?.count)
    }

    @Test
    fun controlsAreAskedAfterTwoDrops() {
        val engine = lesson(phone, asksControls = true)
        for (i in 0 until 1_200) {
            if (engine.phase == LessonPhase.CONTROLS) break
            if (engine.phase == LessonPhase.DOING) engine.play(LessonStep.DROP) else engine.setMove(MoveInput.NONE)
            engine.step(1.0 / 60)
        }
        assertEquals(LessonPhase.CONTROLS, engine.phase)
        assertEquals(1, engine.lesson?.done)
        val ball = engine.ballY
        engine.wait(2.0)
        assertEquals("The game waits for the answer", ball, engine.ballY, 0.0)
        // Answered: a new field may come with it.
        engine.start(RunMode.Practice(PracticeOptions()), screens[1], seed = 7uL)
        engine.startLesson(LessonStep.entries, at = 1)
        assertEquals(LessonStep.STAY_LOW to LessonPhase.DOING, engine.lesson?.step to engine.phase)
    }

    /** Too high waits behind its card, then goes on with what was done, slower. */
    @Test
    fun aFallSaysWhyAndGoesOn() {
        val engine = lesson(phone, listOf(LessonStep.STAY_LOW))
        engine.run { if (lesson!!.count < 2) play(LessonStep.STAY_LOW) else setMove(MoveInput.NONE) }
        assertEquals(LessonPhase.TOO_HIGH, engine.phase)
        assertEquals("A fall never ends the run", RunState.PLAY, engine.state)
        val seen = engine.lesson!!.count
        assertTrue("$seen", seen >= 2)
        val bars = engine.bars.map { it.y }
        engine.wait(1.0)
        assertEquals(bars, engine.bars.map { it.y })
        for (speed in listOf(0.7, 0.5, 0.5)) {
            engine.continueLesson()
            assertEquals(LessonPhase.DOING, engine.phase)
            engine.step(1.0 / 60)
            assertEquals(seen, engine.lesson?.count)
            assertEquals(55 * speed, engine.riseSpeed, 0.01)
            engine.run()
            assertEquals(LessonPhase.TOO_HIGH, engine.phase)
        }
        assertEquals(0, host.deaths)
    }

    @Test
    fun theSawSaysTooLow() {
        val engine = lesson(phone, listOf(LessonStep.STAY_LOW))
        engine.testPlaceBall(200.0, phone.playHeight - 40)
        engine.run(2.0)
        assertEquals(LessonPhase.TOO_LOW, engine.phase)
    }

    /** What is done early counts, but the green half wants one more while it's lit. */
    @Test
    fun lowLandingsCountEarly() {
        val engine = lesson(phone, listOf(LessonStep.STAY_LOW, LessonStep.LAND_LOW))
        for (i in 0 until 60 * 40) {
            if (engine.lesson?.step == LessonStep.LAND_LOW) break
            if (engine.phase == LessonPhase.DOING) engine.play(LessonStep.STAY_LOW) else engine.setMove(MoveInput.NONE)
            engine.step(1.0 / 60)
        }
        assertEquals(LessonStep.LAND_LOW to LessonPhase.DOING, engine.lesson?.step to engine.phase)
        assertTrue("${engine.lesson}", engine.lesson!!.count < LessonStep.LAND_LOW.target)
    }

    @Test
    fun onlyBurstEndsItsGoal() {
        val engine = lesson(phone, listOf(LessonStep.BURST))
        engine.wait(2.0)
        assertEquals(LessonPhase.DOING, engine.phase)
        engine.burst()
        engine.step(1.0 / 60)
        assertEquals(LessonPhase.PRAISE, engine.phase)
        val other = lesson(phone, listOf(LessonStep.STAY_LOW))
        other.testCharge()
        assertFalse("Burst waits for its goal", other.burst())
    }

    @Test
    fun freePlayLastsTwentySeconds() {
        val engine = lesson(phone, listOf(LessonStep.FREE_PLAY))
        assertEquals(20, engine.lesson?.secondsLeft)
        var played = 0
        for (i in 0 until 60 * 60) {
            if (engine.phase == LessonPhase.FINISHED) break
            if (engine.phase.isFall) engine.continueLesson()
            engine.playOn()
            engine.step(1.0 / 60)
            played++
        }
        assertEquals(LessonPhase.FINISHED, engine.phase)
        assertEquals(0, engine.lesson?.secondsLeft)
        assertTrue("$played", played in 1_199..1_210)
    }

    @Test
    fun anOrdinaryRunHasNoLesson() {
        val engine = lesson(phone)
        engine.start(RunMode.Arcade(), phone, seed = 7uL)
        assertNull(engine.lesson)
        engine.step(1.0 / 60)
        assertNotEquals(0.0, engine.riseSpeed, 0.01)
    }
}
