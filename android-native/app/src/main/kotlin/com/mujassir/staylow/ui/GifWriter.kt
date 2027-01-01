package com.mujassir.staylow.ui

import java.io.OutputStream

/** Up to 255 colours for a whole GIF, picked from some of its pictures. Android has nothing that makes one. */
internal class GifPalette {
    /** How often each colour comes, with 5 bits for each part. */
    private val counts = IntArray(1 shl 15)

    /** 0xRRGGBB. */
    val colors: IntArray by lazy(::pick)

    /** The nearest entry in [colors] for each 15-bit colour. */
    val nearest: ByteArray by lazy {
        ByteArray(counts.size) { key ->
            val r = wide(key shr 10)
            val g = wide(key shr 5)
            val b = wide(key)
            var best = 0
            var least = Int.MAX_VALUE
            for (i in colors.indices) {
                val dr = r - (colors[i] shr 16 and 255)
                val dg = g - (colors[i] shr 8 and 255)
                val db = b - (colors[i] and 255)
                val far = 2 * dr * dr + 4 * dg * dg + 3 * db * db
                if (far < least) {
                    least = far
                    best = i
                }
            }
            best.toByte()
        }
    }

    fun count(pixels: IntArray) {
        for (pixel in pixels) counts[key(pixel shr 16 and 255, pixel shr 8 and 255, pixel and 255)]++
    }

    /** Median cut: the box with the most to gain is halved until there are enough. */
    private fun pick(): IntArray {
        val used = counts.indices.filter { counts[it] > 0 }
        if (used.isEmpty()) return intArrayOf(0)
        val boxes = mutableListOf(Box(used))
        while (boxes.size < MOST) {
            val next = boxes.filter { it.keys.size > 1 }.maxByOrNull { it.weight } ?: break
            boxes.remove(next)
            boxes += next.halves()
        }
        return IntArray(boxes.size) { boxes[it].color() }
    }

    private inner class Box(val keys: List<Int>) {
        private val total = keys.sumOf { counts[it].toLong() }
        private val shift: Int
        val weight: Double

        init {
            val spans = intArrayOf(10, 5, 0).map { part -> part to keys.maxOf { it shr part and 31 } - keys.minOf { it shr part and 31 } }
            val (part, span) = spans.maxBy { it.second }
            shift = part
            // Rare colours still get their share: an edge or a small icon.
            weight = Math.sqrt(total.toDouble()) * span
        }

        fun halves(): List<Box> {
            val sorted = keys.sortedBy { it shr shift and 31 }
            var sum = 0L
            var cut = sorted.indexOfFirst { sum += counts[it]; sum * 2 >= total } + 1
            cut = cut.coerceIn(1, sorted.size - 1)
            return listOf(Box(sorted.subList(0, cut)), Box(sorted.subList(cut, sorted.size)))
        }

        fun color(): Int {
            fun part(shift: Int) = (keys.sumOf { wide(it shr shift).toLong() * counts[it] } / total).toInt()
            return (part(10) shl 16) or (part(5) shl 8) or part(0)
        }
    }

    companion object {
        /** One of the 256 is kept for "as before". */
        private const val MOST = 255

        fun key(r: Int, g: Int, b: Int) = (r shr 3 shl 10) or (g shr 3 shl 5) or (b shr 3)

        /** 5 bits back to 8, so white stays white. */
        private fun wide(part: Int) = (part and 31).let { (it shl 3) or (it shr 2) }
    }
}

/** A GIF that plays for ever. Each picture only holds what changed since the one before. [delay] is in hundredths of a second. */
internal class GifWriter(private val out: OutputStream, private val width: Int, private val height: Int, private val palette: GifPalette, private val delay: Int) {
    private var last: ByteArray? = null

    init {
        out.write("GIF89a".toByteArray(Charsets.US_ASCII))
        short(width)
        short(height)
        // 256 colours for the whole file.
        out.write(byteArrayOf(0xF7.toByte(), 0, 0))
        for (i in 0 until 256) {
            val color = palette.colors.getOrElse(i) { 0 }
            out.write(color shr 16)
            out.write(color shr 8)
            out.write(color)
        }
        out.write(byteArrayOf(0x21, 0xFF.toByte(), 11))
        out.write("NETSCAPE2.0".toByteArray(Charsets.US_ASCII))
        out.write(byteArrayOf(3, 1, 0, 0, 0))
    }

