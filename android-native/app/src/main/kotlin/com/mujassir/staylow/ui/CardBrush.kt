package com.mujassir.staylow.ui

import android.content.Context
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import androidx.annotation.DrawableRes
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.core.content.ContextCompat
import androidx.core.content.res.ResourcesCompat
import androidx.core.graphics.withClip
import com.mujassir.staylow.R
import kotlin.math.min

/** The pieces of every shared picture. Everything has its place on [ShareCard.WIDTH] × [ShareCard.HEIGHT]. */
internal abstract class CardBrush(protected val context: Context, protected val canvas: Canvas) {
    protected val display: Typeface = ResourcesCompat.getFont(context, R.font.archivo_display)!!
    protected val heavy: Typeface = ResourcesCompat.getFont(context, R.font.archivo_heavy)!!
    protected val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)

    /** The avatar, or the name's first letter, with a white edge around its [radius]. */
    protected fun face(name: String, avatar: String?, x: Float, y: Float, radius: Float) {
        paint.color = WHITE
        canvas.drawCircle(x, y, radius * 1.125f, paint)
        val known = Avatar.known(avatar)
        paint.color = if (known == null) TILE else (known.color ?: Color(0xFFDBEAF6)).toArgb()
        canvas.drawCircle(x, y, radius, paint)
        if (known == null) return line(name.substring(0, name.offsetByCodePoints(0, 1)).uppercase(), y, radius * 0.95f, heavy, INK, x)
        if (known.color != null) return icon(known.art, x, y, radius * 1.16f, WHITE)
        val picture = BitmapFactory.decodeResource(context.resources, known.art) ?: return
        canvas.withClip(Path().apply { addCircle(x, y, radius, Path.Direction.CW) }) {
            drawBitmap(picture, null, RectF(x - radius, y - radius, x + radius, y + radius), paint)
        }
        picture.recycle()
    }

    protected fun stores(y: Float) {
        val stores = listOf(R.drawable.ic_store_apple to "App Store", R.drawable.ic_store_google to "Google Play")
        val wide = stores.map { font(32f, heavy, INK).measureText(it.second) + 112 }
        var x = (ShareCard.WIDTH - wide.sum() - 26) / 2
        for ((i, store) in stores.withIndex()) {
            box(x, y - 33, x + wide[i], y + 45, 24f, 0xFFA9CFE6.toInt())
            box(x, y - 39, x + wide[i], y + 39, 24f, WHITE)
            icon(store.first, x + 43, y, 54f, null)
            line(store.second, y, 32f, heavy, INK, x + 84 + (wide[i] - 112) / 2)
            x += wide[i] + 26
        }
    }

    protected fun box(left: Float, top: Float, right: Float, bottom: Float, radius: Float, color: Int) {
        paint.color = color
        canvas.drawRoundRect(left, top, right, bottom, radius, radius, paint)
    }

    protected fun icon(@DrawableRes id: Int, x: Float, y: Float, side: Float, tint: Int?) {
        val drawable = ContextCompat.getDrawable(context, id)!!.mutate()
        if (tint != null) drawable.setTint(tint)
        drawable.setBounds((x - side / 2).toInt(), (y - side / 2).toInt(), (x + side / 2).toInt(), (y + side / 2).toInt())
        drawable.draw(canvas)
    }

    protected fun font(size: Float, face: Typeface, color: Int) = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        typeface = face
        textSize = size
        textAlign = Paint.Align.CENTER
        this.color = color
    }

    /** Capitals have their middle at [y]. Too wide: smaller. */
    protected fun line(text: String, y: Float, size: Float, face: Typeface, color: Int, x: Float = ShareCard.WIDTH / 2f, room: Float = ROOM) {
        val font = font(size, face, color)
        font.textSize = size * min(1f, room / font.measureText(text))
        canvas.drawText(text, x, y + capital(font) / 2, font)
    }

    protected fun capital(font: Paint) = Rect().also { font.getTextBounds("H", 0, 1, it) }.height()

    /** Like [RaisedTitle]. Too wide: smaller. */
    protected fun raised(text: String, y: Float, size: Float, tint: TitleTint, room: Float = ShareCard.WIDTH - 80f) {
        val words = text.uppercase()
        val font = font(size, display, WHITE).apply { letterSpacing = 0.02f }
        font.textSize = size * min(1f, room / font.measureText(words))
        val high = capital(font)
        val base = y + high / 2f
        val rim = Paint(font).apply {
            style = Paint.Style.FILL_AND_STROKE
            strokeWidth = size * 0.115f
            strokeJoin = Paint.Join.ROUND
        }
        rim.color = tint.edge.toArgb()
        for (down in (size * 0.11f).toInt() downTo 1) canvas.drawText(words, ShareCard.WIDTH / 2f, base + down, rim)
        rim.color = WHITE
        canvas.drawText(words, ShareCard.WIDTH / 2f, base, rim)
        font.shader = LinearGradient(0f, base - high, 0f, base, tint.light.toArgb(), tint.main.toArgb(), Shader.TileMode.CLAMP)
        canvas.drawText(words, ShareCard.WIDTH / 2f, base, font)
    }

    protected fun stroked(width: Float, color: Int, draw: (Paint) -> Unit) = draw(
        Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = width
            this.color = color
        },
    )

    companion object {
        /** Inside the win card's white panel. */
        private const val ROOM = 740f
        const val WHITE = -1
        const val INK = 0xFF1B1440.toInt()
        private const val TILE = 0xFFE6F0FA.toInt()
    }
}
