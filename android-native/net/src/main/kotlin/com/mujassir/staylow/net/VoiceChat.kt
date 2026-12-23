package com.mujassir.staylow.net

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable

/** The phone's side of a voice call: WebRTC on Android. */
interface VoiceEngine {
    enum class Event {
        CONNECTED,
        FAILED,

        /** Another player's sound arrived: say again who we hear and how loud. */
        RECEIVING,
    }

    class Offer(val sdp: String, val mid: String)

    /** Opens the connection and offers our microphone; null when it can't. */
    suspend fun start(sendMic: Boolean): Offer?
    suspend fun accept(answer: String)

    /** The server's offer with others' microphones; our answer. */
    suspend fun answer(offer: String): String
    fun setMicOn(on: Boolean)

    /** One player we hear, by where their sound arrives; 0 is silent, 1 as sent. */
    fun setVolume(mid: String, volume: Double)

    /** How loud each player we hear is now, 0 to 1. */
    suspend fun levels(): Map<String, Double>
    fun stop()
}

data class VoiceState(
    val status: Status = Status.OFF,
    /** Our microphone is off; we still hear the others. */
    val isMuted: Boolean = false,
    /** Not allowed to use the microphone: we only listen. */
    val micDenied: Boolean = false,
    /** Game ids of everyone in voice, us included. */
    val inVoice: Set<String> = emptySet(),
    /** Players this phone doesn't want to hear. */
    val silenced: Set<String> = emptySet(),
    val someoneTalking: Boolean = false,
) {
    enum class Status {
        OFF,

        /** Connecting, or about to try again after a problem. */
        CONNECTING,
        ON,

        /** Couldn't connect after several tries. */
        FAILED,
    }

    val isActive: Boolean get() = status == Status.ON || status == Status.CONNECTING
}

/**
 * Voice chat for an online game: one connection to the voice server sends our microphone and
 * receives everyone else's. The relay sets it up and checks that only players in the room talk
 * and listen; the room tells everyone who is in voice.
 */