    /** ARGB, every pixel filled. */
    fun add(pixels: IntArray) {
        val now = ByteArray(pixels.size)
        val before = last
        var left = width
        var top = height
        var right = 0
        var bottom = 0
        for (y in 0 until height) for (x in 0 until width) {
            val i = y * width + x
            val pixel = pixels[i]
            // A fixed pattern of slightly lighter and darker dots hides the steps in the glow.
            val dot = DOTS[(y and 3) * 4 + (x and 3)]
            now[i] = palette.nearest[GifPalette.key(near(pixel shr 16 and 255, dot), near(pixel shr 8 and 255, dot), near(pixel and 255, dot))]
            if (before == null || before[i] != now[i]) {
                if (x < left) left = x
                if (x >= right) right = x + 1
                if (y < top) top = y
                if (y >= bottom) bottom = y + 1
            }
        }
        last = now
        if (right == 0) {
            left = 0
            top = 0
            right = 1
            bottom = 1
        }
        // Stays in place, with SAME see-through.
        out.write(byteArrayOf(0x21, 0xF9.toByte(), 4, 5))
        short(delay)
        out.write(byteArrayOf(SAME, 0))
        out.write(0x2C)
        for (value in intArrayOf(left, top, right - left, bottom - top)) short(value)
        out.write(0)
        val packed = Packer(out)
        for (y in top until bottom) for (x in left until right) {
            val i = y * width + x
            packed.add((if (before != null && before[i] == now[i]) SAME else now[i]).toInt() and 255)
        }
        packed.finish()
    }

    fun finish() {
        out.write(0x3B)
        out.flush()
    }

    private fun near(value: Int, dot: Int) = if (value == 255 || value == 0) value else (value + dot).coerceIn(0, 255)

    private fun short(value: Int) {
        out.write(value)
        out.write(value shr 8)
    }

    /** GIF's own LZW, in blocks of up to 255 bytes. */
    private class Packer(private val out: OutputStream) {
        private val keys = IntArray(SLOTS)
        private val codes = ShortArray(SLOTS)
        private val block = ByteArray(255)
        private var filled = 0
        private var bits = 0
        private var held = 0
        private var size = 9
        private var next = FIRST
        private var prefix = -1

        init {
            out.write(8)
            restart()
        }

        fun add(value: Int) {
            if (prefix < 0) {
                prefix = value
                return
            }
            val key = (prefix shl 8 or value) + 1
            var slot = (key * 0x9E3779B1.toInt()) ushr 32 - SLOT_BITS
            while (keys[slot] != 0) {
                if (keys[slot] == key) {
                    prefix = codes[slot].toInt()
                    return
                }
                slot = slot + 1 and SLOTS - 1
            }
            send(prefix)
            prefix = value
            if (next == 4_096) return restart()
            keys[slot] = key
            codes[slot] = next.toShort()
            if (next == 1 shl size) size++
            next++
        }

        fun finish() {
            if (prefix >= 0) send(prefix)
            send(END)
            if (held > 0) byte(bits)
            if (filled > 0) flush()
            out.write(0)
        }

        private fun restart() {
            send(CLEAR)
            keys.fill(0)
            size = 9
            next = FIRST
        }

        private fun send(code: Int) {
            bits = bits or (code shl held)
            held += size
            while (held >= 8) {
                byte(bits)
                bits = bits ushr 8
                held -= 8
            }
        }

        private fun byte(value: Int) {
            block[filled++] = value.toByte()
            if (filled == block.size) flush()
        }

        private fun flush() {
            out.write(filled)
            out.write(block, 0, filled)
            filled = 0
        }
    }

    private companion object {
        /** The last colour: as in the picture before. */
        const val SAME: Byte = -1
        const val CLEAR = 256
        const val END = 257
        const val FIRST = 258
        const val SLOT_BITS = 13
        const val SLOTS = 1 shl SLOT_BITS
        val DOTS = intArrayOf(-4, 0, -3, 1, 2, -2, 3, -1, -3, 1, -4, 0, 3, -1, 2, -2)
    }
}
