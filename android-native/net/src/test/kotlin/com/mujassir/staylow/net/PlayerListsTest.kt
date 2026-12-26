package com.mujassir.staylow.net

import org.junit.Assert.assertEquals
import org.junit.Test

class PlayerListsTest {
    private fun friend(id: String, online: Boolean?, pinned: Boolean = false) =
        Friend(id = id, name = id, pinned = pinned, state = Relation.FRIENDS, online = online)

    private fun met(id: String, online: Boolean?) = Found(id = id, name = id, relation = Relation.NONE, online = online)

    @Test
    fun onlinePlayersComeFirstAndTheRestKeepTheirOrder() {
        val state = ProfileState(
            people = listOf(friend("Pia", false, pinned = true), friend("Ann", null), friend("Bo", true), friend("Dee", true)),
            friendsLoaded = true,
            recent = listOf(met("Newest", false), met("Bo", true), met("Older", true), met("Oldest", null)),
        )
        assertEquals(listOf("Bo", "Dee", "Pia", "Ann"), state.friends.map { it.id })
        assertEquals(listOf("Older", "Newest", "Oldest"), state.recentStrangers.map { it.id })
    }

    @Test
    fun anAskWaitsUntilTheRelayListsItThenFollowsIt() {
        var asking = Asking("B2", "Bo")
        fun hear(status: String?, invited: Boolean = false) = asking.next(listOfNotNull(status?.let { Asked("B2", it) }), invited)
        assertEquals("an older no, while ours is on its way", asking, hear("declined").first)
        asking = asking.copy(isSending = false)
        assertEquals("a list from before it", asking, hear(null).first)
        asking = hear("asked").first!!
        assertEquals(true, asking.isListed)
        assertEquals(true, hear("playing").first?.waitsForMatch)
        assertEquals(asking, hear("accepted").first)
        assertEquals("their yes", asking, hear(null, invited = true).first)
        for ((status, note) in listOf("declined" to "Bo said not now.", "full" to "Their team is full now.", "gone" to "Bo isn’t in a team any more.", null to "Bo didn’t answer.")) {
            assertEquals(null to note, hear(status))
        }
    }

    @Test
    fun aTeamAnOlderAppDoesNotKnowIsNone() {
        assertEquals(listOf(null, TeamState.OPEN, null), listOf(null, "open", "new").map { Friend("A2", "Ann", state = Relation.FRIENDS, game = it).team })
    }
}
