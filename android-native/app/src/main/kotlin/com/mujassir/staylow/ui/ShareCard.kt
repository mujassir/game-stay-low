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
import androidx.core.content.ContextCompat
import androidx.core.graphics.createBitmap
import com.mujassir.staylow.R
import com.mujassir.staylow.engine.MatchMode
import com.mujassir.staylow.net.PlayerName
import com.mujassir.staylow.progression.SeasonRank
import java.io.OutputStream

/**
 * What goes with a shared score or win: the player, the result, staylow.io and the stores. A score is a
 * moving picture ([ScoreCard]), a win a still one. iPhone: UI/ShareCard.swift, the same places. Never another player.
 */
internal class ShareCard(val name: String?, val avatar: String?, val result: Result) {
    sealed interface Result

    /** [bars] were cleared in this run. [rank] is the season's, now. */
    class Score(val score: Int, val bars: Int, val rank: SeasonRank, val newBest: Boolean) : Result
    class Win(val mode: MatchMode) : Result

    val text: String
        get() = when (result) {
            is Score -> ShareText.score(result.score, result.bars, result.newBest)
            is Win -> ShareText.win(result.mode)
        }

    val type: String get() = if (result is Score) "image/gif" else "image/png"

    /** Takes a moment: not for the main thread. */
    fun write(context: Context, out: OutputStream) = when (result) {
        is Score -> ScoreCard(context, name, avatar, result).write(out)
        is Win -> {
            val picture = createBitmap(WIDTH, HEIGHT)
            WinBrush(context, Canvas(picture), result.mode).card()
            check(picture.compress(Bitmap.CompressFormat.PNG, 100, out))
            picture.recycle()
        }
    }

    private inner class WinBrush(context: Context, canvas: Canvas, private val mode: MatchMode) : CardBrush(context, canvas) {
        fun card() {
            scene()
            raised("Stay Low", 92f, 74f, TitleTint.BLUE)
            box(PANEL.left, PANEL.top + 12, PANEL.right, PANEL.bottom + 12, 60f, 0xFFCFE0EE.toInt())
            box(PANEL.left, PANEL.top, PANEL.right, PANEL.bottom, 60f, WHITE)
            if (name != null) face(name, avatar, WIDTH / 2f, 254f, 80f)
            result()
            line("Play me!", 974f, 40f, heavy, GREEN)
            line("staylow.io", 1_124f, 56f, display, INK)
            stores(1_212f)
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

        /** The name, then the result, in the middle of the room there is. */
        private fun result() {
            val top = if (name == null) 280f else 352f
            val tall = (if (name == null) 0f else 74f) + 423f
            var y = top + (940f - top - tall) / 2
            if (name != null) {
                line(name, y + 30, 46f, heavy, INK)
                y += 74
            }
            raised(if (mode.isTeam) "We Won!" else "I Won!", y + 61, 96f, TitleTint.GOLD)
            trophy(y + 245)
            line("${mode.option} match", y + 395, 42f, heavy, MUTED)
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
    }

    companion object {
        const val WIDTH = 1_080
        const val HEIGHT = 1_350
        private val PANEL = RectF(120f, 250f, 960f, 1_040f)
        private const val MUTED = 0xFF5A5578.toInt()
        private const val GREEN = 0xFF23853A.toInt()
        private const val BAR = 0xFF31404A.toInt()

        /** Nobody yet: "Player" and a number is only a stand-in. */
        fun of(name: String, avatar: String?, result: Result): ShareCard {
            return ShareCard(name.takeUnless { it.isBlank() || (avatar == null && PlayerName.isStandIn(it)) }, avatar, result)
        }
    }
}
