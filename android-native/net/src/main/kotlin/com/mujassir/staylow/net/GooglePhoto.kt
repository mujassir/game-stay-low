package com.mujassir.staylow.net

import java.net.URI
import java.util.Base64
import kotlinx.serialization.Serializable

/** The photo of a Google account, as the token of a sign-in names it. */
object GooglePhoto {
    /** Sharp at the largest it's shown. */
    const val SIDE = 512

    @Serializable
    private class Claims(val nonce: String? = null, val picture: String? = null)

    /** Where the photo is, from a token that came straight from Google for the sign-in with this [nonce]. Null when there is none. */
    fun address(token: String, nonce: String): String? {
        val body = token.split('.').takeIf { it.size == 3 }?.get(1) ?: return null
        val claims = runCatching { RelayApi.json.decodeFromString(Claims.serializer(), Base64.getUrlDecoder().decode(body).decodeToString()) }.getOrNull()
        if (claims?.nonce != nonce) return null
        // Google gives a small one, 96 across, and says so at the end of the address.
        val large = claims.picture?.replace(Regex("=s\\d+-c$"), "=s$SIDE-c") ?: return null
        val at = runCatching { URI(large) }.getOrNull() ?: return null
        return large.takeIf { at.scheme == "https" && at.host?.endsWith(".googleusercontent.com") == true }
    }
}
