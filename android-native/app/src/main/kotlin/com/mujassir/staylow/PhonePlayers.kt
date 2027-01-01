package com.mujassir.staylow

import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.ImageBitmap
import com.mujassir.staylow.device.PhoneParts
import com.mujassir.staylow.net.AccountLinks
import com.mujassir.staylow.net.AccountProof
import com.mujassir.staylow.net.InviteLine
import com.mujassir.staylow.net.PlayerIdentity
import com.mujassir.staylow.net.PlayerProfile
import com.mujassir.staylow.net.ProfileStore
import com.mujassir.staylow.net.RelayFailure
import com.mujassir.staylow.progression.FileStorage
import com.mujassir.staylow.progression.PhoneProfile
import com.mujassir.staylow.progression.PhoneProfiles
import com.mujassir.staylow.progression.Profile
import com.mujassir.staylow.progression.Storage
import java.time.Clock
import java.util.UUID
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.withContext

/** Where each player's things are kept. Tests bring their own. */
interface PlayerPlaces {
    /** The list of players itself. */
    val list: Storage
    fun storage(id: String): Storage

    /** With an own identity for the relay, which so sees one player per profile. */
    fun parts(id: String): PhoneParts

    /** Everything of [id] on this phone goes. */
    fun forget(id: String)
}

/** The players on this phone. One plays at a time; nothing is shared but the phone's own settings (sound, controls, look). */
@Stable
class PhonePlayers(
    private val places: PlayerPlaces,
    private val clock: Clock = Clock.systemDefaultZone(),
    private val newGame: (players: PhonePlayers, isFirst: Boolean, storage: Storage, parts: PhoneParts) -> GameModel,
) {
    private var saved by mutableStateOf(PhoneProfiles.decoded(places.list.read(PhoneProfiles.FILE)))

    var game: GameModel by mutableStateOf(open(saved.playing))
        private set

    /** The activity moves along to the new game. */
    var onSwitch: (from: GameModel, to: GameModel) -> Unit = { _, _ -> }

    /** With what the one playing has right now. */
    val list: PhoneProfiles get() = saved.changed(saved.playing) { asPlayed(game) }

    private fun open(id: String, storage: Storage = places.storage(id), parts: PhoneParts = places.parts(id)) =
        newGame(this, id == PhoneProfile.FIRST, storage, parts)

    private fun save(next: PhoneProfiles) {
        saved = next
        places.list.write(PhoneProfiles.FILE, next.encoded())
    }

    /** The own photo of one who isn't playing, for their card. */
    suspend fun photo(id: String): ImageBitmap? = withContext(Dispatchers.IO) { OwnPhotos.read(places.storage(id)) }

    private fun PhoneProfile.asPlayed(game: GameModel): PhoneProfile {
        val me = game.together.player.takeUnless { it.needsProfile }?.me
        return copy(
            name = me?.name ?: game.together.typedName.ifBlank { "Player" }, avatar = me?.avatar, playerId = me?.id,
            linked = linked && me != null,
            level = game.progress.map.currentLevel, rings = game.progress.rings, gems = game.progress.gems,
            rank = game.progress.ladders.rank.name, season = game.season.rank.name,
        )
    }

    fun switchTo(id: String) {
        if (id != saved.playing && saved.all.any { it.id == id }) change(list.playing(id))
    }

    /** From the game on screen to the one [next] says is playing. */
    private fun change(next: PhoneProfiles, storage: Storage = places.storage(next.playing), parts: PhoneParts = places.parts(next.playing)) {
        val old = game
        old.close()
        save(next)
        val new = open(next.playing, storage, parts)
        new.profile.takeSettings(old.progress.settings)
        new.profile.setGraphics(old.device.graphics)
        game = new
        onSwitch(old, new)
        new.enterForeground()
    }

    /** Deleted at the relay already: off this phone too, and the next one plays. */
    fun removeCurrent() {
        val gone = saved.playing
        val next = list.removing(gone)
        if (next.playing == gone) return
        change(next)
        places.forget(gone)
        // Pick who plays.
        game.together.sheet = Sheet.Profiles
    }

    // MARK: - Linked accounts

    fun setLinked(linked: Boolean) = save(saved.changed(saved.playing) { copy(linked = linked) })

    /** Asks the relay first about the one playing: linked or not may have changed on another phone. */
    suspend fun findUnlinked(): PhoneProfile? {
        if (!game.together.player.needsProfile) setLinked(game.together.links.load().isLinked)
        return list.unlinked
    }

    // MARK: - Getting a profile back

    /** For the one playing, who has none. Throws [RelayFailure] for the page to show. */
    suspend fun getBack(proof: AccountProof) {
        val together = game.together
        together.profile.getBack(proof, together.links) { taken(it, otherThan = list.playing) }
        together.photos.takeGoogle(proof, together.google)
        try {
            setLinked(together.links.load().isLinked)
        } catch (_: RelayFailure) {
            // They are back; asked again before it matters.
        }
    }

    /** As one more player on this phone, who then plays. */
    suspend fun addBack(proof: AccountProof) {
        if (!list.hasRoom) throw RelayFailure.Refused(NO_ROOM)
        val draft = ProfileDraft(places, clock, game)
        try {
            draft.profile.getBack(proof, draft.links) { taken(it, otherThan = "") }
        } catch (e: RelayFailure) {
            // Only off this phone: the relay may know them as the found player by now.
            draft.flush()
            places.forget(draft.id)
            throw e
        }
        draft.photos.takeGoogle(proof, game.together.google)
        add(draft, linked = true)
    }

    /** Two profiles on one phone can't be the same player. */
    private fun taken(playerId: String, otherThan: String): String? =
        list.playerNamed(playerId, otherThan)?.let { "${it.name} on this phone already uses that account." }

    // MARK: - A new one

    /** Throws [RelayFailure] for the page to show, leaving nothing behind. */
    suspend fun draft(name: String, avatar: String?): ProfileDraft {
        val draft = ProfileDraft(places, clock, game)
        try {
            draft.make(name, avatar)
        } catch (e: RelayFailure) {
            drop(draft)
            throw e
        }
        return draft
    }

    /** The player changed their mind. */
    suspend fun drop(draft: ProfileDraft) {
        if (draft.profile.state.value.me != null) draft.profile.delete()
        draft.flush()
        places.forget(draft.id)
    }

    /** On the list, and playing. False when the rules say no. */
    fun add(draft: ProfileDraft, linked: Boolean): Boolean {
        val next = list.adding(PhoneProfile(draft.id, linked = linked))
        if (next.playing != draft.id) return false
        draft.flush()
        change(next, draft.storage, draft.parts)
        return true
    }

    companion object {
        const val NO_ROOM = "This phone has no place for another profile."
    }
}

