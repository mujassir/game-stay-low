package com.mujassir.staylow.net

import java.io.IOException
import java.util.concurrent.TimeUnit
import kotlin.coroutines.resumeWithException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Job
import kotlinx.coroutines.async
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.serialization.DeserializationStrategy
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import okhttp3.Call
import okhttp3.Callback
import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener

/** Why the Stay Low server couldn't help; the message is for the player. */
sealed class RelayFailure(message: String) : Exception(message) {
    class Offline : RelayFailure("Couldn’t reach the Stay Low server. Check your internet connection.")

    /** It doesn't accept this phone. */
    class Rejected(val reason: String, val status: Int) : RelayFailure("The Stay Low server didn’t accept this device ($reason).")
    /** [status]: the HTTP status, when there was one. */
    class Server(val status: Int? = null) : RelayFailure("The Stay Low server had a problem. Try again in a moment.")

    /** It said no in words meant for the player. */
    open class Refused(reason: String, val status: Int? = null) : RelayFailure(reason)

    /** A relay older than the app: it has no such call. */
    val isUnknownRoute: Boolean get() = this is Refused && message == "not found"
}

/** Small secrets that must survive the app being closed: never backed up in the clear. */
interface Vault {
    fun read(key: String): String?
    fun write(key: String, value: String)
    fun delete(key: String)
}

@Serializable
data class SignIn(val token: String, val playerId: String, val expiresAt: Double)

/** How this phone proves itself to the relay. */
fun interface SignInMethod {
    suspend fun signIn(api: RelayApi): SignIn
}

/** Plain calls to the relay, before there is a token. */
class RelayApi(baseUrl: String, val client: OkHttpClient = httpClient()) {
    private val base: HttpUrl = baseUrl.toHttpUrl()

    @Serializable
    private class Challenge(val challenge: String)

    @Serializable
    private class Problem(val error: String)

    /** [path] may end in a query. */
    fun url(path: String): HttpUrl =
        base.newBuilder().addPathSegments(path.substringBefore('?')).apply { if ('?' in path) query(path.substringAfter('?')) }.build()

    suspend fun challenge(): String = signInCall("GET", "v1/challenge", null, Challenge.serializer()).challenge

    suspend fun post(path: String, body: Map<String, String>): SignIn =
        signInCall("POST", path, json.encodeToString(body), SignIn.serializer())

    private suspend fun <T> signInCall(method: String, path: String, body: String?, reply: DeserializationStrategy<T>): T {
        val (status, text) = send(method, path, body, null)
        return when (status) {
            200 -> read(reply, text)
            in 400..499 -> throw RelayFailure.Rejected(problem(text) ?: "$status", status)
            else -> throw RelayFailure.Server()
        }
    }

    internal fun <T> read(reply: DeserializationStrategy<T>, text: String): T =
        runCatching { json.decodeFromString(reply, text) }.getOrElse { throw RelayFailure.Server() }

    internal fun problem(text: String): String? = runCatching { json.decodeFromString(Problem.serializer(), text).error }.getOrNull()

    internal suspend fun send(method: String, path: String, body: String?, token: String?): Pair<Int, String> {
        val request = Request.Builder().url(url(path))
            .method(method, body?.toRequestBody(JSON_TYPE) ?: if (method == "POST" || method == "PATCH") ByteArray(0).toRequestBody() else null)
        if (token != null) request.header("Authorization", "Bearer $token")
        return client.newCall(request.build()).await()
    }

    companion object {
        internal val json = Json {
            ignoreUnknownKeys = true
            explicitNulls = false
        }
        private val JSON_TYPE = "application/json".toMediaType()

        fun httpClient(): OkHttpClient = OkHttpClient.Builder()
            .connectTimeout(10, TimeUnit.SECONDS)
            .callTimeout(10, TimeUnit.SECONDS)
            .build()
    }
}

