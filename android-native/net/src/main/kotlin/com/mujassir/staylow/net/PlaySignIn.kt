package com.mujassir.staylow.net

import java.security.MessageDigest
import java.util.Base64

/** A P-256 key that never leaves the phone's secure hardware. */
interface PhoneKey {
    val exists: Boolean

    /** A new key in place of any other. */
    fun create()

    /** The public half, as SubjectPublicKeyInfo. */
    val publicKey: ByteArray

    /** SHA-256 with ECDSA, in DER. */
    fun sign(text: ByteArray): ByteArray
}

/**
 * Release builds: Google Play vouches once that this is the real game on a real phone, for a key made on this phone.
 * After that the key is enough. The server's side is Server/relay/src/playIntegrity.ts.
 */
class PlaySignIn(
    private val key: PhoneKey,
    private val vault: Vault,
    /** Google Play's word for a request hash; null when it can't give one. */
    private val integrityToken: suspend (requestHash: String) -> String?,
) : SignInMethod {
    override suspend fun signIn(api: RelayApi): SignIn {
        if (!key.exists) {
            vault.delete(REGISTERED)
            key.create()
        }
        if (vault.read(REGISTERED) != null) {
            try {
                return renew(api)
            } catch (e: RelayFailure.Rejected) {
                if (e.status != UNKNOWN_KEY) throw e
                vault.delete(REGISTERED)
            }
        }
        return try {
            register(api).also { vault.write(REGISTERED, "yes") }
        } catch (e: RelayFailure.Rejected) {
            if (e.status != KEY_TAKEN) throw e
            // Registered before, but the answer never got here.
            vault.write(REGISTERED, "yes")
            renew(api)
        }
    }

    private suspend fun register(api: RelayApi): SignIn {
        val challenge = api.challenge()
        val text = "staylow-register-v1\n$challenge"
        val publicKey = encode(key.publicKey)
        val token = integrityToken(encode(sha256("$text\n$publicKey".toByteArray())))
            ?: throw RelayFailure.Rejected("Google Play couldn’t check it. Try again in a moment", 0)
        return api.post(
            "v1/player/android",
            mapOf("publicKey" to publicKey, "integrityToken" to token, "challenge" to challenge, "signature" to encode(key.sign(text.toByteArray()))),
        )
    }

    private suspend fun renew(api: RelayApi): SignIn {
        val challenge = api.challenge()
        val signature = key.sign("staylow-token-v1\n$challenge".toByteArray())
        return api.post(
            "v1/token/android",
            mapOf("keyId" to encode(sha256(key.publicKey)), "challenge" to challenge, "signature" to encode(signature)),
        )
    }

    private fun sha256(bytes: ByteArray) = MessageDigest.getInstance("SHA-256").digest(bytes)
    private fun encode(bytes: ByteArray) = Base64.getUrlEncoder().withoutPadding().encodeToString(bytes)

    private companion object {
        const val REGISTERED = "playRegistered"
        const val UNKNOWN_KEY = 404
        const val KEY_TAKEN = 409
    }
}
