package com.mujassir.staylow.net

import com.mujassir.staylow.engine.FieldSize
import com.mujassir.staylow.engine.GameEngine
import com.mujassir.staylow.engine.MatchMode
import com.mujassir.staylow.engine.MatchRunResult
import com.mujassir.staylow.engine.RunHost
import com.mujassir.staylow.engine.RunMode
import java.util.concurrent.Executors
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test

/**
 * Against the relay's own code, in Server/relay: `npx wrangler dev`, then
 * `./gradlew :net:test -Prelay=http://127.0.0.1:8787`. Skipped without it.
 */
class RealRelayTest {
    private val url: String? = System.getProperty("relay.url")
    private val main = Executors.newSingleThreadExecutor()
    private val scope = CoroutineScope(main.asCoroutineDispatcher() + SupervisorJob())

    @After
    fun close() {
        scope.cancel()
        main.shutdown()
    }

    private inner class Player(name: String) {
        val vault = MemoryVault()
        val api = RelayApi(url!!)
        val identity = PlayerIdentity(api, DevSignIn(vault), vault, scope)
        val profile = PlayerProfile(identity, InviteLine(api, identity), MemorySecrets(), MemoryProfileStore(), { name }, {})
        val rooms = RelayRooms(api, identity, scope)
        val events = ArrayList<RoomEvent>()
        val name = name
        lateinit var room: Room

        fun open(code: String, role: RoomRole) {
            room = rooms.open(code, role, name) { events += it }
        }

        val id get() = profile.state.value.me!!.id
    }

    private fun waitFor(what: String, done: () -> Boolean) = runBlocking {
        withTimeout(10_000) { while (!withContext(scope.coroutineContext) { done() }) delay(20) }
        what
    }

    private fun <T> onMain(work: suspend () -> T): T = runBlocking { withTimeout(20_000) { withContext(scope.coroutineContext) { work() } } }

    @Test
    fun profilesFriendsAndRooms() {
        assumeTrue("no relay to test against", url != null)
        val ana = Player("Ana")
        val bo = Player("Bo${System.nanoTime() % 100_000}")
        // Rooms need a profile.
        val code = InviteCode.make()
        onMain { ana.open(code, RoomRole.HOST) }
        waitFor("no profile") { RoomEvent.Refused("noProfile") in ana.events }

        onMain {
            ana.profile.make(ana.name, findable = false)
            bo.profile.make(bo.name, findable = true)
        }
        assertEquals(8, ana.id.length)
        assertEquals(bo.id, onMain { ana.profile.search(bo.name) }.single().id)
        assertTrue(onMain { bo.profile.search("Ana") }.none { it.id == ana.id })
        assertEquals(ana.id, onMain { bo.profile.search(PlayerProfile.formatted(ana.id)) }.single().id)
        assertEquals(Relation.SENT, onMain { ana.profile.add(bo.id) })
        assertEquals(Relation.FRIENDS, onMain { bo.profile.add(ana.id) })
        onMain { ana.profile.edit(bo.id, nickname = "Bobby", pinned = true) }
        val friend = ana.profile.state.value.friends.single()
        assertEquals("Bobby", friend.shownName)
        assertTrue(friend.pinned)

        ana.events.clear()
        onMain { ana.open(code, RoomRole.HOST) }
        // Bo sees Ana's invite until Ana takes it back. Looking also shows Bo online.
        onMain {
            ana.profile.invite(bo.id, code)
            bo.profile.checkWaiting()
        }
        assertEquals(listOf(code), bo.profile.state.value.gameInvites.map { it.code })
        onMain {
            ana.profile.takeBackInvite(bo.id)
            bo.profile.checkWaiting()
            ana.profile.refresh()
        }
        assertTrue(bo.profile.state.value.gameInvites.isEmpty())
        assertEquals(true, ana.profile.state.value.friends.single().online)
        waitFor("hosting") { RoomEvent.Hosting in ana.events }
        onMain { bo.open(code, RoomRole.GUEST) }
        waitFor("welcome") { RoomEvent.Welcome in bo.events }
        waitFor("join") { ana.events.any { it is RoomEvent.Join } }
        val peer = (ana.events.first { it is RoomEvent.Join } as RoomEvent.Join).peer
        val hello = NetMsg.Hello("bo", "Bo", "1.0.0", NetMsg.PROTOCOL_VERSION)
        val lobby = NetMsg.Lobby(MatchMode.SURVIVE, emptyList(), emptyList())
        onMain {
            bo.room.send(hello.encoded(), null)
            ana.room.send(lobby.encoded(), peer)
        }
        waitFor("lines") { RoomEvent.Line(peer, hello.encoded()) in ana.events && RoomEvent.Line(null, lobby.encoded()) in bo.events }
        waitFor("ids") { ana.events.any { it is RoomEvent.Players && it.ids[bo.name] == bo.id } }
        onMain { ana.room.kick(peer) }
        waitFor("kicked") { RoomEvent.HostLeft in bo.events && bo.events.last() == RoomEvent.Closed(null) }

        onMain { ana.profile.loadAll() }
        assertTrue(ana.profile.state.value.recent.any { it.id == bo.id })
        assertTrue(onMain { ana.profile.report(bo.id, ReportReason.NAME) })
        assertTrue(onMain { ana.profile.block(bo.id) })
        assertEquals(bo.id, ana.profile.state.value.blocked.single().id)
        assertTrue(ana.profile.state.value.friends.isEmpty())
        bo.events.clear()
        onMain { bo.open(code, RoomRole.GUEST) }
        waitFor("kept out") { RoomEvent.Refused("unavailable") in bo.events }
        onMain {
            ana.room.close()
            ana.profile.unblock(bo.id)
            ana.profile.delete()
            bo.profile.delete()
        }
        assertTrue(ana.profile.state.value.isDeleted)
        assertEquals(null, ana.profile.state.value.problem)
    }

