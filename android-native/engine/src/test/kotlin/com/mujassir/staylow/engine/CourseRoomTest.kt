package com.mujassir.staylow.engine

import org.junit.Assert.assertEquals
import org.junit.Test

class CourseRoomTest {
    /** The same numbers as in iPhone's CourseTests: both phones in a match must agree. */
    @Test
    fun aMatchRoomComesFromTheSeed() {
        assertEquals(ArcadeRoom.entries.toList(), (0uL..4uL).map(ArcadeRoom::match))
        assertEquals(ArcadeRoom.FACTORY_HALL, ArcadeRoom.match((1uL shl 53) - 1uL))
        assertEquals(ArcadeRoom.entries.toSet(), List(200) { ArcadeRoom.match(Course.newSeed()) }.toSet())
    }
}
