package com.mujassir.staylow

import android.os.Looper
import androidx.compose.runtime.key
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.performTextInput
import com.mujassir.staylow.device.PhoneParts
import com.mujassir.staylow.progression.PhoneProfile
import com.mujassir.staylow.progression.PhoneProfiles
import com.mujassir.staylow.progression.Profile
import com.mujassir.staylow.progression.Storage
import com.mujassir.staylow.ui.GameRoot
import java.time.Duration
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.robolectric.Shadows.shadowOf

/** Several players on one phone, each with their own relay identity. */
class ProfilesTest : Shots() {
    private val clock = TestClock()
    private val air = Air()
    private val relays = ArrayList<FakeRelay>()
    private val storages = HashMap<String, MemoryStorage>()
    private val forgotten = ArrayList<String>()

    private val places = object : PlayerPlaces {
        override val list: Storage = MemoryStorage()
        private val own = HashMap<String, PhoneParts>()
        override fun storage(id: String) = storages.getOrPut(id) { MemoryStorage() }
        override fun parts(id: String) = own.getOrPut(id) {
            val relay = if (relays.isEmpty()) FakeRelay() else FakeRelay("NEWPLA${relays.size + 1}Y", "Player")
            relays += relay
            testParts(air, relay.url)
        }

        override fun forget(id: String) {
            forgotten += id
            storages -= id
        }
    }

    @After
    fun close() = relays.forEach(FakeRelay::close)

    private fun players() = PhonePlayers(places, clock) { players, isFirst, storage, parts ->
        GameModel(rule.activity, storage, clock, sounds = null, parts = parts, players = players, usesPlayGames = isFirst)
    }

    /** Ana has played for a while and has a profile. */
    private fun start(setUp: Profile.() -> Unit = {}): PhonePlayers {
        Profile(places.storage(PhoneProfile.FIRST), clock).apply {
            finishTutorial(claimsBonus = true)
            markVersionSeen(BuildConfig.VERSION_NAME)
            experienced()
            madeProfile("Ana", "toyhero")
            setUp()
        }
        val players = players()
        rule.setContent { key(players.game) { GameRoot(players.game) } }
        play(600)
        return players
    }

