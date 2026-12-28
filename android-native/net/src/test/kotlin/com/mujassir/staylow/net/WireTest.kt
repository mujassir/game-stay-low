package com.mujassir.staylow.net

import com.mujassir.staylow.engine.MatchAssist
import com.mujassir.staylow.engine.MatchAttack
import com.mujassir.staylow.engine.MatchMode
import com.mujassir.staylow.engine.MatchPlayer
import com.mujassir.staylow.engine.MatchRunResult
import java.net.InetAddress
import java.net.InetSocketAddress
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class NetMsgTest {
    private val players = listOf(MatchPlayer("1A2B3C4D", "Ana"), MatchPlayer("5E6F7A8B", "Bo"))

    /** Written by the iPhone's encoder (04-multiplayer-and-server.md, 5.1), beside what they mean. */
    private val samples = listOf(
        """{"hello":{"id":"5E6F7A8B","name":"Bo","appVersion":"1.5.3","protocolVersion":11}}""" to NetMsg.Hello("5E6F7A8B", "Bo", "1.5.3", 11),
        """{"hello":{"id":"5E6F7A8B","name":"Bo","appVersion":"1.5.4","protocolVersion":11,"profile":"7KQ4M2XP","avatar":"cat"}}""" to
            NetMsg.Hello("5E6F7A8B", "Bo", "1.5.4", 11, "7KQ4M2XP", "cat"),
        """{"lobby":{"mode":"survive","players":[{"id":"1A2B3C4D","name":"Ana","profile":"7KQ4M2XP","avatar":"cat"}],"ready":[],"waiting":[{"id":"ABCD2345","name":"Cy","avatar":"dog"},{"id":"ABCD6789","name":"Di"}]}}""" to
            NetMsg.Lobby(
                MatchMode.SURVIVE, listOf(MatchPlayer("1A2B3C4D", "Ana", "7KQ4M2XP", "cat")), emptyList(),
                listOf(WaitingPlayer("ABCD2345", "Cy", "dog"), WaitingPlayer("ABCD6789", "Di")),
            ),
        """{"invited":{"from":"5E6F7A8B","player":{"id":"ABCD2345","name":"Cy"}}}""" to NetMsg.Invited("5E6F7A8B", WaitingPlayer("ABCD2345", "Cy")),
        """{"refused":{"_0":"That game is full."}}""" to NetMsg.Refused("That game is full."),
        """{"invite":{"hostID":"1A2B3C4D","hostName":"Ana","mode":"survive"}}""" to NetMsg.Invite("1A2B3C4D", "Ana", MatchMode.SURVIVE),
        """{"decline":{}}""" to NetMsg.Decline,
        """{"lobby":{"mode":"sprint60","players":[{"id":"1A2B3C4D","name":"Ana"},{"id":"5E6F7A8B","name":"Bo"}],"ready":["5E6F7A8B"]}}""" to
            NetMsg.Lobby(MatchMode.SPRINT_60, players, listOf("5E6F7A8B")),
        """{"addPlayer":{"from":"5E6F7A8B","playerID":"9C0D1E2F"}}""" to NetMsg.AddPlayer("5E6F7A8B", "9C0D1E2F"),
        """{"ready":{"from":"5E6F7A8B","isReady":true}}""" to NetMsg.Ready("5E6F7A8B", true),
        """{"start":{"seed":9007199254740991,"mode":"survive","startInMs":3000,"players":[{"id":"1A2B3C4D","name":"Ana"},{"id":"5E6F7A8B","name":"Bo"}]}}""" to
            NetMsg.Start(9_007_199_254_740_991uL, MatchMode.SURVIVE, 3000, players),
        """{"ball":{"from":"1A2B3C4D","t":12.5,"x":0.25,"y":-12.1,"bar":7,"score":1200,"level":3,"progress":42,"sx":0.5,"sy":0.7}}""" to
            NetMsg.Ball("1A2B3C4D", 12.5, 0.25, -12.1, 7, 1200, 3, 42, 0.5, 0.7),
        """{"died":{"from":"5E6F7A8B","result":{"score":4000,"elapsed":33.3,"atBottom":false,"forfeit":false,"progress":42,"finished":false}}}""" to
            NetMsg.Died("5E6F7A8B", MatchRunResult(4000, 33.3, atBottom = false, progress = 42)),
        """{"down":{"from":"1A2B3C4D","need":10,"deadline":0.0}}""" to NetMsg.Down("1A2B3C4D", 10, 0.0),
        """{"rescueProgress":{"from":"1A2B3C4D","got":4}}""" to NetMsg.RescueProgress("1A2B3C4D", 4),
        """{"revived":{"from":"1A2B3C4D"}}""" to NetMsg.Revived("1A2B3C4D"),
        """{"assist":{"from":"1A2B3C4D","to":"5E6F7A8B","assist":"magnet","seconds":5.0}}""" to
            NetMsg.Assist("1A2B3C4D", "5E6F7A8B", MatchAssist.MAGNET, 5.0),
        """{"attack":{"from":"1A2B3C4D","to":"5E6F7A8B","attack":"sawCreep"}}""" to NetMsg.Attack("1A2B3C4D", "5E6F7A8B", MatchAttack.SAW_CREEP),
        """{"rematch":{"from":"5E6F7A8B"}}""" to NetMsg.Rematch("5E6F7A8B"),
        """{"left":{"_0":"1A2B3C4D"}}""" to NetMsg.Left("1A2B3C4D"),
        """{"ping":{"_0":1234.5}}""" to NetMsg.Ping(1234.5),
        """{"pong":{"_0":1234.5}}""" to NetMsg.Pong(1234.5),
    )

    @Test
    fun readsAndWritesTheIPhonesMessages() {
        for ((line, message) in samples) {
            assertEquals(message, NetMsg.decode(line))
            // Every value is there, defaults too, or an iPhone drops the message.
            assertEquals(Json.parseToJsonElement(line), Json.parseToJsonElement(message.encoded()))
            assertFalse('\n' in message.encoded())
        }
    }

    @Test
    fun isAsForgivingAndAsStrictAsAnIPhone() {
        assertEquals(NetMsg.Down("a", 10, 0.0), NetMsg.decode("""{"down":{"from":"a","need":10,"deadline":0,"new":1}}"""))
        val ball = """{"ball":{"from":"a","t":1,"x":0,"y":320,"bar":null,"score":1,"level":1,"progress":0}}"""
        assertEquals(NetMsg.Ball("a", 1.0, 0.0, 320.0, null, 1, 1, 0), NetMsg.decode(ball))
        assertFalse("bar" in NetMsg.Ball("a", 1.0, 0.0, 320.0, null, 1, 1, 0).encoded())
        for (bad in listOf("", "{}", "[]", "\"decline\"", """{"ping":5}""", """{"what":{}}""", """{"lobby":{"mode":"chess","players":[],"ready":[]}}""")) {
            assertNull(bad, NetMsg.decode(bad))
        }
        assertFalse('\n' in NetMsg.Hello("a", "A\nB", "1", 11).encoded())
    }
}

