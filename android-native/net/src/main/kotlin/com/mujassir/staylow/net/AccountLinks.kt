package com.mujassir.staylow.net

import kotlinx.serialization.Serializable

/** An account linked to a profile, made here or on another phone. */
@Serializable
data class AccountLink(
    /** As the relay names it: 'email', 'google', 'apple', 'gamecenter', 'playgames', or one this version doesn't know. */
    val provider: String,
    /** Which account: a masked email address or its name there. */
    val label: String? = null,
) {
    val title: String
        get() = when (provider) {
            "email" -> "Email"
            "google" -> "Google"
            "apple" -> "Sign in with Apple"
            "gamecenter" -> "Game Center"
            "playgames" -> "Play Games"
            else -> "Account"
        }
}

/** What is linked, and what the relay can link: nothing on an older relay, or with linking off there. */
@Serializable
data class LinkState(val links: List<AccountLink> = emptyList(), val methods: List<String> = emptyList()) {
    val isLinked: Boolean get() = links.isNotEmpty()

    /** Email is what this phone can link. */
    val canLink: Boolean get() = EMAIL in methods

    companion object {
        const val EMAIL = "email"
    }
}

/** A profile as the player sees it when an account turns out to be another's. */
@Serializable
data class LinkCard(
    val id: String,
    val name: String,
    val avatar: String? = null,
    val friends: Int = 0,
    /** Ours only: using the other one deletes it, as nothing else leads to it. */
    val goes: Boolean = false,
)

/** The account belongs to another profile. */
data class LinkConflict(val found: LinkCard, val mine: LinkCard, val ticket: String)

sealed interface LinkOutcome {
    data class Linked(val state: LinkState) : LinkOutcome
    data class Taken(val conflict: LinkConflict) : LinkOutcome
}

/**
 * Accounts linked to a player's profile (Server/relay, "Linked accounts"): they get the player ID, name and
 * friends back on a new phone. Every call throws [RelayFailure] for the page to show.
 */
class AccountLinks(private val identity: PlayerIdentity) {
    @Serializable
    private class Reply(
        val linked: Boolean? = null,
        val links: List<AccountLink> = emptyList(),
        val methods: List<String> = emptyList(),
        val found: LinkCard? = null,
        val mine: LinkCard? = null,
        val ticket: String? = null,
        val profile: MyProfile? = null,
    ) {
        val state get() = LinkState(links, methods)
    }

    @Serializable
    private class Empty

    private fun body(vararg values: Pair<String, String>) = RelayApi.json.encodeToString(mapOf(*values))

    suspend fun load(): LinkState = try {
        identity.call("GET", "v1/links", Reply.serializer()).state
    } catch (e: RelayFailure) {
        if (e.isUnknownRoute) LinkState() else throw e
    }

    /** Sends a 6-digit code to the address. */
    suspend fun sendCode(email: String) {
        identity.call("POST", "v1/links/email/code", Empty.serializer(), body("email" to email.trim()))
    }

    /** The code from the email. */
    suspend fun linkEmail(code: String): LinkOutcome {
        val reply = identity.call("POST", "v1/links/email", Reply.serializer(), body("code" to code))
        if (reply.linked == true) return LinkOutcome.Linked(reply.state)
        return LinkOutcome.Taken(
            LinkConflict(reply.found ?: throw RelayFailure.Server(), reply.mine ?: throw RelayFailure.Server(), reply.ticket ?: throw RelayFailure.Server()),
        )
    }

    /** This phone's player becomes the found profile. Give it to [PlayerProfile.moved]. */
    suspend fun useFound(conflict: LinkConflict): MyProfile =
        identity.call("POST", "v1/links/resolve", Reply.serializer(), body("ticket" to conflict.ticket, "action" to "switch")).profile ?: throw RelayFailure.Server()

    suspend fun remove(provider: String): LinkState = identity.call("DELETE", "v1/links/$provider", Reply.serializer()).state

    companion object {
        /** Enough to ask the relay, which has the last word. */
        fun looksLikeEmail(text: String): Boolean {
            val parts = text.trim().split('@')
            return parts.size == 2 && parts[0].isNotEmpty() && text.trim().none { it.isWhitespace() } &&
                '.' in parts[1] && !parts[1].startsWith('.') && !parts[1].endsWith('.')
        }
    }
}