    /** Invites and friend requests reach the other phone by themselves; it never looks. */
    @Test
    fun invitesComeOnTheLiveLine() {
        assumeTrue("no relay to test against", url != null)
        val ana = Player("Ana")
        val bo = Player("Bo${System.nanoTime() % 100_000}")
        onMain {
            ana.profile.make(ana.name, findable = false)
            bo.profile.make(bo.name, findable = false)
        }
        val keeping = scope.launch { bo.profile.keepInviteLine() }
        waitFor("live") { bo.profile.invitesLive.value }
        fun timed(what: String, act: suspend () -> Unit, done: (ProfileState) -> Boolean) {
            onMain { act() }
            val start = System.nanoTime()
            waitFor(what) { done(bo.profile.state.value) }
            println("LIVE $what: ${(System.nanoTime() - start) / 1_000_000} ms after the call")
        }
        timed("friend request", { ana.profile.add(bo.id) }) { s -> s.newRequests.map { it.id } == listOf(ana.id) }
        onMain { bo.profile.add(ana.id) }
        val code = InviteCode.make()
        timed("invite", { ana.profile.invite(bo.id, code) }) { s -> s.gameInvites.map { it.code } == listOf(code) }
        timed("taken back", { ana.profile.takeBackInvite(bo.id) }) { it.gameInvites.isEmpty() }
        timed("asked again", { ana.profile.invite(bo.id, code) }) { it.gameInvites.isNotEmpty() }
        keeping.cancel()
        waitFor("closed") { !bo.profile.invitesLive.value }
        onMain {
            ana.profile.delete()
            bo.profile.delete()
        }
    }

    /** The relay gives a guest's ball to the other guest itself, once. */
    @Test
    fun ballsGoStraightToTheOtherGuests() {
        assumeTrue("no relay to test against", url != null)
        val (ana, bo, cy) = listOf(Player("Ana"), Player("Bo"), Player("Cy")).onEach { onMain { it.profile.make(it.name, false) } }
        val code = InviteCode.make()
        onMain { ana.open(code, RoomRole.HOST) }
        waitFor("hosting") { RoomEvent.Hosting in ana.events }
        for (guest in listOf(bo, cy)) {
            onMain { guest.open(code, RoomRole.GUEST) }
            waitFor("welcome") { RoomEvent.Welcome in guest.events }
        }
        waitFor("joins") { ana.events.filterIsInstance<RoomEvent.Join>().let { it.size == 2 && it.all { join -> join.copies } } }
        val ball = NetMsg.Ball("Bo", 1.0, 0.5, 0.0, 3, 10, 1, 0, 0.5, 0.5).encoded()
        val rematch = NetMsg.Rematch("Bo").encoded()
        onMain {
            bo.room.send(ball, null)
            bo.room.send(rematch, null)
        }
        waitFor("the captain's") { ana.events.count { it is RoomEvent.Line } == 2 }
        runBlocking { delay(200) }
        assertEquals(listOf(RoomEvent.Line(null, ball)), cy.events.filterIsInstance<RoomEvent.Line>())
        assertTrue(bo.events.none { it is RoomEvent.Line })
        onMain { ana.room.close() }
    }