/** A player being made: known to the relay, but not on the list yet. */
class ProfileDraft internal constructor(places: PlayerPlaces, clock: Clock, phone: GameModel) {
    internal val id = UUID.randomUUID().toString().take(8)
    internal val storage = places.storage(id)
    internal val parts = places.parts(id)
    private val own = Profile(storage, clock).apply {
        takeSettings(phone.progress.settings)
        setGraphics(phone.device.graphics)
        // Android's own answers count for the whole phone.
        changeTogether { copy(micAsked = phone.device.together.micAsked) }
        changeNotify { phone.device.notify.copy(sent = null, sentAt = 0) }
    }
    private val scope = MainScope()
    private val identity = PlayerIdentity(parts.api, parts.signIn, parts.vault, scope)
    private val store = object : ProfileStore {
        override var savedProfile: String?
            get() = own.device.together.profile
            set(value) = own.changeTogether { copy(profile = value) }
        override var deleted: Boolean
            get() = own.device.together.profileDeleted
            set(value) = own.changeTogether { copy(profileDeleted = value) }
    }
    val profile = PlayerProfile(
        identity, InviteLine(parts.api, identity), parts.secrets, store, { own.device.together.name.trim() }, { name -> own.changeTogether { copy(name = name) } },
    )
    val links = AccountLinks(identity)

    /** For when they play. */
    val photos = OwnPhotos(storage)

    internal suspend fun make(name: String, avatar: String?) {
        // Others find a new player by ID only, until the player says otherwise.
        profile.make(name, findable = false)
        profile.saveCard(name, avatar, findable = false)
    }

    internal fun flush() {
        own.close()
        (storage as? FileStorage)?.flush()
    }
}
