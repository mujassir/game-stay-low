package com.mujassir.staylow.net

import java.security.SecureRandom
import java.util.Base64
import java.util.Locale
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

@Serializable
data class MyProfile(
    /** The public, unique player ID, without the dash. */
    val id: String,
    val name: String,
    /** Others can find us by name. The ID always finds us. */
    val findable: Boolean,
    val avatar: String? = null,
    /** The name we sent isn't allowed; the relay kept [name]. */
    val nameRefused: Boolean = false,
)

@Serializable
enum class Relation {
    @SerialName("none")
    NONE,

    @SerialName("friends")
    FRIENDS,

    /** We asked them. */
    @SerialName("sent")
    SENT,

    /** They asked us. */
    @SerialName("received")
    RECEIVED,
}

/** Another player, as the lists show them. */
interface Person {
    val id: String
    val shownName: String
    val avatar: String?
}

@Serializable
data class Friend(
    override val id: String,
    val name: String,
    override val avatar: String? = null,
    /** Ours for them; only we see it. */
    val nickname: String? = null,
    val pinned: Boolean = false,
    val state: Relation,
) : Person {
    override val shownName: String get() = nickname ?: name
}

/** Found by searching, or someone we shared an online room with in the last 30 days. */
@Serializable
data class Found(
    override val id: String,
    val name: String,
    override val avatar: String? = null,
    val relation: Relation,
    /** Recent players: milliseconds since 1970. */
    val played: Double = 0.0,
) : Person {
    override val shownName: String get() = name
}

@Serializable
data class Blocked(override val id: String, val name: String, override val avatar: String? = null) : Person {
    override val shownName: String get() = name
}

enum class ReportReason(val wire: String, val title: String) {
    NAME("name", "Offensive name"),
    VOICE("voice", "Abusive voice chat"),
    CHEATING("cheating", "Cheating"),
    OTHER("other", "Something else"),
}

data class ProfileState(
    val me: MyProfile? = null,
    /** Friends and requests both ways, pinned first, then by name. */
    val people: List<Friend> = emptyList(),
    val friendsLoaded: Boolean = false,
    val recent: List<Found> = emptyList(),
    val blocked: List<Blocked> = emptyList(),
    /** The player agreed to have a profile, now or before. Nothing is sent before that. */
    val hasAgreed: Boolean = false,
    /** The player deleted their profile here: don't make another until they ask. */
    val isDeleted: Boolean = false,
    val problem: String? = null,
) {
    /** Online play and friends wait for one. */
    val needsProfile: Boolean get() = isDeleted || !hasAgreed
    val friends: List<Friend> get() = people.filter { it.state == Relation.FRIENDS }
    val received: List<Friend> get() = people.filter { it.state == Relation.RECEIVED }
    val sent: List<Friend> get() = people.filter { it.state == Relation.SENT }

    fun relation(id: String): Relation =
        people.firstOrNull { it.id == id }?.state ?: recent.firstOrNull { it.id == id }?.relation ?: Relation.NONE
}

/** Settings of the profile kept on the phone, outside any backup. */
interface ProfileStore {
    var savedProfile: String?
    var deleted: Boolean
}

/** Keeps the profile's secret where a reinstall or a new phone can find it again. */
interface SecretKeeper {
    suspend fun read(): String?
    suspend fun write(secret: String)
    suspend fun delete()
}

/**
 * This player's profile and friends, kept by the relay. The profile outlives the phone's key: a
 * secret gets it back after a reinstall.
 */
