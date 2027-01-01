package com.mujassir.staylow

import android.os.Handler
import android.os.Looper
import com.mujassir.staylow.device.GoogleAccount
import com.mujassir.staylow.device.PlayGamesAccount
import com.mujassir.staylow.device.PhoneParts
import com.mujassir.staylow.device.PhoneVoice
import com.mujassir.staylow.device.PushAddress
import com.mujassir.staylow.net.DevSignIn
import com.mujassir.staylow.net.NearbyNetwork
import com.mujassir.staylow.net.NearbyService
import com.mujassir.staylow.net.RelayApi
import com.mujassir.staylow.net.Room
import com.mujassir.staylow.net.RoomEvent
import com.mujassir.staylow.net.RoomRole
import com.mujassir.staylow.net.Rooms
import com.mujassir.staylow.net.SecretKeeper
import com.mujassir.staylow.net.Vault
import com.mujassir.staylow.net.VoiceEngine
import com.mujassir.staylow.net.VoicePeer
import com.mujassir.staylow.net.Wire
import com.mujassir.staylow.net.WireListener
import mockwebserver3.Dispatcher
import mockwebserver3.MockResponse
import mockwebserver3.MockWebServer
import mockwebserver3.RecordedRequest
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener

/** The Wi‑Fi and the relay between the games in one test. */
class Air {
    /** The games' own time. The test phone's clock runs ahead of it, as drawing a frame moves that too. */
    var seconds = 100.0
    private val handler = Handler(Looper.getMainLooper())
    private fun soon(work: () -> Unit) = handler.postDelayed(work, 20)

    private val shown = LinkedHashMap<Any, Pair<NearbyService, (Wire) -> Unit>>()
    private val watchers = LinkedHashMap<Any, (List<NearbyService>) -> Unit>()
    private fun announce() {
        for (watcher in watchers.values) soon { watcher(shown.values.map { it.first }) }
    }

    fun wifi(): NearbyNetwork = object : NearbyNetwork {
        override fun listen(service: NearbyService, accept: (Wire) -> Unit) {
            shown[this] = service.copy(endpoint = this) to accept
            announce()
        }

        override fun update(service: NearbyService) {
            shown[this] = service.copy(endpoint = this) to (shown[this] ?: return).second
            announce()
        }

        override fun stopListening() {
            shown -= this
            announce()
        }

        override fun browse(found: (List<NearbyService>) -> Unit) {
            watchers[this] = found
            announce()
        }

        override fun stopBrowsing() {
            watchers -= this
        }

        override fun connect(service: NearbyService): Wire {
            val (mine, theirs) = PairedWire() to PairedWire()
            mine.other = theirs
            theirs.other = mine
            mine.reach = { shown[service.endpoint!!]?.second?.invoke(theirs) }
            return mine
        }
    }

    private inner class PairedWire : Wire {
        lateinit var other: PairedWire
        var reach: () -> Unit = {}
        private var listener: WireListener? = null
        private var closed = false
        override fun open(listener: WireListener) {
            this.listener = listener
            soon {
                reach()
                listener.onReady()
            }
        }

        override fun send(line: String) {
            if (!closed) soon { if (!other.closed) other.listener?.onLine(line) }
        }

        override fun close() {
            if (closed) return
            closed = true
            soon {
                if (!other.closed) other.listener?.onClosed()
                other.closed = true
            }
        }
    }

    // One room is enough for a test.
    private inner class Seat(override val code: String, val role: RoomRole, val member: String, val onEvent: (RoomEvent) -> Unit) : Room {
        fun hear(event: RoomEvent) = soon { if (this in seats) onEvent(event) }
        override fun send(line: String, peer: String?) {
            for (seat in seats) when {
                role == RoomRole.GUEST -> if (seat.role == RoomRole.HOST) seat.hear(RoomEvent.Line(member, line))
                seat !== this && (peer == null || seat.member == peer) -> seat.hear(RoomEvent.Line(null, line))
            }
        }

        override fun kick(peer: String) {
            seats.firstOrNull { it.member == peer }?.let {
                // After what was already sent, as on the relay.
                soon {
                    seats -= it
                    it.onEvent(RoomEvent.HostLeft)
                }
            }
        }

        override fun close() {
            seats -= this
            for (seat in seats) seat.hear(if (role == RoomRole.HOST) RoomEvent.HostLeft else RoomEvent.Left(member))
        }
    }

