package com.mujassir.staylow.ui

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RadialGradient
import android.graphics.RectF
import android.graphics.Shader
import androidx.compose.ui.graphics.toArgb
import androidx.core.graphics.createBitmap
import androidx.core.graphics.scale
import androidx.core.graphics.withClip
import androidx.core.graphics.withTranslation
import java.io.OutputStream
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin

/**
 * A shared score: a GIF that loops without a seam. The season shield turns while light crosses it, gold rings
 * and rays go out behind it, and the player asks "Can you beat it?". The first picture already shows
 * everything, for apps that only show that one. iPhone: UI/ScoreCard.swift, the same places and times.
 */
internal class ScoreCard(private val context: Context, private val name: String?, private val avatar: String?, private val result: ShareCard.Score) {
    private val art = ShieldArt(context.resources, result.rank)
    private val tint = result.rank.tier.titleTint

    /** The shield's size and middle: a crown or wings keep clear of the title, and all stand on one line. */
    private val unit = min(6.45f, 448 / (art.bottom - art.top))
    private val middle = 560 - art.bottom * unit

    // What stays the same is drawn once.
    private val back = layer { Words(it).back() }
    private val front = layer { Words(it).front() }
    private val bubble = layer { Words(it).bubble() }

    private val rays = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        shader = RadialGradient(0f, 0f, 640f, intArrayOf(light(0.34f), light(0.34f), light(0f)), floatArrayOf(0f, 0.2f, 1f), Shader.TileMode.CLAMP)
    }
    private val glow = Paint(Paint.ANTI_ALIAS_FLAG).apply { shader = RadialGradient(0f, 0f, 320f, light(0.54f), light(0f), Shader.TileMode.CLAMP) }
    private val ring = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE }
    private val white = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG).apply { color = CardBrush.WHITE }
    private val shine = Paint(Paint.ANTI_ALIAS_FLAG)

    fun write(out: OutputStream) {
        val picture = createBitmap(WIDTH, HEIGHT)
        val canvas = Canvas(picture)
        val pixels = IntArray(WIDTH * HEIGHT)
        fun frame(index: Int): IntArray {
            draw(canvas, index.toFloat() / FRAMES)
            picture.getPixels(pixels, 0, WIDTH, 0, 0, WIDTH, HEIGHT)
            return pixels
        }
        // One palette for the whole loop, so still parts never flicker.
        val palette = GifPalette()
        for (index in 0 until FRAMES step FRAMES / 6) palette.count(frame(index))
        val gif = GifWriter(out, WIDTH, HEIGHT, palette, DELAY)
        for (index in 0 until FRAMES) gif.add(frame(index))
        gif.finish()
        for (used in listOf(picture, back, front, bubble, art.picture)) used.recycle()
    }

    /** [t] is the part of the loop, 0 to 1. */
    private fun draw(canvas: Canvas, t: Float) {
        canvas.drawBitmap(back, 0f, 0f, null)
        canvas.save()
        canvas.scale(SCALE, SCALE)
        canvas.withTranslation(CENTER, middle) {
            // Twelve rays, which move on by one.
            val fan = Path()
            for (i in 0 until 12) {
                val angle = (i + t) / 12 * TURN
                fan.moveTo(0f, 0f)
                fan.lineTo(1_100 * cos(angle - 0.13f), 1_100 * sin(angle - 0.13f))
                fan.lineTo(1_100 * cos(angle + 0.13f), 1_100 * sin(angle + 0.13f))
                fan.close()
            }
            drawPath(fan, rays)
            for (i in 0 until 3) {
                val part = (t + i / 3f) % 1
                ring.color = GOLD
                ring.alpha = (255 * min(1f, part * 6) * (1 - part).pow(1.3f)).toInt()
                ring.strokeWidth = 22 * (1 - part) + 3
                drawCircle(0f, 0f, 150 + part * 330, ring)
            }
            drawCircle(0f, 0f, 320f, glow)
            for ((x, y, start) in STARS) star(this, x, y, 34 * swell(t, start, 0.4f), 0f)
            shield(this, t)
            star(this, 24 * unit, -25 * unit, 68 * swell(t, 0.48f, 0.3f), t * 3)
        }
        canvas.restore()
        canvas.drawBitmap(front, 0f, 0f, null)
        // The question beats twice.
        canvas.save()
        val beat = 1 + 0.045f * (swell(t, 0.05f, 0.16f) + swell(t, 0.55f, 0.16f))
        canvas.scale(beat, beat, (if (name == null) CENTER else BUBBLE_TIP) * SCALE, BUBBLE_Y * SCALE)
        canvas.drawBitmap(bubble, 0f, 0f, white)
        canvas.restore()
    }

    private fun shield(canvas: Canvas, t: Float) {
        canvas.save()
        canvas.scale(unit * cos(0.5f * sin(t * TURN)), unit)
        canvas.drawBitmap(art.picture, null, RectF(-art.half, art.top, art.half, art.bottom), white)
        val part = (t - 0.1f) / 0.5f
        if (part in 0f..1f) {
            val x = -43 + 86 * part * part * (3 - 2 * part)
            shine.shader = LinearGradient(x - 10, -2f, x + 10, 2f, intArrayOf(0x00FFFFFF, 0xE0FFFFFF.toInt(), 0x00FFFFFF), null, Shader.TileMode.CLAMP)
            canvas.withClip(art.body) { drawRect(-art.half, art.top, art.half, art.bottom, shine) }
        }
        canvas.restore()
    }

    private fun star(canvas: Canvas, x: Float, y: Float, size: Float, turn: Float) {
        if (size < 0.5f) return
        val path = Path()
        for (i in 0 until 8) {
            val radius = if (i % 2 == 0) size else size * 0.24f
            val angle = i * TURN / 8 + turn
            val px = x + radius * sin(angle)
            val py = y - radius * cos(angle)
            if (i == 0) path.moveTo(px, py) else path.lineTo(px, py)
        }
        path.close()
        canvas.drawPath(path, white)
    }

    /** Up and away again between [start] and [start] + [length], else 0. */
    private fun swell(t: Float, start: Float, length: Float): Float {
        val part = ((t - start + 1) % 1) / length
        return if (part < 1) max(0f, sin(part * PI.toFloat())) else 0f
    }

    /** Drawn big and made smaller once: smoother letters. */
    private fun layer(draw: (Canvas) -> Unit): Bitmap {
        val big = createBitmap(ShareCard.WIDTH, ShareCard.HEIGHT)
        draw(Canvas(big))
        return big.scale(WIDTH, HEIGHT).also { big.recycle() }
    }

    private fun light(alpha: Float) = tint.light.copy(alpha = alpha).toArgb()

    private inner class Words(canvas: Canvas) : CardBrush(context, canvas) {
        fun back() {
            paint.shader = RadialGradient(CENTER, middle, 1_010f, intArrayOf(0xFF3D63D6.toInt(), 0xFF24307E.toInt(), 0xFF12123F.toInt()), floatArrayOf(0f, 0.5f, 1f), Shader.TileMode.CLAMP)
            canvas.drawRect(0f, 0f, ShareCard.WIDTH.toFloat(), ShareCard.HEIGHT.toFloat(), paint)
        }

        fun front() {
            raised("Stay Low", 62f, 50f, TitleTint.BLUE)
            raised(result.rank.name, 632f, 80f, tint)
            if (result.newBest) line("NEW BEST!", 715f, 42f, display, GOLD) else line("MY SCORE", 715f, 32f, heavy, SOFT)
            line(number(result.score), 806f, 150f, display, WHITE, room = 960f)
            bars()
            if (name != null) face(name, avatar, 165f, BUBBLE_Y, 72f)
            line("staylow.io", 1_174f, 38f, display, WHITE)
            stores(1_262f)
        }

        /** Three little bars and how many were cleared. */
        private fun bars() {
            val text = "${ShareText.bars(result.bars)} cleared"
            val wide = font(34f, heavy, WHITE).measureText(text)
            val left = CENTER - (wide + 80) / 2
            box(left - 32, 879f, left + wide + 112, 945f, 33f, 0x24FFFFFF)
            for ((x, y, color) in listOf(Triple(0f, 890f, 0xFFF24F52), Triple(21f, 906f, 0xFF3A86FF), Triple(0f, 922f, 0xFF48BD57))) {
                box(left + x, y, left + x + 41, y + 11, 5.5f, color.toInt())
            }
            line(text, 912f, 34f, heavy, WHITE, left + 80 + wide / 2)
        }

        fun bubble() {
            val left = if (name == null) 190f else 300f
            val right = if (name == null) 890f else 1_000f
            if (name != null) {
                paint.color = WHITE
                canvas.drawPath(Path().apply { moveTo(BUBBLE_TIP, BUBBLE_Y); lineTo(312f, BUBBLE_Y - 32); lineTo(312f, BUBBLE_Y + 32); close() }, paint)
            }
            box(left, BUBBLE_Y - 75, right, BUBBLE_Y + 75, 50f, WHITE)
            val x = (left + right) / 2
            if (name != null) line(name, BUBBLE_Y - 40, 32f, heavy, 0xFF1C81B5.toInt(), x, 600f)
            line("Can you beat it?", if (name == null) BUBBLE_Y else BUBBLE_Y + 21, 76f, heavy, INK, x, 610f)
        }
    }

    companion object {
        /** Half of the card's own size: small enough to send. */
        const val WIDTH = ShareCard.WIDTH / 2
        const val HEIGHT = ShareCard.HEIGHT / 2
        private const val SCALE = 0.5f
        const val FRAMES = 36

        /** Hundredths of a second for each picture. */
        private const val DELAY = 8
        private const val CENTER = ShareCard.WIDTH / 2f
        private const val BUBBLE_Y = 1_050f
        private const val BUBBLE_TIP = 262f
        private const val TURN = 2 * PI.toFloat()
        private const val GOLD = 0xFFFFD62E.toInt()
        private const val SOFT = 0xFFB9CCFF.toInt()

        /** Around the shield: where, and when they light up. */
        private val STARS = listOf(
            Triple(-350f, -150f, 0f), Triple(350f, -130f, 0.25f), Triple(-325f, 170f, 0.55f),
            Triple(330f, 150f, 0.75f), Triple(-420f, 10f, 0.4f), Triple(420f, 20f, 0.9f),
        )
    }
}
