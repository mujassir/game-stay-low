package com.mujassir.staylow.progression

import com.mujassir.staylow.engine.Board
import com.mujassir.staylow.engine.LevelMap
import com.mujassir.staylow.engine.PlayDelta
import java.time.LocalDate
import kotlin.random.Random
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

private const val T0 = 1_800_000_000_000L
private const val MINUTE = 60_000L

/** Ported from StayLowTests/HeartsTests.swift. */
class HeartsTest {
    private fun spent(times: Int, at: Long = T0): Hearts = (1..times).fold(Hearts()) { h, _ -> h.spent(at)!! }

    @Test
    fun startsFull() {
        assertTrue(Hearts().isFull)
        assertEquals(5, Hearts().count)
        assertNull(Hearts().untilNext(T0))
    }

    @Test
    fun spendingStartsTheTimerOnce() {
        val one = Hearts().spent(T0)!!
        assertEquals(Hearts(4, T0), one)
        assertEquals(20 * MINUTE, one.untilNext(T0))
        assertEquals(Hearts(3, T0), one.spent(T0 + 5 * MINUTE))
    }

    @Test
    fun cannotSpendWithNoneLeft() = assertNull(spent(5).spent(T0))

    @Test
    fun heartsComeBackOverTime() {
        val none = spent(5)
        assertEquals(0, none.settled(T0 + 19 * MINUTE).count)
        assertEquals(1, none.settled(T0 + 20 * MINUTE).count)
        assertEquals(Hearts(), none.settled(T0 + 100 * MINUTE))
        assertEquals(Hearts(), none.settled(T0 + 1_000 * MINUTE))
        assertEquals(Hearts(), none.settled(T0 + 5_000L * 365 * 24 * 60 * MINUTE))
    }

    @Test
    fun knowsWhenEveryHeartIsBack() {
        assertNull(Hearts().fullAt(T0))
        assertEquals(T0 + 100 * MINUTE, spent(5).fullAt(T0))
        assertEquals("The same however late it's asked", T0 + 100 * MINUTE, spent(5).fullAt(T0 + 50 * MINUTE))
        assertNull(spent(5).fullAt(T0 + 100 * MINUTE))
        assertEquals(T0 + 20 * MINUTE, spent(1).fullAt(T0))
    }

    @Test
    fun offersNotificationsTwiceAWeekApart() {
        val week = 7 * 24 * 60 * MINUTE
        assertTrue(NotifyState().mayOffer(T0))
        assertFalse(NotifyState(offers = 1, offeredAt = T0).mayOffer(T0 + week - 1))
        assertTrue(NotifyState(offers = 1, offeredAt = T0).mayOffer(T0 + week))
        assertFalse(NotifyState(offers = 2, offeredAt = T0).mayOffer(T0 + 9 * week))
    }

    @Test
    fun partOfARefillCarriesOver() {
        val h = spent(3).settled(T0 + 30 * MINUTE)
        assertEquals(Hearts(3, T0 + 20 * MINUTE), h)
        assertEquals(10 * MINUTE, h.untilNext(T0 + 30 * MINUTE))
    }

    @Test
    fun clockMovedBackGivesNothing() {
        val h = spent(2).settled(T0 - 5 * MINUTE)
        assertEquals(Hearts(3, T0), h)
        assertEquals(Hearts(3, T0), h.settled(T0 + MINUTE))
    }

    @Test
    fun timerFarInTheFutureMovesToNow() =
        assertEquals(Hearts(4, T0 - 60 * MINUTE), spent(1).settled(T0 - 60 * MINUTE))

    @Test
    fun refundKeepsTheTimerUntilFull() {
        assertEquals(Hearts(4, T0), spent(2).refunded(T0 + 5 * MINUTE))
        assertEquals(Hearts(), spent(1).refunded(T0 + MINUTE))
        assertEquals(Hearts(), Hearts().refunded(T0))
    }

    @Test
    fun whichLevelsCostAHeart() {
        val fresh = MapProgress()
        assertFalse(Hearts.costs(1, fresh))
        assertFalse(Hearts.costs(20, fresh))
        assertTrue(Hearts.costs(21, fresh))
        assertTrue(Hearts.costs(25, fresh))
        val passed = fresh.withPass(21, 1, 0.2, false)
        assertFalse(Hearts.costs(21, passed))
        assertTrue(Hearts.costs(22, passed))
    }
}