    private val seats = ArrayList<Seat>()
    val rooms = Rooms { code, role, member, onEvent ->
        Seat(code, role, member, onEvent).also { seat ->
            val host = seats.firstOrNull { it.role == RoomRole.HOST && it.code == code }
            seats += seat
            when {
                role == RoomRole.HOST -> seat.hear(RoomEvent.Hosting)
                host == null -> seat.hear(RoomEvent.Refused("notFound"))
                else -> {
                    seat.hear(RoomEvent.Welcome)
                    host.hear(RoomEvent.Join(member))
                }
            }
            for (other in seats) {
                other.hear(RoomEvent.Players(seats.mapIndexed { i, it -> it.member to "2ABCDEF${i + 2}" }.toMap()))
                other.hear(RoomEvent.Voice(seats.map { VoicePeer(it.member, "s-${it.member}") }))
            }
        }
    }
}

class QuietVoice : PhoneVoice {
    var started = 0
    override fun setInBackground(value: Boolean) {}
    override suspend fun start(sendMic: Boolean): VoiceEngine.Offer {
        started++
        return VoiceEngine.Offer("offer", "0")
    }
    override suspend fun accept(answer: String) {}
    override suspend fun answer(offer: String) = "answer"
    override fun setMicOn(on: Boolean) {}
    override fun setVolume(mid: String, volume: Double) {}
    override suspend fun levels() = emptyMap<String, Double>()
    override fun stop() {}
}

/** A phone's parts without the phone. Nothing answers at [relay] unless the test runs a [FakeRelay]. */
fun testParts(air: Air = Air(), relay: String = "http://127.0.0.1:9", voice: PhoneVoice = QuietVoice(), push: PushAddress? = null, google: GoogleAccount? = null, playGames: PlayGamesAccount? = null): PhoneParts {
    val saved = HashMap<String, String>()
    val vault = object : Vault {
        override fun read(key: String) = saved[key]
        override fun write(key: String, value: String) { saved[key] = value }
        override fun delete(key: String) { saved -= key }
    }
    return PhoneParts(
        air.wifi(), RelayApi(relay), DevSignIn(vault), vault,
        object : SecretKeeper {
            override suspend fun read() = vault.read("secret")
            override suspend fun write(secret: String) = vault.write("secret", secret)
            override suspend fun delete() = vault.delete("secret")
        },
        air.rooms,
        push,
        { air.seconds },
        google,
        playGames,
    ) { voice }
}

/** Answers like Server/relay, with one made-up set of players. */
class FakeRelay(id: String = "7KQ4M2XP", name: String = "Ana") {
    /** Accounts linked, as JSON; and what linking an email address says, null for yes. */
    @Volatile var links = ""
    @Volatile var taken: String? = null
    @Volatile var methods = "\"email\",\"google\""
    val calls = ArrayList<String>()

    /** It meets this phone for the first time: a new profile, without a name or friends until an account brings one. */
    @Volatile var isBlank = false
    private var profile = """{"id":"$id","name":"$name","findable":true,"avatar":"cat"}"""
    var received = """{"id":"CCCCCCC2","name":"Chidi","avatar":"dog","state":"received"}"""

    /** Who asks this player into a game or to be friends. */
    var waiting = "{}"

    /** The team Bo is in, as JSON. */
    @Volatile
    var game = "null"

