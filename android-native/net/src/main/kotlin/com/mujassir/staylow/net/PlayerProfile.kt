package com.mujassir.staylow.net

import java.security.SecureRandom
import java.util.Base64
import java.util.Locale
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.serialization.EncodeDefault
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
/** Where the player is, for how often to look for invites. */
enum class InvitePlace { MULTIPLAYER, MENUS, RUN }

/**
 * Seconds until the next look. With the live line ([InviteLine]) only now and then, in case it
 * missed something and to show us online (the relay's 75 seconds allow two misses). Else quickest
 * where players wait for each other. Slower everywhere once the server has had enough for today,
 * or when it doesn't answer.
 */
fun inviteWait(place: InvitePlace, answered: Boolean, slow: Boolean, live: Boolean): Int = when {
    live && answered -> 30
    !answered || slow || place == InvitePlace.RUN -> 5
    place == InvitePlace.MULTIPLAYER -> 1
    else -> 2
}

interface Person {
    val id: String
    val shownName: String
    val avatar: String?

    /** Has the game open now. Null when the relay doesn't say. */
    val online: Boolean? get() = null

    /** A [TeamState], for [team]. */
    val game: String? get() = null
}

/** The online team someone is in: a place is free, a match is on with a place in the next one, or full. */
enum class TeamState(val wire: String) { OPEN("open"), PLAYING("playing"), FULL("full") }

/** Null: in no online team, as far as we know. */
val Person.team: TeamState? get() = TeamState.entries.firstOrNull { it.wire == game }

/** What they're doing now, on their profile. Null when the relay doesn't say. */
val Person.status: String?
    get() = when {
        online == null -> null
        online == false -> "Offline"
        team == TeamState.PLAYING -> "In a match"
        team != null -> "In a team"
        else -> "Online"
    }

/** Someone asks to join our team. */
@Serializable
data class JoinAsk(
    val id: String,
    /** Our nickname for them, if any. */
    val name: String,
    val publicName: String,
    val avatar: String? = null,
    val friend: Boolean = true,
) {
    fun invitee() = WaitingFriend(id, name, publicName, avatar)
}

/** How the one whose team we asked to join stands, as the relay says it. */
@Serializable
data class Asked(val id: String, val status: String)

/** Whose team we asked to join. */
data class Asking(
    val id: String,
    val name: String,
    /** Not at the relay yet. */
    val isSending: Boolean = true,
    /** The relay has listed it: once gone from there, it's over. */
    val isListed: Boolean = false,
    /** Their match is on: they're asked after it. */
    val waitsForMatch: Boolean = false,
) {
    /** After the relay's latest word: how it stands, or null when it's over, and what to tell the player then. */
    fun next(asked: List<Asked>, invited: Boolean): Pair<Asking?, String?> {
        // Their yes. Lists from before the relay had our ask say nothing about it.
        if (invited || isSending) return this to null
        return when (val status = asked.firstOrNull { it.id == id }?.status) {
            null -> if (isListed) null to "$name didn’t answer." else this to null
            "declined" -> null to "$name said not now."
            "full" -> null to "Their team is full now."
            "gone" -> null to "$name isn’t in a team any more."
            else -> copy(isListed = true, waitsForMatch = status == "playing") to null
        }
    }
}

/** As asked into a game: the others see their own name, not our nickname for them. */
fun Person.invitee() = WaitingFriend(id, shownName, if (this is Friend) name else shownName, avatar)

@Serializable
data class Friend(
    override val id: String,
    val name: String,
    override val avatar: String? = null,
    /** Ours for them; only we see it. */
    val nickname: String? = null,
    val pinned: Boolean = false,
    val state: Relation,
    override val online: Boolean? = null,
    override val game: String? = null,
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
    override val online: Boolean? = null,
    override val game: String? = null,
) : Person {
    override val shownName: String get() = name
}

@Serializable
data class Blocked(override val id: String, val name: String, override val avatar: String? = null) : Person {
    override val shownName: String get() = name
}

/** A friend, or someone from a recent game, asks us into their online game. */
@Serializable
data class GameInvite(
    val id: String,
    /** Our nickname for them, if any. */
    val name: String,
    val avatar: String? = null,
    val code: String,
    val friend: Boolean? = null,
)

/** Someone asks to be friends. */
@Serializable
data class FriendRequest(val id: String, val name: String, val avatar: String? = null)

/** One we asked into a game, and how they stand: an [InviteStatus]. */
@Serializable
data class SentInvite(val id: String, val code: String, val status: String)

