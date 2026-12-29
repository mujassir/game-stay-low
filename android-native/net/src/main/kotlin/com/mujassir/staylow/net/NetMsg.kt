package com.mujassir.staylow.net

import com.mujassir.staylow.engine.MatchAssist
import com.mujassir.staylow.engine.MatchAttack
import com.mujassir.staylow.engine.MatchMode
import com.mujassir.staylow.engine.MatchPlayer
import com.mujassir.staylow.engine.MatchRunResult
import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonObject

/**
 * What phones say to each other in a game, one JSON object per line. iPhones speak the same: an
 * object with one key, the message's name, holding its values.
 */
@Serializable
sealed interface NetMsg {
    /** Guest → captain, first thing after connecting. */
    @Serializable
    data class Hello(
        val id: String,
        val name: String,
        val appVersion: String,
        val protocolVersion: Int,
        val profile: String? = null,
        val avatar: String? = null,
        /** Career title and season tier as numbers, for the match's bars. Older versions send none. */
        val career: Int? = null,
        val season: Int? = null,
    ) : NetMsg

    /** Captain → guest: can't join (full, started or another version). */
    @Serializable
    data class Refused(@SerialName("_0") val reason: String) : NetMsg

    /** Captain → a nearby player: asks them to join. They answer with [Hello] or [Decline]. */
    @Serializable
    data class Invite(val hostID: String, val hostName: String, val mode: MatchMode) : NetMsg

    @Serializable
    data object Decline : NetMsg

    /** Captain → guests: who is in, the mode, and online who was invited, whenever it changes. */
    @Serializable
    data class Lobby(
        val mode: MatchMode,
        val players: List<MatchPlayer>,
        val ready: List<String>,
        val waiting: List<WaitingPlayer>? = null,
    ) : NetMsg

    /** Guest → captain: I invited this player online; put them on the list. */
    @Serializable
    data class Invited(val from: String, val player: WaitingPlayer) : NetMsg

    /** Guest → captain: please ask this nearby player to join. */
    @Serializable
    data class AddPlayer(val from: String, val playerID: String) : NetMsg

    @Serializable
    data class Ready(val from: String, val isReady: Boolean) : NetMsg

    /**
     * Captain → guests: start after [startInMs], with these players. [bars]: the match's bar level
     * ([com.mujassir.staylow.engine.MatchBars.level]); older versions send none and play plain bars.
     */
    @Serializable
    data class Start(
        val seed: ULong,
        val mode: MatchMode,
        val startInMs: Int,
        val players: List<MatchPlayer>,
        val bars: Int? = null,
    ) : NetMsg

    /** About 15 times a second while alive. See [com.mujassir.staylow.engine.MatchBall] for the places. */
    @Serializable
    data class Ball(
        val from: String,
        val t: Double,
        val x: Double,
        val y: Double,
        val bar: Int? = null,
        val score: Int,
        val level: Int,
        val progress: Int,
        val sx: Double? = null,
        val sy: Double? = null,
    ) : NetMsg

    @Serializable
    data class Died(val from: String, val result: MatchRunResult) : NetMsg

    /** Tag Team: down, waiting for [need] more rings from the partner. */
    @Serializable
    data class Down(val from: String, val need: Int, val deadline: Double) : NetMsg

    /** Tag Team, from the downed phone: the rings collected so far, so both hearts fill the same. */
    @Serializable
    data class RescueProgress(val from: String, val got: Int) : NetMsg

    @Serializable
    data class Revived(val from: String) : NetMsg

    /** Tag Team: a magnet or slowdown shared with the partner. */
    @Serializable
    data class Assist(val from: String, val to: String, val assist: MatchAssist, val seconds: Double) : NetMsg

    /** A full Burst at one player. */
    @Serializable
    data class Attack(val from: String, val to: String, val attack: MatchAttack) : NetMsg

    @Serializable
    data class Rematch(val from: String) : NetMsg

    /** Captain → a guest who isn't Ready: we're waiting for you. */
    @Serializable
    data class Nudge(val from: String) : NetMsg

    /** That player left; when it is the captain, the game is over. */
    @Serializable
    data class Left(@SerialName("_0") val id: String) : NetMsg

    @Serializable
    data class Ping(@SerialName("_0") val time: Double) : NetMsg

