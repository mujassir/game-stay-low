package com.mujassir.staylow.progression

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test

class PhoneProfilesTest {
    private val alone = PhoneProfiles()
    private fun PhoneProfiles.linked(id: String) = changed(id) { copy(linked = true) }

    @Test
    fun onlyOneGoesWithoutAnAccount() {
        assertSame("the first has none", alone, alone.adding(PhoneProfile("b")))
        val both = alone.adding(PhoneProfile("b", linked = true))
        assertEquals("b", both.playing)
        assertEquals(PhoneProfile.FIRST, both.unlinked?.id)
        assertFalse(both.mayUnlink("b"))
        assertTrue("others are linked", both.mayUnlink(PhoneProfile.FIRST))
        val free = alone.linked(PhoneProfile.FIRST).adding(PhoneProfile("b"))
        assertEquals("b", free.unlinked?.id)
    }

    @Test
    fun threeAtMost() {
        val three = alone.adding(PhoneProfile("b", linked = true)).adding(PhoneProfile("c", linked = true))
        assertEquals(3, three.all.size)
        assertFalse(three.hasRoom)
        assertSame(three, three.adding(PhoneProfile("d", linked = true)))
    }

    @Test
    fun removing() {
        val two = alone.adding(PhoneProfile("b", linked = true))
        assertEquals(alone, two.removing("b"))
        assertEquals("b", two.playing(PhoneProfile.FIRST).removing(PhoneProfile.FIRST).playing)
        assertSame("never nobody", alone, alone.removing(PhoneProfile.FIRST))
        assertSame(alone, alone.playing("gone"))
    }

    @Test
    fun savedAndRead() {
        val two = alone.adding(PhoneProfile("b", "Nana", "toygrandma", "7KQ4M2XP", linked = true, level = 4, rings = 12, gems = 3))
        assertEquals(two, PhoneProfiles.decoded(two.encoded()))
        assertEquals(alone, PhoneProfiles.decoded(null))
        assertEquals(alone, PhoneProfiles.decoded("{broken"))
        assertEquals(alone, PhoneProfiles.decoded("""{"playing":"x","all":[]}"""))
        assertEquals("Nana", two.playerNamed("7KQ4M2XP", PhoneProfile.FIRST)?.name)
        assertNull(two.playerNamed("7KQ4M2XP", "b"))
    }
}
