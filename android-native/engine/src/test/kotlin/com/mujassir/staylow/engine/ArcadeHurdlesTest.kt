package com.mujassir.staylow.engine

import kotlin.math.abs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

private const val STEP = 1.0 / 60

/** Arcade hurdles, abilities and ball weights in the game itself. Ported from StayLowTests/ArcadeHurdlesTests.swift. */
class ArcadeHurdlesTest {
    private val field = FieldSize(402.0, 874.0)

    private class Host : RunHost {
        val seen = mutableListOf<BarKind>()
        var deaths = 0
        override fun onBarSeen(kind: BarKind) { seen += kind }
        override fun onDeath() { deaths++ }
    }

    private fun skills(vararg abilities: Ability, weight: BallWeight = BallWeight.STANDARD) =
        RunSkills(HurdlePlan.arcade, Handling(weight, abilities.toSet()))

    private fun engine(skills: RunSkills = skills(), host: RunHost = Host()) =
        GameEngine(host).also { it.start(RunMode.Arcade(skills = skills), field, 11uL) }

    private fun GameEngine.run(seconds: Double) = repeat((seconds / STEP + 0.5).toInt()) { step(STEP) }

    private fun course(engine: GameEngine, count: Int): Map<Int, Bar> {
        val seen = HashMap<Int, Bar>()
        fun note(bars: List<Bar>) = bars.forEach { bar -> bar.courseIndex?.let { seen[it] = bar } }
        note(engine.bars)
        engine.testScrollCourse(count, ::note)
        return seen
    }

    @Test
    fun hurdlesArriveByLevel() {
        val bars = course(engine(), 760)
        assertTrue(bars.size > 600)
        val first = HashMap<BarKind, Int>()
        for ((index, bar) in bars) {
            if (bar.kind == BarKind.PLAIN) continue
            val level = index / 20 + 1
            assertTrue("${bar.kind} at level $level", level >= bar.kind.fromLevel)
            first[bar.kind] = minOf(first[bar.kind] ?: Int.MAX_VALUE, level)
        }
        for (index in 0 until 60) assertEquals(BarKind.PLAIN, bars.getValue(index).kind)
        for (kind in BarKind.hurdles) assertTrue("$kind", (first[kind] ?: 999) <= kind.fromLevel + 4)
    }

    @Test
    fun aHurdleAlwaysHasAPlainBarUnderIt() {
        val bars = course(engine(), 760)
        for ((index, bar) in bars) {
            if (bar.kind != BarKind.PLAIN) assertEquals(BarKind.PLAIN, bars[index + 1]?.kind ?: BarKind.PLAIN)
        }
        val late = bars.filterKeys { it >= 600 }.values
        assertTrue(late.count { it.kind != BarKind.PLAIN }.toDouble() / late.size <= 0.45)
        val narrow = bars.values.filter { it.kind == BarKind.NARROW }
        assertTrue(narrow.isNotEmpty() && narrow.all { it.w <= 80 })
    }

    @Test
    fun noHurdlesWithoutAPlanOrOnTheMapOrInAMatch() {
        assertTrue(course(engine(RunSkills.NONE), 300).values.all { it.kind == BarKind.PLAIN })
        val engine = GameEngine(Host())
        engine.start(RunMode.Level(LevelMap.level(1)), field)
        assertEquals(RunSkills.NONE, engine.skills)
        engine.start(RunMode.Match(5uL, MatchMode.SURVIVE, 0.0), field)
        assertEquals(RunSkills.NONE, engine.skills)
    }

    @Test
    fun theSameSeedGivesTheSameBars() {
        fun kinds() = course(engine(), 300).toSortedMap().values.map { it.kind }
        assertEquals(kinds(), kinds())
    }