/** The status and body, or [RelayFailure.Offline]. */
private suspend fun Call.await(): Pair<Int, String> = suspendCancellableCoroutine { waiting ->
    waiting.invokeOnCancellation { cancel() }
    enqueue(object : Callback {
        override fun onFailure(call: Call, e: IOException) {
            if (!waiting.isCancelled) waiting.resumeWithException(RelayFailure.Offline())
        }

        override fun onResponse(call: Call, response: Response) {
            val answer = runCatching { response.use { it.code to it.body.string() } }
            if (waiting.isCancelled) return
            waiting.resumeWith(answer.recoverCatching { throw RelayFailure.Offline() })
        }
    })
}

/** Who this phone is to the relay, with no sign-in screen: a token kept on the phone, renewed as needed. */
class PlayerIdentity(
    private val api: RelayApi,
    private val method: SignInMethod,
    private val vault: Vault,
    private val scope: CoroutineScope,
    /** Unix time, in seconds. */
    private val time: () -> Double = { System.currentTimeMillis() / 1000.0 },
) {
    private var signingIn: Deferred<String>? = null

    private fun saved(): SignIn? =
        vault.read(TOKEN)?.let { runCatching { RelayApi.json.decodeFromString(SignIn.serializer(), it) }.getOrNull() }

    /** The saved token while it is good, else a new one. */
    suspend fun token(): String {
        saved()?.let { if (it.expiresAt > time() + RENEW_BEFORE) return it.token }
        // One sign-in, however many callers wait for it, even if the first gives up.
        val waiting = signingIn ?: CoroutineScope(scope.coroutineContext.minusKey(Job)).async {
            try {
                val signIn = method.signIn(api)
                vault.write(TOKEN, RelayApi.json.encodeToString(SignIn.serializer(), signIn))
                signIn.token
            } finally {
                signingIn = null
            }
        }.also { signingIn = it }
        return waiting.await()
    }

    /** The relay didn't take [token]: forget it, unless there is a newer one. */
    fun rejected(token: String) {
        if (saved()?.token == token) vault.delete(TOKEN)
    }

    /** For a sign-in elsewhere to sign, so the relay knows it is this one. */
    suspend fun challenge(): String = api.challenge()

    /** A call to the relay as this player. An old token gets one retry with a new one. */
    suspend fun <T> call(method: String, path: String, reply: DeserializationStrategy<T>, body: String? = null): T {
        repeat(2) { attempt ->
            val token = token()
            val (status, text) = api.send(method, path, body, token)
            when {
                status == 200 -> return api.read(reply, text)
                status == 401 && attempt == 0 -> rejected(token)
                status in 400..499 -> throw RelayFailure.Refused(api.problem(text) ?: throw RelayFailure.Server(status), status)
                else -> throw RelayFailure.Server(status)
            }
        }
        throw RelayFailure.Server()
    }

    private companion object {
        const val TOKEN = "relayToken"
        const val RENEW_BEFORE = 3600.0
    }
}

/** Debug builds, on staging and local relays only: a random id and nothing to prove. */
class DevSignIn(private val vault: Vault) : SignInMethod {
    override suspend fun signIn(api: RelayApi): SignIn {
        val id = vault.read(DEVICE) ?: java.util.UUID.randomUUID().toString().also { vault.write(DEVICE, it) }
        return api.post("v1/player/dev", mapOf("deviceId" to id))
    }

    private companion object {
        const val DEVICE = "devDeviceId"
    }
}

/** Rooms on the relay: one WebSocket each. Events arrive on [scope]'s thread, in order. */
class RelayRooms(private val api: RelayApi, private val identity: PlayerIdentity, private val scope: CoroutineScope) : Rooms {
    // Not the 10-second limit on whole calls: a room stays open.
    private val client = api.client.newBuilder().callTimeout(0, TimeUnit.SECONDS).pingInterval(20, TimeUnit.SECONDS).build()

    override fun open(code: String, role: RoomRole, member: String, onEvent: (RoomEvent) -> Unit): Room =
        RelayRoom(code, role, member, onEvent).also { it.connect() }

