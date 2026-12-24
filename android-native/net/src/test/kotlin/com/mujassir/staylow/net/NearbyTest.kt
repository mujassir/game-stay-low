package com.mujassir.staylow.net

import java.io.ByteArrayOutputStream
import java.io.DataOutputStream
import java.net.DatagramPacket
import java.net.Inet4Address
import java.net.InetSocketAddress
import java.net.MulticastSocket
import java.net.NetworkInterface
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Test

/** Two phones on this machine's own network, over real Bonjour. */
class NearbyTest {
    /** This machine's own address: a build server may have no local network. */
    private val address = NetworkInterface.getNetworkInterfaces().toList().filter { it.isUp }
        .sortedBy { it.isLoopback }.flatMap { it.inetAddresses.toList() }.filterIsInstance<Inet4Address>().take(1)

    private val thread = Executors.newSingleThreadExecutor()
    private val main = MainThread { work -> thread.execute(work) }
    private val ana = MdnsNearby(main, addresses = { address })
    private val bo = MdnsNearby(main, addresses = { address })

    @Volatile
    private var seen: List<NearbyService> = emptyList()

    @Before
    fun hasNetwork() = assumeTrue("no local network here", address.isNotEmpty())

    @After
    fun stop() {
        ana.stopListening()
        bo.stopListening()
        bo.stopBrowsing()
    }

    private fun waitFor(what: String, seconds: Int = 12, done: () -> Boolean) {
        repeat(seconds * 20) {
            if (done()) return
            Thread.sleep(50)
        }
        throw AssertionError("never: $what; $seen")
    }

    @Test
    fun findsFollowsAndConnects() {
        val heard = LinkedBlockingQueue<String>()
        val listener = object : WireListener {
            override fun onReady() = heard.put("ready")
            override fun onLine(line: String) = heard.put(line)
            override fun onClosed() = heard.put("closed")
        }
        // Real phones on this Wi‑Fi may have the game open too.
        bo.browse { all -> seen = all.filter { it.txt["id"] == "A1" } }
        ana.listen(NearbyService("Ana Büyük", mapOf("id" to "A1", "s" to "home"))) { wire ->
            wire.open(object : WireListener {
                override fun onReady() = wire.send("welcome")
                override fun onLine(line: String) = wire.send("you said $line")
                override fun onClosed() {}
            })
        }
        waitFor("Ana") { seen.any { it.name == "Ana Büyük" && it.txt["s"] == "home" } }

        // A new status keeps the phone in the list.
        ana.update(NearbyService("Ana Büyük", mapOf("id" to "A1", "s" to "open", "m" to "rings100", "n" to "2")))
        waitFor("the game") { seen.single().txt["n"] == "2" }
        assertEquals(mapOf("id" to "A1", "s" to "open", "m" to "rings100", "n" to "2"), seen.single().txt)
        assertTrue((seen.single().endpoint as List<*>).first() is InetSocketAddress)

        val wire = bo.connect(seen.single())
        wire.open(listener)
        assertEquals("ready", heard.poll(5, TimeUnit.SECONDS))
        assertEquals("welcome", heard.poll(5, TimeUnit.SECONDS))
        wire.send("hi")
        assertEquals("you said hi", heard.poll(5, TimeUnit.SECONDS))
        wire.close()

        ana.update(NearbyService("Anna", mapOf("id" to "A1")))
        waitFor("the new name") { seen.any { it.name == "Anna" } && seen.size == 1 }
        ana.stopListening()
        waitFor("gone") { seen.isEmpty() }
    }

    /** A phone whose text was lost on the way: it sends that again only when asked for it. */
    @Test
    fun asksAgainForLostText() {
        val group = InetSocketAddress("224.0.0.251", 5353)
        val phone = MulticastSocket(5353)
        val card = NetworkInterface.getByInetAddress(address.single())
        phone.joinGroup(group, card)
        phone.networkInterface = card
        val type = listOf("_staylow", "_tcp", "local")
        val service = listOf("Lost") + type
        val host = listOf("lost-phone", "local")
        fun name(labels: List<String>) = bytes { labels.forEach { writeByte(it.length); writeBytes(it) }; writeByte(0) }
        fun record(labels: List<String>, kind: Int, data: ByteArray) = bytes {
            write(name(labels))
            writeShort(kind)
            writeShort(1)
            writeInt(120)
            writeShort(data.size)
            write(data)
        }
        fun say(vararg records: ByteArray) {
            val packet = bytes {
                for (n in listOf(0, 0x8400, 0, records.size, 0, 0)) writeShort(n)
                records.forEach(::write)
            }
            phone.send(DatagramPacket(packet, packet.size, group))
        }
        val txt = record(service, 16, bytes { for (pair in listOf("id=L1", "s=home")) { writeByte(pair.length); writeBytes(pair) } })
        val asked = CountDownLatch(1)
        val ear = Thread {
            runCatching {
                val packet = DatagramPacket(ByteArray(9000), 9000)
                while (true) {
                    phone.receive(packet)
                    // A question for the text alone: header, name, kind 16.
                    val wanted = bytes { for (n in listOf(0, 1, 0, 0, 0)) writeShort(n); write(name(service)); writeShort(16) }
                    val got = packet.data.copyOfRange(packet.offset + 2, packet.offset + packet.length)
                    if (got.size < wanted.size || !got.copyOf(wanted.size).contentEquals(wanted)) continue
                    asked.countDown()
                    say(txt)
                }
            }
        }.apply { isDaemon = true; start() }
        try {
            bo.browse { seen = it }
            Thread.sleep(1_500)
            val srv = record(service, 33, bytes { writeShort(0); writeShort(0); writeShort(4242); write(name(host)) })
            say(record(type, 12, name(service)), srv, record(host, 1, address.single().address))
            waitFor("the text") { seen.any { it.name == "Lost" } }
            assertEquals(mapOf("id" to "L1", "s" to "home"), seen.single { it.name == "Lost" }.txt)
            assertEquals(0L, asked.count)
        } finally {
            phone.close()
            ear.join(1_000)
        }
    }

    private fun bytes(write: DataOutputStream.() -> Unit): ByteArray = ByteArrayOutputStream().also { DataOutputStream(it).write() }.toByteArray()
}
