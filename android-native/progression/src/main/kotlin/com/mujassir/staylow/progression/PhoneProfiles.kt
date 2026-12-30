package com.mujassir.staylow.progression

import kotlinx.serialization.Serializable

/**
 * One of the players on this phone, as the Profiles page shows them. Everything else of theirs is kept
 * apart, in their own place: progress, hearts, friends, and who they are to the relay.
 */
@Serializable
data class PhoneProfile(
    /** Names their place on this phone. Never used again once they're gone. */
    val id: String,
    /** From here on as they last played. */
    val name: String = "",
    val avatar: String? = null,
    /** The public player ID; null without a player profile. */
    val playerId: String? = null,
    /** An account is linked, as far as this phone knows. */
    val linked: Boolean = false,
    val level: Int = 1,
    val rings: Int = 0,
    val gems: Int = 0,
    val rank: String = "",
    val season: String = "",
) {
    /** The player the phone had before there were profiles: theirs are the Play Games account and the backups. */
    val isFirst: Boolean get() = id == FIRST

    companion object {
        const val FIRST = "first"
    }
}

/** Who plays on this phone: up to [MAX], one of them without a linked account. */
@Serializable
data class PhoneProfiles(
    val playing: String = PhoneProfile.FIRST,
    val all: List<PhoneProfile> = listOf(PhoneProfile(PhoneProfile.FIRST)),
) {
    val current: PhoneProfile get() = all.first { it.id == playing }
    val hasRoom: Boolean get() = all.size < MAX

    /** Whoever has no account linked. Another one can't go without while there is one. */
    val unlinked: PhoneProfile? get() = all.firstOrNull { !it.linked }

    /** May [id] take its last account off? Not while another has none. */
    fun mayUnlink(id: String): Boolean = all.none { it.id != id && !it.linked }

    /** Who on this phone, other than [id], already is this player: two can't be one and the same. */
    fun playerNamed(playerId: String, otherThan: String): PhoneProfile? = all.firstOrNull { it.id != otherThan && it.playerId == playerId }

    fun changed(id: String, change: PhoneProfile.() -> PhoneProfile) = copy(all = all.map { if (it.id == id) it.change() else it })

    /** Adds and plays them. The same as before when it can't be. */
    fun adding(profile: PhoneProfile): PhoneProfiles =
        if (!hasRoom || all.any { it.id == profile.id } || !profile.linked && unlinked != null) this else copy(playing = profile.id, all = all + profile)

    fun playing(id: String): PhoneProfiles = if (all.any { it.id == id }) copy(playing = id) else this

    /** Without [id]; the next one plays if they did. The last one stays. */
    fun removing(id: String): PhoneProfiles {
        val left = all.filter { it.id != id }
        if (left.isEmpty() || left.size == all.size) return this
        return PhoneProfiles(if (playing == id) left.first().id else playing, left)
    }

    fun encoded(): String = json.encodeToString(serializer(), this)

    companion object {
        const val MAX = 3
        const val FILE = "profiles.json"

        /** The first player alone when there is no list, or none that makes sense. */
        fun decoded(text: String?): PhoneProfiles =
            text?.let { runCatching { json.decodeFromString<PhoneProfiles>(it) }.getOrNull() }?.takeIf { list -> list.all.any { it.id == list.playing } } ?: PhoneProfiles()
    }
}
