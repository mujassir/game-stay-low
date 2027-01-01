package com.mujassir.staylow.net

import java.text.Normalizer
import java.util.Locale

/**
 * Names other players see in rooms go from phone to phone, so the app refuses the plainly offensive
 * ones itself, coming and going. Keep the words in step with the relay's names.ts and the iPhone app.
 */
object PlayerName {
    const val MAX_LENGTH = 24
    private const val STAND_IN = "Player"

    /** A new profile's name until the player types one, such as "Player4821". */
    fun random(): String = STAND_IN + (1000..9999).random()

    /** What a new profile starts with: the name the player [typed] themselves, else a [random] one. */
    fun starting(typed: String): String = typed.trim().takeIf { it.isNotEmpty() && it != STAND_IN } ?: random()

    /** "Player", or "Player" and a number: nobody chose it. */
    fun isStandIn(name: String): Boolean = name.startsWith(STAND_IN) && name.drop(STAND_IN.length).all { it in '0'..'9' }

    /** [name] cut to length, or "Player" when it is empty or not allowed. */
    fun shown(name: String): String {
        val trimmed = cut(name.trim())
        return if (trimmed.isEmpty() || isOffensive(trimmed)) STAND_IN else trimmed
    }

    /** At most [MAX_LENGTH] characters, never half of one. */
    fun cut(name: String): String =
        if (name.codePointCount(0, name.length) <= MAX_LENGTH) name else name.substring(0, name.offsetByCodePoints(0, MAX_LENGTH))

    /** Never part of an ordinary word: refused anywhere in a word, or spelled out ("f u c k"). */
    private val anywhere = listOf(
        "fuck", "nigger", "nigga", "faggot", "bitch", "whore", "hitler", "pedophile", "paedophile", "asshole", "childporn",
        "hijodeputa", "arschloch", "hurensohn", "enculer", "bhenchod", "behenchod", "madarchod", "orospu", "vaffanculo",
    )

    /** Part of ordinary words or names too (Scunthorpe, grape): refused only on their own. */
    private val whole = setOf(
        "cunt", "cunts", "shit", "slut", "sluts", "dick", "cock", "pussy", "rape", "rapist", "nazi", "nazis", "penis", "vagina",
        "porn", "fag", "kike", "spic", "chink", "paki", "tranny", "retard", "kkk",
        "puta", "puto", "maricon", "mierda", "merde", "putain", "salope", "connard", "fotze", "scheisse", "wichser", "caralho",
        "viado", "cazzo", "stronzo", "puttana", "chutiya", "harami", "gandu", "sharmuta", "kurwa", "сука", "блядь", "хуй", "пидор",
    )
    private val leet = mapOf('0' to 'o', '1' to 'i', '3' to 'e', '4' to 'a', '5' to 's', '7' to 't', '@' to 'a', '$' to 's', '!' to 'i')
    private val invisible = Regex("\\p{C}")
    private val marks = Regex("\\p{M}")
    private val notLetters = Regex("\\P{L}+")

    fun isOffensive(name: String): Boolean {
        // Invisible characters could split a word.
        val visible = Normalizer.normalize(name, Normalizer.Form.NFKC).replace(invisible, "")
        val plain = Normalizer.normalize(visible, Normalizer.Form.NFD).replace(marks, "").lowercase(Locale.ROOT)
        val leetRead = plain.map { leet[it] ?: it }.joinToString("")
        return listOf(plain, leetRead).any { text ->
            val words = text.split(notLetters).filter { it.isNotEmpty() }
            val spelled = if (words.size > 2 && words.all { it.length <= 2 }) listOf(words.joinToString("")) else emptyList()
            (words + spelled).any { word -> word in whole || anywhere.any { it in word } }
        }
    }
}