    @Serializable
    private class Event(
        val t: String,
        val peer: String? = null,
        val copies: Boolean = false,
        val error: String? = null,
        val peers: List<VoicePeer> = emptyList(),
        val players: List<Player> = emptyList(),
    ) {
        @Serializable
        class Player(val member: String, @SerialName("id") val id: String)
    }

    private inner class RelayRoom(
        override val code: String,
        private val role: RoomRole,
        private val member: String,
        private val onEvent: (RoomEvent) -> Unit,
    ) : Room {
        private var socket: WebSocket? = null
        private var opened = false
        private var closed = false
        private var retried = false

        fun connect() {
            scope.launch {
                val token = try {
                    identity.token()
                } catch (e: RelayFailure) {
                    return@launch finish(e.message)
                }
                if (closed) return@launch
                val url = api.url("v1/rooms/$code").newBuilder()
                    .addQueryParameter("role", role.wire).addQueryParameter("member", member)
                    // The other guests' balls straight from the relay, not by way of the captain.
                    .addQueryParameter("copies", "1").build()
                val request = Request.Builder().url(url).header("Authorization", "Bearer $token").build()
                socket = client.newWebSocket(request, Listener(token))
            }
        }

        private inner class Listener(private val token: String) : WebSocketListener() {
            private fun main(work: () -> Unit) {
                scope.launch { if (!closed) work() }
            }

            override fun onOpen(webSocket: WebSocket, response: Response) = main { opened = true }
            override fun onMessage(webSocket: WebSocket, text: String) = main { frame(text) }

            override fun onClosing(webSocket: WebSocket, code: Int, reason: String) {
                webSocket.close(NORMAL, null)
                main { finish(null) }
            }

            override fun onClosed(webSocket: WebSocket, code: Int, reason: String) = main { finish(null) }

            override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) {
                val status = response?.code
                main {
                    when {
                        opened -> finish(null)
                        // Maybe an old token: once more with a new one.
                        status == 401 && !retried -> {
                            retried = true
                            identity.rejected(token)
                            connect()
                        }
                        else -> finish((if (status == null) RelayFailure.Offline() else RelayFailure.Server()).message)
                    }
                }
            }
        }

        private fun frame(text: String) {
            if (text.startsWith("!")) {
                val event = runCatching { RelayApi.json.decodeFromString(Event.serializer(), text.substring(1)) }.getOrNull() ?: return
                when (event.t) {
                    "hosting" -> onEvent(RoomEvent.Hosting)
                    "welcome" -> onEvent(RoomEvent.Welcome)
                    "join" -> event.peer?.let { onEvent(RoomEvent.Join(it, event.copies)) }
                    "left" -> event.peer?.let { onEvent(RoomEvent.Left(it)) }
                    "hostLeft" -> onEvent(RoomEvent.HostLeft)
                    "voice" -> onEvent(RoomEvent.Voice(event.peers))
                    "players" -> onEvent(RoomEvent.Players(event.players.associate { it.member to it.id }))
                    "error" -> onEvent(RoomEvent.Refused(event.error ?: "unknown"))
                }
                return
            }
            if (role == RoomRole.GUEST) return onEvent(RoomEvent.Line(null, text))
            val space = text.indexOf(' ')
            if (space > 0) onEvent(RoomEvent.Line(text.substring(0, space), text.substring(space + 1)))
        }

        override fun send(line: String, peer: String?) {
            if (!closed) socket?.send(if (role == RoomRole.HOST) "${peer ?: "*"} $line" else line)
        }

        override fun kick(peer: String) {
            if (!closed && role == RoomRole.HOST) socket?.send("""!{"t":"kick","peer":"$peer"}""")
        }

        override fun close() {
            if (closed) return
            closed = true
            socket?.close(NORMAL, null)
        }

        private fun finish(reason: String?) {
            if (closed) return
            close()
            onEvent(RoomEvent.Closed(reason))
        }
    }

    private companion object {
        const val NORMAL = 1000
    }
}