class MapProgressTest {
    private fun passed(levels: IntRange, stars: (Int) -> Int) =
        levels.fold(MapProgress()) { map, n -> map.withPass(n, stars(n), 0.5, false) }

    @Test
    fun zonesNeedEveryLevelAndEnoughStars() {
        val twoEach = passed(1..20) { 2 }
        assertFalse(twoEach.isZoneOpen(2))
        assertEquals("the last open level", 20, twoEach.currentLevel)
        val enough = passed(1..20) { if (it <= 5) 3 else 2 }
        assertEquals(45, enough.totalStars)
        assertTrue(enough.isZoneOpen(2))
        assertEquals(21, enough.currentLevel)
        assertTrue(enough.isUnlocked(21))
        assertFalse(enough.isUnlocked(22))
        val gap = passed(2..20) { 3 }
        assertFalse(gap.isZoneOpen(2))
        assertEquals(1, gap.currentLevel)
    }

    @Test
    fun aWorseReplayKeepsTheBest() {
        val map = MapProgress().withPass(3, 3, 0.9, false).withPass(3, 1, 0.1, false)
        assertEquals(LevelRecord(3, 0.9, 2), map.record(3))
    }

    @Test
    fun titles() {
        assertNull(passed(1..115) { 3 }.title)
        assertEquals(MapTitle.CHAMPION, passed(1..116) { 2 }.title)
        assertEquals(MapTitle.LEGEND, passed(1..116) { 3 }.title)
        assertEquals(LevelMap.MAX_STARS, passed(1..116) { 3 }.totalStars)
    }

    @Test
    fun mergeKeepsTheBestOfEach() {
        val a = MapProgress().withPass(1, 1, 0.9, false).withPass(25, 3, 1.0, true)
        val b = MapProgress().withPass(1, 3, 0.7, false).withPass(2, 2, 0.5, false)
        val merged = a.merged(b)
        assertEquals(merged, b.merged(a))
        assertEquals(LevelRecord(3, 0.9, 1), merged.record(1))
        assertEquals(2, merged.stars(2))
        assertEquals(setOf(25), merged.bonusPaid)
    }
}

class EconomyTest {
    @Test
    fun resumePrices() {
        assertEquals(ResumePrice(ResumeTier.RINGS, 250), Economy.resumePrice(0, 0))
        assertEquals(1_000, Economy.resumePrice(2, 2).cost)
        assertEquals(ResumePrice(ResumeTier.INTRO_GEMS, 5), Economy.resumePrice(5, 3))
        assertEquals(ResumeTier.INTRO_GEMS, Economy.resumePrice(6, 0).tier)
        assertEquals(ResumePrice(ResumeTier.GEMS, 10), Economy.resumePrice(7, 0))
        assertEquals(40, Economy.resumePrice(20, 2).cost)
        assertTrue(Economy.resumePrice(20, 500).cost > 0)
    }

    @Test
    fun forgeBatches() {
        assertEquals(10, Economy.forgeGems(1, hot = true))
        assertEquals(30, Economy.forgeGems(5, hot = true))
        assertEquals(25, Economy.forgeGems(5, hot = false))
    }

    @Test
    fun ringResumesLeft() {
        assertEquals(0, Economy.ringResumes(249, 0))
        assertEquals(2, Economy.ringResumes(750, 0))
        assertEquals(1, Economy.ringResumes(100_000, 4))
        assertEquals(0, Economy.ringResumes(100_000, 5))
    }

    @Test
    fun dailyStreak() {
        assertEquals(DailyClaim(1), DailyStreak.nextClaim(0, null))
        assertNull(DailyStreak.nextClaim(3, 0))
        assertNull(DailyStreak.nextClaim(3, -2))
        assertEquals(DailyClaim(4), DailyStreak.nextClaim(3, 1))
        assertEquals(DailyClaim(4, 1), DailyStreak.nextClaim(3, 2))
        assertEquals(10, DailyStreak.nextClaim(3, 3)!!.keepGems)
        assertEquals("too many missed", DailyClaim(1), DailyStreak.nextClaim(3, 4))
        assertEquals("a finished week", DailyClaim(1), DailyStreak.nextClaim(7, 1))
        assertEquals(1_250, DailyClaim(7).rings)
    }

