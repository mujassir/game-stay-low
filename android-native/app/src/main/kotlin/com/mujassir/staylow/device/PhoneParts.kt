package com.mujassir.staylow.device

import android.content.Context
import android.net.wifi.WifiManager
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import androidx.core.content.edit
import com.google.android.gms.auth.blockstore.Blockstore
import com.google.android.gms.auth.blockstore.DeleteBytesRequest
import com.google.android.gms.auth.blockstore.RetrieveBytesRequest
import com.google.android.gms.auth.blockstore.StoreBytesData
import com.google.android.gms.tasks.Task
import com.google.android.play.core.integrity.IntegrityManagerFactory
import com.google.android.play.core.integrity.StandardIntegrityManager.PrepareIntegrityTokenRequest
import com.google.android.play.core.integrity.StandardIntegrityManager.StandardIntegrityTokenProvider
import com.google.android.play.core.integrity.StandardIntegrityManager.StandardIntegrityTokenRequest
import com.mujassir.staylow.BuildConfig
import com.mujassir.staylow.PlayerPlaces
import com.mujassir.staylow.R
import com.mujassir.staylow.net.DevSignIn
import com.mujassir.staylow.net.MainThread
import com.mujassir.staylow.net.MdnsNearby
import com.mujassir.staylow.net.NearbyNetwork
import com.mujassir.staylow.net.PhoneKey
import com.mujassir.staylow.net.PlaySignIn
import com.mujassir.staylow.net.RelayApi
import com.mujassir.staylow.net.Rooms
import com.mujassir.staylow.net.SecretKeeper
import com.mujassir.staylow.net.SignInMethod
import com.mujassir.staylow.net.Vault
import com.mujassir.staylow.net.VoiceEngine
import com.mujassir.staylow.progression.FileStorage
import com.mujassir.staylow.progression.PhoneProfile
import com.mujassir.staylow.progression.Storage
import java.io.File
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.PrivateKey
import java.security.Signature
import java.security.spec.ECGenParameterSpec
import kotlin.coroutines.resume
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext

/** What games with others need from the phone. Tests bring their own. */
class PhoneParts(
    val nearby: NearbyNetwork,
    val api: RelayApi,
    val signIn: SignInMethod,
    val vault: Vault,
    val secrets: SecretKeeper,
    /** Null: the relay's. */
    val rooms: Rooms? = null,
    /** Null: no push notifications. */
    val push: PushAddress? = null,
    /** Seconds; only ever goes forward. */
    val clock: () -> Double = { SystemClock.elapsedRealtimeNanos() / 1e9 },
    /** Null: no linking with Google. */
    val google: GoogleAccount? = null,
    /** Null: no linking with Play Games, which belongs to the phone's first player. */
    val playGames: PlayGamesAccount? = null,
    /** Given what to tell about its connection. */
    val voice: (onEvent: (VoiceEngine.Event) -> Unit) -> PhoneVoice,
)

/** Voice that can go quiet both ways while the game is in the background. */
interface PhoneVoice : VoiceEngine {
    fun setInBackground(value: Boolean)
}

/** [own]: for one more player on this phone, with things of their own; null for the phone's first. */
fun phoneParts(context: Context, own: String? = null): PhoneParts {
    val app = context.applicationContext
    val handler = Handler(Looper.getMainLooper())
    val main = MainThread { work -> handler.post(work) }
    val vault = PrefsVault(app, own)
    return PhoneParts(
        nearby = MdnsNearby(main, GroupLock(app)::hold),
        api = RelayApi(BuildConfig.RELAY_URL),
        signIn = if (BuildConfig.DEBUG) DevSignIn(vault) else playSignIn(app, vault, own),
        vault = vault,
        // One more player comes back by their linked account.
        secrets = if (own == null) BlockStoreSecrets(app, vault) else VaultSecrets(vault),
        push = FirebasePush.takeIf { it.start(app) },
        google = GoogleSheet,
        playGames = PlayGamesCode.takeIf { own == null && it.isReady(app) },
        voice = { onEvent -> WebRtcVoice(app, main, onEvent) },
    )
}

/** Making a key and signing take a while, so they stay off the main thread. */
private fun playSignIn(context: Context, vault: Vault, own: String?): SignInMethod {
    val method by lazy { PlaySignIn(HardwareKey(own), vault, PlayIntegrityTokens(context)::token) }
    return SignInMethod { api -> withContext(Dispatchers.IO) { method.signIn(api) } }
}

/** Kept with the app's own files, which no backup includes. */
private class PrefsVault(context: Context, own: String?) : Vault {
    private val prefs by lazy { context.getSharedPreferences(named("relay", own), Context.MODE_PRIVATE) }
    override fun read(key: String): String? = prefs.getString(key, null)
    override fun write(key: String, value: String) = prefs.edit { putString(key, value) }
    override fun delete(key: String) = prefs.edit { remove(key) }
}

/** Android phones ignore messages to a whole network, such as "who has Stay Low open?", unless this is held. */
private class GroupLock(context: Context) {
    private val lock by lazy {
        (context.getSystemService(Context.WIFI_SERVICE) as WifiManager).createMulticastLock("staylow-nearby").apply { setReferenceCounted(false) }
    }