class NamesAndCodesTest {
    @Test
    fun codes() {
        val relay = Regex("^[ABCDEFGHJKMNPQRSTUVWXYZ]{3}[2-9]{3}$")
        repeat(300) {
            val code = InviteCode.make()
            assertTrue(relay.matches(code) && InviteCode.isValid(code))
        }
        assertEquals("UYU234", InviteCode.clean(" uyu-234 "))
        assertEquals("UYU-234", InviteCode.formatted("UYU234"))
        assertFalse(InviteCode.isValid("UY2345"))
        assertFalse(InviteCode.isValid("UYU23"))
    }

    @Test
    fun theCodeFieldAddsTheDash() {
        fun typed(keys: String) = keys.fold("") { shown, key -> InviteCode.typing(shown + key, shown) }
        assertEquals("UYU-", typed("uyu"))
        assertEquals("UYU-234", typed("uyu234"))
        assertEquals("UYU-234", typed("uyu-234"))
        assertEquals("UYU-234", typed("uyu 2345"))
        // Deleting goes back over the dash.
        assertEquals("UYU-2", InviteCode.typing("UYU-2", "UYU-23"))
        assertEquals("UYU", InviteCode.typing("UYU-", "UYU-2"))
        assertEquals("UYU", InviteCode.typing("UYU", "UYU-"))
        assertEquals("UY", InviteCode.typing("UY", "UYU"))
        assertEquals("UYU-234", InviteCode.typing("uyu-234", ""))
    }

