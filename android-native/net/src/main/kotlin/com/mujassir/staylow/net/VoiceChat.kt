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
    val problem: String? = null,
) {
    enum class Status { OFF, CONNECTING, ON, FAILED }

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

    private var code: String? = null
    private var member: String? = null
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

    override fun start(code: String, member: String) {
        if (now.isActive) return
        this.code = code
        this.member = member
        _state.update { it.copy(status = VoiceState.Status.CONNECTING, problem = null) }
        call = scope.launch { connect(code, member) }
    }

    /** Joins again after leaving voice, while still in the room. */
    fun rejoin() {
        start(code ?: return, member ?: return)
    }

    /** Leaves voice but not the game. */
    fun stop() {
        val code = code
        if (code != null && session != null) {
            scope.launch { runCatching { identity.call("POST", "v1/rooms/$code/voice/leave", Empty.serializer(), "{}") } }
        }
        tearDown(VoiceState.Status.OFF)
    }

    /** The room closed or changed: voice ends with it. */
    override fun roomClosed() {
        tearDown(VoiceState.Status.OFF)
        code = null
        member = null
        peers = emptyList()
        _state.update { it.copy(inVoice = emptySet(), silenced = emptySet()) }
    }

    fun setMuted(muted: Boolean) {
        if (now.micDenied) return
        _state.update { it.copy(isMuted = muted) }
        engine.setMicOn(!muted)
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

    private suspend fun connect(code: String, member: String) {
        try {
            // Without the microphone we still listen.
            val allowed = askForMic()
            _state.update { it.copy(micDenied = !allowed, isMuted = if (allowed) it.isMuted && !it.micDenied else true) }
            val offer = engine.start(sendMic = allowed) ?: return fail("Voice chat couldn’t start.")
            engine.setMicOn(!now.isMuted)
            val published = post(code, "publish", Publish(offer.sdp, offer.mid, member), Publish.serializer(), Published.serializer())
            engine.accept(published.answer)
            session = published.session
            _state.update { it.copy(status = VoiceState.Status.ON) }
            sync()
            watchLevels()
        } catch (e: CancellationException) {
            throw e
        } catch (e: RelayFailure.Refused) {
            fail(e.message ?: CANT_CONNECT)
        } catch (_: Exception) {
            fail(CANT_CONNECT)
        }
    }

    /** The connection to the voice server is lost. */
    fun connectionLost() {
        if (now.isActive) fail("Voice chat lost the connection.")
    }

    /** Hear everyone in voice we don't hear yet, one exchange at a time. */
    private fun sync() {
        if (syncing?.isActive == true) {
            needsSync = true
            return
        }
        val call = call ?: return
        if (now.status != VoiceState.Status.ON) return
        syncing = scope.launch(call) {
            do {
                needsSync = false
                hearNew()
            } while (needsSync)
        }
    }

    private suspend fun hearNew() {
        val code = code ?: return
        val session = session ?: return
        val wanted = peers.map { it.session }.filter { it != session && it !in receiving && (attempts[it] ?: 0) < MAX_ATTEMPTS }
        if (wanted.isEmpty()) return
        try {
            val reply = post(code, "subscribe", Subscribe(session, wanted), Subscribe.serializer(), Subscribed.serializer())
            for (track in reply.tracks) {
                receiving[track.session] = track.mid
                attempts -= track.session
            }
            if (reply.offer != null) {
                val answer = engine.answer(reply.offer)
                post(code, "answer", Answer(session, answer), Answer.serializer(), Empty.serializer())
            }
            applyVolumes()
            val missing = wanted.filter { it !in receiving }
            if (missing.isNotEmpty()) tryLater(missing)
        } catch (e: CancellationException) {
            throw e
        } catch (_: Exception) {
            wanted.forEach { receiving -= it }
            tryLater(wanted)
        }
    }

    /** Again in a moment, a little later each time: half a second, up to three. */
    private fun tryLater(sessions: List<String>) {
        for (s in sessions) attempts[s] = (attempts[s] ?: 0) + 1
        if (retry?.isActive == true) return
        val wait = minOf(3.0, 0.5 * (attempts.values.maxOrNull() ?: 1))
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
        for (mid in receiving.values) engine.setVolume(mid, if (mid in silent) 0.0 else volume)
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

    private fun fail(message: String) {
        // The job ends itself: leave it be.
        tearDown(VoiceState.Status.FAILED)
        _state.update { it.copy(problem = message) }
    }

    fun dismissProblem() = _state.update { it.copy(problem = null) }

    private fun tearDown(status: VoiceState.Status) {
        val wasActive = now.isActive
        retry?.cancel()
        retry = null
        val ending = call
        call = null
        syncing = null
        session = null
        receiving.clear()
        attempts.clear()
        lastTalk = Double.NEGATIVE_INFINITY
        _state.update { it.copy(status = status, someoneTalking = false) }
        if (wasActive) engine.stop()
        ending?.cancel()
    }

    private companion object {
        const val MAX_ATTEMPTS = 12
        const val LEVEL_MS = 200L

        /** Speech is well above this, room noise below. */
        const val TALK_LEVEL = 0.02
        const val TALK_HOLD = 0.9
        const val CANT_CONNECT = "Voice chat couldn’t connect."
    }
}
