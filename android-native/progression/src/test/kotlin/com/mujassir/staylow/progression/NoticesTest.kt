package com.mujassir.staylow.progression

import com.mujassir.staylow.engine.CareerTitle
import java.time.ZoneOffset
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Ported from StayLowTests/NoticesTests.swift: the notification list's Earlier part keeps the same things on both phones. */
class NoticesTest {
    private val start = 1_800_000_000_000L
    private val medal = SeasonMedal("2027-01", SeasonTier.SILVER, 0, 0, 0, 0)

    private fun friend(id: String) = NoticePlayer(id, "Player $id", null)

    @Test
    fun newestFirstAndOnePerSubject() {
        val log = NoticeLog()
            .adding(Notice.missedInvite("AAA111", "Sara", null, start), start)
            .adding(Notice.friends("BBB222", "Omar", null, start + 60_000), start + 60_000)
            .adding(Notice.missedInvite("AAA111", "Sara", null, start + 120_000), start + 120_000)
        assertEquals(listOf("missed AAA111", "friends BBB222"), log.list.map { it.id })
        assertEquals(2, log.unread)
    }

    @Test
    fun keepsThirtyDaysAndFiftyAtMost() {
        var log = NoticeLog().adding(Notice.friends("OLD000", "Old", null, start - NoticeLog.KEPT_MS - 1), start - NoticeLog.KEPT_MS - 1)
        for (i in 0 until 60) log = log.adding(Notice.friends("P$i", "P", null, start + i), start + 100)
        assertEquals(NoticeLog.MOST, log.list.size)
        assertEquals("P59", log.list.first().player)
        assertFalse(log.list.any { it.player == "OLD000" })
    }

    @Test
    fun readingClearsTheCount() {
        val log = NoticeLog().adding(Notice.friends("BBB222", "Omar", null, start), start).read()
        assertEquals(0, log.unread)
        assertEquals(listOf("friends BBB222"), log.list.map { it.id })
    }

    @Test
    fun firstFriendsListOnlySaysWhoTheyAre() {
        assertTrue(NoticeLog().heard(listOf(friend("AAA111"), friend("BBB222")), "ME0001", start).list.isEmpty())
    }

    @Test
    fun friendNewSinceTheLastListIsNoticed() {
        val known = NoticeLog().heard(listOf(friend("AAA111")), "ME0001", start)
        val log = known.heard(listOf(friend("AAA111"), friend("BBB222")), "ME0001", start)
        assertEquals(listOf("You and Player BBB222 are friends"), log.list.map { it.text })
        assertEquals(1, log.unread)
        assertEquals(1, log.heard(listOf(friend("AAA111"), friend("BBB222")), "ME0001", start).list.size)
    }

    @Test
    fun anotherProfileStartsAgain() {
        val log = NoticeLog().heard(listOf(friend("AAA111")), "ME0001", start).heard(listOf(friend("CCC333")), "ME0002", start)
        assertTrue(log.list.isEmpty())
    }

    @Test
    fun acceptingTheirRequestIsKeptButNotNew() {
        val log = NoticeLog().heard(emptyList(), "ME0001", start).accepted(NoticePlayer("AAA111", "Sara", null), start)
            .heard(listOf(friend("AAA111")), "ME0001", start)
        assertEquals(listOf("friends AAA111"), log.list.map { it.id })
        assertEquals(0, log.unread)
    }

    @Test
    fun blockedPlayerLeavesTheList() {
        val log = NoticeLog().adding(Notice.missedInvite("AAA111", "Sara", null, start), start).adding(Notice.seasonEnded(medal, start), start)
            .forgetting("AAA111")
        assertEquals(listOf(NoticeKind.SEASON_ENDED), log.list.map { it.kind })
    }

    @Test
    fun deletedProfileKeepsOnlyTheGamesOwn() {
        val log = NoticeLog().heard(emptyList(), "ME0001", start).adding(Notice.friends("AAA111", "Sara", null, start), start)
            .adding(Notice.rankUp(CareerRank(CareerTitle.ROOKIE, 1), start), start).withoutPlayers()
        assertEquals(listOf("New career title: Rookie"), log.list.map { it.text })
        // A new profile's first list says nothing.
        assertEquals(1, log.heard(listOf(friend("AAA111")), "ME0001", start).list.size)
    }

    @Test
    fun seasonAndTitleAreReadFromTheStart() {
        val season = Notice.seasonEnded(medal, start)
        assertTrue(season.read)
        assertEquals("Season ended: Silver medal", season.text)
        assertEquals("+%,d career points".format(java.util.Locale.US, CareerPoints.seasonEnd(SeasonTier.SILVER)), season.detail)
        assertTrue(Notice.rankUp(CareerRank(CareerTitle.STRIKER, 1), start).read)
    }

    @Test
    fun ages() {
        // 15 January 2027, noon UTC.
        val noon = 1_800_014_400_000L
        val utc = ZoneOffset.UTC
        assertEquals("Just now", NoticeLog.age(noon - 30_000, noon, utc))
        assertEquals("5 min ago", NoticeLog.age(noon - 5 * 60_000, noon, utc))
        assertEquals("1 hour ago", NoticeLog.age(noon - 3_600_000, noon, utc))
        assertEquals("3 hours ago", NoticeLog.age(noon - 3 * 3_600_000, noon, utc))
        assertEquals("Yesterday", NoticeLog.age(noon - 20 * 3_600_000, noon, utc))
    }
}