class PlayerProfile(
    private val identity: PlayerIdentity,
    private val secrets: SecretKeeper,
    private val store: ProfileStore,
    /** The name used in games, nearby ones too. */
    private val gameName: () -> String,
    private val useName: (String) -> Unit,
) {
    private val _state = MutableStateFlow(
        store.savedProfile?.let { runCatching { RelayApi.json.decodeFromString(MyProfile.serializer(), it) }.getOrNull() }
            .let { ProfileState(me = it, hasAgreed = it != null, isDeleted = store.deleted) },
    )
    val state: StateFlow<ProfileState> = _state.asStateFlow()
    private val now get() = _state.value

    @Serializable
    private class Changes(val secret: String, val name: String? = null, val findable: Boolean? = null, val avatar: String? = null)

    @Serializable
    private class Query(val query: String)

    @Serializable
    private class Edit(val nickname: String? = null, val pinned: Boolean? = null)

    @Serializable
    private class Empty

    @Serializable
    private class FriendsReply(val friends: List<Friend>)

    @Serializable
    private class FoundReply(val players: List<Found>)

    @Serializable
    private class BlockedReply(val players: List<Blocked>)

    @Serializable
    private class StateReply(val state: Relation)

    // MARK: - Profile

    /** Gets the profile, with the name used in games. Only once the player has made one. */
    suspend fun load() {
        // After a reinstall only the secret is left: the player agreed before.
        if (!now.isDeleted && !now.hasAgreed && secrets.read() != null) _state.update { it.copy(hasAgreed = true) }
        if (!now.needsProfile) perform { save(name = gameName().takeIf { it.isNotEmpty() }).also { if (gameName().isEmpty()) useName(it.name) } }
    }

    /** The player said yes on Make a Profile. Throws for the page to show. */
    suspend fun make(name: String, findable: Boolean) {
        // Before the server hears of it: a refused name would leave a profile called "Player".
        if (PlayerName.isOffensive(name)) throw RelayFailure.Refused(NOT_ALLOWED)
        val made = save(name = name, findable = findable)
        store.deleted = false
        _state.update { it.copy(isDeleted = false, hasAgreed = true, problem = null) }
        keep(made)
        useName(made.name)
        if (made.nameRefused) throw RelayFailure.Refused(NOT_ALLOWED)
    }

    /** From the edit page. A name that isn't allowed stays as it was. */
    suspend fun saveCard(name: String, avatar: String?) {
        val saved = save(name = name, avatar = avatar.orEmpty())
        if (saved.nameRefused) throw RelayFailure.Refused(NOT_ALLOWED)
        useName(saved.name)
        _state.update { it.copy(problem = null) }
    }

    /** The player changed their name on the Multiplayer page. */
    suspend fun nameChanged() {
        if (now.me != null && now.me?.name != gameName()) load()
    }

    suspend fun setFindable(findable: Boolean) = perform { save(findable = findable) }

    suspend fun delete() = perform {
        identity.call("DELETE", "v1/profile", Empty.serializer())
        secrets.delete()
        store.deleted = true
        store.savedProfile = null
        _state.value = ProfileState(isDeleted = true)
    }

    private suspend fun save(name: String? = null, findable: Boolean? = null, avatar: String? = null): MyProfile {
        // Saved before the relay hears of it, so a lost answer loses nothing.
        val secret = secrets.read() ?: newSecret().also { secrets.write(it) }
        val body = RelayApi.json.encodeToString(Changes.serializer(), Changes(secret, name, findable, avatar))
        val saved = identity.call("POST", "v1/profile", MyProfile.serializer(), body)
        if (!now.isDeleted) keep(saved)
        return saved
    }

    private fun keep(me: MyProfile) {
        store.savedProfile = RelayApi.json.encodeToString(MyProfile.serializer(), me)
        _state.update { it.copy(me = me) }
    }

    private fun newSecret(): String =
        Base64.getUrlEncoder().withoutPadding().encodeToString(ByteArray(32).also(SecureRandom()::nextBytes))

    // MARK: - Friends

    private suspend fun fetchFriends() {
        val friends = identity.call("GET", "v1/friends", FriendsReply.serializer()).friends
        _state.update { it.copy(people = friends, friendsLoaded = true) }
    }

    suspend fun loadFriends() {
        if (now.me != null) perform { fetchFriends() }
    }

    /** Everything on the Friends page. */
    suspend fun loadAll() {
        if (now.me != null) perform { fetchAll() }
    }

    private suspend fun fetchAll() = coroutineScope {
        val recent = async { identity.call("GET", "v1/recent", FoundReply.serializer()).players }
        val blocked = async { identity.call("GET", "v1/blocks", BlockedReply.serializer()).players }
        fetchFriends()
        val (played, hidden) = recent.await() to blocked.await()
        _state.update { it.copy(recent = played, blocked = hidden) }
    }

    /** Players with this ID, or whose name starts with it. Throws for the page to show. */
    suspend fun search(query: String): List<Found> =
        identity.call("POST", "v1/players/search", FoundReply.serializer(), RelayApi.json.encodeToString(Query.serializer(), Query(query))).players

    /** Sends a friend request, or accepts theirs. How things stand now, or null on a problem. */
    suspend fun add(id: String): Relation? {
        var state: Relation? = null
        perform {
            state = identity.call("POST", "v1/friends/$id", StateReply.serializer()).state
            fetchFriends()
        }
        return state
    }

    /** Removes a friend, declines their request, or takes ours back. */
    suspend fun remove(id: String) = perform {
        identity.call("DELETE", "v1/friends/$id", Empty.serializer())
        _state.update { s -> s.copy(people = s.people.filter { it.id != id }) }
    }

    /** An empty nickname goes back to their own name. */
    suspend fun edit(id: String, nickname: String? = null, pinned: Boolean? = null) = perform {
        identity.call("PATCH", "v1/friends/$id", Empty.serializer(), RelayApi.json.encodeToString(Edit.serializer(), Edit(nickname, pinned)))
        fetchFriends()
    }

    /** They can't find us, ask to be friends or join our online games any more. True once the relay has it. */
    suspend fun block(id: String): Boolean {
        var done = false
        perform {
            identity.call("POST", "v1/blocks/$id", Empty.serializer())
            done = true
            fetchAll()
        }
        return done
    }

    suspend fun unblock(id: String) = perform {
        identity.call("DELETE", "v1/blocks/$id", Empty.serializer())
        fetchAll()
    }

    /** True once the relay has it. */
    suspend fun report(id: String, reason: ReportReason): Boolean {
        var sent = false
        perform {
            identity.call("POST", "v1/reports/$id", Empty.serializer(), """{"reason":"${reason.wire}"}""")
            sent = true
        }
        return sent
    }

    fun dismissProblem() = _state.update { it.copy(problem = null) }

    private suspend fun perform(work: suspend () -> Unit) {
        try {
            work()
            _state.update { it.copy(problem = null) }
        } catch (e: CancellationException) {
            throw e
        } catch (e: RelayFailure) {
            _state.update { it.copy(problem = e.message) }
        }
    }

    companion object {
        private const val NOT_ALLOWED = "That name isn’t allowed. Pick another."
        private const val ID_CHARACTERS = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"

        /** Shown and shared as 7KQ4-M2XP. */
        fun formatted(id: String): String = if (id.length == 8) "${id.take(4)}-${id.drop(4)}" else id

        /** As typed or pasted, dash and spaces dropped; null when it can't be an ID. */
        fun cleanId(text: String): String? =
            text.uppercase(Locale.ROOT).filter { it != '-' && !it.isWhitespace() }.takeIf { id -> id.length == 8 && id.all { it in ID_CHARACTERS } }
    }
}
