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
    fun aProfileShowsTheNewestWeKnow() {
        val old = friend("Bo", false)
        val state = ProfileState(
            people = listOf(friend("Bo", true), friend("Cy", false).copy(state = Relation.SENT)),
            friendsLoaded = true,
            recent = listOf(met("Bo", null).copy(played = 5.0), met("Cy", true), met("Gone", true).copy(relation = Relation.FRIENDS)),
        )
        assertEquals(state.people[0], state.latest(old))
        assertEquals("the friends list doesn't say whether someone we only asked is online", true, state.latest(state.people[1]).online)
        assertEquals("on no list any more", met("Zed", null), state.latest(met("Zed", null)))
        assertEquals(listOf(5.0, null), listOf("Bo", "Zed").map(state::played))
        assertEquals("no friend any more", Relation.NONE, state.relation("Gone"))
        assertEquals(Relation.FRIENDS, state.copy(friendsLoaded = false).relation("Gone"))
    }

    @Test
    fun aProfileSaysWhatTheyAreDoing() {
        fun status(online: Boolean?, game: String? = null) = friend("Bo", online).copy(game = game).status
        assertEquals(listOf(null, "Offline", "Online"), listOf(null, false, true).map { status(it) })
        assertEquals(listOf("In a team", "In a match", "In a team", "Online"), listOf("open", "playing", "full", "new").map { status(true, it) })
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
