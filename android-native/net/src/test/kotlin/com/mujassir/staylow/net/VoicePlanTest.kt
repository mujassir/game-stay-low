package com.mujassir.staylow.net

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The same checks as VoicePlanTests on iPhone. */
class VoicePlanTest {
    private val room = VoicePlan.Room("CND648", "guest")
    private val plan = VoicePlan()

    @Test
    fun connectsOncePerStayInARoom() {
        assertTrue(plan.join(room))
        assertFalse("someone else joining doesn't start voice again", plan.join(room))
        plan.leave()
        assertTrue("the same link again", plan.join(room))
    }

    @Test
    fun triesAgainAfterAProblemThenGivesUp() {
        plan.join(room)
        assertEquals(listOf(1, 2, 4, 8, 15, 15, 15, 15), List(VoicePlan.MAX_FAILURES) { plan.failed() })
        assertNull(plan.failed())
    }

    @Test
    fun aConnectionThatWorkedStartsTheTriesOver() {
        plan.join(room)
        repeat(2) { plan.failed() }
        plan.connected()
        assertEquals(1, plan.failed())
    }

    @Test
    fun noMoreTriesAfterLeaving() {
        plan.join(room)
        plan.leave()
        assertNull(plan.failed())
    }
}
