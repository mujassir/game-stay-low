package com.mujassir.staylow.net

import java.io.BufferedInputStream
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.ServerSocket
import java.net.Socket
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread

/** Runs work on the main thread, in order. */
fun interface MainThread {
    fun post(work: () -> Unit)
}

/** Messages as lines over a plain connection on the local network, the way iPhones send them. */
class SocketWire private constructor(private val main: MainThread, private val connect: () -> Socket) : Wire {
    constructor(socket: Socket, main: MainThread) : this(main, { socket }) {
        this.socket = socket
    }

    /** Tries each address in turn: a phone may have several, and not all lead there. */
    constructor(addresses: () -> List<InetSocketAddress>, main: MainThread) : this(main, { firstThatWorks(addresses()) })

    @Volatile
    private var socket: Socket? = null

    @Volatile
    private var closed = false
    private val outbox = LinkedBlockingQueue<String>()

    override fun open(listener: WireListener) {
        thread(name = "nearby-read", isDaemon = true) {
            try {
                val socket = connect()
                this.socket = socket
                if (closed) socket.close()
                socket.tcpNoDelay = true
                thread(name = "nearby-write", isDaemon = true) { write(socket) }
                main.post { if (!closed) listener.onReady() }
                read(socket, listener)
            } catch (_: Exception) {
                // Reported as closed, below.
            }
            val wasClosed = closed
            close()
            if (!wasClosed) main.post { listener.onClosed() }
        }
    }

    private fun read(socket: Socket, listener: WireListener) {
        val input = BufferedInputStream(socket.getInputStream())
        val line = ByteArrayOutputStream()
        while (true) {
            val byte = input.read()
            if (byte < 0) return
            if (byte != '\n'.code) {
                line.write(byte)
                if (line.size() > MAX_LINE) return
                continue
            }
            val text = line.toString("UTF-8")
            line.reset()
            main.post { if (!closed) listener.onLine(text) }
        }
    }

    private fun write(socket: Socket) {
        try {
            val output = socket.getOutputStream()
            while (true) {
                val line = outbox.poll(1, TimeUnit.SECONDS)
                if (line == null) {
                    if (closed) return
                    continue
                }
                output.write((line + "\n").toByteArray())
                output.flush()
            }
        } catch (_: IOException) {
            closeSocket()
        } catch (_: InterruptedException) {
            closeSocket()
        }
    }

    override fun send(line: String) {
        if (!closed && outbox.size < MAX_WAITING) outbox += line
    }

    override fun close() {
        closed = true
        closeSocket()
    }

    private fun closeSocket() {
        // Closing can touch the network, which the main thread mustn't.
        thread(isDaemon = true) { runCatching { socket?.close() } }
    }

    private companion object {
        const val MAX_LINE = 64 * 1024
        const val MAX_WAITING = 1_000
        const val CONNECT_MS = 5_000

        fun firstThatWorks(addresses: List<InetSocketAddress>): Socket {
            for (address in addresses) {
                val socket = Socket()
                try {
                    socket.connect(address, CONNECT_MS)
                    return socket
                } catch (_: IOException) {
                    runCatching { socket.close() }
                }
            }
            throw IOException("no address works")
        }
    }
}

/** Takes connections from phones nearby, on whichever port the system gives. */
class WireServer(private val main: MainThread, private val accept: (Wire) -> Unit) {
    // Every address, IPv6 and IPv4.
    private val server = ServerSocket(0, BACKLOG, null as InetAddress?)
    val port: Int get() = server.localPort

    init {
        thread(name = "nearby-accept", isDaemon = true) {
            while (true) {
                val socket = try {
                    server.accept()
                } catch (_: IOException) {
                    if (server.isClosed) return@thread else continue
                }
                main.post { if (server.isClosed) socket.close() else accept(SocketWire(socket, main)) }
            }
        }
    }

    fun close() = runCatching { server.close() }.let {}

    private companion object {
        const val BACKLOG = 8
    }
}
