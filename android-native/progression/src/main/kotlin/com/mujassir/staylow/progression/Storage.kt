package com.mujassir.staylow.progression

import java.io.File
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import kotlinx.serialization.json.Json

/** Named files: text, and the odd picture. */
interface Storage {
    fun read(name: String): String?
    fun write(name: String, text: String)
    fun readBytes(name: String): ByteArray?

    /** Null takes the file away. */
    fun writeBytes(name: String, bytes: ByteArray?)

    /** Keeps an unreadable file's text aside instead of overwriting it. */
    fun setAside(name: String) {}
}

/**
 * Files in [folder], written on a background thread. Each write goes to a temporary file first, so a phone that
 * dies halfway keeps the old one. Only the newest content waiting for a file is written.
 */
class FileStorage(private val folder: File) : Storage {
    private class Content(val bytes: ByteArray?)

    private val waiting = ConcurrentHashMap<String, Content>()
    private val writer = Executors.newSingleThreadExecutor { Thread(it, "storage").apply { isDaemon = true } }

    override fun read(name: String): String? = readBytes(name)?.decodeToString()
    override fun write(name: String, text: String) = writeBytes(name, text.toByteArray())

    override fun readBytes(name: String): ByteArray? {
        flush()
        return runCatching { File(folder, name).takeIf { it.exists() }?.readBytes() }.getOrNull()
    }

    override fun writeBytes(name: String, bytes: ByteArray?) {
        if (waiting.put(name, Content(bytes)) == null) writer.execute { save(name) }
    }

    override fun setAside(name: String) {
        flush()
        File(folder, name).renameTo(File(folder, "$name.unreadable"))
    }

    /** Waits for everything written so far. Call when the app goes to the background. */
    fun flush() {
        writer.submit {}.get(2, TimeUnit.SECONDS)
    }

    private fun save(name: String) {
        val content = waiting.remove(name) ?: return
        runCatching {
            val bytes = content.bytes ?: return@runCatching check(File(folder, name).run { !exists() || delete() })
            folder.mkdirs()
            val temporary = File(folder, "$name.new")
            temporary.outputStream().use {
                it.write(bytes)
                it.fd.sync()
            }
            check(temporary.renameTo(File(folder, name)))
        }
    }
}

internal val json = Json {
    ignoreUnknownKeys = true
    // A value a newer version wrote, such as an unknown look, falls back to the default.
    coerceInputValues = true
}
