package com.mujassir.staylow.engine

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class LevelMapTest {
    @Test
    fun levelsInTenZones() {
        assertEquals((1..116).toList(), LevelMap.levels.map { it.number })
        assertEquals(10, LevelMap.zones.size)
        assertEquals(101..116, LevelMap.zone(10).levels)
        assertEquals(1..20, LevelMap.zone(1).levels)
        assertEquals(21..30, LevelMap.zone(2).levels)
        assertEquals(91..100, LevelMap.zone(9).levels)
        assertEquals(348, LevelMap.MAX_STARS)
        for (zone in LevelMap.zones) for (n in zone.levels) assertEquals(zone.number, LevelMap.zoneNumber(n))
    }

    @Test
    fun sixteenBossesThenBossRush() {
        val bosses = LevelMap.levels.filter { it.isBoss }.map { it.number }
        assertEquals((25..100 step 5) + (101..116), bosses)
        assertEquals(1, LevelMap.level(25).boss)
        assertEquals(16, LevelMap.level(100).boss)
        for (n in 25..100 step 5) assertTrue(LevelMap.level(n).goalBars > LevelMap.level(n - 1).goalBars)
    }

    @Test
    fun barCounts() {
        val expected = mapOf(1 to 15, 5 to 20, 6 to 30, 20 to 53, 25 to 68, 99 to 74, 100 to 111, 101 to 89, 116 to 161)
        for ((n, bars) in expected) assertEquals("level $n", bars, LevelMap.level(n).goalBars)
    }

    @Test
    fun bonusGemsStartAtFiveAndGrowByTwo() {
        assertEquals(5, LevelMap.bonusGems(1))
        assertEquals(35, LevelMap.bonusGems(16))
        assertEquals(320, (1..16).sumOf(LevelMap::bonusGems))
    }

    @Test
    fun eachZoneBringsOneHurdleAtItsMidBoss() {
        assertTrue(LevelMap.levels.take(20).all { it.hurdles.isEmpty() && it.newHurdle == null })
        assertEquals(LevelMap.hurdleOrder, LevelMap.levels.mapNotNull { it.newHurdle })
        LevelMap.hurdleOrder.forEachIndexed { i, hurdle ->
            assertEquals(hurdle, LevelMap.level(25 + i * 10).newHurdle)
            for (n in 21..<25 + i * 10) assertNull(LevelMap.level(n).hurdles[hurdle])
        }
        assertEquals(8, LevelMap.level(100).hurdles.size)
        for (level in LevelMap.levels) assertTrue(level.hurdles.values.sum() <= 0.85 + 1e-9)
    }

    @Test
    fun pickFollowsTheMix() {
        val mix = mapOf(Hurdle.SIDE to 0.2, Hurdle.ICY to 0.3)
        assertEquals(Hurdle.SIDE, LevelMap.pick(mix, 0.1))
        assertEquals(Hurdle.ICY, LevelMap.pick(mix, 0.4))
        assertNull(LevelMap.pick(mix, 0.6))
        assertNull(LevelMap.pick(emptyMap(), 0.0))
    }

    @Test
    fun bossRushReplaysEveryBossFasterAndLonger() {
        LevelMap.rematches.forEachIndexed { i, original ->
            val rematch = LevelMap.level(101 + i)
            val boss = LevelMap.level(original)
            assertEquals(original, rematch.rematchOf)
            assertEquals(17 + i, rematch.boss)
            assertEquals(10, rematch.zone)
            assertEquals(boss.seed, rematch.seed)
            assertEquals(boss.hurdles, rematch.hurdles)
            assertNull(rematch.newHurdle)
            assertEquals(boss.startSpeed * (1.2 + 0.01 * i), rematch.startSpeed, 1e-6)
            assertEquals(boss.maxSpeed * (1.2 + 0.01 * i), rematch.maxSpeed, 1e-6)
        }
        assertEquals(0.35, LevelMap.level(116).extraSpeed, 1e-9)
        assertEquals(0.08, LevelMap.level(101).sawShare, 1e-9)
        assertEquals(0.15, LevelMap.level(116).sawShare, 1e-9)
        assertTrue((1..100).all { LevelMap.level(it).sawShare == 0.0 })
        assertEquals(0.45, LevelMap.level(116).extraBars, 1e-9)
    }

    @Test
    fun noSlowdownsOnTheMap() = assertTrue(LevelMap.levels.none { it.slowdowns })

    // Stars

    @Test
    fun starThresholds() {
        assertEquals(1, StarRating.stars(1, 0.49, usedResume = false))
        assertEquals(2, StarRating.stars(1, 0.5, usedResume = false))
        assertEquals(2, StarRating.stars(1, 0.59, usedResume = false))
        assertEquals(3, StarRating.stars(1, 0.6, usedResume = false))
        assertEquals(2, StarRating.stars(1, 0.9, usedResume = true))
        assertEquals(1, StarRating.stars(1, 0.3, usedResume = true))
        assertEquals(2, StarRating.stars(12, 0.69, usedResume = false))
        assertEquals(3, StarRating.stars(12, 0.7, usedResume = false))
        assertEquals(2, StarRating.stars(30, 0.7, usedResume = false))
        assertEquals(2, StarRating.stars(1, 0.9, usedResume = false, goalMet = false))
    }

    @Test
    fun threeStarShareRisesWithLevel() {
        val expected = mapOf(5 to 60, 6 to 65, 10 to 65, 11 to 70, 20 to 70, 21 to 75, 100 to 75)
        for ((n, percent) in expected) assertEquals(percent, StarRating.threeStarPercent(n))
    }

    @Test
    fun ringShare() {
        assertEquals(0.6, StarRating.share(30, 50), 0.0)
        assertEquals(1.0, StarRating.share(0, 0), 0.0)
        assertEquals(1.0, StarRating.share(60, 50), 0.0)
        // 20 collected and 20 left on skipped bars: 30 of 50.
        assertEquals(0.6, StarRating.share(20, 50, skipped = 20), 1e-9)
        assertEquals(2, StarRating.stars(1, StarRating.share(0, 50, skipped = 50), usedResume = false))
    }

    @Test
    fun missedReasonNamesWhatWasMissing() {
        assertNull(StarRating.missedReason(1, 0.7, usedResume = false))
        assertEquals("★★ needs 50% of the rings: you got 42%", StarRating.missedReason(1, 0.42, usedResume = false))
        assertEquals("★★★ needs 60% of the rings: you got 55%", StarRating.missedReason(1, 0.55, usedResume = false))
        assertEquals("★★★ needs 75% of the rings: you got 72%", StarRating.missedReason(30, 0.72, usedResume = false))
        assertEquals("★★★ needs no resume: you resumed", StarRating.missedReason(1, 0.7, usedResume = true))
        assertEquals(
            "★★★ needs a 5x combo and a 3x combo: your best was 4x",
            StarRating.missedReason(1, 0.7, false, StarGoal.Combos(listOf(5, 3)), LevelFeats(combos = listOf(4))),
        )
        assertEquals(
            "★★★ needs landing on 5 icy bars: you landed on 4",
            StarRating.missedReason(39, 0.8, false, StarGoal.LandOn(Hurdle.ICY, 5), LevelFeats(landings = mapOf(Hurdle.ICY to 4))),
        )
    }

    @Test
    fun missingStarSaysWhatToTry() {
        fun missing(share: Double, resume: Boolean = false, goal: StarGoal? = null) = StarRating.missing(30, share, resume, goal)
        assertNull(missing(0.8))
        assertEquals(StarRating.Missing.Rings(50), missing(0.4))
        assertEquals(StarRating.Missing.Rings(75), missing(0.6, resume = true))
        assertEquals(StarRating.Missing.NoResume, missing(0.8, resume = true))
        assertEquals("5x + 3x combos", missing(0.8, goal = StarGoal.Combos(listOf(3, 5)))?.text)
        assertEquals("land on 5 icy bars", StarGoal.LandOn(Hurdle.ICY, 5).short)
        assertEquals("75% of the rings", StarRating.Missing.Rings(75).text)
    }

    // Goals

    @Test
    fun goalsSitBeforeEachBoss() {
        assertEquals(StarGoal.Combos(listOf(2)), LevelMap.level(5).starGoal)
        assertNull(LevelMap.level(6).starGoal)
        for (boss in 25..100 step 5) {
            assertNotNull(LevelMap.level(boss - 1).starGoal)
            assertNull(LevelMap.level(boss).starGoal)
        }
        for (zone in 2..8) {
            val level = LevelMap.level(zone * 10 + 9)
            assertEquals(LevelMap.zone(zone).hurdle, (level.starGoal as StarGoal.LandOn).hurdle)
        }
    }

    @Test
    fun comboGoals() {
        fun feats(vararg combos: Int) = LevelFeats(combos = combos.toList())
        assertFalse(StarGoal.Combos(listOf(3)).isMet(feats(2, 2)))
        assertTrue(StarGoal.Combos(listOf(3)).isMet(feats(2, 4)))
        assertFalse(StarGoal.Combos(listOf(5, 3)).isMet(feats(5)))
        assertFalse(StarGoal.Combos(listOf(5, 3)).isMet(feats(4, 4)))
        assertTrue(StarGoal.Combos(listOf(5, 3)).isMet(feats(3, 2, 6)))
    }

    @Test
    fun otherGoals() {
        assertTrue(StarGoal.StayLow.isMet(LevelFeats()))
        assertTrue(StarGoal.StayLow.isLost(LevelFeats(wentHigh = true)))
        val f = LevelFeats(combos = listOf(4, 3, 2), lowCombos = listOf(3), fullBars = 3, landings = mapOf(Hurdle.ICY to 4, Hurdle.SIDE to 3))
        assertTrue(StarGoal.LowCombo(3).isMet(f))
        assertFalse(StarGoal.LowCombo(4).isMet(f))
        assertTrue(StarGoal.CombosOf(3, 2).isMet(f))
        assertEquals("2x+ 3/3", StarGoal.CombosOf(3, 2).chip(f))
        assertEquals("Full 3/4", StarGoal.FullBars(4).chip(f))
        assertEquals("Icy 4/5", StarGoal.LandOn(Hurdle.ICY, 5).chip(f))
        assertEquals("landing on 5 icy bars", StarGoal.LandOn(Hurdle.ICY, 5).text)
        assertTrue(StarGoal.LandOn(null, 7).isMet(f))
    }

    // Rewards

    @Test
    fun rewards() {
        fun reward(level: Int, stars: Int, previous: Int, first: Boolean, rings: Int, gems: Int) =
            LevelReward.compute(LevelMap.level(level), stars, previous, first, rings, gems)
        assertEquals(LevelReward(newStarRings = 20), reward(7, 3, 1, false, 40, 2))
        assertEquals(LevelReward(extraRings = 40, extraGems = 3, newStarRings = 20), reward(25, 2, 0, true, 40, 3))
        assertFalse(reward(30, 1, 0, true, 40, 3).doubled)
        assertEquals(9, reward(35, 3, 0, true, 10, 0).bonusGems)
        assertEquals(0, reward(35, 3, 2, false, 10, 0).bonusGems)
        assertEquals(10, reward(35, 3, 2, false, 10, 0).extraRings)
    }
}
