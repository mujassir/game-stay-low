package com.mujassir.staylow.progression

import java.io.File
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import kotlinx.serialization.json.Json

/** Named text files. */
interface Storage {
    fun read(name: String): String?
    fun write(name: String, text: String)

    /** Keeps an unreadable file's text aside instead of overwriting it. */
    fun setAside(name: String) {}
}

/**
 * Files in [folder], written on a background thread. Each write goes to a temporary file first, so a phone that
 * dies halfway keeps the old one. Only the newest text waiting for a file is written.
 */
class FileStorage(private val folder: File) : Storage {
    private val waiting = ConcurrentHashMap<String, String>()
    private val writer = Executors.newSingleThreadExecutor { Thread(it, "storage").apply { isDaemon = true } }

    override fun read(name: String): String? {
        flush()
        return runCatching { File(folder, name).takeIf { it.exists() }?.readText() }.getOrNull()
    }

    override fun write(name: String, text: String) {
        if (waiting.put(name, text) == null) writer.execute { save(name) }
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
        val text = waiting.remove(name) ?: return
        runCatching {
            folder.mkdirs()
            val temporary = File(folder, "$name.new")
            temporary.outputStream().use {
                it.write(text.toByteArray())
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
