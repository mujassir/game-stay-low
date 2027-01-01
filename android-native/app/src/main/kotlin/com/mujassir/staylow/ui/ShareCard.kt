package com.mujassir.staylow.ui

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RadialGradient
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import androidx.annotation.DrawableRes
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.core.content.ContextCompat
import androidx.core.content.res.ResourcesCompat
import androidx.core.graphics.createBitmap
import androidx.core.graphics.withClip
import com.mujassir.staylow.R
import com.mujassir.staylow.engine.MatchMode
import com.mujassir.staylow.net.PlayerName
import kotlin.math.min

/**
 * The picture that goes with a shared score or win: the player, the result, staylow.io and the stores.
 * iPhone: UI/ShareCard.swift, the same places. Never another player.
 */
internal class ShareCard(val name: String?, val avatar: String?, val result: Result) {
    sealed interface Result
    class Score(val score: Int, val level: Int, val rings: Int, val newBest: Boolean) : Result
    class Win(val mode: MatchMode) : Result

    val text: String
        get() = when (result) {
            is Score -> ShareText.score(result.score, result.level, result.newBest)
            is Win -> ShareText.win(result.mode)
        }

    /** Takes a moment: not for the main thread. */
    fun draw(context: Context): Bitmap {
        val bitmap = createBitmap(WIDTH, HEIGHT)
        Brush(context, Canvas(bitmap)).card()
        return bitmap
    }

    private inner class Brush(private val context: Context, private val canvas: Canvas) {
        private val display = ResourcesCompat.getFont(context, R.font.archivo_display)!!
        private val heavy = ResourcesCompat.getFont(context, R.font.archivo_heavy)!!
        private val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)

        fun card() {
            scene()
            raised("Stay Low", 92f, 74f, TitleTint.BLUE)
            box(PANEL.left, PANEL.top + 12, PANEL.right, PANEL.bottom + 12, 60f, 0xFFCFE0EE.toInt())
            box(PANEL.left, PANEL.top, PANEL.right, PANEL.bottom, 60f, WHITE)
            if (name != null) face(name)
            result()
            line(if (result is Score) "Can you beat it?" else "Play me!", 974f, 40f, heavy, GREEN)
            line("staylow.io", 1_124f, 56f, display, INK)
            stores()
        }

        private fun scene() {
            paint.shader = LinearGradient(0f, 0f, 0f, HEIGHT.toFloat(), intArrayOf(0xFF58B9F7.toInt(), 0xFFBFEAFF.toInt(), 0xFFD8F4FF.toInt()), floatArrayOf(0f, 0.7f, 1f), Shader.TileMode.CLAMP)
            canvas.drawRect(0f, 0f, WIDTH.toFloat(), HEIGHT.toFloat(), paint)
            paint.shader = null
            for ((x, y, wide) in listOf(Triple(-60f, 330f, 250f), Triple(900f, 250f, 260f), Triple(-70f, 760f, 160f), Triple(985f, 700f, 200f))) box(x, y, x + wide, y + 26, 13f, BAR)
            paint.shader = RadialGradient(980f, 213f, 44f, intArrayOf(0xFFFFC27A.toInt(), 0xFFFF8C1F.toInt(), 0xFFC95E08.toInt()), floatArrayOf(0f, 0.55f, 1f), Shader.TileMode.CLAMP)
            canvas.drawCircle(988f, 222f, 28f, paint)
            paint.shader = null
            val saw = Path()
            for (i in 0..27) {
                saw.moveTo(i * 40f - 10, HEIGHT + 4f)
                saw.lineTo(i * 40f + 4, HEIGHT - 40f)
                saw.lineTo(i * 40f + 30, HEIGHT + 4f)
                saw.close()
            }
            paint.color = 0xFFAAB2C0.toInt()
            canvas.drawPath(saw, paint)
            stroked(3f, 0xFF6D7686.toInt()) { canvas.drawPath(saw, it) }
        }

        private fun face(name: String) {
            val x = WIDTH / 2f
            val y = 254f
            paint.color = WHITE
            canvas.drawCircle(x, y, 90f, paint)
            val known = Avatar.known(avatar)
            paint.color = if (known == null) TILE else (known.color ?: Color(0xFFDBEAF6)).toArgb()
            canvas.drawCircle(x, y, 80f, paint)
            if (known == null) return line(name.substring(0, name.offsetByCodePoints(0, 1)).uppercase(), y, 76f, heavy, INK)
            if (known.color != null) return icon(known.art, x, y, 93f, WHITE)
            val picture = BitmapFactory.decodeResource(context.resources, known.art) ?: return
            canvas.withClip(Path().apply { addCircle(x, y, 80f, Path.Direction.CW) }) { drawBitmap(picture, null, RectF(x - 80, y - 80, x + 80, y + 80), paint) }
            picture.recycle()
        }

        /** The name, then the result, in the middle of the room there is. */
        private fun result() {
            val top = if (name == null) 280f else 352f
            val tall = (if (name == null) 0f else 74f) + if (result is Score) 457f else 423f
            var y = top + (940f - top - tall) / 2
            if (name != null) {
                line(name, y + 30, 46f, heavy, INK)
                y += 74
            }
            when (result) {
                is Score -> {
                    if (result.newBest) raised("New Best!", y + 45, 70f, TitleTint.GOLD) else raised("Game Over", y + 45, 70f, TitleTint.RED)
                    line("SCORE", y + 132, 30f, heavy, MUTED)
                    line(number(result.score), y + 234, 150f, display, INK)
                    tile("LEVEL", "${result.level}", 190f, y + 333)
                    tile("RINGS", number(result.rings), 552f, y + 333)
                }
                is Win -> {
                    raised(if (result.mode.isTeam) "We Won!" else "I Won!", y + 61, 96f, TitleTint.GOLD)
                    trophy(y + 245)
                    line("${result.mode.option} match", y + 395, 42f, heavy, MUTED)
                }
            }
        }