class VoiceChat(
    private val engine: VoiceEngine,
    private val identity: PlayerIdentity,
    private val scope: CoroutineScope,
    /** Asks for the microphone; false when the player says no. */
    private val askForMic: suspend () -> Boolean,
    private val clock: () -> Double,
) : MatchVoice {
    private val _state = MutableStateFlow(VoiceState())
    val state: StateFlow<VoiceState> = _state.asStateFlow()
    private val now get() = _state.value

    /** Someone else's voice in Settings, 0 to 2. */
    var volume = 1.0
        set(value) {
            field = value
            applyVolumes()
        }

    private val plan = VoicePlan()
    private var inBackground = false

    /** The engine was started and not yet stopped. */
    private var isOpen = false
    private var reconnect: Job? = null
    private var session: String? = null
    private var peers: List<VoicePeer> = emptyList()

    /** Publisher session → where their sound arrives here. */
    private val receiving = HashMap<String, String>()

    /** Times asked for a session without getting it: someone who has just joined isn't ready at once. */
    private val attempts = HashMap<String, Int>()
    private var call: Job? = null
    private var retry: Job? = null
    private var syncing: Job? = null
    private var needsSync = false
    private var lastTalk = Double.NEGATIVE_INFINITY

    @Serializable
    private class Publish(val offer: String, val mid: String, val member: String)

    @Serializable
    private class Published(val session: String, val answer: String)

    @Serializable
    private class Subscribe(val session: String, val publishers: List<String>)

    @Serializable
    private class Subscribed(val offer: String? = null, val tracks: List<Track> = emptyList()) {
        @Serializable
        class Track(val session: String, val mid: String)
    }

    @Serializable
    private class Answer(val session: String, val answer: String)

    @Serializable
    private class Empty

    /** Join the voice of this room. Fine to call again while in it. */
    override fun start(code: String, member: String) {
        if (!plan.join(VoicePlan.Room(code, member))) return
        disconnect()
        connect()
    }

    /** The room closed or changed: voice ends with it. */
    override fun roomClosed() {
        plan.leave()
        disconnect()
        peers = emptyList()
        _state.update { it.copy(status = VoiceState.Status.OFF, inVoice = emptySet(), silenced = emptySet()) }
    }

    /** Only listening so far: connects again, now with our microphone. The relay swaps the old session for the new one. */
    fun micAllowed() {
        if (!now.micDenied || !now.isActive) return
        disconnect()
        connect()
    }

    fun enterBackground() {
        inBackground = true
    }

    /** Back in the game: connect, if voice waited for us. */
    fun enterForeground() {
        inBackground = false
        if (now.status == VoiceState.Status.CONNECTING && call == null && reconnect == null) connect()
    }

    fun setMuted(muted: Boolean) {
        if (now.micDenied) return
        _state.update { it.copy(isMuted = muted) }
        if (isOpen) engine.setMicOn(!muted)
    }

    /** Stop, or start again, hearing one player, on this phone only. */
    override fun setSilenced(member: String, silenced: Boolean) {
        _state.update { it.copy(silenced = if (silenced) it.silenced + member else it.silenced - member) }
        applyVolumes()
    }

    override fun peersChanged(peers: List<VoicePeer>) {
        this.peers = peers
        _state.update { it.copy(inVoice = peers.mapTo(HashSet()) { p -> p.member }) }
        val live = peers.mapTo(HashSet()) { it.session }
        receiving.keys.retainAll(live)
        attempts.keys.retainAll(live)
        sync()
    }

    private fun connect() {
        val room = plan.room ?: return
        _state.update { it.copy(status = VoiceState.Status.CONNECTING) }
        // Android gives no microphone in the background (sharing the code in another app): on return.
        if (inBackground) return
        call = scope.launch { connect(room) }
    }

    private suspend fun connect(room: VoicePlan.Room) {
        try {
            // Without the microphone we still listen.
            val allowed = askForMic()
            _state.update { it.copy(micDenied = !allowed, isMuted = if (allowed) it.isMuted && !it.micDenied else true) }
            isOpen = true
            val offer = engine.start(sendMic = allowed) ?: return problem(null)
            engine.setMicOn(!now.isMuted)
            val published = post(room.code, "publish", Publish(offer.sdp, offer.mid, room.member), Publish.serializer(), Published.serializer())
            engine.accept(published.answer)
            session = published.session
            _state.update { it.copy(status = VoiceState.Status.ON) }
            // Muted while connecting.
            engine.setMicOn(!now.isMuted)
            sync()
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            return problem(e)
        }
        watchLevels()
    }

    /** From the engine; never about a connection already stopped. */
    fun engineEvent(event: VoiceEngine.Event) {
        if (!isOpen) return
        when (event) {
            VoiceEngine.Event.CONNECTED -> plan.connected()
            VoiceEngine.Event.FAILED -> problem(null)
            VoiceEngine.Event.RECEIVING -> applyVolumes()
        }
    }

    /** Couldn't connect, or lost it: again in a moment, as long as we're in the room. */
    private fun problem(error: Exception?) {
        disconnect()
        // The server has no voice: no use asking again.
        val delay = if (error is RelayFailure.Server && error.status == 503) null else plan.failed()
        _state.update { it.copy(status = if (delay == null) VoiceState.Status.FAILED else VoiceState.Status.CONNECTING) }
        if (delay == null) return
        reconnect = scope.launch {
            delay(delay * 1000L)
            reconnect = null
            connect()
        }
    }

    /** Hear everyone in voice we don't hear yet, one exchange at a time. */
    private fun sync() {
        if (syncing?.isActive == true) {
            needsSync = true
            return
        }
        if (now.status != VoiceState.Status.ON) return
        syncing = scope.launch {
            do {
                needsSync = false
                hearNew()
            } while (needsSync)
        }
    }

    private suspend fun hearNew() {
        val code = plan.room?.code ?: return
        val session = session ?: return
        val wanted = peers.map { it.session }.filter { it != session && it !in receiving }
        if (wanted.isEmpty()) return
        var offered = false
        try {
            val reply = post(code, "subscribe", Subscribe(session, wanted), Subscribe.serializer(), Subscribed.serializer())
            for (track in reply.tracks) if (peers.any { it.session == track.session }) {
                receiving[track.session] = track.mid
                attempts -= track.session
            }
            if (reply.offer != null) {
                offered = true
                val answer = engine.answer(reply.offer)
                post(code, "answer", Answer(session, answer), Answer.serializer(), Empty.serializer())
            }
            applyVolumes()
            tryLater(wanted.filter { it !in receiving })
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            // Half-way through an exchange, or no longer known to the room: only a new connection sorts that out.
            if (offered || e is RelayFailure.Refused && e.status == 403) problem(e) else tryLater(wanted)
        }
    }

    /** Again in a moment, a little later each time (half a second, up to five), while they're in voice. */
    private fun tryLater(sessions: List<String>) {
        val missing = sessions.filter { s -> peers.any { it.session == s } }
        if (missing.isEmpty()) return
        for (s in missing) attempts[s] = (attempts[s] ?: 0) + 1
        if (retry != null) return
        val wait = minOf(5.0, 0.5 * attempts.values.max())
        retry = scope.launch {
            delay((wait * 1000).toLong())
            retry = null
            sync()
        }
    }

    private fun silencedMids(): Set<String> =
        peers.filter { it.member in now.silenced }.mapNotNullTo(HashSet()) { receiving[it.session] }

    private fun applyVolumes() {
        val silent = silencedMids()
        if (isOpen) for (mid in receiving.values) engine.setVolume(mid, if (mid in silent) 0.0 else volume)
    }

    /** Anyone above room noise is talking; held for a moment between words. */
    private suspend fun watchLevels() {
        while (scope.isActive && now.status == VoiceState.Status.ON) {
            delay(LEVEL_MS)
            val silent = silencedMids()
            // Levels are read before our own volume is applied.
            val loud = volume > 0 && receiving.isNotEmpty() && engine.levels().any { it.key !in silent && it.value > TALK_LEVEL }
            val time = clock()
            if (loud) lastTalk = time
            val talking = time - lastTalk < TALK_HOLD
            if (talking != now.someoneTalking) _state.update { it.copy(someoneTalking = talking) }
        }
    }

    private suspend fun <B, T> post(
        code: String,
        action: String,
        body: B,
        write: kotlinx.serialization.SerializationStrategy<B>,
        read: kotlinx.serialization.DeserializationStrategy<T>,
    ): T = identity.call("POST", "v1/rooms/$code/voice/$action", read, RelayApi.json.encodeToString(write, body))

    private fun disconnect() {
        reconnect?.cancel()
        reconnect = null
        retry?.cancel()
        retry = null
        syncing?.cancel()
        syncing = null
        needsSync = false
        session = null
        receiving.clear()
        attempts.clear()
        lastTalk = Double.NEGATIVE_INFINITY
        if (now.someoneTalking) _state.update { it.copy(someoneTalking = false) }
        // May be what called this; it ends at its next wait.
        call?.cancel()
        call = null
        if (isOpen) engine.stop()
        isOpen = false
    }

    private companion object {
        const val LEVEL_MS = 200L

        /** Speech is well above this, room noise below. */
        const val TALK_LEVEL = 0.02
        const val TALK_HOLD = 0.9
    }
}
