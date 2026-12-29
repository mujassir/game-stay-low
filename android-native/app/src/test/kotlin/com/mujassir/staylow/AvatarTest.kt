package com.mujassir.staylow

import com.mujassir.staylow.ui.Avatar
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeNotNull
import org.junit.Test

class AvatarTest {
    @Test
    fun everyAvatarHasAnIdTheRelayTakes() {
        assertEquals(listOf(29, 32, 16), Avatar.groups.map { it.avatars.size })
        assertEquals(Avatar.all.size, Avatar.all.map { it.id }.toSet().size)
        for (avatar in Avatar.all) assertTrue(avatar.id, Regex("[a-z]{1,20}").matches(avatar.id))
    }

    @Test
    fun picturesAreNamedLikeTheirIds() {
        for (avatar in Avatar.all.filter { it.color == null }) assertEquals(avatar.id, R.drawable::class.java.getField(avatar.id).getInt(null), avatar.art)
    }

    /** Players who picked one of the first avatars keep it. */
    @Test
    fun theFirstAvatarsAreStillKnown() {
        for (id in "cat dog hare tortoise bird fish lizard ladybug bear paw bolt flame star crown moon leaf".split(" ")) assertNotNull(id, Avatar.known(id))
        assertNull(Avatar.known("fromalaterversion"))
        assertNull(Avatar.known(null))
    }

    /** Out of the picker: the first two since 1.5.4, Casual boy later. */
    private val retired = listOf("toycasualboy", "toywarrior", "toydemon")

    @Test
    fun retiredAvatarsAreDrawnButNotOffered() {
        for (id in retired) {
            assertNotNull(id, Avatar.known(id))
            assertTrue(id, Avatar.groups.none { group -> group.avatars.any { it.id == id } })
        }
    }

    /** The same ids, names and order as on iPhone, or players see different pictures of each other. */
    @Test
    fun theSameAsOnIPhone() {
        val swift = generateSequence(File("").absoluteFile) { it.parentFile }.map { File(it, "StayLow/UI/PlayerCardViews.swift") }.firstOrNull { it.exists() }?.readText()
        assumeNotNull("without the iPhone app next to it there is nothing to compare".takeIf { swift != null })
        val theirs = Regex("""PlayerAvatar\(id: "(\w+)", name: "([^"]+)"""").findAll(swift!!).map { it.groupValues[1] to it.groupValues[2] }.toList()
        val picker = Avatar.groups.flatMap { it.avatars }.map { it.id to it.name }
        assertEquals("the picker, in order", theirs.filter { it.first !in retired }, picker)
        assertEquals("everyone known", theirs.toSet(), Avatar.all.map { it.id to it.name }.toSet())
    }
}
