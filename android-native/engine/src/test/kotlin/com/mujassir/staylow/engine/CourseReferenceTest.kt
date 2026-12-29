package com.mujassir.staylow.engine

import java.io.File
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.double
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** Checks the course against numbers printed by the iPhone code. */
class CourseReferenceTest {
    private val reference: JsonObject =
        Json.parseToJsonElement(File(System.getProperty("reference.dir"), "course-reference.json").readText()).jsonObject

    private fun JsonObject.number(key: String) = getValue(key).jsonPrimitive.double
    private fun JsonObject.text(key: String) = getValue(key).jsonPrimitive.content

    @Test
    fun generatorStartsLikeTheIPhones() {
        val rng = CourseRandom(0uL)
        val expected = reference.getValue("splitMixSeed0First3").jsonArray.map { it.jsonPrimitive.content }
        assertEquals(3, expected.size)
        for (value in expected) assertEquals(value.removePrefix("0x").toULong(16), rng.next())
    }

    @Test
    fun everyReferenceRollMatches() {
        val rolls = reference.getValue("rolls").jsonArray.map { it.jsonObject }
        assertEquals(24, rolls.size)
        for (r in rolls) {
            val got = Course.rolls(r.text("seed").toULong(), r.getValue("bar").jsonPrimitive.int)
            val expected = BarRolls(
                r.number("width"), r.number("x"), r.number("gap"), r.number("rings"), r.number("gem"),
                r.number("magnet"), r.number("slowdown"), r.number("hurdle"), r.number("side"),
            )
            // `pick` (Arcade hurdles) is drawn after these and isn't in the reference: the older rolls must not move.
            assertEquals("$r", expected, got.copy(pick = expected.pick))
        }
    }

    @Test
    fun everyLevelMatches() {
        val levels = reference.getValue("levels").jsonArray.map { it.jsonObject }
        assertEquals(LevelMap.LEVEL_COUNT, levels.size)
        for (r in levels) {
            val level = LevelMap.level(r.getValue("level").jsonPrimitive.int)
            val name = "level ${level.number}"
            assertEquals(name, r.getValue("zone").jsonPrimitive.int, level.zone)
            assertEquals(name, r.getValue("goalBars").jsonPrimitive.int, level.goalBars)
            assertEquals(name, r.text("seed").toULong(), level.seed)
            assertEquals(name, r.number("startSpeed"), level.startSpeed, 1e-6)
            assertEquals(name, r.number("speedRamp"), level.speedRamp, 1e-6)
            assertEquals(name, r.number("maxSpeed"), level.maxSpeed, 1e-6)
            assertEquals(name, r.number("minBarWidth"), level.minBarWidth, 1e-6)
            assertEquals(name, r.number("maxBarWidth"), level.maxBarWidth, 1e-6)
            assertEquals(name, r.getValue("magnets").jsonPrimitive.boolean, level.magnets)
            assertEquals(name, r.getValue("slowdowns").jsonPrimitive.boolean, level.slowdowns)
            assertEquals(name, r.getValue("gems").jsonPrimitive.boolean, level.gems)
            assertEquals(name, r.getValue("threeStarPercent").jsonPrimitive.int, StarRating.threeStarPercent(level.number))
            val hurdles = r.getValue("hurdles").jsonObject
            assertEquals(name, hurdles.keys, level.hurdles.keys.map { it.name.lowercase() }.toSet())
            for ((hurdle, chance) in level.hurdles) assertEquals(name, hurdles.number(hurdle.name.lowercase()), chance, 1e-6)
        }
    }

    @Test
    fun everyBarOfEveryLevelHasTheSameHurdle() {
        var bars = 0
        for (r in reference.getValue("levels").jsonArray.map { it.jsonObject }) {
            val level = LevelMap.level(r.getValue("level").jsonPrimitive.int)
            val expected = r.getValue("courseHurdles").jsonArray.map { it.jsonPrimitive.content }
            val got = (0 until level.goalBars).map {
                LevelMap.pick(level.hurdles, Course.rolls(level.seed, it).hurdle)?.name?.lowercase() ?: "plain"
            }
            assertEquals("level ${level.number}", expected, got)
            bars += got.size
        }
        assertTrue(bars > 5000)
    }

    @Test
    fun rollsDependOnlyOnSeedAndPlace() {
        assertEquals(Course.rolls(42uL, 30), Course.rolls(42uL, 30))
        assertNotEquals((0..<50).map { Course.rolls(1uL, it) }, (0..<50).map { Course.rolls(2uL, it) })
        repeat(500) {
            val r = Course.rolls(7uL, it)
            for (v in listOf(r.width, r.x, r.gap, r.rings, r.gem, r.magnet, r.slowdown, r.hurdle, r.side)) {
                assertTrue(v >= 0 && v < 1)
            }
        }
    }

    @Test
    fun newSeedsSurviveJson() = repeat(200) { assertTrue(Course.newSeed() < (1uL shl 53)) }

    @Test
    fun matchDifficultyRampsWithBarIndex() {
        assertEquals(0.0, Course.matchDifficulty(0), 0.0)
        assertEquals(0.0, Course.matchDifficulty(Course.START_BARS), 0.0)
        assertEquals(1.0, Course.matchDifficulty(10_000), 0.0)
    }
}
