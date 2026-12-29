package com.mujassir.staylow.net

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** For the notification list: which invites ended without an answer. */
class MissedInvitesTest {
    @Test
    fun inviteGoneWithoutAnAnswerWasMissed() {
        val before = listOf(GameInvite("AAA111", "Sara", code = "1111"), GameInvite("BBB222", "Omar", code = "2222"))
        // Sara asked again with a new room: the same invite still.
        val now = listOf(GameInvite("AAA111", "Sara", code = "3333"))
        assertEquals(listOf("BBB222"), missedInvites(before, now).map { it.id })
        assertTrue(missedInvites(emptyList(), now).isEmpty())
    }
}
