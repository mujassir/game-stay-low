package com.mujassir.staylow.net

import java.util.concurrent.TimeUnit
import kotlin.math.min
import kotlin.math.pow
import kotlin.random.Random
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import okhttp3.Request
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener

/**
 * The live line to the relay for invites and friend requests: a WebSocket kept while the app is
 * open, so they show at once and not at the next look. The relay sends what `GET v1/invites`
 * would say whenever it changes. Without a line the app looks every second or so ([inviteWait]).
 */
class InviteLine(private val api: RelayApi, private val identity: PlayerIdentity) {
    sealed interface End {
        /** It worked until now. */
        data object Dropped : End

        /** Never got in; no [status] when there was no answer. */
        data class Refused(val status: Int?) : End
    }

    // Open for hours, mostly quiet. A ping without an answer ends it; the relay doesn't count pings.
    private val client by lazy { api.client.newBuilder().callTimeout(0, TimeUnit.SECONDS).pingInterval(PING_SECONDS, TimeUnit.SECONDS).build() }

    private val _isOpen = MutableStateFlow(false)
    val isOpen: StateFlow<Boolean> = _isOpen.asStateFlow()

    /** Keeps a line until cancelled. */
    suspend fun keep(onText: (String) -> Unit) {
        var misses = 0
        while (true) {
            val end = connect(onText)
            misses = if (end == End.Dropped) 0 else misses + 1
            delay((retryWait(end, misses, Random.nextDouble()) * 1000).toLong())
        }
    }

    private sealed interface News {
        data object Open : News
        class Text(val text: String) : News
        class Over(val status: Int?) : News
    }

    /** One line from start to end. */
    private suspend fun connect(onText: (String) -> Unit): End {
        val token = try {
            identity.token()
        } catch (_: RelayFailure) {
            return End.Refused(null)
        }
        val news = Channel<News>(Channel.UNLIMITED)
        val request = Request.Builder().url(api.url("v1/inbox")).header("Authorization", "Bearer $token").build()
        val socket = client.newWebSocket(request, object : WebSocketListener() {
            override fun onOpen(webSocket: WebSocket, response: Response) { news.trySend(News.Open) }
            override fun onMessage(webSocket: WebSocket, text: String) { news.trySend(News.Text(text)) }
            override fun onClosing(webSocket: WebSocket, code: Int, reason: String) {
                webSocket.close(NORMAL, null)
                news.trySend(News.Over(null))
            }
            override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) { news.trySend(News.Over(response?.code)) }
        })
        try {
            for (item in news) when (item) {
                News.Open -> _isOpen.value = true
                is News.Text -> onText(item.text)
                is News.Over -> {
                    if (_isOpen.value) return End.Dropped
                    // Maybe an old token: the next try gets a new one.
                    if (item.status == 401) identity.rejected(token)
                    return End.Refused(item.status)
                }
            }
            return End.Dropped
        } finally {
            _isOpen.value = false
            // The relay should know we're gone; before it was open there is nobody to tell.
            if (!socket.close(NORMAL, null)) socket.cancel()
        }
    }

    companion object {
        private const val NORMAL = 1000
        private const val PING_SECONDS = 15L

        /** Seconds. [chance], 0 to 1, spreads the phones out: a relay update drops every line at once. */
        fun retryWait(end: End, misses: Int, chance: Double): Double = when {
            end !is End.Refused -> 0.5 + 4 * chance
            // An older relay without lines, no profile there, or suspended: it won't change soon.
            end.status == 403 || end.status == 404 -> 60 + 30 * chance
            else -> min(2.0.pow(misses), 30.0) * (0.5 + 0.5 * chance)
        }
    }
}
