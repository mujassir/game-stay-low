package com.mujassir.staylow.net

import java.net.Inet4Address
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.NetworkInterface
import java.util.concurrent.Executors
import java.util.concurrent.ScheduledExecutorService
import java.util.concurrent.TimeUnit
import javax.jmdns.JmDNS
import javax.jmdns.ServiceEvent
import javax.jmdns.ServiceInfo
import javax.jmdns.ServiceListener
import javax.jmdns.impl.DNSOutgoing
import javax.jmdns.impl.DNSQuestion
import javax.jmdns.impl.JmDNSImpl
import javax.jmdns.impl.constants.DNSConstants
import javax.jmdns.impl.constants.DNSRecordClass
import javax.jmdns.impl.constants.DNSRecordType

/**
 * Finds phones over Bonjour, as iPhones do. Android has its own discovery, but before Android 14 it doesn't say
 * when a phone's status changes, and it can't change our own without dropping out of everyone's list.
 */
class MdnsNearby(
    private val main: MainThread,
    /** Android phones drop group messages, which this needs, unless asked not to. */
    private val hearGroups: (Boolean) -> Unit = {},
    private val addresses: () -> List<InetAddress> = ::localAddresses,
) : NearbyNetwork {
    /** This phone on one of its networks. */
    private inner class Site(val address: InetAddress, val dns: JmDNS) : ServiceListener {
        var shown: ServiceInfo? = null
        var name = ""
        var txt: Map<String, String> = emptyMap()
        var browsing = false
        val seen = HashMap<String, NearbyService>()

        // On its own threads.
        override fun serviceAdded(event: ServiceEvent) = dns.requestServiceInfo(TYPE, event.name, true)
        override fun serviceResolved(event: ServiceEvent) = run { read(event.name, event.info) }

        /** On [worker]. A service's address can arrive without its text. JmDNS takes that for all there is, so ask for it here. */
        private fun read(name: String, info: ServiceInfo, tries: Int = 0) {
            if (!browsing) return
            val txt = info.propertyNames.toList().associateWith { info.getPropertyString(it).orEmpty() }
            if ("id" !in txt) {
                if (tries < MAX_READS) worker.schedule({
                    runCatching {
                        if (seen[name.lowercase()] != null) return@runCatching
                        read(name, dns.getServiceInfo(TYPE, name, false, 200) ?: info, tries + 1)
                        if (seen[name.lowercase()] == null) askForText(info)
                    }
                }, READ_AGAIN_MS, TimeUnit.MILLISECONDS)
                return
            }
            val places = info.inetAddresses.filter { !it.isLinkLocalAddress || it is Inet4Address }
                .sortedByDescending { it is Inet4Address }.map { InetSocketAddress(it, info.port) }
            if (places.isEmpty()) return
            seen[name.lowercase()] = NearbyService(name, txt, places)
            report()
        }

        private fun askForText(info: ServiceInfo) {
            val question = DNSOutgoing(DNSConstants.FLAGS_QR_QUERY)
            question.addQuestion(DNSQuestion.newQuestion(info.qualifiedName, DNSRecordType.TYPE_TXT, DNSRecordClass.CLASS_IN, false))
            (dns as? JmDNSImpl)?.send(question)
        }

        override fun serviceRemoved(event: ServiceEvent) = run {
            if (seen.remove(event.name.lowercase()) != null) report()
        }
    }

    // Everything below is touched on [worker] only: starting and stopping can take a second.
    private val worker: ScheduledExecutorService = Executors.newSingleThreadScheduledExecutor { work ->
        Thread(work, "nearby-find").apply { isDaemon = true }
    }
    private val sites = ArrayList<Site>()
    private var service: NearbyService? = null
    private var found: ((List<NearbyService>) -> Unit)? = null
    private var checking = false

    /** Main thread. */
    private var server: WireServer? = null

    private fun run(work: () -> Unit) {
        worker.execute { runCatching(work) }
    }

    override fun listen(service: NearbyService, accept: (Wire) -> Unit) {
        val server = server ?: WireServer(main, accept).also { server = it }
        run {
            this.service = service.copy(endpoint = server.port)
            settle()
        }
    }

    override fun update(service: NearbyService) = run {
        this.service = service.copy(endpoint = this.service?.endpoint ?: return@run)
        settle()
    }

    override fun stopListening() {
        server?.close()
        server = null
        run {
            service = null
            settle()
        }
    }

    override fun browse(found: (List<NearbyService>) -> Unit) = run {
        this.found = found
        settle()
        report()
    }

    override fun stopBrowsing() = run {
        found = null
        settle()
    }

    override fun connect(service: NearbyService): Wire {
        @Suppress("UNCHECKED_CAST")
        return SocketWire({ service.endpoint as List<InetSocketAddress> }, main)
    }

    private fun report() {
        val found = found ?: return
        // The same phone over two networks: any one of its addresses may work.
        val all = sites.flatMap { it.seen.values }.groupBy { it.txt["id"] }.values.map { same ->
            @Suppress("UNCHECKED_CAST")
            same.last().copy(endpoint = same.flatMap { it.endpoint as List<InetSocketAddress> }.distinct())
        }
        main.post { found(all) }
    }

    /** Makes every network show and look for what is wanted now. */
    private fun settle() {
        val wanted = if (service != null || found != null) addresses() else emptyList()
        val gone = sites.filter { it.address !in wanted }
        if (gone.isNotEmpty()) {
            sites -= gone.toSet()
            gone.forEach { site -> closing.execute { runCatching { site.dns.close() } } }
            report()
        }
        hearGroups(wanted.isNotEmpty())
        for (address in wanted) {
            if (sites.any { it.address == address }) continue
            runCatching { sites += Site(address, JmDNS.create(address, null)) }
        }
        for (site in sites) runCatching { settle(site) }
        // Joining a Wi‑Fi or turning a hotspot on.
        if (service != null || found != null) checkLater()
    }

    private fun settle(site: Site) {
        val service = service
        val shown = site.shown
        if (shown != null && (service == null || shown.port != service.endpoint || site.name != service.name)) {
            site.dns.unregisterService(shown)
            site.shown = null
        }
        if (service != null) {
            val now = site.shown
            if (now == null) {
                val info = ServiceInfo.create(TYPE, service.name.ifEmpty { "Player" }, service.endpoint as Int, 0, 0, service.txt)
                site.dns.registerService(info)
                site.shown = info
                site.name = service.name
                site.txt = service.txt
            } else if (site.txt != service.txt) {
                now.setText(service.txt)
                site.txt = service.txt
            }
        }
        if (found != null && !site.browsing) {
            site.browsing = true
            site.dns.addServiceListener(TYPE, site)
        } else if (found == null && site.browsing) {
            site.browsing = false
            site.dns.removeServiceListener(TYPE, site)
            site.seen.clear()
        }
    }

    private fun checkLater() {
        if (checking) return
        checking = true
        worker.schedule({
            checking = false
            runCatching(::settle)
        }, CHECK_SECONDS, TimeUnit.SECONDS)
    }

    companion object {
        private const val TYPE = "_staylow._tcp.local."
        private const val CHECK_SECONDS = 5L
        private const val READ_AGAIN_MS = 400L
        private const val MAX_READS = 15

        init {
            // Seconds until a phone that vanished is forgotten; an hour unless told otherwise.
            System.setProperty("net.dns.ttl", "120")
        }

        /** Saying goodbye takes seconds, and nothing waits for it. */
        private val closing = Executors.newCachedThreadPool { work -> Thread(work, "nearby-close").apply { isDaemon = true } }

        /** This phone on Wi‑Fi, and on its own hotspot; never on mobile data or a VPN. */
        fun localAddresses(): List<InetAddress> = runCatching {
            NetworkInterface.getNetworkInterfaces().toList()
                .filter { it.isUp && !it.isLoopback && !it.isPointToPoint && it.supportsMulticast() && OTHER.none(it.name::startsWith) }
                .mapNotNull { card -> card.inetAddresses.toList().firstOrNull { it is Inet4Address && it.isSiteLocalAddress } }
        }.getOrDefault(emptyList())

        private val OTHER = listOf("rmnet", "ccmni", "pdp", "tun", "ppp", "dummy", "p2p", "v4-", "clat")
    }
}