        private fun tile(title: String, value: String, left: Float, top: Float) {
            box(left, top, left + 338, top + 124, 28f, TILE)
            line(title, top + 35, 26f, heavy, MUTED, left + 169, 300f)
            line(value, top + 83, 46f, display, INK, left + 169, 300f)
        }

        private fun trophy(y: Float) {
            val side = 220
            val cup = createBitmap(side, side)
            val on = Canvas(cup)
            ContextCompat.getDrawable(context, R.drawable.ic_trophy)!!.run {
                setBounds(0, 0, side, side)
                draw(on)
            }
            val gold = Paint().apply {
                shader = LinearGradient(0f, 0f, 0f, side.toFloat(), 0xFFFFD13D.toInt(), 0xFFE68F0A.toInt(), Shader.TileMode.CLAMP)
                xfermode = android.graphics.PorterDuffXfermode(android.graphics.PorterDuff.Mode.SRC_IN)
            }
            on.drawRect(0f, 0f, side.toFloat(), side.toFloat(), gold)
            canvas.drawBitmap(cup, (WIDTH - side) / 2f, y - side / 2f, paint)
            line("1", y - 36, 76f, display, WHITE)
        }

        private fun stores() {
            val stores = listOf(R.drawable.ic_store_apple to "App Store", R.drawable.ic_store_google to "Google Play")
            val wide = stores.map { font(32f, heavy, INK).measureText(it.second) + 112 }
            var x = (WIDTH - wide.sum() - 26) / 2
            for ((i, store) in stores.withIndex()) {
                box(x, 1_179f, x + wide[i], 1_257f, 24f, 0xFFA9CFE6.toInt())
                box(x, 1_173f, x + wide[i], 1_251f, 24f, WHITE)
                icon(store.first, x + 43, 1_212f, 54f, null)
                line(store.second, 1_212f, 32f, heavy, INK, x + 84 + (wide[i] - 112) / 2)
                x += wide[i] + 26
            }
        }

        // MARK: - Pieces

        private fun box(left: Float, top: Float, right: Float, bottom: Float, radius: Float, color: Int) {
            paint.color = color
            canvas.drawRoundRect(left, top, right, bottom, radius, radius, paint)
        }

        private fun icon(@DrawableRes id: Int, x: Float, y: Float, side: Float, tint: Int?) {
            val drawable = ContextCompat.getDrawable(context, id)!!.mutate()
            if (tint != null) drawable.setTint(tint)
            drawable.setBounds((x - side / 2).toInt(), (y - side / 2).toInt(), (x + side / 2).toInt(), (y + side / 2).toInt())
            drawable.draw(canvas)
        }

        private fun font(size: Float, face: Typeface, color: Int) = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = face
            textSize = size
            textAlign = Paint.Align.CENTER
            this.color = color
        }

        /** Capitals have their middle at [y]. Too wide: smaller. */
        private fun line(text: String, y: Float, size: Float, face: Typeface, color: Int, x: Float = WIDTH / 2f, room: Float = ROOM) {
            val font = font(size, face, color)
            font.textSize = size * min(1f, room / font.measureText(text))
            canvas.drawText(text, x, y + capital(font) / 2, font)
        }

        private fun capital(font: Paint) = Rect().also { font.getTextBounds("H", 0, 1, it) }.height()

        /** Like [RaisedTitle]. */
        private fun raised(text: String, y: Float, size: Float, tint: TitleTint) {
            val words = text.uppercase()
            val font = font(size, display, WHITE).apply { letterSpacing = 0.02f }
            val high = capital(font)
            val base = y + high / 2f
            val rim = Paint(font).apply {
                style = Paint.Style.FILL_AND_STROKE
                strokeWidth = size * 0.115f
                strokeJoin = Paint.Join.ROUND
            }
            rim.color = tint.edge.toArgb()
            for (down in (size * 0.11f).toInt() downTo 1) canvas.drawText(words, WIDTH / 2f, base + down, rim)
            rim.color = WHITE
            canvas.drawText(words, WIDTH / 2f, base, rim)
            font.shader = LinearGradient(0f, base - high, 0f, base, tint.light.toArgb(), tint.main.toArgb(), Shader.TileMode.CLAMP)
            canvas.drawText(words, WIDTH / 2f, base, font)
        }

        private fun stroked(width: Float, color: Int, draw: (Paint) -> Unit) = draw(
            Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.STROKE
                strokeWidth = width
                this.color = color
            },
        )
    }

    companion object {
        const val WIDTH = 1_080
        const val HEIGHT = 1_350
        private val PANEL = RectF(120f, 250f, 960f, 1_040f)

        /** Inside the panel. */
        private const val ROOM = 740f
        private const val WHITE = -1
        private const val INK = 0xFF1B1440.toInt()
        private const val MUTED = 0xFF5A5578.toInt()
        private const val TILE = 0xFFE6F0FA.toInt()
        private const val GREEN = 0xFF23853A.toInt()
        private const val BAR = 0xFF31404A.toInt()

        /** Nobody yet: "Player" and a number is only a stand-in. */
        fun of(name: String, avatar: String?, result: Result): ShareCard {
            return ShareCard(name.takeUnless { it.isBlank() || (avatar == null && PlayerName.isStandIn(it)) }, avatar, result)
        }
    }
}
