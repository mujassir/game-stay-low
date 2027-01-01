package com.mujassir.staylow.device

import android.app.Activity
import androidx.compose.ui.graphics.ImageBitmap
import androidx.credentials.CredentialManager
import androidx.credentials.GetCredentialRequest
import androidx.credentials.exceptions.GetCredentialCancellationException
import androidx.credentials.exceptions.GetCredentialException
import androidx.credentials.exceptions.NoCredentialException
import com.google.android.libraries.identity.googleid.GetSignInWithGoogleOption
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential
import com.google.android.libraries.identity.googleid.GoogleIdTokenParsingException
import com.mujassir.staylow.OwnPhoto
import com.mujassir.staylow.R
import com.mujassir.staylow.net.GooglePhoto
import com.mujassir.staylow.net.RelayFailure
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.security.SecureRandom
import java.util.Base64
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** Google's own sheet. */
fun interface GoogleAccount {
    /** A token for the relay with [nonce] in it, or null when the player closed the sheet. */
    suspend fun token(activity: Activity, nonce: String): String?

    /** What is at the address of an account's photo, straight from Google. */
    suspend fun download(address: String): ByteArray = withContext(Dispatchers.IO) {
        val line = URL(address).openConnection() as HttpURLConnection
        try {
            line.connectTimeout = 8_000
            line.readTimeout = 8_000
            if (line.responseCode != 200) throw noPhoto()
            line.inputStream.use { it.readBytes() }
        } catch (_: IOException) {
            throw RelayFailure.Refused("Couldn’t reach Google. Check your connection.")
        } finally {
            line.disconnect()
        }
    }

    suspend fun photo(address: String): ImageBitmap {
        val bytes = download(address)
        return withContext(Dispatchers.Default) { OwnPhoto.square(bytes) } ?: throw noPhoto()
    }

    /** The photo of the account the player picks. It links nothing, and the relay hears nothing of it. Null when they closed the sheet. */
    suspend fun ownPhoto(activity: Activity): OwnPhoto? {
        val nonce = Base64.getUrlEncoder().withoutPadding().encodeToString(ByteArray(32).also(SecureRandom()::nextBytes))
        val token = try {
            token(activity, nonce) ?: return null
        } catch (_: NoGoogleAccount) {
            // An email has no photo to use instead.
            throw RelayFailure.Refused("No Google account on this phone. Add one in the phone’s settings.")
        }
        return OwnPhoto(photo(GooglePhoto.address(token, nonce) ?: throw noPhoto()), isGoogle = true)
    }
}

class NoGoogleAccount : RelayFailure.Refused("No Google account on this phone. Add one in the phone’s settings, or use your email.")

private fun noPhoto() = RelayFailure.Refused("That Google account has no photo.")

/**
 * The token is made for the web client, which the relay knows (`GOOGLE_CLIENT_IDS`). Google also wants an Android
 * client in the same project, with this app's package and the certificate it is signed with.
 */
object GoogleSheet : GoogleAccount {
    override suspend fun token(activity: Activity, nonce: String): String? {
        val ask = GetSignInWithGoogleOption.Builder(activity.getString(R.string.google_web_client)).setNonce(nonce).build()
        try {
            val answer = CredentialManager.create(activity).getCredential(activity, GetCredentialRequest(listOf(ask)))
            return GoogleIdTokenCredential.createFrom(answer.credential.data).idToken
        } catch (e: GetCredentialCancellationException) {
            // Google also calls it cancelled when it turned the app or the account down, with a code in front.
            if (isRefusal(e.message)) throw failed()
            return null
        } catch (_: NoCredentialException) {
            throw NoGoogleAccount()
        } catch (_: GetCredentialException) {
            throw failed()
        } catch (_: GoogleIdTokenParsingException) {
            throw failed()
        }
    }

    internal fun isRefusal(message: String?) = message?.startsWith("[16]") == true && "cancel" !in message.lowercase()

    private fun failed() = RelayFailure.Refused("Google sign-in didn’t work. Try again.")
}