    /** Tells phones of [waiting] itself, on [line]. Off, it is an older relay. */
    @Volatile var hasLine = false
    @Volatile var line: WebSocket? = null
    private val server = MockWebServer().apply {
        dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest): MockResponse {
                val body = request.body?.utf8().orEmpty()
                val path = request.url.encodedPath
                synchronized(calls) { calls += "${request.method} $path${request.url.query?.let { "?$it" }.orEmpty()} $body".trim() }
                if (path == "/v1/inbox") {
                    if (!hasLine) return MockResponse(404)
                    return MockResponse.Builder().webSocketUpgrade(object : WebSocketListener() {
                        override fun onOpen(webSocket: WebSocket, response: Response) { line = webSocket }
                        override fun onClosing(webSocket: WebSocket, code: Int, reason: String) {
                            line = null
                            webSocket.close(1000, null)
                        }
                    }).build()
                }
                return MockResponse(body = answer(request.method, path, body))
            }
        }
        start()
    }
    val url = server.url("/").toString()
    fun close() = server.close()

    private fun answer(method: String, path: String, body: String): String = when {
        path == "/v1/player/dev" -> """{"playerId":"dev-x","token":"t","expiresAt":4000000000}"""
        path == "/v1/profile" && isBlank && "\"name\"" !in body -> """{"id":"BLANK234","name":"Player","findable":false}"""
        path == "/v1/friends" && isBlank -> """{"friends":[]}"""
        path == "/v1/profile" -> {
            Regex("\"name\":\"([^\"]+)\"").find(body)?.let { profile = profile.replace(Regex("\"name\":\"[^\"]+\""), "\"name\":\"${it.groupValues[1]}\"") }
            Regex("\"avatar\":\"([^\"]+)\"").find(body)?.let { profile = profile.replace(Regex("\"avatar\":\"[^\"]+\""), "\"avatar\":\"${it.groupValues[1]}\"") }
            profile
        }
        path == "/v1/challenge" -> """{"challenge":"c1.test"}"""
        path == "/v1/links/email/code" -> "{}"
        path == "/v1/links/resolve" -> {
            links = """{"provider":"google","since":1}"""
            val found = taken?.let { Regex("\"found\":\\{\"id\":\"([^\"]+)\"").find(it)?.groupValues?.get(1) } ?: "FOUND234"
            if (isBlank) profile = """{"id":"$found","name":"Old Me","findable":true,"avatar":"toyking"}"""
            isBlank = false
            """{"linked":true,"profile":{"id":"$found","name":"Old Me","findable":true},"links":[$links],"methods":["email","google"]}"""
        }
        path.startsWith("/v1/links") -> {
            val refused = taken
            if (method == "DELETE") links = ""
            if (method == "POST" && refused == null) links = listOf(links, """{"provider":"${path.substringAfterLast('/')}","since":1,"label":"a•••a@mail.com"}""").filter { it.isNotEmpty() }.joinToString()
            if (method == "POST" && refused != null) refused
            else """{${if (method == "POST") "\"linked\":true," else ""}"links":[$links],"methods":[$methods]}"""
        }
        path == "/v1/friends" -> """{"friends":[
            {"id":"BBBBBBB2","name":"Bo Lindqvist","nickname":"Bo","avatar":"flathijab","pinned":true,"state":"friends","online":true,"game":$game},
            {"id":"DDDDDDD2","name":"Dee","state":"friends"},{"id":"EEEEEEE2","name":"Esra","avatar":"moon","state":"sent"}
            ${if (received.isEmpty()) "" else ",$received"}]}"""
        path == "/v1/recent" -> """{"players":[{"id":"FFFFFFF2","name":"Farid","avatar":"toyviking","relation":"none","played":${System.currentTimeMillis() - 7_300_000},"online":true},
            {"id":"CCCCCCC2","name":"Chidi","avatar":"dog","relation":"received","played":${System.currentTimeMillis() - 100_000_000}}]}"""
        path == "/v1/invites" -> waiting
        path == "/v1/blocks" -> """{"players":[{"id":"GGGGGGG2","name":"Rude One"}]}"""
        path == "/v1/players/search" -> """{"players":[{"id":"HHHHHHH2","name":"Hana","avatar":"fish","relation":"none"},{"id":"JJJJJJJ2","name":"Hank","avatar":"lizard","relation":"none"}]}"""
        path.endsWith("/publish") -> """{"session":"s-me","answer":"a"}"""
        path.endsWith("/subscribe") -> """{"tracks":[],"offer":null}"""
        path.startsWith("/v1/friends/") && method == "POST" -> {
            received = received.replace("received", "friends")
            """{"state":"friends"}"""
        }
        else -> "{}"
    }
}