    @Test
    fun links() {
        val link = InviteCode.link("UYU234", "Alpha Team")
        assertEquals("https://staylow.io/join/?code=UYU-234&from=Alpha%20Team", link)
        assertEquals(LinkInvite("UYU234", "Alpha Team"), InviteCode.parse(link))
        // From older versions.
        assertEquals(LinkInvite("UYU234", "Alpha Team"), InviteCode.parse("https://mujassir.com/staylow/join/?code=UYU-234&from=Alpha%20Team"))
        assertEquals(LinkInvite("UYU234", null), InviteCode.parse("staylow://join?code=uyu-234"))
        for (other in listOf(
            "https://mujassir.com/staylow/?code=UYU-234", "https://example.com/staylow/join/?code=UYU-234", "staylow://join?code=ABC",
            "https://mujassir.com/staylow/joined?code=UYU-234", "not a link", "",
            "https://staylow.io/?code=UYU-234", "https://staylow.io/joined?code=UYU-234", "https://staylow.io.example.com/join/?code=UYU-234",
        )) assertNull(other, InviteCode.parse(other))
    }

    @Test
    fun names() {
        assertEquals("Ana", PlayerName.shown("  Ana "))
        assertEquals("Player", PlayerName.shown("   "))
        for (bad in listOf("fuck", "FuCk3r", "f u c k", "sh1t", "fu\u200Bck", "Fück", "xXfuckXx")) assertTrue(bad, PlayerName.isOffensive(bad))
        for (good in listOf("Scunthorpe", "grape", "Dickens", "José", "山田", "A B")) assertFalse(good, PlayerName.isOffensive(good))
        assertEquals(24, PlayerName.shown("a".repeat(40)).length)
        assertEquals("Ana", PlayerName.starting(" Ana "))
        for (none in listOf("", "  ", "Player")) repeat(50) { assertTrue(PlayerName.starting(none).matches(Regex("Player[1-9][0-9]{3}"))) }
        assertEquals("😀".repeat(24), PlayerName.shown("😀".repeat(30)))
    }

    @Test
    fun ids() {
        assertEquals("7KQ4-M2XP", PlayerProfile.formatted("7KQ4M2XP"))
        assertEquals("7KQ4M2XP", PlayerProfile.cleanId(" 7kq4-m2xp "))
        assertEquals("7KQ-M2X", PlayerProfile.formatted("7KQM2X"))
        assertEquals("7KQM2X", PlayerProfile.cleanId(" 7kq-m2x "))
        for (none in listOf("7KQM2", "7KQM2O", "7KQ4M2X")) assertNull(none, PlayerProfile.cleanId(none))
        assertNull(PlayerProfile.cleanId("7KQ4M2XO"))
    }
}

/** Real connections, on this machine. */
class LocalSocketsTest {
    private val main = LinkedBlockingQueue<() -> Unit>()

    private fun pump(what: String, done: () -> Boolean) {
        val end = System.nanoTime() + 5_000_000_000
        while (!done()) {
            assertTrue("never: $what", System.nanoTime() < end)
            main.poll(50, TimeUnit.MILLISECONDS)?.invoke()
        }
    }

    private class Ear : WireListener {
        var ready = false
        var closed = false
        val lines = ArrayList<String>()
        override fun onReady() { ready = true }
        override fun onLine(line: String) { lines += line }
        override fun onClosed() { closed = true }
    }

    @Test
    fun linesGoBothWaysAndClosingIsNoticed() {
        val here = Ear()
        val there = Ear()
        var taken: Wire? = null
        val server = WireServer({ main += it }) { wire -> taken = wire.also { it.open(there) } }
        // The first address leads nowhere.
        val dead = java.net.ServerSocket(0).use { it.localPort }
        val local = InetAddress.getLoopbackAddress()
        val wire = SocketWire({ listOf(InetSocketAddress(local, dead), InetSocketAddress(local, server.port)) }) { main += it }
        wire.open(here)
        wire.send("sent before it opened: é😀")
        pump("connected") { here.ready && there.ready }
        repeat(100) { taken!!.send("line $it") }
        pump("lines") { here.lines.size == 100 && there.lines.size == 1 }
        assertEquals("line 99", here.lines.last())
        assertEquals("sent before it opened: é😀", there.lines.single())
        wire.close()
        pump("closed") { there.closed }
        assertFalse(here.closed)
        server.close()
    }

    @Test
    fun nobodyThereIsClosed() {
        val dead = java.net.ServerSocket(0).use { it.localPort }
        val ear = Ear()
        SocketWire({ listOf(InetSocketAddress(InetAddress.getLoopbackAddress(), dead)) }) { main += it }.open(ear)
        pump("closed") { ear.closed }
        assertFalse(ear.ready)
    }
}