    @Test
    fun practiceOnOneBar() {
        val plan = HurdlePlan(setOf(BarKind.CONVEYOR), mapOf(BarKind.CONVEYOR to 1), fixedShare = 0.6)
        val engine = GameEngine(Host())
        engine.start(RunMode.Practice(PracticeOptions(), RunSkills(plan)), field, 3uL)
        val bars = course(engine, 60)
        assertEquals(setOf(BarKind.PLAIN, BarKind.CONVEYOR), bars.values.map { it.kind }.toSet())
        assertTrue(bars.values.count { it.kind == BarKind.CONVEYOR } > 10)
    }

    @Test
    fun aNewKindIsReportedOnceARun() {
        val host = Host()
        val engine = engine(host = host)
        engine.testPut(BarKind.CONVEYOR)
        engine.run(0.5)
        assertEquals(listOf(BarKind.CONVEYOR), host.seen)
    }

    @Test
    fun conveyorPushesAndGripHalvesIt() {
        fun drift(skills: RunSkills): Double {
            val engine = engine(skills)
            engine.testPut(BarKind.CONVEYOR)
            val start = engine.ballX
            engine.run(0.5)
            assertTrue(engine.testOnBar)
            return abs(engine.ballX - start)
        }
        val plain = drift(skills())
        assertEquals(42.5, plain, 3.0)
        assertEquals(plain * 0.4, drift(skills(Ability.GRIP)), 2.0)
        assertEquals(plain * 0.7, drift(RunSkills(HurdlePlan.arcade, Handling(levels = mapOf(Ability.GRIP to 5)))), 2.0)
        assertTrue(drift(skills(weight = BallWeight.LIGHT)) > plain + 5)
        assertTrue(drift(skills(weight = BallWeight.HEAVY)) < plain - 5)
    }

    @Test
    fun crumblingBreaksAndLightFeetHoldsIt() {
        fun rideTime(skills: RunSkills): Double {
            val engine = engine(skills)
            engine.testPut(BarKind.CRUMBLING, falling = true)
            var time = 0.0
            var landed = false
            while (time < 3) {
                engine.step(STEP)
                if (engine.testOnBar) { landed = true; time += STEP } else if (landed) break
            }
            assertTrue(landed)
            return time
        }
        assertEquals(0.6, rideTime(skills()), 0.08)
        assertEquals(1.1, rideTime(skills(Ability.LIGHT_FEET)), 0.08)
        assertEquals(0.8, rideTime(RunSkills(HurdlePlan.arcade, Handling(levels = mapOf(Ability.LIGHT_FEET to 4)))), 0.08)
    }

    @Test
    fun hotBurnsAndLightFeetGivesLonger() {
        fun survives(skills: RunSkills, seconds: Double): Boolean {
            val engine = engine(skills)
            engine.testPut(BarKind.HOT)
            engine.run(seconds)
            if (engine.state == RunState.DEAD) assertEquals(BarKind.HOT, engine.deathBar)
            return engine.state == RunState.PLAY
        }
        assertTrue(survives(skills(), 1.7))
        assertFalse(survives(skills(), 2.2))
        assertTrue(survives(skills(Ability.LIGHT_FEET), 3.2))
        assertFalse(survives(skills(Ability.LIGHT_FEET), 3.7))
    }

    @Test
    fun bouncyThrowsTheBallAndSoftLandingStopsIt() {
        fun lands(skills: RunSkills, steering: Boolean): Pair<Boolean, Double> {
            val engine = engine(skills)
            engine.testPut(BarKind.BOUNCY, falling = true)
            if (steering) engine.setMove(MoveInput.RIGHT)
            var up = 0.0
            repeat(30) {
                engine.step(STEP)
                up = minOf(up, engine.testBallVY)
                if (engine.testOnBar) return true to up
            }
            return false to up
        }
        val plain = lands(skills(), steering = false)
        assertFalse(plain.first)
        assertTrue(plain.second < -400)
        assertTrue(lands(skills(Ability.SOFT_LANDING), steering = false).first)
        assertFalse(lands(skills(Ability.SOFT_LANDING), steering = true).first)
        assertTrue(lands(skills(weight = BallWeight.HEAVY), steering = false).second > plain.second)
    }