    /** Two whole phones: a game from code to results through the relay. */
    @Test
    fun aMatchThroughTheRelay() {
        assumeTrue("no relay to test against", url != null)
        val players = listOf(Player("Ana"), Player("Bo"))
        players.forEach { onMain { it.profile.make(it.name, false) } }
        val clock = { System.nanoTime() / 1e9 }
        val phones = players.mapIndexed { i, player -> RealPhone(scope, player.rooms, player.profile, clock, player.name, "PHONE00$i") }
        val (ana, bo) = phones
        onMain {
            ana.center.openPage()
            ana.center.shareCode()
        }
        waitFor("room") { ana.center.state.value.roomOpen }
        // The two aren't friends and never played: the relay says no, and the list is empty again.
        onMain { ana.center.invite(WaitingFriend(players[1].id, "Bo")) }
        waitFor("no invite") { ana.center.state.value.friendsNote != null && ana.center.state.value.waiting.isEmpty() }
        onMain { bo.center.joinCode(ana.center.state.value.hostCode!!) }
        waitFor("in the team") { bo.center.state.value.phase == MatchPhase.GUEST_LOBBY }
        onMain { bo.center.toggleReady() }
        waitFor("team") { ana.center.state.value.canStart && bo.center.state.value.phase == MatchPhase.GUEST_LOBBY }
        onMain { ana.center.startGame() }
        waitFor("start") { bo.center.state.value.phase == MatchPhase.PLAYING }
        runBlocking {
            withTimeout(45_000) {
                while (phones.any { it.center.state.value.phase != MatchPhase.RESULTS }) {
                    delay(8)
                    withContext(scope.coroutineContext) { phones.forEach { it.engine.step(0.016) } }
                }
            }
        }
        assertEquals(ana.center.state.value.myResult, bo.center.state.value.opponents.single().result)
        assertEquals(bo.center.state.value.myResult, ana.center.state.value.opponents.single().result)
        onMain { phones.forEach { it.center.exitToHome() } }
    }
}

private class RealPhone(private val scope: CoroutineScope, rooms: Rooms, private val profile: PlayerProfile, clock: () -> Double, override val playerName: String, id: String) :
    MatchStage, RunHost, MatchVoice, GameInvites {
    override val engine = GameEngine(this)
    private val alone = object : NearbyNetwork {
        override fun listen(service: NearbyService, accept: (Wire) -> Unit) {}
        override fun update(service: NearbyService) {}
        override fun stopListening() {}
        override fun browse(found: (List<NearbyService>) -> Unit) {}
        override fun stopBrowsing() {}
        override fun connect(service: NearbyService): Wire = error("nobody nearby")
    }
    val center = MatchCenter(
        scope, alone, rooms, this, this,
        object : OwnCodes {
            override fun load() = emptyList<String>()
            override fun save(codes: List<String>) {}
        },
        "1.0.0", clock, id,
    ).also { it.stage = this }

    override fun startMatch(seed: ULong, mode: MatchMode, countdown: Double, bars: Int) =
        engine.start(
            RunMode.Match(seed, mode, countdown, bars), FieldSize(393.0, 852.0),
        )
    override fun leaveMatch() = engine.returnToTitle()
    override fun earnGems(count: Int) {}
    override fun buzz() {}
    override fun shareInvite(text: String) {}
    override fun showTeam(online: Boolean) {}
    override suspend fun send(playerId: String, code: String) = profile.invite(playerId, code)
    override fun takeBack(playerId: String) { scope.launch { profile.takeBackInvite(playerId) } }
    override fun useAutoBurst(): String? = null
    override fun onMatchStep() = center.localStep()
    override fun onMatchDown(result: MatchRunResult) = center.localDown()
    override fun onMatchRunEnded(result: MatchRunResult, bars: Int) = center.localRunEnded(result, bars)
    override fun start(code: String, member: String) {}
    override fun roomClosed() {}
    override fun peersChanged(peers: List<VoicePeer>) {}
    override fun setSilenced(member: String, silenced: Boolean) {}
}