    fun hold(wanted: Boolean) {
        if (wanted == lock.isHeld) return
        if (wanted) lock.acquire() else lock.release()
    }
}

/** In the phone's secure hardware, where nothing can copy it. */
private class HardwareKey(own: String?) : PhoneKey {
    private val name = named(NAME, own)
    private val store = KeyStore.getInstance(STORE).apply { load(null) }
    override val exists: Boolean get() = store.containsAlias(name)
    override val publicKey: ByteArray get() = store.getCertificate(name).publicKey.encoded

    override fun create() {
        KeyPairGenerator.getInstance(KeyProperties.KEY_ALGORITHM_EC, STORE).run {
            initialize(
                KeyGenParameterSpec.Builder(name, KeyProperties.PURPOSE_SIGN)
                    .setAlgorithmParameterSpec(ECGenParameterSpec("secp256r1"))
                    .setDigests(KeyProperties.DIGEST_SHA256)
                    .build(),
            )
            generateKeyPair()
        }
    }

    override fun sign(text: ByteArray): ByteArray = Signature.getInstance("SHA256withECDSA").run {
        initSign(store.getKey(name, null) as PrivateKey)
        update(text)
        sign()
    }

    fun delete() = store.deleteEntry(name)

    private companion object {
        const val STORE = "AndroidKeyStore"
        const val NAME = "staylow-player"
    }
}

/** Google Play's word that this is the real game on a real phone. */
private class PlayIntegrityTokens(private val context: Context) {
    private var provider: StandardIntegrityTokenProvider? = null

    suspend fun token(requestHash: String): String? {
        val project = context.getString(R.string.play_integrity_project).toLongOrNull() ?: return null
        val kept = provider
        val first = kept ?: prepare(project) ?: return null
        // One prepared earlier runs out after some hours.
        return ask(first, requestHash) ?: if (kept != null) prepare(project)?.let { ask(it, requestHash) } else null
    }

    private suspend fun prepare(project: Long) = IntegrityManagerFactory.createStandard(context)
        .prepareIntegrityToken(PrepareIntegrityTokenRequest.builder().setCloudProjectNumber(project).build())
        .result().also { provider = it }

    private suspend fun ask(provider: StandardIntegrityTokenProvider, hash: String) =
        provider.request(StandardIntegrityTokenRequest.builder().setRequestHash(hash).build()).result()?.token()
}

/**
 * The profile's secret, with a copy in Google's Block Store: that one comes back after a reinstall, and on a new
 * phone when the backup is encrypted end to end. Phones without Google Play have the local copy only.
 */
private class BlockStoreSecrets(context: Context, private val vault: Vault) : SecretKeeper {
    private val store by lazy { Blockstore.getClient(context) }

    override suspend fun read(): String? {
        vault.read(NAME)?.let { return it }
        val found = store.retrieveBytes(RetrieveBytesRequest.Builder().setKeys(listOf(NAME)).build()).result()
        return found?.blockstoreDataMap?.get(NAME)?.bytes?.decodeToString()?.also { vault.write(NAME, it) }
    }

    override suspend fun write(secret: String) {
        vault.write(NAME, secret)
        val private = store.isEndToEndEncryptionAvailable.result() == true
        store.storeBytes(StoreBytesData.Builder().setKey(NAME).setBytes(secret.toByteArray()).setShouldBackupToCloud(private).build()).result()
    }

    override suspend fun delete() {
        vault.delete(NAME)
        store.deleteBytes(DeleteBytesRequest.Builder().setKeys(listOf(NAME)).build()).result()
    }

    private companion object {
        const val NAME = "profileSecret"
    }
}

private class VaultSecrets(private val vault: Vault) : SecretKeeper {
    override suspend fun read(): String? = vault.read("profileSecret")
    override suspend fun write(secret: String) = vault.write("profileSecret", secret)
    override suspend fun delete() = vault.delete("profileSecret")
}

private fun named(name: String, own: String?) = if (own == null) name else "$name-$own"

/** Each player's own folder, relay key and secrets. The first one's are where they were before there were more. */
class PhonePlaces(context: Context) : PlayerPlaces {
    private val app = context.applicationContext
    private fun own(id: String) = id.takeIf { it != PhoneProfile.FIRST }
    private fun folder(id: String) = File(app.filesDir, named("save", own(id)))

    override val list: Storage = FileStorage(File(app.filesDir, "players"))
    override fun storage(id: String): Storage = FileStorage(folder(id))
    override fun parts(id: String): PhoneParts = phoneParts(app, own(id))

    override fun forget(id: String) {
        folder(id).deleteRecursively()
        app.deleteSharedPreferences(named("relay", own(id)))
        val _ = runCatching { HardwareKey(own(id)).delete() }
    }
}

/** What it came to; null when it failed. */
internal suspend fun <T> Task<T>.result(): T? = suspendCancellableCoroutine { waiting ->
    addOnCompleteListener { waiting.resume(if (it.isSuccessful) it.result else null) }
}