    @Test
    fun times() {
        assertEquals("30 min", TimePass.durationText(30 * MINUTE))
        assertEquals("1 hour", TimePass.durationText(TimePass.HOUR))
        assertEquals("1 day", TimePass.durationText(TimePass.DAY))
        assertEquals("7 days", TimePass.durationText(7 * TimePass.DAY))
        assertEquals("1 min", TimePass.remainingText(1))
        assertEquals("42 min", TimePass.remainingText(41 * MINUTE + 1))
        assertEquals("3 h 20 min", TimePass.remainingText(200 * MINUTE))
        assertEquals("2 d 4 h", TimePass.remainingText(52 * TimePass.HOUR))
    }
}

class MissionsTest {
    private val monday = LocalDate.of(2026, 12, 21)
    private fun mission(id: String) = Mission.all.single { it.id == id }

    @Test
    fun theWholeList() {
        assertEquals(4, Mission.list(Period.DAILY).size)
        assertEquals(5, Mission.list(Period.WEEKLY).size)
        assertEquals(27, MissionGroup.entries.sumOf { Mission.list(it).size })
        assertEquals(Mission.all.size, Mission.all.map { it.id }.toSet().size)
        assertTrue(Mission.all.all { (it.rings > 0) != (it.gems > 0) })
    }

    @Test
    fun daysAndWeeksStartOver() {
        var m = Missions(monday).recorded(PlayDelta(seconds = 70.0, rounds = 1), monday)
        assertTrue(m.canClaim(mission("d.play1m"), monday))
        m = m.claimed(mission("d.play1m"), monday)!!
        assertNull(m.claimed(mission("d.play1m"), monday))
        val sunday = monday.plusDays(6)
        val next = m.rolled(sunday)
        assertEquals(0, next.value(mission("d.play1m"), sunday))
        assertEquals("the same week", 70, next.value(mission("w.play30m"), sunday))
        assertEquals(0, m.rolled(monday.plusDays(7)).value(mission("w.play30m"), monday.plusDays(7)))
        assertEquals("a clock moved back reopens nothing", next, next.rolled(monday))
    }

    @Test
    fun beatYourMaxLevel() {
        val m = Missions(monday).recorded(PlayDelta(rounds = 1, level = 6), monday)
        val tuesday = monday.plusDays(1)
        val daily = mission("d.nextMax")
        val rolled = m.rolled(tuesday)
        assertEquals(7, rolled.target(daily))
        val beaten = rolled.recorded(PlayDelta(rounds = 1, level = 8), tuesday)
        assertEquals("a new best doesn't move today's target", 7, beaten.target(daily))
        assertTrue(beaten.canClaim(daily, tuesday))
        assertEquals("at least level 2", 2, Missions(monday).target(daily))
    }

    @Test
    fun beatingTheWeeksBestCountsOncePerRun() {
        val weekly = mission("w.beatMax2")
        var m = Missions(monday).recorded(PlayDelta(rounds = 1, level = 3), monday)
        m = m.recorded(PlayDelta(level = 5), monday)
        assertEquals(1, m.value(weekly, monday))
        m = m.recorded(PlayDelta(rounds = 1, level = 1), monday)
        assertEquals(2, m.value(weekly, monday))
    }

    @Test
    fun daysInARowAndPlayDays() {
        var m = Missions(monday)
        for (offset in listOf(0L, 1L, 3L, 4L, 5L)) {
            m = m.recorded(PlayDelta(seconds = 1.0), monday.plusDays(offset))
            m = m.recorded(PlayDelta(seconds = 1.0), monday.plusDays(offset))
        }
        assertEquals(3, m.value(mission("w.days4"), monday.plusDays(5)))
        assertEquals(5, m.playDays)
        assertEquals(15, m.value(mission("o.installed15"), monday.plusDays(40)))
        assertEquals(2, Missions.longestRun(setOf("2026-12-31", "2027-01-01")))
    }

    @Test
    fun aRoundStartedWithoutPlayTimeIsNotAPlayDay() {
        val m = Missions(monday).recorded(PlayDelta(rounds = 1), monday)
        assertEquals(0, m.playDays)
        assertEquals(1, m.value(mission("w.rounds25"), monday))
    }

    @Test
    fun mergeTakesTheNewerDay() {
        val a = Missions(monday).recorded(PlayDelta(seconds = 100.0, rounds = 3), monday)
            .claimed(mission("d.play1m"), monday)!!
        val b = Missions(monday.plusDays(1)).recorded(PlayDelta(seconds = 10.0, rounds = 5), monday.plusDays(1))
        val merged = a.merged(b)
        assertEquals(merged, b.merged(a))
        assertEquals(b.daily, merged.daily)
        assertEquals(5, merged.overall.rounds)
        assertEquals(monday.toString(), merged.installDay)
    }
}

