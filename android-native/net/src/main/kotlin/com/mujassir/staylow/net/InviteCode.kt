package com.mujassir.staylow.net

import java.net.URI
import java.net.URLDecoder
import java.net.URLEncoder
import java.security.SecureRandom
import java.util.Locale

/** An invite link: the code of a game, and its captain's name when the link has it. */
data class LinkInvite(val code: String, val from: String?)

/** Codes read like UYU-234: three letters, then three digits, none that look alike (no I, L, O, 0 or 1). */
object InviteCode {
    private const val LETTERS = "ABCDEFGHJKMNPQRSTUVWXYZ"
    private const val DIGITS = "23456789"
    const val LENGTH = 6
    private const val MAX_NAME = 24
    private val random = SecureRandom()

    fun make(): String =
        (1..3).map { LETTERS[random.nextInt(LETTERS.length)] }.joinToString("") +
            (1..3).map { DIGITS[random.nextInt(DIGITS.length)] }.joinToString("")

    /** Typed by hand or from a link: upper case, dash and spaces dropped. */
    fun clean(text: String): String = text.uppercase(Locale.ROOT).filter { it in LETTERS || it in DIGITS }.take(LENGTH)

    /**
     * The code field while it's typed: "UYU" becomes "UYU-", and a dash typed as well isn't
     * doubled. Deleting goes back over the dash.
     */
    fun typing(text: String, before: String): String {
        val code = clean(text)
        if (code.length < 3 || code.length == 3 && text.length < before.length) return code
        return "${code.take(3)}-${code.drop(3)}"
    }

    fun isValid(code: String): Boolean =
        code.length == LENGTH && code.take(3).all { it in LETTERS } && code.takeLast(3).all { it in DIGITS }

    fun formatted(code: String): String = if (code.length == LENGTH) "${code.take(3)}-${code.takeLast(3)}" else code

    /** Opens the game on Multiplayer with a Join card, or a page about it on a phone without the game. */
    fun link(code: String, from: String): String =
        "https://staylow.io/join/?code=${formatted(code)}&from=${encode(from.take(MAX_NAME))}"

    fun shareText(code: String, from: String): String =
        "Race me in Stay Low! Tap to join my game: ${link(code, from)}\n\n" +
            "Or open Play with Friends (Arcade in older versions), tap … then Join with Code, and type ${formatted(code)}"

    /** The invite in a link, if it is one. */
    fun parse(link: String): LinkInvite? {
        val uri = runCatching { URI(link) }.getOrNull() ?: return null
        val scheme = uri.scheme?.lowercase(Locale.ROOT)
        val host = uri.host?.lowercase(Locale.ROOT)
        val page = when (host) {
            "staylow.io" -> "/join"
            // Older versions send these.
            "mujassir.com" -> "/staylow/join"
            else -> null
        }
        val path = uri.path.orEmpty().lowercase(Locale.ROOT)
        val isWeb = (scheme == "https" || scheme == "http") && page != null && (path == page || path.startsWith("$page/"))
        val isApp = scheme == "staylow" && host == "join"
        if (!isWeb && !isApp) return null
        val query = uri.rawQuery.orEmpty().split('&').associate { it.substringBefore('=') to decode(it.substringAfter('=', "")) }
        val code = clean(query["code"] ?: return null)
        if (!isValid(code)) return null
        return LinkInvite(code, query["from"]?.trim()?.take(MAX_NAME)?.takeIf { it.isNotEmpty() })
    }

    // Forms write a space as "+"; links between the apps use %20.
    private fun encode(text: String) = URLEncoder.encode(text, "UTF-8").replace("+", "%20")
    private fun decode(text: String) = runCatching { URLDecoder.decode(text, "UTF-8") }.getOrDefault("")
}
