package com.mujassir.staylow

import android.app.Activity
import android.content.Intent
import android.graphics.Color
import android.os.Looper
import android.provider.MediaStore
import androidx.compose.runtime.key
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.performTextInput
import androidx.core.net.toUri
import com.mujassir.staylow.device.GoogleAccount
import com.mujassir.staylow.device.GoogleSheet
import com.mujassir.staylow.device.NoGoogleAccount
import com.mujassir.staylow.device.PhoneParts
import com.mujassir.staylow.device.PlayGamesAccount
import com.mujassir.staylow.progression.Graphics
import com.mujassir.staylow.progression.PhoneProfile
import com.mujassir.staylow.progression.PhoneProfiles
import com.mujassir.staylow.progression.Profile
import com.mujassir.staylow.progression.Storage
import com.mujassir.staylow.ui.GameRoot
import com.mujassir.staylow.ui.RanksTab
import java.time.Duration
import java.util.Base64
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

private const val PHOTO_AT = "https://lh3.googleusercontent.com/a/ACg8oc"

/** Several players on one phone, each with their own relay identity. */
class ProfilesTest : Shots() {
    private val clock = TestClock()
    private val air = Air()
    private val relays = ArrayList<FakeRelay>()
    private val storages = HashMap<String, MemoryStorage>()
    private val forgotten = ArrayList<String>()

    /** What Google's sheet gives; null: the player closed it. */
    private var googleToken: String? = "token"

    /** The photo of that Google account; null when it has none. */
    @Volatile private var googlePhoto: ByteArray? = null

    /** The next player added meets their relay for the first time, and their account has a profile. */
    private var nextIsBlank = false
    private var nextTaken: String? = null

    /** The phone has no Google account. */
    private var noGoogle = false

    /** How often Google's sheet was opened. */
    @Volatile private var googleAsked = 0