/** Ported from StayLowTests/AchievementRulesTests.swift. */
class AchievementTest {
    @Test
    fun thresholds() {
        assertEquals(16, Achievement.entries.size)
        assertEquals(emptyList<Achievement>(), Achievement.earned(mapOf(Board.SURVIVAL to 29)))
        assertEquals(
            listOf(Achievement.SURVIVE_30, Achievement.SURVIVE_60),
            Achievement.earned(mapOf(Board.SURVIVAL to 119)),
        )
        assertEquals(
            Achievement.entries,
            Achievement.earned(
                mapOf(
                    Board.SURVIVAL to 120, Board.GAMES_PLAYED to 1_000, Board.CHAIN_LEAP to 10,
                    Board.BIGGEST_DROP to 10_000, Board.SPRINT_60 to 25_000, Board.HIGH_SCORE to 1_000_000,
                    Board.RINGS_RUN to 1_000, Board.ONE_LIFE to 250_000,
                ),
            ),
        )
        assertTrue(Achievement.entries.filter { it.incremental }.all { it.board == Board.GAMES_PLAYED })
    }
}

/** Two devices must reach the same save, whichever merges first and however often. */
class MergeTest {
    private val day = LocalDate.of(2026, 12, 21)

    private fun random(r: Random, install: String): SavedProgress {
        val today = day.plusDays(r.nextLong(10))
        var missions = Missions(today)
        repeat(3) { missions = missions.recorded(PlayDelta(r.nextDouble() * 90, 1, r.nextInt(99), level = r.nextInt(9)), today) }
        val shop = ShopCounter.entries.fold(ShopState()) { s, c -> s.counted(install, c, r.nextInt(5)) }
        return SavedProgress(
            wallets = mapOf(install to Wallet(r.nextInt(999), r.nextInt(99), r.nextInt(99), r.nextInt(9))),
            topRuns = SavedProgress.ranked(List(8) { TopRun("$install$it", r.nextInt(1, 6), 1, r.nextLong(3)) }),
            resumesEver = r.nextInt(9),
            boardBests = mapOf(Board.entries.random(r) to r.nextInt(1, 99)),
            giftDay = today.toString(),
            giftStreak = r.nextInt(1, 8),
            giftIsPlaceholder = r.nextBoolean(),
            map = MapProgress().withPass(r.nextInt(1, 5), r.nextInt(1, 4), r.nextDouble(), false),
            missions = missions,
            shop = shop.copy(
                lookEnds = mapOf(Look.entries.random(r) to r.nextLong(99)),
                choices = ShopChoices(autoBurst = r.nextBoolean(), updatedAt = r.nextLong(2), updatedBy = install),
            ),
            settings = Settings(music = r.nextBoolean(), updatedAt = r.nextLong(2), updatedBy = install),
            lastPlayed = if (r.nextBoolean()) LastPlayed(PlayMode.entries.random(r), r.nextLong(2), install) else null,
        )
    }

    @Test
    fun mergingIsTheSameFromEitherSide() {
        val r = Random(7)
        repeat(300) {
            val a = random(r, "a")
            val b = random(r, "b")
            val merged = a.merged(b)
            assertEquals(merged, b.merged(a))
            assertEquals("again changes nothing", merged, merged.merged(b))
            assertEquals(a, a.merged(a))
            val c = random(r, "c")
            assertEquals(a.merged(b).merged(c), a.merged(b.merged(c)))
        }
    }

    @Test
    fun balancesAddUpAndNeverCountTwice() {
        val a = SavedProgress(missions = Missions(day), wallets = mapOf("a" to Wallet(ringsEarned = 500, ringsSpent = 100)))
        val b = SavedProgress(missions = Missions(day), wallets = mapOf("a" to Wallet(ringsEarned = 300), "b" to Wallet(ringsEarned = 50)))
        assertEquals(450, a.merged(b).rings)
        assertEquals(450, a.merged(b).merged(a).rings)
    }

    @Test
    fun aRealStreakBeatsANewInstallsPlaceholder() {
        val real = SavedProgress(missions = Missions(day), giftDay = "2026-12-20", giftStreak = 5)
        val fresh = SavedProgress(missions = Missions(day), giftDay = "2026-12-21", giftStreak = 1, giftIsPlaceholder = true)
        assertEquals(5, fresh.merged(real).giftStreak)
        assertFalse(fresh.merged(real).giftIsPlaceholder)
        assertNotNull(real.merged(fresh).giftDay)
    }
}