    @Test
    fun movingBarSwingsSlowerUnderTheBallWithBrake() {
        fun travel(skills: RunSkills): Double {
            val engine = engine(skills)
            val bar = engine.testPut(BarKind.MOVING)
            var last = bar.x
            var total = 0.0
            repeat(60) {
                engine.step(STEP)
                total += abs(bar.x - last)
                last = bar.x
            }
            return total
        }
        val plain = travel(skills())
        assertTrue(plain > 20)
        assertTrue(travel(skills(Ability.BRAKE)) < plain * 0.6)
    }

    @Test
    fun ballWeightChangesSpeedAndPlainBarsFeelAsBefore() {
        fun run(weight: BallWeight): Double {
            val engine = engine(skills(weight = weight))
            engine.testPut(BarKind.PLAIN)
            val start = engine.ballX
            engine.setMove(MoveInput.RIGHT)
            engine.run(0.2)
            return engine.ballX - start
        }
        val standard = run(BallWeight.STANDARD)
        assertEquals(Tuning.MOVE_SPEED * 0.2, standard, 6.0)
        assertEquals(standard * 1.1, run(BallWeight.LIGHT), 2.0)
        assertEquals(standard * 0.9, run(BallWeight.HEAVY), 2.0)
    }

    @Test
    fun fastBurstNeedsFewerRings() {
        assertEquals(50, engine(skills()).burstCost)
        assertEquals(35, engine(skills(Ability.FAST_BURST)).burstCost)
        val half = engine(RunSkills(HurdlePlan.arcade, Handling(levels = mapOf(Ability.FAST_BURST to 5)))).burstCost
        assertTrue(half in 36..49)
    }

    @Test
    fun landingsAndTheBarThatEndedTheRun() {
        val engine = engine()
        engine.testPut(BarKind.CONVEYOR, falling = true)
        engine.run(0.3)
        assertEquals(1, engine.landings[BarKind.CONVEYOR])
        // Carried to the top on it: put down to the conveyor.
        engine.run(20.0)
        assertEquals(RunState.DEAD, engine.state)

        val plain = engine()
        plain.testPut(BarKind.PLAIN)
        plain.run(20.0)
        assertEquals(RunState.DEAD, plain.state)
        assertNull(plain.deathBar)
    }

    // MARK: Bars in matches

    private fun player(title: CareerTitle, tier: Int) = MatchBars.Player(title.ordinal, tier)

    @Test
    fun matchLevelIsTheAverageRoundedDown() {
        // Striker in Gold (2.0) and Veteran in Silver (2.3).
        assertEquals(2, MatchBars.level(listOf(player(CareerTitle.STRIKER, 2), player(CareerTitle.VETERAN, 1))))
        assertEquals(0, MatchBars.level(listOf(player(CareerTitle.NOVICE, 0), player(CareerTitle.NOVICE, 0))))
        assertEquals(5, MatchBars.level(listOf(player(CareerTitle.LEGEND, 5), player(CareerTitle.MASTER, 5))))
        // The Legend season rank is number 6, and counts as the fifth level too.
        assertEquals(5, MatchBars.level(listOf(player(CareerTitle.LEGEND, 6), player(CareerTitle.LEGEND, 6))))
        // Career counts double: (2 × 4 + 0) ÷ 3.
        assertEquals(2, MatchBars.level(listOf(player(CareerTitle.ELITE, 0))))
        val rookie = player(CareerTitle.ROOKIE, 5)
        assertEquals(2, MatchBars.level(listOf(rookie, rookie, rookie, player(CareerTitle.ELITE, 5))))
    }

    @Test
    fun matchLevelIsAtMostOneAboveTheLowestPlayer() {
        assertEquals(1, MatchBars.level(listOf(player(CareerTitle.NOVICE, 0), player(CareerTitle.MASTER, 2))))
        assertEquals(1, MatchBars.level(listOf(player(CareerTitle.ROOKIE, 0), player(CareerTitle.LEGEND, 5))))
    }