    @Serializable
    data class Pong(@SerialName("_0") val time: Double) : NetMsg

    fun encoded(): String = NetMsgFormat.encode(this)

    /** The player it says it's from, where it says. */
    val sender: String?
        get() = when (this) {
            is Invited -> from
            is AddPlayer -> from
            is Ready -> from
            is Ball -> from
            is Died -> from
            is Down -> from
            is RescueProgress -> from
            is Revived -> from
            is Rematch -> from
            is Nudge -> from
            is Attack -> from
            is Assist -> from
            is Left -> id
            is Hello, is Refused, is Invite, Decline, is Lobby, is Start, is Ping, is Pong -> null
        }

    companion object {
        /** Phones with another number can't play together. */
        const val PROTOCOL_VERSION = 11

        /** Null for anything this version doesn't know: it is dropped, as iPhones do. */
        fun decode(line: String): NetMsg? = NetMsgFormat.decode(line)
    }
}

/** Invited to an online team and not in it yet, by player ID. */
@Serializable
data class WaitingPlayer(
    val id: String,
    val name: String,
    val avatar: String? = null,
    /** An [InviteStatus]. Older versions don't send it. */
    val status: String? = null,
)

/** Outside [NetMsg], whose messages must be loaded before this table of them. */
private object NetMsgFormat {
    // iPhones reject a message with a missing value, even one that has a default.
    private val json = Json {
        encodeDefaults = true
        explicitNulls = false
        ignoreUnknownKeys = true
    }

    private class Kind<T : NetMsg>(val name: String, val type: Class<T>, val serializer: KSerializer<T>) {
        fun write(message: NetMsg) = json.encodeToJsonElement(serializer, type.cast(message))
    }

    private val kinds = listOf(
        Kind("ball", NetMsg.Ball::class.java, NetMsg.Ball.serializer()),
        Kind("ping", NetMsg.Ping::class.java, NetMsg.Ping.serializer()),
        Kind("pong", NetMsg.Pong::class.java, NetMsg.Pong.serializer()),
        Kind("hello", NetMsg.Hello::class.java, NetMsg.Hello.serializer()),
        Kind("refused", NetMsg.Refused::class.java, NetMsg.Refused.serializer()),
        Kind("invite", NetMsg.Invite::class.java, NetMsg.Invite.serializer()),
        Kind("decline", NetMsg.Decline::class.java, NetMsg.Decline.serializer()),
        Kind("lobby", NetMsg.Lobby::class.java, NetMsg.Lobby.serializer()),
        Kind("invited", NetMsg.Invited::class.java, NetMsg.Invited.serializer()),
        Kind("addPlayer", NetMsg.AddPlayer::class.java, NetMsg.AddPlayer.serializer()),
        Kind("ready", NetMsg.Ready::class.java, NetMsg.Ready.serializer()),
        Kind("start", NetMsg.Start::class.java, NetMsg.Start.serializer()),
        Kind("died", NetMsg.Died::class.java, NetMsg.Died.serializer()),
        Kind("down", NetMsg.Down::class.java, NetMsg.Down.serializer()),
        Kind("rescueProgress", NetMsg.RescueProgress::class.java, NetMsg.RescueProgress.serializer()),
        Kind("revived", NetMsg.Revived::class.java, NetMsg.Revived.serializer()),
        Kind("assist", NetMsg.Assist::class.java, NetMsg.Assist.serializer()),
        Kind("attack", NetMsg.Attack::class.java, NetMsg.Attack.serializer()),
        Kind("rematch", NetMsg.Rematch::class.java, NetMsg.Rematch.serializer()),
        Kind("nudge", NetMsg.Nudge::class.java, NetMsg.Nudge.serializer()),
        Kind("left", NetMsg.Left::class.java, NetMsg.Left.serializer()),
    )

    fun encode(message: NetMsg): String {
        val kind = kinds.first { it.type.isInstance(message) }
        return JsonObject(mapOf(kind.name to kind.write(message))).toString()
    }

    fun decode(line: String): NetMsg? = runCatching {
        val message = json.parseToJsonElement(line).jsonObject
        val kind = kinds.first { it.name in message }
        json.decodeFromJsonElement(kind.serializer, message.getValue(kind.name).jsonObject)
    }.getOrNull()
}