/** What the player is doing, for those whose invites wait here. */
/**
 * Invites that were waiting and are gone from the relay's list without an answer from us. One from
 * the same player with a new code is the same invite still.
 */
fun missedInvites(before: List<GameInvite>, now: List<GameInvite>): List<GameInvite> = before.filter { old -> now.none { it.id == old.id } }

enum class OwnStatus(val wire: String) { FREE("free"), PLAYING("playing"), TEAM("team") }

enum class ReportReason(val wire: String, val title: String) {
    NAME("name", "Offensive name"),
    VOICE("voice", "Abusive voice chat"),
    CHEATING("cheating", "Cheating"),
    OTHER("other", "Something else"),
}

/** Players to play with now on top; otherwise the order stays. */
private fun <T : Person> List<T>.onlineFirst(): List<T> = sortedByDescending { it.online == true }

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
    /** From the last few minutes, newest first, without the answered ones. */
    val gameInvites: List<GameInvite> = emptyList(),
    /** Friend requests to ask about now, newest first: not answered, nor put off with Later. */
    val newRequests: List<FriendRequest> = emptyList(),
    /** Who wants to join our team, first come first, without the answered ones. */
    val joinAsks: List<JoinAsk> = emptyList(),
    /** We asked to join this player's team. Their yes is an invite, taken without asking us again. */
    val asking: Asking? = null,
    /** Why that came to nothing. */
    val askNote: String? = null,
) {
    /** Online play and friends wait for one. */
    val needsProfile: Boolean get() = isDeleted || !hasAgreed
    /** Online first, then as in [people]. */
    val friends: List<Friend> get() = people.filter { it.state == Relation.FRIENDS }.onlineFirst()
    val received: List<Friend> get() = people.filter { it.state == Relation.RECEIVED }
    val sent: List<Friend> get() = people.filter { it.state == Relation.SENT }

    /**
     * Recent players who aren't friends: those have their own list, which knows better than the
     * older answer in [recent]. Online first, then newest.
     */
    val recentStrangers: List<Found>
        get() = recent.filter { player ->
            val relation = if (friendsLoaded) people.firstOrNull { it.id == player.id }?.state else player.relation
            relation != Relation.FRIENDS
        }.onlineFirst()

    /** Once loaded, the friends list knows better than the older answer in [recent]. */
    fun relation(id: String): Relation =
        people.firstOrNull { it.id == id }?.state ?: recent.firstOrNull { it.id == id }?.relation?.takeIf { !friendsLoaded } ?: Relation.NONE

    /** The newest we know of [person]. Of others than friends, only [recent] says who's online. */
    fun latest(person: Person): Person =
        friends.firstOrNull { it.id == person.id } ?: recent.firstOrNull { it.id == person.id } ?: person

    /** When we last played online with them, in milliseconds since 1970. Null: not in the last 30 days. */
    fun played(id: String): Double? = recent.firstOrNull { it.id == id }?.played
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
    private val inviteLine: InviteLine,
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
    private class Code(val code: String)

    @Serializable
    private class Status(val status: String)

    @Serializable
    private class WaitingReply(
        val invites: List<GameInvite> = emptyList(),
        val requests: List<FriendRequest> = emptyList(),
        /** Null from an older relay. */
        val sent: List<SentInvite>? = null,
        val asks: List<JoinAsk> = emptyList(),
        val asked: List<Asked> = emptyList(),
        val slow: Boolean = false,
    )

    @Serializable
    private class Game(val game: String)

    /** Answered here, while the relay still lists them. */
    private val answeredAsks = HashSet<String>()

    /** An ask that came to nothing here, still to take back. */
    private var lostAsk: String? = null

    /** The server asks for fewer looks for invites, until tomorrow. */
    var invitesSlow = false
        private set

    /** How those we asked into a game stand. */
    var onSent: (List<SentInvite>) -> Unit = {}

    /** The player asked someone to be friends, or said yes. */
    var onAdded: () -> Unit = {}

    /** For the notification list: our friends as the relay lists them, and whose profile they are. */
    var onFriends: (List<Friend>, me: String) -> Unit = { _, _ -> }

    /** We accepted this player's request ourselves. */
    var onAccepted: (Friend) -> Unit = {}

    /** An invite that was waiting ended without an answer from us. */
    var onMissed: (GameInvite) -> Unit = {}

    /** A blocked player, by ID, or with null everyone: the profile was deleted. */
    var onForget: (String?) -> Unit = {}

    /** The profile is gone, or this is another player from now on: what was only theirs goes. */
    var onLeft: () -> Unit = {}

    /** Codes answered here: the relay may still list them for a moment. */
    private val answeredCodes = HashSet<String>()

    /**
     * Answered or put off here, while the relay still lists them. Later lasts until the app is
     * next opened; the request stays on the Friends page.
     */
    private val quietRequests = HashSet<String>()

    /** Invites and friend requests come by themselves now. */
    val invitesLive: StateFlow<Boolean> get() = inviteLine.isOpen

    /** How often the line said something: an answer asked for before that is older news. */
    private var saidOnLine = 0

    /** This relay doesn't know invites yet: don't keep asking. */
    private var invitesUnknown = false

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
    suspend fun saveCard(name: String, avatar: String?, findable: Boolean) {
        val saved = save(name = name, findable = findable, avatar = avatar.orEmpty())
        if (saved.nameRefused) throw RelayFailure.Refused(NOT_ALLOWED)
        useName(saved.name)
        _state.update { it.copy(problem = null) }
    }

    /** The player changed their name on the Multiplayer page. */
    suspend fun nameChanged() {
        if (now.me != null && now.me?.name != gameName()) load()
    }

    suspend fun delete() = perform {
        identity.call("DELETE", "v1/profile", Empty.serializer())
        secrets.delete()
        store.deleted = true
        store.savedProfile = null
        _state.value = ProfileState(isDeleted = true)
        onForget(null)
        onLeft()
    }

    /**
     * For a player without a profile here: the one an account belongs to becomes theirs, or [RelayFailure] says why not.
     * The relay only looks an account up for a phone with a profile, so a blank one stands in meanwhile.
     * [refuse] may turn a found player ID down, with the words for the page.
     */
    suspend fun getBack(proof: AccountProof, links: AccountLinks, refuse: (playerId: String) -> String?) {
        val kept = secrets.read()
        // Not saved, and no name sent: nothing here changes if this comes to nothing.
        val body = RelayApi.json.encodeToString(Changes.serializer(), Changes(kept ?: newSecret()))
        val blank = identity.call("POST", "v1/profile", MyProfile.serializer(), body)
        // The relay still knew this phone: that profile is theirs, not one to throw away.
        if (kept != null || blank.name != BLANK_NAME || blank.avatar != null || blank.findable || links.load().isLinked || hasPeople()) return moved(blank)
        val found = try {
            when (val outcome = links.link(proof)) {
                is LinkOutcome.Linked -> throw RelayFailure.Refused("No Stay Low profile is linked to that account.")
                is LinkOutcome.Taken -> outcome.conflict.also { conflict -> refuse(conflict.found.id)?.let { throw RelayFailure.Refused(it) } }
            }
        } catch (e: RelayFailure) {
            try {
                identity.call("DELETE", "v1/profile", Empty.serializer())
            } catch (_: RelayFailure) {
                // It is used the next time.
            }
            throw e
        }
        // From here on nothing is deleted, even when no answer comes: this phone may be the found player already.
        moved(links.useFound(found))
    }

    private suspend fun hasPeople() = identity.call("GET", "v1/friends", FriendsReply.serializer()).friends.isNotEmpty()

    /** A linked account brought another profile here: [me] is ours from now on, with its own friends. */
    suspend fun moved(me: MyProfile) {
        store.deleted = false
        // Whose it was stays until [keep] has seen who it is now.
        _state.value = ProfileState(me = now.me, hasAgreed = true)
        keep(me)
        useName(me.name)
        onForget(null)
        perform {
            // With our secret, so a reinstall gets this profile back and not the one we left.
            save()
            fetchAll()
        }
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
        if (now.me != null && now.me?.id != me.id) onLeft()
        store.savedProfile = RelayApi.json.encodeToString(MyProfile.serializer(), me)
        _state.update { it.copy(me = me) }
    }

    private fun newSecret(): String =
        Base64.getUrlEncoder().withoutPadding().encodeToString(ByteArray(32).also(SecureRandom()::nextBytes))

    // MARK: - Friends

    private suspend fun fetchFriends() {
        val friends = identity.call("GET", "v1/friends", FriendsReply.serializer()).friends
        _state.update { it.copy(people = friends, friendsLoaded = true) }
        now.me?.let { onFriends(now.friends, it.id) }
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
            onAdded()
            // Their request, accepted here: nothing new to us when the list comes.
            if (state == Relation.FRIENDS) now.people.firstOrNull { it.id == id }?.let(onAccepted)
            fetchFriends()
        }
        return state
    }

    /** Removes a friend, declines their request, or takes ours back. */
    suspend fun remove(id: String) = perform {
        identity.call("DELETE", "v1/friends/$id", Empty.serializer())
        _state.update { s -> s.copy(people = s.people.filter { it.id != id }) }
    }

    // MARK: - Notifications

    /** Where Google reaches this phone, and about what. */
    @Serializable
    data class PushTarget(val token: String, val invites: Boolean, val friends: Boolean, val strangers: Boolean, @EncodeDefault val platform: String = "fcm")

    /** Null: not any more. Throws for the caller to try again later. */
    suspend fun setPush(target: PushTarget?) {
        if (target == null) identity.call("DELETE", "v1/push", Empty.serializer())
        else identity.call("PUT", "v1/push", Empty.serializer(), RelayApi.json.encodeToString(PushTarget.serializer(), target))
    }

    // MARK: - Waiting for an answer

    /** Asks a friend into the room with this code. Throws for the team page to say. */
    suspend fun invite(id: String, code: String) {
        identity.call("POST", "v1/invites/$id", Empty.serializer(), RelayApi.json.encodeToString(Code.serializer(), Code(code)))
    }

    /** Our own invite to this player. */
    suspend fun takeBackInvite(id: String) {
        try {
            identity.call("DELETE", "v1/invites/$id/sent", Empty.serializer())
        } catch (_: RelayFailure) {
            // It runs out by itself.
        }
    }

    /** Who is online now, for the green dots, and with whom we played. Quiet: a problem with this is no news. */
    suspend fun refresh(withRecent: Boolean = true) {
        if (now.me == null || now.needsProfile) return
        try {
            fetchFriends()
            if (!withRecent) return
            val recent = identity.call("GET", "v1/recent", FoundReply.serializer()).players
            _state.update { it.copy(recent = recent) }
        } catch (_: RelayFailure) {
            // The next look may work.
        }
    }

    /** Hears of friends' games and friend requests at once, until cancelled. */
    suspend fun keepInviteLine() = coroutineScope {
        state.map { it.me != null && !it.needsProfile }.distinctUntilChanged().collectLatest { wanted ->
            if (wanted) inviteLine.keep { text ->
                val said = runCatching { RelayApi.json.decodeFromString(WaitingReply.serializer(), text) }.getOrNull() ?: return@keep
                saidOnLine++
                if (take(said)) launch { loadFriends() }
                launch { dropLostAsk() }
            }
        }
    }

    /**
     * Friends' games and friend requests. Quiet: the next look may work. False when there was
     * nobody to ask or no answer.
     */
    suspend fun checkWaiting(): Boolean {
        if (now.me == null || now.needsProfile || invitesUnknown) return false
        val said = saidOnLine
        val reply = try {
            identity.call("GET", "v1/invites", WaitingReply.serializer())
        } catch (e: RelayFailure) {
            invitesUnknown = e.isUnknownRoute
            return false
        }
        invitesSlow = reply.slow
        if (said == saidOnLine && take(reply)) loadFriends()
        dropLostAsk()
        return true
    }

    /** True when the friend requests changed: the count on Friends is old. */
    private fun take(reply: WaitingReply): Boolean {
        if (now.me == null || now.needsProfile) return false
        // Answered and gone: a new request from them asks again.
        quietRequests.retainAll(reply.requests.map { it.id }.toSet())
        // The same for a game: taken off the team and added back, or a change of mind.
        answeredCodes.retainAll(reply.invites.map { it.code }.toSet())
        answeredAsks.retainAll(reply.asks.map { it.id }.toSet())
        val before = now.newRequests
        val asking = now.asking
        // Answered ones left the list at once, so what's gone now ended by itself.
        missedInvites(now.gameInvites, reply.invites).forEach(onMissed)
        _state.update { s ->
            s.copy(
                gameInvites = reply.invites.filter { it.code !in answeredCodes },
                newRequests = reply.requests.filter { it.id !in quietRequests },
                joinAsks = reply.asks.filter { it.id !in answeredAsks },
            )
        }
        if (asking != null) {
            val (next, note) = asking.next(reply.asked, invited = now.gameInvites.any { it.id == asking.id })
            _state.update { it.copy(asking = next, askNote = note ?: it.askNote) }
            if (next == null) lostAsk = asking.id
        }
        reply.sent?.let(onSent)
        return now.newRequests != before
    }

    /** Tells those who invited us what we're doing. Quiet: tried a few times, until cancelled. */
    suspend fun report(status: OwnStatus) {
        repeat(3) {
            try {
                identity.call("POST", "v1/invites", Empty.serializer(), RelayApi.json.encodeToString(Status.serializer(), Status(status.wire)))
                return
            } catch (e: RelayFailure) {
                if (e.isUnknownRoute) return
                delay(5_000)
            }
        }
    }

    /** Yes or no: it goes away here at once, then on the relay, which tells the sender of a no. */
    suspend fun answered(invite: GameInvite, declined: Boolean) {
        answeredCodes += invite.code
        _state.update { s -> s.copy(gameInvites = s.gameInvites.filter { it.id != invite.id }, asking = s.asking?.takeIf { it.id != invite.id }) }
        try {
            identity.call("DELETE", "v1/invites/${invite.id}" + if (declined) "?declined=1" else "", Empty.serializer())
        } catch (_: RelayFailure) {
            // It runs out by itself.
        }
    }

    // MARK: - Asking to join a team

    /** May we join their team? One at a time: asking another takes the last one back. */
    suspend fun askToJoin(id: String, name: String) {
        _state.update { it.copy(asking = Asking(id, name), askNote = null) }
        try {
            identity.call("POST", "v1/asks/$id", Empty.serializer())
            if (now.asking == null) takeBackAsk(id)
            else _state.update { s -> s.copy(asking = s.asking?.let { if (it.id == id) it.copy(isSending = false) else it }) }
        } catch (e: RelayFailure) {
            if (now.asking?.id != id) return
            _state.update { it.copy(asking = null, askNote = e.message) }
            // Their team changed since the lists came.
            refresh()
        }
    }

    /** Not any more: a change of mind, or another game. */
    suspend fun stopAsking() {
        val id = now.asking?.id ?: return
        _state.update { it.copy(asking = null) }
        takeBackAsk(id)
    }

    fun askNoteSeen() = _state.update { it.copy(askNote = null) }

    private suspend fun dropLostAsk() {
        val id = lostAsk ?: return
        lostAsk = null
        takeBackAsk(id)
        // Their button goes with what we just said.
        refresh()
    }

    private suspend fun takeBackAsk(id: String) {
        try {
            identity.call("DELETE", "v1/asks/$id/sent", Empty.serializer())
        } catch (_: RelayFailure) {
            // It runs out by itself.
        }
    }

    /** Yes or no to someone who wants to join. After a yes comes our invite. True once the relay has it. */
    suspend fun answer(ask: JoinAsk, yes: Boolean): Boolean {
        answeredAsks += ask.id
        _state.update { s -> s.copy(joinAsks = s.joinAsks.filter { it.id != ask.id }) }
        return try {
            identity.call("DELETE", "v1/asks/${ask.id}?answer=" + if (yes) "yes" else "no", Empty.serializer())
            true
        } catch (_: RelayFailure) {
            // It asks again.
            answeredAsks -= ask.id
            false
        }
    }

    /** Tells friends and recent players which team we're in, if any. Quiet: until the relay has it, or cancelled. */
    suspend fun report(team: TeamState?) {
        while (true) {
            try {
                identity.call("POST", "v1/game", Empty.serializer(), RelayApi.json.encodeToString(Game.serializer(), Game(team?.wire ?: "none")))
                return
            } catch (e: RelayFailure) {
                if (e.isUnknownRoute) return
                delay(10_000)
            }
        }
    }

    /** Accept or Reject on the prompt. If that fails, it asks again. */
    suspend fun answer(request: FriendRequest, accept: Boolean) {
        putOff(request)
        if (accept) add(request.id) else remove(request.id)
        if (now.problem != null) quietRequests -= request.id
    }

    /** Later on the prompt. */
    fun putOff(request: FriendRequest) {
        quietRequests += request.id
        _state.update { s -> s.copy(newRequests = s.newRequests.filter { it.id != request.id }) }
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
            onForget(id)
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
        /** What the relay calls a new profile that came without a name. */
        private const val BLANK_NAME = "Player"
        private const val NOT_ALLOWED = "That name isn’t allowed. Pick another."
        private const val ID_CHARACTERS = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"

        /** Older players have 8 characters. */
        private val ID_LENGTHS = setOf(6, 8)

        /** Shown and shared as 7KQ-M2X, or 7KQ4-M2XP. */
        fun formatted(id: String): String = if (id.length in ID_LENGTHS) "${id.take(id.length / 2)}-${id.drop(id.length / 2)}" else id

        /** As typed or pasted, dash and spaces dropped; null when it can't be an ID. */
        fun cleanId(text: String): String? =
            text.uppercase(Locale.ROOT).filter { it != '-' && !it.isWhitespace() }.takeIf { id -> id.length in ID_LENGTHS && id.all { it in ID_CHARACTERS } }
    }
}
