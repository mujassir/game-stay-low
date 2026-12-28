package com.mujassir.staylow.engine

import kotlin.math.abs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Learn by playing can be finished on every screen, and never ends or counts. */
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

    private fun lesson(field: FieldSize, steps: List<LessonStep> = LessonStep.entries) = GameEngine(host).apply {
        start(RunMode.Practice(PracticeOptions()), field, seed = 7uL)
        startLesson(steps)
    }

    private fun GameEngine.hold(x: Double) = setMove(if (x < ballX - 4) MoveInput.LEFT else if (x > ballX + 4) MoveInput.RIGHT else MoveInput.NONE)
    private val GameEngine.riding get() = bars.firstOrNull { abs(it.y - ballY - Tuning.BALL_RADIUS) < 0.01 }

    /** Plays the step as its words ask. */
    private fun GameEngine.play(step: LessonStep) {
        val width = field.width
        val riding = riding
        when (step) {
            LessonStep.ROLL, LessonStep.DROP, LessonStep.COMBO -> setMove(MoveInput.RIGHT)
            // Off the inner end, then to the rings at the right.
            LessonStep.RINGS -> hold(if (riding == null) width * 0.35 else if (riding.x == 0.0) width else if (riding.x + riding.w / 2 > width / 2) 0.0 else width)
            LessonStep.BURST -> {
                setMove(MoveInput.NONE)
                burst()
            }
            LessonStep.RISE -> {
                val next = bars.filter { it.y > ballY + 13 }.minByOrNull { it.y } ?: return
                // Low already: ride up first, or the saw is next.
                if (riding != null && ballY > field.playHeight * 0.6) return setMove(MoveInput.NONE)
                // Over the next bar, off the near end of this one.
                hold(
                    if (riding == null || next.x >= riding.x + riding.w || next.x + next.w <= riding.x) next.x + next.w / 2
                    else if (next.x < riding.x - 6) riding.x - 20 else riding.x + riding.w + 20,
                )
            }
        }
    }

    private fun finish(field: FieldSize, steps: List<LessonStep>) {
        val engine = lesson(field, steps)
        val done = mutableListOf<LessonStep>()
        repeat(60 * 120) {
            val lesson = engine.lesson!!
            if (lesson.phase == LessonPhase.FINISHED) return@repeat
            if (done.lastOrNull() != lesson.step) done += lesson.step
            if (lesson.phase == LessonPhase.DOING) engine.play(lesson.step) else engine.setMove(MoveInput.NONE)
            engine.step(1.0 / 60)
            assertEquals(RunState.PLAY, engine.state)
        }
        assertEquals("$field, stuck at ${engine.lesson}", LessonPhase.FINISHED, engine.lesson?.phase)
        assertEquals("$field", steps, done)
        engine.returnToTitle()
        assertNull(engine.lesson)
    }

    @Test
    fun theWholeLessonCanBePlayed() {
        for (field in screens) finish(field, LessonStep.entries)
        assertEquals("A lesson counts toward nothing", 0 to 0, host.plays to host.deaths)
    }

    @Test
    fun eachStepCanBeTriedAlone() {
        for (field in screens) for (step in LessonStep.entries) finish(field, listOf(step))
    }

    /** What the praise says is what the game paid. */
    @Test
    fun praiseIsTrue() {
        for (field in screens) {
            val engine = lesson(field, listOf(LessonStep.COMBO))
            while (engine.lesson?.phase == LessonPhase.DOING) {
                engine.play(LessonStep.COMBO)
                engine.step(1.0 / 60)
            }
            // The three bars, and the landing: double in the lower half.
            assertTrue("$field: ${engine.score}", engine.score == 1_000 || engine.score == 1_100)
        }
    }

    /** Either side of the first bar lands, with the thumb held all the way down. */
    @Test
    fun eitherWayOffLands() {
        for (field in screens) for (side in listOf(MoveInput.LEFT, MoveInput.RIGHT)) {
            val engine = lesson(field, listOf(LessonStep.DROP, LessonStep.RISE))
            var frames = 0
            while (engine.lesson?.phase == LessonPhase.DOING && frames < 600) {
                engine.setMove(side)
                engine.step(1.0 / 60)
                frames++
            }
            assertEquals(LessonPhase.PRAISE, engine.lesson?.phase)
            assertTrue("Landed the first time: $field $side", frames < 120)
        }
    }

    /** With no thumb down, the pale ball makes the whole move: it starts on the ball and ends on a bar. */
    @Test
    fun thePaleBallShowsTheMove() {
        for (field in screens) for (step in listOf(LessonStep.ROLL, LessonStep.DROP, LessonStep.RINGS, LessonStep.COMBO)) {
            val engine = lesson(field, listOf(step))
            repeat(60) { engine.step(1.0 / 60) }
            val guide = engine.lessonGuide ?: error("No guide: $field $step")
            assertEquals(engine.ballX, guide.x(0.0), 0.01)
            assertEquals(engine.ballY, guide.y(0.0), 0.01)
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

    /** Rolling off the wrong way starts the step over, and never ends the run. */
    @Test
    fun aMissStartsTheStepOver() {
        val engine = lesson(screens[2], listOf(LessonStep.BURST))
        repeat(600) {
            engine.setMove(MoveInput.LEFT)
            engine.step(1.0 / 60)
            assertEquals(RunState.PLAY, engine.state)
        }
        assertEquals(LessonProgress(listOf(LessonStep.BURST)), engine.lesson)
        assertEquals(0, host.deaths)
    }

    @Test
    fun nothingRisesBeforeTheLastStep() {
        val engine = lesson(screens[2])
        val before = engine.bars.map { it.y }
        repeat(480) { engine.step(1.0 / 60) }
        assertEquals(before, engine.bars.map { it.y })
        assertEquals(LessonProgress(LessonStep.entries), engine.lesson)
    }

    @Test
    fun anOrdinaryRunHasNoLesson() {
        val engine = lesson(screens[2])
        engine.start(RunMode.Arcade(), screens[2], seed = 7uL)
        assertNull(engine.lesson)
        engine.step(1.0 / 60)
        assertNotEquals(0.0, engine.riseSpeed, 0.01)
    }
}