    private val places = object : PlayerPlaces {
        override val list: Storage = MemoryStorage()
        private val own = HashMap<String, PhoneParts>()
        override fun storage(id: String) = storages.getOrPut(id) { MemoryStorage() }
        override fun parts(id: String) = own.getOrPut(id) {
            val relay = if (relays.isEmpty()) FakeRelay() else FakeRelay("NEWPLA${relays.size + 1}Y", "Player")
            if (nextIsBlank) {
                relay.isBlank = true
                relay.taken = nextTaken
            }
            relays += relay
            testParts(air, relay.url, google = object : GoogleAccount {
                override suspend fun token(activity: Activity, nonce: String): String? {
                    googleAsked++
                    if (noGoogle) throw NoGoogleAccount()
                    if (googlePhoto != null) return "e30." + Base64.getUrlEncoder().withoutPadding().encodeToString("""{"nonce":"$nonce","picture":"$PHOTO_AT=s96-c"}""".toByteArray()) + ".c2ln"
                    return googleToken?.let { "$it for $nonce" }
                }

                override suspend fun download(address: String): ByteArray {
                    assertEquals("$PHOTO_AT=s512-c", address)
                    return googlePhoto!!
                }
            }, playGames = if (relays.size == 1) PlayGamesAccount { "games-code" } else null)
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
    private fun start(hasProfile: Boolean = true, setUp: Profile.() -> Unit = {}): PhonePlayers {
        Profile(places.storage(PhoneProfile.FIRST), clock).apply {
            finishTutorial(claimsBonus = true)
            markVersionSeen(BuildConfig.VERSION_NAME)
            experienced()
            if (hasProfile) madeProfile("Ana", "toyhero")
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
    fun ranksOpenFromTheProfileAndBackReturnsToIt() {
        val game = start().game
        assertTrue("not on Home", rule.onAllNodes(hasContentDescription("Rank, ", substring = true)).fetchSemanticsNodes().isEmpty())
        game.openProfile()
        play(300)
        tap("Rank, ", part = true)
        assertEquals(Screen.RANKS, game.screen)
        assertEquals(RanksTab.RANK, game.ranksTab)
        assertNull(game.together.sheet)
        tap("Back")
        assertEquals(Screen.HOME, game.screen)
        assertTrue(game.together.sheet is Sheet.EditPlayer)
        // With a change not saved, it asks first.
        tap("Find me by name")
        tap("Rank, ", part = true)
        assertTrue(showing("Save your changes?"))
        tap("Don’t Save")
        assertEquals(Screen.RANKS, game.screen)
        // Opened from elsewhere, Back goes Home alone.
        tap("Back")
        game.together.sheet = null
        game.openRanks()
        play(300)
        tap("Back")
        assertNull(game.together.sheet)
    }

    @Test
    fun ranksOpenWithoutAProfileToo() {
        val game = start(hasProfile = false).game
        game.openProfile()
        play(300)
        shot("make-profile-home")
        tap("Rank, ", part = true)
        assertEquals(Screen.RANKS, game.screen)
        tap("Back")
        assertTrue(game.together.sheet is Sheet.MakeProfile)
        // The other ways to that page have nothing to do with ranks.
        game.open(Screen.FRIENDS)
        game.together.sheet = Sheet.MakeProfile()
        play(300)
        assertFalse(rule.onAllNodes(hasContentDescription("Rank, ", substring = true)).fetchSemanticsNodes().isNotEmpty())
    }

    @Test
    fun aNewProfileStartsFromNothingAndTheOldOneKeepsEverything() {
        val players = start { changeSettings { copy(music = false, musicVolume = 0.1f) }; setGraphics(Graphics.BEST) }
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
        tap("Change avatar")
        shot("profiles-4-new-avatars")
        tap("Done")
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
        assertEquals("the phone's graphics", Graphics.BEST, new.device.graphics)
        assertFalse(new.playGames.isAvailable)
        assertEquals("others can't find a new one by name", true, synchronized(relays[1].calls) { relays[1].calls.any { "\"findable\":false" in it } })

        // What the new one does stays theirs.
        new.leaveLesson(done = false)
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
        players.game.leaveLesson(done = false)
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
    fun googleIsLinkedBesideEmail() {
        val players = start()
        googleToken = null
        players.game.together.sheet = Sheet.Account
        play(300)
        wait("the choices") { showing("Link Google") && showing("Send Code") }
        shot("profiles-account-choices")
        tap("Link Google")
        wait("the sheet closed") { googleAsked == 1 && showing("Send Code") }
        assertFalse("closed: nothing happens", synchronized(relays[0].calls) { relays[0].calls.any { it.startsWith("POST /v1/links/google") } })
        googleToken = "token"
        tap("Link Google")
        wait("linked") { players.list.current.linked }
        assertTrue("with the relay's own challenge", synchronized(relays[0].calls) { relays[0].calls.any { it.startsWith("POST /v1/links/google") && "token for c1.test" in it && "\"challenge\":\"c1.test\"" in it } })
        wait("email is still to have") { showing("Send Code") && !showing("Link Google") }
        linkByEmail()
        wait("both") { !showing("Send Code") && rule.onAllNodes(hasContentDescription("Remove Email")).fetchSemanticsNodes().isNotEmpty() }
        assertTrue(rule.onAllNodes(hasContentDescription("Remove Google")).fetchSemanticsNodes().isNotEmpty())
        assertFalse(showing("One moment"))
        shot("profiles-account-both")
    }

    private val oldMe = """{"linked":false,"found":{"id":"FOUND234","name":"Old Me","avatar":"toyking","friends":3},"mine":{"id":"BLANK234","name":"Player","friends":0,"goes":true},"ticket":"t"}"""
    private fun called(relay: Int, call: String) = synchronized(relays[relay].calls) { relays[relay].calls.any { it.startsWith(call) } }

    /** A new phone: Make a Profile offers the old one back. */
    @Test
    fun theOldProfileComesBackByGoogle() {
        val players = start(hasProfile = false)
        relays[0].isBlank = true
        googleToken = null
        tap("Make a profile")
        shot("back-make-profile")
        tap("Sign in with Google")
        wait("the sheet closed") { googleAsked == 1 }
        play(300)
        assertFalse("closed: nothing happens", called(0, "POST /v1/profile"))
        googleToken = "token"
        // An account nobody linked.
        tap("Sign in with Google")
        wait("no such profile") { showing("No Stay Low profile is linked") }
        assertTrue("the stand-in is gone", called(0, "DELETE /v1/profile"))
        assertTrue(players.game.together.player.needsProfile)
        shot("back-none")
        relays[0].links = ""
        relays[0].taken = oldMe
        tap("Sign in with Google")
        wait("back") { players.game.together.player.me?.id == "FOUND234" && players.game.together.sheet == null }
        assertFalse(players.game.together.player.needsProfile)
        wait("linked") { players.list.current.linked }
        assertEquals("Old Me", players.list.current.name)
        play(300)
        shot("back-home")
    }

    @Test
    fun theOldProfileComesBackByPlayGames() {
        val players = start(hasProfile = false)
        relays[0].isBlank = true
        relays[0].taken = oldMe
        tap("Make a profile")
        tap("Sign in with Play Games")
        wait("back") { players.game.together.player.me?.id == "FOUND234" }
        assertTrue(synchronized(relays[0].calls) { relays[0].calls.any { it.startsWith("POST /v1/links/playgames") && "\"serverAuthCode\":\"games-code\"" in it } })
    }

    @Test
    fun playGamesIsLinkedToo() {
        val players = start()
        relays[0].methods = "\"playgames\",\"google\",\"email\""
        players.game.together.sheet = Sheet.Account
        play(300)
        wait("the choices") { showing("Link Play Games") }
        shot("profiles-account-games")
        tap("Link Play Games")
        wait("linked") { players.list.current.linked }
    }

    /** One more player on this phone, from another one. */
    @Test
    fun anOldProfileJoinsThisPhone() {
        val players = start()
        players.game.together.sheet = Sheet.NewProfile
        play(300)
        assertFalse("the first player's only", showing("Sign in with Play Games"))
        shot("back-new-profile")
        nextIsBlank = true
        nextTaken = oldMe
        tap("Sign in with Google")
        wait("the old one plays") { players.list.playing != PhoneProfile.FIRST }
        assertEquals("Old Me", players.list.current.name)
        assertEquals(listOf(false, true), players.list.all.map { it.linked })
        assertTrue(called(1, "POST /v1/links/resolve"))
    }

    @Test
    fun aNewProfileLinkedWithGoogle() {
        val players = start()
        players.game.together.sheet = Sheet.NewProfile
        play(300)
        tap("Create")
        wait("asked to link") { showing("instead") }
        tap("Link Player", part = true)
        wait("the choices") { showing("needs one") && showing("Link Google") }
        tap("Link Google")
        wait("the new one plays") { players.list.playing != PhoneProfile.FIRST }
        assertEquals(listOf(false, true), players.list.all.map { it.linked })
    }

    @Test
    fun joiningBothKeepsTheOneChosen() {
        val players = start()
        relays[0].taken = """{"linked":false,"found":{"id":"FOUND234","name":"Old Me","avatar":"toyking","friends":3},"mine":{"id":"7KQ4M2XP","name":"Ana","friends":2,"goes":true},"ticket":"t"}"""
        players.game.together.sheet = Sheet.Account
        play(300)
        wait("the choices") { showing("Link Google") }
        tap("Link Google")
        wait("the choice") { showing("This Google account already has a profile: Old Me") }
        tap("Join Both Into One")
        shot("profiles-join")
        tap("Keep Old Me", part = true)
        wait("joined") { players.game.together.typedName == "Old Me" }
        assertTrue(synchronized(relays[0].calls) { relays[0].calls.any { "\"action\":\"merge\"" in it && "\"keep\":\"found\"" in it } })
        wait("linked") { players.list.current.linked }
    }

    @Test @Config(qualifiers = "w360dp-h640dp-xhdpi")
    fun smallPhone() = everyPage("small")

    @Test @Config(qualifiers = "+night")
    fun dark() = everyPage("night")

    /** Every button can be reached there. */
    private fun everyPage(look: String) {
        val players = start()
        openCards(players)
        shot("profiles-$look-cards")
        tap("Show Add a profile")
        play(600)
        shot("profiles-$look-add")
        tap("Add a profile")
        shot("profiles-$look-new")
        tap("Create")
        wait("the choices") { showing("instead") && showing("Link Google") }
        play(300)
        shot("profiles-$look-link")
        players.game.together.sheet = Sheet.Account
        play(300)
        wait("the choices") { showing("Link Google") }
        shot("profiles-$look-account")
    }

    @Test
    fun googleRefusalsAreNotTakenForClosing() {
        assertTrue(GoogleSheet.isRefusal("[16] Account reauth failed."))
        assertFalse(GoogleSheet.isRefusal("[16] Cancelled by user."))
        assertFalse(GoogleSheet.isRefusal("activity is cancelled by the user."))
        assertFalse(GoogleSheet.isRefusal(null))
    }

    @Test
    fun deletingOneLeavesTheOther() {
        val players = startWithTwo()
        val gone = players.list.playing
        players.game.leaveLesson(done = false)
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

    // MARK: - Your own photo

    private val GameModel.photo get() = together.photos.photo?.asAndroidBitmap()?.getPixel(256, 256)
    private fun isText(text: String) = rule.onAllNodes(hasText(text)).fetchSemanticsNodes().isNotEmpty()
    private fun isShown(name: String) = rule.onAllNodes(hasContentDescription(name)).fetchSemanticsNodes().isNotEmpty()
    private fun calls() = synchronized(relays[0].calls) { relays[0].calls.filter { it.startsWith("POST") || it.startsWith("PUT") }.toList() }

    /** Chooses in Android's photo picker. */
    private fun upload(picture: ByteArray) {
        tap("Upload a photo")
        val asked = shadowOf(rule.activity).nextStartedActivityForResult
        assertTrue("the system's picker: ${asked.intent}", asked.intent.action in listOf(MediaStore.ACTION_PICK_IMAGES, Intent.ACTION_OPEN_DOCUMENT) && asked.intent.type == "image/*")
        val at = "content://photos/1".toUri()
        shadowOf(rule.activity.contentResolver).registerInputStream(at, picture.inputStream())
        shadowOf(rule.activity).receiveResult(asked.intent, Activity.RESULT_OK, Intent().setData(at))
        play(100)
        wait("the photo is read") { !showing("One moment") }
    }

    private fun near(color: Int, actual: Int?) = actual != null && listOf(Color::red, Color::green, Color::blue).all { kotlin.math.abs(it(color) - it(actual)) < 24 }

    @Test
    fun yourOwnPhotoFromThePhone() {
        val players = start()
        val ana = players.game
        ana.together.sheet = Sheet.EditPlayer
        play(300)
        tap("Change avatar")
        assertTrue(showing("Your photo") && showing("Only you see it, on this phone.") && showing("Avatar other players see"))
        assertFalse(isText("You see") || isText("Others see") || showing("Remove photo"))
        shot("photo-1-none")
        val before = calls()

        upload("no picture".toByteArray())
        assertTrue(showing("Couldn’t open that photo"))
        assertNull(ana.photo)
        upload(picture(900, 600, Color.MAGENTA))
        assertFalse(showing("Couldn’t open that photo"))
        assertTrue(near(Color.MAGENTA, ana.photo))
        assertTrue(isText("You see") && isText("Others see") && showing("Remove photo"))
        shot("photo-2-picked")
        tap("Done")
        shot("photo-3-edit")
        // The photo is no change to save.
        tap("Cancel")
        play(3_000)
        shot("photo-4-home")
        assertEquals("the relay hears nothing of it", before, calls())
        assertEquals("others get the avatar", "toyhero", ana.together.avatar)
        openCards(players)
        shot("photo-5-card")

        assertTrue("also after the game is opened again", near(Color.MAGENTA, players().game.photo))
        ana.together.sheet = Sheet.EditPlayer
        play(300)
        tap("Change avatar")
        tap("Remove photo")
        assertNull(ana.photo)
        assertFalse(isText("You see"))
        assertEquals(emptySet<String>(), storages[PhoneProfile.FIRST]!!.pictures.keys)
    }

    @Test
    fun yourOwnPhotoFromGoogle() {
        val players = start()
        googleToken = null
        players.game.together.sheet = Sheet.EditPlayer
        play(300)
        tap("Change avatar")
        tap("Use my Google photo")
        wait("the sheet closed") { googleAsked == 1 && !showing("One moment") }
        assertNull(players.game.photo)
        noGoogle = true
        tap("Use my Google photo")
        wait("no account") { isText("No Google account on this phone. Add one in the phone’s settings.") }
        noGoogle = false
        googleToken = "token"
        tap("Use my Google photo")
        wait("none there") { showing("That Google account has no photo.") }
        googlePhoto = picture(512, 512, Color.CYAN)
        tap("Use my Google photo")
        wait("the photo") { near(Color.CYAN, players.game.photo) }
        assertFalse("nothing is linked", called(0, "POST /v1/links/google"))
        assertFalse(players.list.current.linked)
    }

    @Test
    fun linkingGoogleBringsItsPhotoWhenThereIsNone() {
        googlePhoto = picture(512, 512, Color.CYAN)
        val players = start()
        val photos = players.game.together.photos
        players.game.together.sheet = Sheet.Account
        play(300)
        wait("the choices") { showing("Link Google") }
        tap("Link Google")
        wait("linked") { isShown("Remove Google") }
        assertTrue(near(Color.CYAN, players.game.photo))
        play(300)
        shot("photo-6-account")
        tap("Remove Google")
        wait("taken off") { showing("Link Google") }
        assertNull("not in the list of accounts", photos.google)
        assertTrue("but theirs until they remove it", near(Color.CYAN, players.game.photo))

        photos.pick(OwnPhoto(OwnPhoto.square(picture(512, 512, Color.MAGENTA))!!))
        tap("Link Google")
        wait("linked again") { isShown("Remove Google") }
        assertTrue("never instead of one they picked", near(Color.MAGENTA, players.game.photo))
        assertTrue(near(Color.CYAN, photos.google?.asAndroidBitmap()?.getPixel(256, 256)))
    }

    @Test
    fun anotherProfileHereBringsItsOwnPhoto() {
        googlePhoto = picture(512, 512, Color.CYAN)
        val players = start()
        players.game.together.photos.pick(OwnPhoto(OwnPhoto.square(picture(512, 512, Color.MAGENTA))!!))
        relays[0].taken = """{"linked":false,"found":{"id":"FOUND234","name":"Old Me","avatar":"toyking","friends":3},"mine":{"id":"7KQ4M2XP","name":"Ana","friends":2,"goes":true},"ticket":"t"}"""
        players.game.together.sheet = Sheet.Account
        play(300)
        wait("the choices") { showing("Link Google") }
        tap("Link Google")
        wait("the choice") { showing("already has a profile: Old Me") }
        assertTrue("nothing yet", near(Color.MAGENTA, players.game.photo))
        assertNull(players.game.together.photos.google)
        tap("Use Old Me")
        wait("moved, and not with Ana's photo") { near(Color.CYAN, players.game.photo) }
    }

    @Test
    fun gettingAProfileBackBringsTheGooglePhoto() {
        googlePhoto = picture(512, 512, Color.CYAN)
        val players = start(hasProfile = false)
        relays[0].isBlank = true
        relays[0].taken = oldMe
        tap("Make a profile")
        tap("Sign in with Google")
        wait("back") { players.game.together.player.me?.id == "FOUND234" && players.game.together.sheet == null }
        assertTrue(near(Color.CYAN, players.game.photo))

        // One more player, from another phone.
        players.game.together.sheet = Sheet.NewProfile
        play(300)
        nextIsBlank = true
        googlePhoto = picture(512, 512, Color.YELLOW)
        nextTaken = oldMe.replace("FOUND234", "FOUND567")
        tap("Sign in with Google")
        wait("the other one plays") { players.list.playing != PhoneProfile.FIRST }
        assertTrue(near(Color.YELLOW, players.game.photo))
        assertEquals("each their own", setOf(2), storages.values.map { it.pictures.size }.toSet())
    }

    @Test
    fun eachProfileHasItsOwnPhotoAndDeletingTakesItAlong() {
        val players = start()
        val ana = players.game
        ana.together.photos.pick(OwnPhoto(OwnPhoto.square(picture(512, 512, Color.MAGENTA))!!))
        relays[0].links = """{"provider":"email","since":1}"""
        ana.together.sheet = Sheet.NewProfile
        play(300)
        tap("Change avatar")
        assertFalse("not Ana's", showing("Remove photo"))
        upload(picture(600, 900, Color.YELLOW))
        tap("Done")
        shot("photo-7-new-profile")
        assertTrue("Ana keeps hers", near(Color.MAGENTA, ana.photo))
        tap("Create")
        wait("the new one plays") { players.game !== ana }
        play(600)
        assertTrue(near(Color.YELLOW, players.game.photo))
        val gone = players.list.playing
        players.game.closeTutorial()
        players.game.leaveRun(Screen.HOME)
        openCards(players)
        tap("Show Ana")
        play(600)
        wait("Ana's card") { true }
        shot("photo-8-other-card")

        players.game.together.sheet = Sheet.EditPlayer
        play(300)
        tap("Delete Profile")
        tap("Delete")
        wait("Ana plays") { players.list.playing == PhoneProfile.FIRST }
        assertEquals(listOf(gone), forgotten)
        assertTrue("Ana still has hers", near(Color.MAGENTA, players.game.photo))

        // The last one's things stay on the phone, but not the photo.
        players.game.together.photos.takeGoogle(OwnPhoto.square(picture(512, 512, Color.CYAN)))
        players.game.together.sheet = Sheet.EditPlayer
        play(300)
        tap("Delete Profile")
        tap("Delete")
        wait("no profile") { players.game.together.player.needsProfile }
        assertNull(players.game.photo)
        assertNull(players.game.together.photos.google)
        assertEquals(emptySet<String>(), storages[PhoneProfile.FIRST]!!.pictures.keys)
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
            PhoneProfiles(all = listOf(PhoneProfile(PhoneProfile.FIRST), PhoneProfile("b", "Nana", "toygrandma", linked = true, level = 4, rings = 1_240, gems = 18, rank = "Career 5", season = "Gold II"), PhoneProfile("c", "Leo the very long name ab", "toyrobot", linked = true))).encoded(),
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
