package com.mujassir.staylow.device

import android.app.Activity
import androidx.credentials.CredentialManager
import androidx.credentials.GetCredentialRequest
import androidx.credentials.exceptions.GetCredentialCancellationException
import androidx.credentials.exceptions.GetCredentialException
import androidx.credentials.exceptions.NoCredentialException
import com.google.android.libraries.identity.googleid.GetSignInWithGoogleOption
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential
import com.google.android.libraries.identity.googleid.GoogleIdTokenParsingException
import com.mujassir.staylow.R
import com.mujassir.staylow.net.RelayFailure

/** Google's own sheet. Gives a token for the relay with [nonce] in it, or null when the player closed the sheet. */
fun interface GoogleAccount {
    suspend fun token(activity: Activity, nonce: String): String?
}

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
            throw RelayFailure.Refused("No Google account on this phone. Add one in the phone’s settings, or use your email.")
        } catch (_: GetCredentialException) {
            throw failed()
        } catch (_: GoogleIdTokenParsingException) {
            throw failed()
        }
    }

    internal fun isRefusal(message: String?) = message?.startsWith("[16]") == true && "cancel" !in message.lowercase()

    private fun failed() = RelayFailure.Refused("Google sign-in didn’t work. Try again.")
}
