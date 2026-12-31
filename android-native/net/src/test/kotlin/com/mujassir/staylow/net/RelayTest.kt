package com.mujassir.staylow.net

import java.util.concurrent.Executors
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.cancel
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import mockwebserver3.Dispatcher
import mockwebserver3.MockResponse
import mockwebserver3.MockWebServer
import mockwebserver3.RecordedRequest
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

internal class MemoryVault : Vault {
    val saved = HashMap<String, String>()
    override fun read(key: String) = saved[key]
    override fun write(key: String, value: String) { saved[key] = value }
    override fun delete(key: String) { saved -= key }
}

internal class MemorySecrets : SecretKeeper {
    var secret: String? = null
    override suspend fun read() = secret
    override suspend fun write(secret: String) { this.secret = secret }
    override suspend fun delete() { secret = null }
}

internal class MemoryProfileStore : ProfileStore {
    override var savedProfile: String? = null
    override var deleted = false
}

/** Against a server on this machine that answers as Server/relay does. */
class RelayTest {
    private val main = Executors.newSingleThreadExecutor()
    private val scope = CoroutineScope(main.asCoroutineDispatcher() + SupervisorJob())
    private val calls = ArrayList<String>()
    private var answer: (RecordedRequest, String) -> MockResponse = { _, _ -> MockResponse(404) }
    private var signIns = 0
    private val server = MockWebServer().apply {
        dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest): MockResponse = synchronized(calls) {
                val body = request.body?.utf8().orEmpty()
                val path = request.url.encodedPath
                calls += "${request.method} $path $body".trim()
                if (path == "/v1/player/dev") {
                    signIns++
                    reply("""{"playerId":"dev-x","token":"token$signIns","expiresAt":4000000000}""")
                } else answer(request, body)
            }
        }
        start()
    }
    private val vault = MemoryVault()
    private val api = RelayApi(server.url("/").toString())
    private val identity = PlayerIdentity(api, DevSignIn(vault), vault, scope)

    private fun reply(json: String, status: Int = 200) = MockResponse(status, body = json)

    private fun <T> onMain(work: suspend () -> T): T = runBlocking {
        withTimeout(10_000) { withContext(scope.coroutineContext) { work() } }
    }

    private fun failure(work: suspend () -> Unit): RelayFailure = onMain {
        try {
            work()
            throw AssertionError("should have failed")
        } catch (e: RelayFailure) {
            e
        }
    }

    @After
    fun close() {
        scope.cancel()
        server.close()
        main.shutdown()
    }

    @Test
    fun signsInOnceAndRenewsARefusedTokenOnce() {
        onMain { (1..5).map { scope.async { identity.token() } }.awaitAll() }
        assertEquals(1, signIns)
        assertEquals("token1", onMain { identity.token() })
        answer = { request, _ ->
            if (request.headers["Authorization"] == "Bearer token1") reply("""{"error":"sign in again"}""", 401)
            else reply("""{"friends":[]}""")
        }
        val profile = PlayerProfile(identity, InviteLine(api, identity), MemorySecrets(), MemoryProfileStore().apply { savedProfile = ME }, { "Ana" }, {})
        onMain { profile.loadFriends() }
        assertTrue(profile.state.value.friendsLoaded)
        assertNull(profile.state.value.problem)
        assertEquals(2, signIns)
        // The same phone each time.
        assertEquals(1, calls.filter { "player/dev" in it }.distinct().size)
        answer = { _, _ -> reply("""{"error":"sign in again"}""", 401) }
        onMain { profile.loadFriends() }
        assertEquals("sign in again", profile.state.value.problem)
        assertEquals(3, signIns)
    }

    @Test
    fun anOldTokenIsRenewedBeforeItRunsOut() {
        vault.write("relayToken", """{"playerId":"p","token":"old","expiresAt":${System.currentTimeMillis() / 1000 + 1800}}""")
        assertEquals("token1", onMain { identity.token() })
    }

    /** Answers for a phone the relay meets for the first time, whose account has the profile FOUND234. */
    private fun oldAccount(own: String = """{"id":"BLANK234","name":"Player","findable":false}""", friends: String = "", resolve: MockResponse? = null) {
        answer = { request, _ ->
            when (request.url.encodedPath) {
                "/v1/profile" -> reply(own)
                "/v1/friends" -> reply("""{"friends":[$friends]}""")
                "/v1/recent", "/v1/blocks" -> reply("""{"players":[]}""")
                "/v1/links" -> reply("""{"links":[],"methods":["google"]}""")
                "/v1/links/playgames" -> reply("""{"linked":false,"found":{"id":"FOUND234","name":"Old Me","friends":3},"mine":{"id":"BLANK234","name":"Player","friends":0,"goes":true},"ticket":"t"}""")
                "/v1/links/resolve" -> resolve ?: reply("""{"linked":true,"profile":{"id":"FOUND234","name":"Old Me","findable":true},"links":[],"methods":[]}""")
                else -> MockResponse(404)
            }
        }
    }
    private val deletes get() = synchronized(calls) { calls.count { it.startsWith("DELETE") } }

    @Test
    fun anAccountGivesTheProfileBack() {
        oldAccount()
        val secrets = MemorySecrets()
        val store = MemoryProfileStore().apply { deleted = true }
        var name = ""
        val profile = PlayerProfile(identity, InviteLine(api, identity), secrets, store, { name }, { name = it })
        val links = AccountLinks(identity)
        assertEquals("not here", failure { profile.getBack(AccountProof.playGames("c"), links) { if (it == "FOUND234") "not here" else null } }.message)
        assertEquals("the stand-in goes", 1, deletes)
        assertNull("and leaves nothing on the phone", onMain { secrets.read() })
        assertTrue(profile.state.value.needsProfile)
        onMain { profile.getBack(AccountProof.playGames("c"), links) { null } }
        assertEquals("Old Me", name)
        assertFalse(store.deleted || profile.state.value.needsProfile)
        assertEquals(1, deletes)
        assertTrue(calls.any { "\"action\":\"switch\"" in it })
    }

    /** The relay may have switched already: a delete would then take the player's real profile. */
    @Test
    fun aLostAnswerDeletesNothing() {
        oldAccount(resolve = MockResponse(502))
        val profile = PlayerProfile(identity, InviteLine(api, identity), MemorySecrets(), MemoryProfileStore(), { "" }, {})
        failure { profile.getBack(AccountProof.playGames("c"), AccountLinks(identity)) { null } }
        assertEquals(0, deletes)
        assertTrue(profile.state.value.needsProfile)
        // It had: the next try finds them here.
        oldAccount(own = ME)
        onMain { profile.getBack(AccountProof.playGames("c"), AccountLinks(identity)) { null } }
        assertFalse(profile.state.value.needsProfile)
        assertEquals(0, deletes)
    }

    /** The relay still knows this phone by a profile with friends: that one stays. */
    @Test
    fun aProfileThePhoneStillHasIsNotThrownAway() {
        oldAccount(friends = """{"id":"BBBBBBB2","name":"Bo","state":"friends"}""")
        val profile = PlayerProfile(identity, InviteLine(api, identity), MemorySecrets(), MemoryProfileStore(), { "" }, {})
        onMain { profile.getBack(AccountProof.playGames("c"), AccountLinks(identity)) { null } }
        assertEquals("BLANK234", profile.state.value.me?.id)
        assertTrue(calls.none { it.startsWith("DELETE") || it.startsWith("POST /v1/links") })
    }

    @Test
    fun nothingIsSentBeforeThePlayerAgrees() {
        val secrets = MemorySecrets()
        val profile = PlayerProfile(identity, InviteLine(api, identity), secrets, MemoryProfileStore(), { "Ana" }, {})
        onMain {
            profile.load()
            profile.loadFriends()
            profile.loadAll()
            profile.nameChanged()
        }
        assertTrue(calls.isEmpty())
        assertNull(secrets.secret)
        assertTrue(profile.state.value.needsProfile)
    }

    @Test
    fun makesKeepsAndDeletesAProfile() {
        val secrets = MemorySecrets()
        val store = MemoryProfileStore()
        var name = ""
        val profile = PlayerProfile(identity, InviteLine(api, identity), secrets, store, { name }, { name = it })
        assertEquals("That name isn’t allowed. Pick another.", failure { profile.make("shit", true) }.message)
        assertTrue(calls.isEmpty())
        answer = { _, _ -> reply(ME) }
        onMain { profile.make("Ana", findable = true) }
        assertEquals("Ana", name)
        assertFalse(profile.state.value.needsProfile)
        val secret = secrets.secret!!
        assertTrue(Regex("[A-Za-z0-9_-]{43}").matches(secret))
        assertTrue(calls.last(), calls.last() == """POST /v1/profile {"secret":"$secret","name":"Ana","findable":true}""")

        // A reinstall: only the secret is left.
        val again = PlayerProfile(identity, InviteLine(api, identity), secrets, MemoryProfileStore(), { "" }, { name = "back: $it" })
        onMain { again.load() }
        assertEquals("7KQ4M2XP", again.state.value.me!!.id)
        assertEquals("back: Ana", name)

        answer = { _, _ -> reply("{}") }
        onMain { profile.delete() }
        assertTrue(store.deleted)
        assertNull(secrets.secret)
        assertNull(profile.state.value.me)
        val before = calls.size
        onMain { profile.load() }
        assertEquals(before, calls.size)
    }

    @Test
    fun friendsBlockAndReport() {
        val profile = PlayerProfile(identity, InviteLine(api, identity), MemorySecrets(), MemoryProfileStore().apply { savedProfile = ME }, { "Ana" }, {})
        answer = { request, _ ->
            when (request.url.encodedPath) {
                "/v1/friends" -> reply(
                    """{"friends":[{"id":"A2","name":"Bo","avatar":null,"gender":null,"nickname":"B","pinned":true,"state":"friends"},
                       {"id":"A3","name":"Cy","avatar":"cat","gender":null,"nickname":null,"pinned":false,"state":"received"}]}""",
                )
                "/v1/recent" -> reply("""{"players":[{"id":"A4","name":"Di","avatar":null,"relation":"none","played":1.7e12}]}""")
                "/v1/blocks" -> reply("""{"players":[{"id":"A5","name":"Em","avatar":null}]}""")
                "/v1/friends/A4" -> if (request.method == "POST") reply("""{"state":"sent"}""") else reply("{}")
                "/v1/players/search" -> reply("""{"error":"Slow down a little."}""", 429)
                else -> reply("{}")
            }
        }
        onMain { profile.loadAll() }
        val state = profile.state.value
        assertEquals(listOf("B"), state.friends.map { it.shownName })
        assertEquals(listOf("Cy"), state.received.map { it.shownName })
        assertEquals("Di", state.recent.single().name)
        assertEquals("Em", state.blocked.single().name)
        assertEquals(Relation.SENT, onMain { profile.add("A4") })
        assertEquals("Slow down a little.", failure { profile.search("di") }.message)
        onMain { profile.edit("A2", nickname = "") }
        assertTrue("""PATCH /v1/friends/A2 {"nickname":""}""" in calls)
        assertTrue(onMain { profile.block("A2") })
        assertTrue(onMain { profile.report("A2", ReportReason.CHEATING) })
        assertTrue("""POST /v1/reports/A2 {"reason":"cheating"}""" in calls)
        onMain { profile.remove("A3") }
        assertEquals(listOf("A2"), profile.state.value.people.map { it.id })
    }

    @Test
    fun problemsInWords() {
        answer = { _, _ -> MockResponse(500) }
        assertTrue(failure { identity.call("GET", "v1/friends", kotlinx.serialization.json.JsonObject.serializer()) } is RelayFailure.Server)
        server.close()
        assertTrue(failure { identity.call("GET", "v1/friends", kotlinx.serialization.json.JsonObject.serializer()) } is RelayFailure.Offline)
    }

    private class TestKey : PhoneKey {
        private var pair: java.security.KeyPair? = null
        var made = 0
        override val exists get() = pair != null
        override fun create() {
            made++
            pair = java.security.KeyPairGenerator.getInstance("EC").apply { initialize(java.security.spec.ECGenParameterSpec("secp256r1")) }.generateKeyPair()
        }
        override val publicKey: ByteArray get() = pair!!.public.encoded
        override fun sign(text: ByteArray): ByteArray =
            java.security.Signature.getInstance("SHA256withECDSA").run { initSign(pair!!.private); update(text); sign() }

        fun checks(text: String, signature: String): Boolean = java.security.Signature.getInstance("SHA256withECDSA").run {
            initVerify(pair!!.public)
            update(text.toByteArray())
            verify(java.util.Base64.getUrlDecoder().decode(signature))
        }
    }

    @Test
    fun playVouchesOnceThenTheKeyIsEnough() {
        val key = TestKey()
        val asked = ArrayList<String>()
        val method = PlaySignIn(key, vault) { hash -> "vouched".also { asked += hash } }
        val base64 = java.util.Base64.getUrlEncoder().withoutPadding()
        fun hash(bytes: ByteArray) = base64.encodeToString(java.security.MessageDigest.getInstance("SHA-256").digest(bytes))
        var refusal: Pair<String, Int>? = null
        answer = { request, body ->
            val sent = runCatching { RelayApi.json.decodeFromString<Map<String, String>>(body) }.getOrDefault(emptyMap())
            val path = request.url.encodedPath
            val refused = refusal?.takeIf { it.first == path }?.second
            if (refused != null) refusal = null
            when {
                path == "/v1/challenge" -> reply("""{"challenge":"c1.2.3"}""")
                refused != null -> reply("""{"error":"no"}""", refused)
                path == "/v1/player/android" -> {
                    assertTrue(key.checks("staylow-register-v1\nc1.2.3", sent.getValue("signature")))
                    assertEquals(hash("staylow-register-v1\nc1.2.3\n${sent["publicKey"]}".toByteArray()), asked.last())
                    assertEquals("vouched", sent["integrityToken"])
                    reply("""{"playerId":"p","token":"first","expiresAt":4000000000}""")
                }
                else -> {
                    assertTrue(key.checks("staylow-token-v1\nc1.2.3", sent.getValue("signature")))
                    assertEquals(hash(key.publicKey), sent["keyId"])
                    reply("""{"playerId":"p","token":"renewed","expiresAt":4000000000}""")
                }
            }
        }
        assertEquals("first", onMain { method.signIn(api) }.token)
        assertEquals("renewed", onMain { method.signIn(api) }.token)
        assertEquals(1, asked.size)
        // The relay forgot the key: Google vouches again.
        refusal = "/v1/token/android" to 404
        assertEquals("first", onMain { method.signIn(api) }.token)
        assertEquals(2, asked.size)
        // It has the key, but the phone never heard.
        vault.delete("playRegistered")
        refusal = "/v1/player/android" to 409
        assertEquals("renewed", onMain { method.signIn(api) }.token)
        assertEquals(1, key.made)
        assertTrue(failure { PlaySignIn(TestKey(), MemoryVault()) { null }.signIn(api) } is RelayFailure.Rejected)
    }

    // MARK: Rooms

    private class ServerSide : WebSocketListener() {
        lateinit var socket: WebSocket
        val heard = Channel<String>(Channel.UNLIMITED)
        override fun onOpen(webSocket: WebSocket, response: Response) {
            socket = webSocket
            heard.trySend("open")
        }

        override fun onMessage(webSocket: WebSocket, text: String) { heard.trySend(text) }
        override fun onClosing(webSocket: WebSocket, code: Int, reason: String) {
            heard.trySend("closing $code")
            webSocket.close(1000, null)
        }
    }

    @Test
    fun aRoomCarriesFramesBothWays() {
        val there = ServerSide()
        var refusedOnce = false
        lateinit var asked: RecordedRequest
        answer = { request, _ ->
            if (!refusedOnce) {
                refusedOnce = true
                reply("""{"error":"sign in again"}""", 401)
            } else {
                asked = request
                MockResponse.Builder().webSocketUpgrade(there).build()
            }
        }
        val events = Channel<RoomEvent>(Channel.UNLIMITED)
        val rooms = RelayRooms(api, identity, scope)
        val room = onMain { rooms.open("UYU234", RoomRole.HOST, "1A2B3C4D") { events.trySend(it) } }
        runBlocking {
            withTimeout(10_000) {
                assertEquals("open", there.heard.receive())
                assertEquals("/v1/rooms/UYU234?role=host&member=1A2B3C4D&copies=1", asked.target)
                assertEquals("Bearer token2", asked.headers["Authorization"])
                for (frame in listOf(
                    """!{"t":"hosting","code":"UYU234"}""", """!{"t":"join","peer":"g1a2B"}""", """!{"t":"join","peer":"g2","copies":true}""", """!{"t":"news"}""",
                    """g1a2B {"decline":{}}""", """!{"t":"players","players":[{"member":"m","id":"7KQ4M2XP"}]}""",
                    """!{"t":"voice","peers":[{"member":"m","session":"s"}]}""", """!{"t":"left","peer":"g1a2B"}""",
                )) there.socket.send(frame)
                assertEquals(RoomEvent.Hosting, events.receive())
                assertEquals(RoomEvent.Join("g1a2B"), events.receive())
                assertEquals(RoomEvent.Join("g2", copies = true), events.receive())
                assertEquals(RoomEvent.Line("g1a2B", """{"decline":{}}"""), events.receive())
                assertEquals(RoomEvent.Players(mapOf("m" to "7KQ4M2XP")), events.receive())
                assertEquals(RoomEvent.Voice(listOf(VoicePeer("m", "s"))), events.receive())
                assertEquals(RoomEvent.Left("g1a2B"), events.receive())
                withContext(scope.coroutineContext) {
                    room.send("hi", "g1a2B")
                    room.send("all", null)
                    room.kick("g1a2B")
                }
                assertEquals(listOf("g1a2B hi", "* all", """!{"t":"kick","peer":"g1a2B"}"""), List(3) { there.heard.receive() })
                there.socket.close(4001, "bye")
                assertEquals(RoomEvent.Closed(null), events.receive())
            }
        }
    }

    @Test
    fun aRoomWeCantReachSaysWhy() {
        answer = { _, _ -> MockResponse(500) }
        val events = Channel<RoomEvent>(Channel.UNLIMITED)
        onMain { RelayRooms(api, identity, scope).open("UYU234", RoomRole.GUEST, "m") { events.trySend(it) } }
        val closed = runBlocking { withTimeout(10_000) { events.receive() } } as RoomEvent.Closed
        assertTrue(closed.reason!!.startsWith("The Stay Low server had a problem"))
    }

    private fun waitFor(what: String, done: () -> Boolean) = runBlocking {
        withTimeout(10_000) { while (!withContext(scope.coroutineContext) { done() }) delay(10) }
        what
    }

    /** Refused once, told, dropped and back again; gone when nobody keeps it or the profile goes. */
    @Test
    fun invitesComeOnTheLiveLine() {
        val lines = Channel<ServerSide>(Channel.UNLIMITED)
        val asked = ArrayList<String?>()
        var look: () -> String = { "{}" }
        answer = { request, _ ->
            when (request.url.encodedPath) {
                "/v1/inbox" -> {
                    asked += request.headers["Authorization"]
                    if (asked.size == 1) reply("""{"error":"sign in again"}""", 401)
                    else MockResponse.Builder().webSocketUpgrade(ServerSide().also { lines.trySend(it) }).build()
                }
                "/v1/invites" -> reply(look())
                "/v1/friends" -> reply("""{"friends":[]}""")
                else -> reply("{}")
            }
        }
        val profile = PlayerProfile(identity, InviteLine(api, identity), MemorySecrets(), MemoryProfileStore().apply { savedProfile = ME }, { "Ana" }, {})
        fun state() = profile.state.value
        val keeping = scope.launch { profile.keepInviteLine() }
        fun line() = runBlocking { withTimeout(10_000) { lines.receive().also { assertEquals("open", it.heard.receive()) } } }

        val first = line()
        assertEquals(listOf("Bearer token1", "Bearer token2"), asked)
        waitFor("live") { profile.invitesLive.value }
        first.socket.send("not for us")
        first.socket.send("""{"invites":[{"id":"BBBBBBB2","name":"Bo","code":"ABC234","friend":true}],"requests":[{"id":"CCCCCCC2","name":"Cy"}]}""")
        waitFor("told") { state().gameInvites.map { it.code } == listOf("ABC234") && state().newRequests.map { it.name } == listOf("Cy") }
        waitFor("the count on Friends") { state().friendsLoaded }

        // An answer from before the line said something is older news.
        look = {
            first.socket.send("""{"invites":[{"id":"BBBBBBB2","name":"Bo","code":"XYZ234"}],"requests":[]}""")
            waitFor("told meanwhile") { state().gameInvites.any { it.code == "XYZ234" } }
            """{"invites":[],"requests":[],"slow":true}"""
        }
        assertTrue(onMain { profile.checkWaiting() })
        assertEquals(listOf("XYZ234"), state().gameInvites.map { it.code })
        assertTrue(profile.invitesSlow)

        // Dropped, as by a relay update.
        first.socket.close(1012, "restart")
        waitFor("not live") { !profile.invitesLive.value }
        val second = line()
        waitFor("live again") { profile.invitesLive.value }
        // The profile goes, and the line with it.
        onMain { profile.delete() }
        assertEquals("closing 1000", runBlocking { withTimeout(10_000) { second.heard.receive() } })
        waitFor("closed") { !profile.invitesLive.value }
        keeping.cancel()
    }

    /** The app goes to the background. */
    @Test
    fun theLiveLineClosesWhenNobodyKeepsIt() {
        val there = ServerSide()
        answer = { _, _ -> MockResponse.Builder().webSocketUpgrade(there).build() }
        val line = InviteLine(api, identity)
        val keeping = scope.launch { line.keep {} }
        waitFor("open") { line.isOpen.value }
        keeping.cancel()
        runBlocking { withTimeout(10_000) { assertEquals(listOf("open", "closing 1000"), List(2) { there.heard.receive() }) } }
        waitFor("closed") { !line.isOpen.value }
    }

    // MARK: Voice

    private class FakeVoice : VoiceEngine {
        val log = ArrayList<String>()
        val volumes = HashMap<String, Double>()
        var levels = emptyMap<String, Double>()
        override suspend fun start(sendMic: Boolean) = VoiceEngine.Offer("offer", "0").also { log += "start $sendMic" }
        override suspend fun accept(answer: String) { log += "accept $answer" }
        override suspend fun answer(offer: String) = "answer to $offer".also { log += it }
        override fun setMicOn(on: Boolean) { log += "mic $on" }
        override fun setVolume(mid: String, volume: Double) { volumes[mid] = volume }
        override suspend fun levels() = levels
        override fun stop() { log += "stop" }
    }

    @Test
    fun voiceConnectsHearsLatecomersAndDucks() {
        val phone = FakeVoice()
        var asks = 0
        answer = { request, _ ->
            when (request.url.encodedPath.substringAfterLast('/')) {
                "publish" -> reply("""{"session":"me","answer":"theirs"}""")
                // Not ready the first time.
                "subscribe" -> if (++asks == 1) reply("""{"tracks":[]}""") else reply("""{"offer":"o","tracks":[{"session":"bo","mid":"1"}]}""")
                else -> reply("{}")
            }
        }
        val voice = VoiceChat(phone, identity, scope, { true }) { System.nanoTime() / 1e9 }
        fun waitFor(what: String, done: (VoiceState) -> Boolean) = runBlocking {
            repeat(100) {
                if (onMain { done(voice.state.value) }) return@runBlocking
                delay(50)
            }
            fail("never: $what; ${voice.state.value}")
        }
        onMain {
            voice.start("UYU234", "m1")
            voice.peersChanged(listOf(VoicePeer("m1", "me"), VoicePeer("m2", "bo")))
        }
        waitFor("heard Bo") { "answer to o" in phone.log && phone.volumes["1"] == 1.0 }
        assertEquals(listOf("start true", "mic true", "accept theirs", "mic true", "answer to o"), phone.log)
        assertTrue("""POST /v1/rooms/UYU234/voice/publish {"offer":"offer","mid":"0","member":"m1"}""" in calls)
        assertTrue("""POST /v1/rooms/UYU234/voice/answer {"session":"me","answer":"answer to o"}""" in calls)

        onMain { phone.levels = mapOf("1" to 0.2) }
        waitFor("talking") { it.someoneTalking }
        onMain { voice.setSilenced("m2", true) }
        assertEquals(0.0, phone.volumes["1"]!!, 0.0)
        waitFor("quiet") { !it.someoneTalking }
        onMain {
            voice.setSilenced("m2", false)
            voice.volume = 1.5
            voice.setMuted(true)
        }
        assertEquals(1.5, phone.volumes["1"]!!, 0.0)
        assertEquals("mic false", phone.log.last())
        onMain { voice.roomClosed() }
        assertEquals("stop", phone.log.last())
        assertEquals(VoiceState.Status.OFF, voice.state.value.status)
    }

    @Test
    fun withoutTheMicrophoneWeListenAndVoiceBeingOffIsNotTriedAgain() {
        val phone = FakeVoice()
        answer = { _, _ -> reply("""{"error":"voice is off"}""", 503) }
        val voice = VoiceChat(phone, identity, scope, { false }) { 0.0 }
        onMain { voice.start("UYU234", "m1") }
        runBlocking { while (voice.state.value.isActive) delay(20) }
        assertTrue(voice.state.value.micDenied && voice.state.value.isMuted)
        assertEquals("start false", phone.log.first())
        assertEquals("stop", phone.log.last())
        assertEquals(VoiceState.Status.FAILED, voice.state.value.status)
        Thread.sleep(1_300)
        assertEquals("no voice there: asked once", 1, phone.starts)
    }

    private val FakeVoice.starts get() = log.count { it.startsWith("start") }

    private fun until(what: String, done: () -> Boolean) {
        repeat(200) {
            if (onMain { done() }) return
            Thread.sleep(25)
        }
        fail("never: $what")
    }

    private fun voiceAnswers(subscribe: () -> MockResponse = { reply("""{"tracks":[]}""") }, answered: () -> MockResponse = { reply("{}") }, publish: () -> MockResponse = { reply("""{"session":"me","answer":"theirs"}""") }) {
        answer = { request, _ ->
            when (request.url.encodedPath.substringAfterLast('/')) {
                "publish" -> publish()
                "subscribe" -> subscribe()
                else -> answered()
            }
        }
    }

    @Test
    fun voiceTriesAgainAfterAProblemAndWhenLost() {
        val phone = FakeVoice()
        var publishes = 0
        voiceAnswers { if (++publishes == 1) reply("""{"error":"voice unavailable"}""", 502) else reply("""{"session":"me","answer":"theirs"}""") }
        val voice = VoiceChat(phone, identity, scope, { true }) { 0.0 }
        onMain { voice.start("UYU234", "m1") }
        until("the first try over") { phone.log.lastOrNull() == "stop" }
        assertEquals("still trying", VoiceState.Status.CONNECTING, voice.state.value.status)
        until("on") { voice.state.value.status == VoiceState.Status.ON }
        assertEquals(2, phone.starts)
        onMain {
            // Someone else joins: nothing starts again.
            voice.start("UYU234", "m1")
            voice.engineEvent(VoiceEngine.Event.CONNECTED)
            voice.engineEvent(VoiceEngine.Event.FAILED)
        }
        assertEquals(VoiceState.Status.CONNECTING, voice.state.value.status)
        until("on again") { voice.state.value.status == VoiceState.Status.ON }
        assertEquals(3, phone.starts)
        onMain { voice.roomClosed() }
    }

    @Test
    fun anExchangeThatBreaksHalfWayOrALostSessionConnectsAnew() {
        for (lost in listOf(true, false)) {
            val phone = FakeVoice()
            var broken = true
            val offer = """{"offer":"o","tracks":[{"session":"bo","mid":"1"},{"session":"gone","mid":"2"}]}"""
            voiceAnswers(
                subscribe = { if (lost && broken) { broken = false; reply("""{"error":"not in this room"}""", 403) } else reply(offer) },
                answered = { if (!lost && broken) { broken = false; reply("""{"error":"voice unavailable"}""", 502) } else reply("{}") },
            )
            val voice = VoiceChat(phone, identity, scope, { true }) { 0.0 }
            onMain {
                voice.start("UYU234", "m1")
                voice.peersChanged(listOf(VoicePeer("m1", "me"), VoicePeer("m2", "bo")))
            }
            until("heard Bo on the second connection") { phone.starts == 2 && phone.volumes["1"] == 1.0 }
            assertNull("not in voice", phone.volumes["2"])
            onMain { voice.roomClosed() }
        }
    }

    @Test
    fun rejoiningTheSameRoomHasVoiceAgain() {
        val phone = FakeVoice()
        voiceAnswers()
        val voice = VoiceChat(phone, identity, scope, { true }) { 0.0 }
        repeat(2) {
            onMain { voice.start("UYU234", "m1") }
            until("on") { voice.state.value.status == VoiceState.Status.ON }
            onMain { voice.roomClosed() }
        }
        assertEquals(2, phone.starts)
    }

    @Test
    fun voiceStartedInTheBackgroundWaitsForThePlayer() {
        val phone = FakeVoice()
        voiceAnswers()
        val voice = VoiceChat(phone, identity, scope, { true }) { 0.0 }
        onMain {
            voice.enterBackground()
            voice.start("UYU234", "m1")
        }
        Thread.sleep(200)
        assertEquals(0 to VoiceState.Status.CONNECTING, phone.starts to voice.state.value.status)
        onMain { voice.enterForeground() }
        until("on") { voice.state.value.status == VoiceState.Status.ON }
        onMain { voice.enterForeground() }
        assertEquals(1, phone.starts)
        onMain { voice.roomClosed() }
    }

    private companion object {
        const val ME = """{"id":"7KQ4M2XP","name":"Ana","findable":true,"avatar":null,"gender":null}"""
    }
}