    @Test
    fun aMatchWithAnOlderVersionIsPlain() {
        assertEquals(0, MatchBars.level(listOf(player(CareerTitle.MASTER, 5), null)))
        assertEquals(0, MatchBars.level(emptyList()))
    }

    @Test
    fun matchLevelsAddBarsInTheCareersOrder() {
        assertEquals(emptySet<BarKind>(), HurdlePlan.match(0, MatchMode.SURVIVE).allowed)
        assertEquals(setOf(BarKind.MOVING), HurdlePlan.match(1, MatchMode.SURVIVE).allowed)
        assertEquals(
            setOf(BarKind.MOVING, BarKind.CRUMBLING, BarKind.CONVEYOR, BarKind.ICE),
            HurdlePlan.match(3, MatchMode.BARS_100).allowed,
        )
        assertEquals(8, HurdlePlan.match(5, MatchMode.TAG_TEAM).allowed.size)
        assertEquals(8, HurdlePlan.match(9, MatchMode.TAG_TEAM).allowed.size)
        assertFalse(BarKind.BOUNCY in HurdlePlan.match(5, MatchMode.LOW_GROUND).allowed)
        assertEquals(
            setOf(BarKind.MOVING, BarKind.CRUMBLING, BarKind.CONVEYOR, BarKind.ICE, BarKind.BOUNCY),
            HurdlePlan.match(5, MatchMode.SUDDEN_DEATH).allowed,
        )
        assertNull(MatchBars.summary(0, MatchMode.SURVIVE))
        assertEquals("Moving, Crumbling", MatchBars.summary(2, MatchMode.SURVIVE))
    }

    @Test
    fun matchBarsArriveByDistance() {
        val plan = HurdlePlan.match(5, MatchMode.SURVIVE)
        assertEquals(emptyList<BarKind>(), plan.kinds(1))
        assertEquals(listOf(BarKind.MOVING), plan.kinds(2))
        assertEquals(setOf(BarKind.MOVING, BarKind.CRUMBLING, BarKind.CONVEYOR), plan.kinds(3).toSet())
        assertEquals(8, plan.kinds(5).size)
        assertEquals(0.0, plan.share(1), 0.001)
        assertEquals(0.10, plan.share(2), 0.001)
        assertEquals(0.25, plan.share(5), 0.001)
        assertEquals(0.25, plan.share(40), 0.001)
        assertEquals(0.10, HurdlePlan.match(1, MatchMode.SURVIVE).share(40), 0.001)
    }

    @Test
    fun aMatchGetsItsSpecialBarsFromTheSeed() {
        fun match(bars: Int, field: FieldSize) =
            GameEngine(Host()).also { it.start(RunMode.Match(77uL, MatchMode.SURVIVE, 0.0, bars), field) }
        val mine = course(match(5, field), 200).mapValues { it.value.kind }
        // Another phone, another screen: the same bars.
        val theirs = course(match(5, FieldSize(480.0, 1000.0)), 200).mapValues { it.value.kind }
        assertTrue(mine.size > 180)
        for (index in mine.keys.intersect(theirs.keys)) assertEquals("bar $index", mine[index], theirs[index])
        for (index in 0 until 20) assertEquals("bar $index", BarKind.PLAIN, mine[index])
        for ((index, kind) in mine) if (kind != BarKind.PLAIN) {
            assertEquals("a plain bar sits under every special one", 1, index % 2)
            assertTrue("$kind at bar $index", index / 20 + 1 >= kind.matchStart)
        }
        assertTrue(mine.values.toSet().size >= 5)
        // A plain match, and one from an older captain, has none.
        assertEquals(setOf(BarKind.PLAIN), course(match(0, field), 200).values.map { it.kind }.toSet())
    }
}