    private fun play(millis: Long) = repeat((millis / 50).toInt()) {
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(50))
        pass(50)
    }

    private fun wait(what: String, done: () -> Boolean) {
        repeat(300) {
            if (done()) return
            Thread.sleep(10)
            play(50)
        }
        throw AssertionError("never: $what")
    }

    private fun showing(text: String) = rule.onAllNodes(hasText(text, substring = true, ignoreCase = true)).fetchSemanticsNodes().isNotEmpty()
    private fun tap(name: String, part: Boolean = false) {
        rule.press(name, part)
        play(300)
    }

    private fun type(field: String, text: String) {
        rule.onAllNodes(hasContentDescription(field)).onFirst().performTextInput(text)
        play(100)
    }

    private fun openCards(players: PhonePlayers) {
        players.game.together.sheet = Sheet.EditPlayer
        play(300)
        tap("Profiles")
        assertEquals(Sheet.Profiles, players.game.together.sheet)
    }

    private fun linkByEmail() {
        wait("the form") { showing("Send Code") }
        play(300)
        type("Email address", "ana@mail.com")
        tap("Send Code")
        wait("the code field") { rule.onAllNodes(hasContentDescription("Code")).fetchSemanticsNodes().isNotEmpty() }
        type("Code", "123456")
        tap("Link")
    }

    /** With Ana linked already, a new one needs nothing. */
    private fun startWithTwo(): PhonePlayers {
        val players = start()
        relays[0].links = """{"provider":"email","since":1,"label":"a•••a@mail.com"}"""
        openCards(players)
        tap("Show Add a profile")
        play(600)
        tap("Add a profile")
        tap("Create")
        wait("the new one plays") { players.list.playing != PhoneProfile.FIRST }
        play(600)
        return players
    }

    @Test
    fun aNewProfileStartsFromNothingAndTheOldOneKeepsEverything() {
        val players = start { changeSettings { copy(music = false, musicVolume = 0.1f) } }
        val ana = players.game
        val before = ana.progress
        assertTrue(before.gems > 0 && before.map.currentLevel > 1)
        players.game.together.sheet = Sheet.EditPlayer
        play(300)
        shot("profiles-1-edit")
        tap("Profiles")
        assertTrue(showing("Playing now"))
        shot("profiles-2-cards")
        tap("Show Add a profile")
        play(600)
        shot("profiles-3-add")
        relays[0].links = """{"provider":"email","since":1}"""
        tap("Add a profile")
        assertTrue(rule.onAllNodes(hasText("Player\\d{4}".toRegex().find(nameTyped())!!.value)).fetchSemanticsNodes().isNotEmpty())
        shot("profiles-4-new")
        val name = nameTyped()
        tap("Create")
        wait("the new one plays") { players.game !== ana }
        play(600)

        val new = players.game
        assertEquals(1, new.progress.map.currentLevel)
        assertEquals(0, new.progress.gems)
        assertEquals("a new player learns the game", true, new.tutorial)
        assertEquals(name, new.together.player.me?.name)
        assertFalse("own player ID", new.together.player.me?.id == ana.together.player.me?.id)
        assertEquals("the phone's sound", 0.1f, new.progress.settings.musicVolume)
        assertFalse(new.progress.settings.music)
        assertFalse(new.playGames.isAvailable)
        assertEquals("others can't find a new one by name", true, synchronized(relays[1].calls) { relays[1].calls.any { "\"findable\":false" in it } })

        // What the new one does stays theirs.
        new.closeTutorial()
        new.leaveRun(Screen.HOME)
        new.profile.earn(rings = 77, gems = 5)
        val earned = new.progress
        new.profile.changeSettings { copy(musicVolume = 0.9f) }
        openCards(players)
        tap("Show Ana")
        play(600)
        shot("profiles-5-switch")
        tap("Play as Ana")
        assertEquals(before.copy(settings = players.game.progress.settings), players.game.progress)
        assertEquals(0.9f, players.game.progress.settings.musicVolume)
        assertNull("on Home", players.game.together.sheet)

        // Late answers for the one who left change nothing.
        new.profile.earn(gems = 1_000)
        val saved = Profile(places.storage(players.list.all[1].id), clock).progress
        assertEquals(earned.rings, saved.rings)
        assertEquals(earned.gems, saved.gems)

        // The same after the app is closed.
        val again = players()
        assertEquals(players.list, again.list)
        assertEquals(listOf("Ana", name), again.list.all.map { it.name })
    }

    private fun nameTyped() = rule.onAllNodes(hasContentDescription("Name")).onFirst().fetchSemanticsNode()
        .config[androidx.compose.ui.semantics.SemanticsProperties.EditableText].text

    @Test
    fun theOldOneIsLinkedFirst() {
        val players = start()
        openCards(players)
        tap("Show Add a profile")
        play(600)
        tap("Add a profile")
        tap("Create")
        wait("asked to link") { showing("Only one profile on a phone") }
        assertEquals(PhoneProfile.FIRST, players.list.playing)
        wait("the form") { showing("Send Code") }
        play(300)
        shot("profiles-6-link")
        linkByEmail()
        wait("the new one plays") { players.list.playing != PhoneProfile.FIRST }
        assertEquals(listOf(true, false), players.list.all.map { it.linked })
    }

    @Test
    fun theNewOneIsLinkedInstead() {
        val players = start()
        openCards(players)
        tap("Show Add a profile")
        play(600)
        tap("Add a profile")
        tap("Create")
        wait("asked to link") { showing("instead") }
        // Changed their mind: nothing is left of it.
        tap("Link Player", part = true)
        wait("the new one is made") { relays.size == 2 && showing("needs one") }
        relays[1].taken = """{"linked":false,"found":{"id":"7KQ4M2XP","name":"Ana","friends":2},"mine":{"id":"x","name":"y","friends":0,"goes":true},"ticket":"t"}"""
        linkByEmail()
        wait("Ana's own address") { showing("Ana on this phone already uses") }
        relays[1].taken = null
        linkByEmail()
        wait("the new one plays") { players.list.playing != PhoneProfile.FIRST }
        assertEquals(listOf(false, true), players.list.all.map { it.linked })
        assertEquals(emptyList<String>(), forgotten)

        // The new one can't take the account off while Ana has none.
        players.game.closeTutorial()
        players.game.leaveRun(Screen.HOME)
        players.game.together.sheet = Sheet.Account
        play(300)
        wait("the link") { showing("a•••a@mail.com") }
        shot("profiles-7-account")
        tap("Remove Email")
        assertTrue(showing("Ana on this phone has no account"))
        assertFalse(relays[1].links.isEmpty())
    }

    @Test
    fun backOutOfLinkingTheNewOne() {
        val players = start()
        players.game.together.sheet = Sheet.NewProfile
        play(300)
        tap("Create")
        wait("asked to link") { showing("instead") }
        tap("Link Player", part = true)
        wait("the new one is made") { showing("needs one") }
        tap("Back")
        wait("gone again") { forgotten.isNotEmpty() }
        assertTrue(synchronized(relays[1].calls) { "DELETE /v1/profile" in relays[1].calls })
        assertEquals(1, players.list.all.size)
    }

    @Test
    fun anAccountOfAnotherProfile() {
        val players = start()
        relays[0].taken = """{"linked":false,"found":{"id":"FOUND234","name":"Old Me","avatar":"toyking","friends":3},"mine":{"id":"7KQ4M2XP","name":"Ana","friends":2,"goes":true},"ticket":"t"}"""
        players.game.together.sheet = Sheet.Account
        play(300)
        linkByEmail()
        wait("the choice") { showing("already has a profile: Old Me") }
        shot("profiles-8-found")
        val gems = players.game.progress.gems
        tap("Use Old Me")
        wait("moved") { players.game.together.player.me?.id == "FOUND234" || players.game.together.typedName == "Old Me" }
        assertEquals(gems, players.game.progress.gems)
    }

    @Test
    fun deletingOneLeavesTheOther() {
        val players = startWithTwo()
        val gone = players.list.playing
        players.game.closeTutorial()
        players.game.leaveRun(Screen.HOME)
        players.game.together.sheet = Sheet.EditPlayer
        play(300)
        tap("Delete Profile")
        assertTrue(showing("from this phone for good"))
        shot("profiles-9-delete")
        tap("Delete")
        wait("Ana plays") { players.list.playing == PhoneProfile.FIRST }
        assertEquals(listOf(gone), forgotten)
        assertEquals(1, players.list.all.size)
        assertEquals("who plays now?", Sheet.Profiles, players.game.together.sheet)
        assertNotNull(players.game.together.player.me)
    }

    @Test
    fun noInternetLeavesNothingBehind() {
        val players = start()
        relays[0].close()
        players.game.together.sheet = Sheet.NewProfile
        play(300)
        tap("Create")
        wait("the problem") { showing("Couldn’t reach") }
        assertEquals(1, players.list.all.size)
        shot("profiles-offline")
    }

    @Test
    fun threeAreEnough() {
        places.list.write(
            PhoneProfiles.FILE,
            PhoneProfiles(all = listOf(PhoneProfile(PhoneProfile.FIRST), PhoneProfile("b", "Nana", "toygrandma", linked = true, level = 4, rings = 1_240, gems = 18, rank = "Novice I", season = "Unranked"), PhoneProfile("c", "Leo the very long name ab", "toyrobot", linked = true))).encoded(),
        )
        val players = start()
        openCards(players)
        assertTrue(rule.onAllNodes(hasContentDescription("Show Add a profile")).fetchSemanticsNodes().isEmpty())
        tap("Show Nana")
        play(600)
        shot("profiles-three")
        tap("Show Leo", part = true)
        play(600)
        shot("profiles-long-name")
    }

    @Test
    fun unsavedChangesAreAskedAbout() {
        val players = start()
        players.game.together.sheet = Sheet.EditPlayer
        play(300)
        type("Name", "x")
        tap("Profiles")
        assertTrue(showing("Save your changes?"))
        tap("Don’t Save")
        assertEquals(Sheet.Profiles, players.game.together.sheet)
        assertEquals("Ana", players.game.together.player.me?.name)
    }
}
