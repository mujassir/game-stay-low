package com.mujassir.staylow.net

/** One two-way line of messages to another phone. Everything happens on the main thread. */
interface Wire {
    fun open(listener: WireListener)
    fun send(line: String)
    fun close()
}

interface WireListener {
    fun onReady()
    fun onLine(line: String)
    fun onClosed()
}

/** What a phone shows to the others nearby: its player's name, and [txt] saying who and what it is doing. */
data class NearbyService(val name: String, val txt: Map<String, String>, val endpoint: Any? = null)

/** Finds phones on the same Wi‑Fi or hotspot and connects to them. Calls back on the main thread. */
interface NearbyNetwork {
    fun listen(service: NearbyService, accept: (Wire) -> Unit)
    fun update(service: NearbyService)
    fun stopListening()
    fun browse(found: (List<NearbyService>) -> Unit)
    fun stopBrowsing()
    fun connect(service: NearbyService): Wire
}

enum class RoomRole(val wire: String) { HOST("host"), GUEST("guest") }

/** Someone in a room's voice chat: their id in the game, and the session with their microphone. */
@kotlinx.serialization.Serializable
data class VoicePeer(val member: String, val session: String)

sealed interface RoomEvent {
    /** Captain: the room is ours, friends can join with the code. */
    data object Hosting : RoomEvent

    /** Guest: in the room. */
    data object Welcome : RoomEvent

    /** Captain: a guest is in. [copies]: the relay gives them the other guests' balls. */
    data class Join(val peer: String, val copies: Boolean = false) : RoomEvent
    data class Left(val peer: String) : RoomEvent

    /** Guest: the captain left, the room is closed. */
    data object HostLeft : RoomEvent
    data class Voice(val peers: List<VoicePeer>) : RoomEvent

    /** Public player IDs by id in the game, to report or block. */
    data class Players(val ids: Map<String, String>) : RoomEvent

    /** The room said no: notFound, full, taken, noProfile, suspended or unavailable. */
    data class Refused(val error: String) : RoomEvent

    /** A message: from a guest ([peer]) for the captain, or from the captain (null). */
    data class Line(val peer: String?, val text: String) : RoomEvent

    /** Gone, for whatever reason. [reason] when we never got in, to show the player. */
    data class Closed(val reason: String?) : RoomEvent
}

/** A room on the relay. The captain names the guest each message is for. */
interface Room {
    val code: String
    fun send(line: String, peer: String?)
    fun kick(peer: String)

    /** Leaves; no more events. The captain leaving closes the room for everyone. */
    fun close()
}

fun interface Rooms {
    fun open(code: String, role: RoomRole, member: String, onEvent: (RoomEvent) -> Unit): Room
}

/** Voice chat, as the match uses it. */
interface MatchVoice {
    fun start(code: String, member: String)
    fun roomClosed()
    fun peersChanged(peers: List<VoicePeer>)
    fun setSilenced(member: String, silenced: Boolean)
}
