package com.mujassir.staylow.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.game.barColors
import com.mujassir.staylow.game.burstPalette
import com.mujassir.staylow.progression.Look
import com.mujassir.staylow.progression.LookKind
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

/** A small taste of a look, in the colours it has in a run. */
@Composable
fun LookPicture(look: Look) = Box(
    Modifier.size(56.dp, 48.dp).clip(RoundedCornerShape(12.dp)).background(Ink.field).drawBehind {
        val middle = Offset(size.width / 2, size.height / 2)
        when (look.kind) {
            LookKind.BURST -> {
                val palette = burstPalette(look)
                drawCircle(Color(palette.firstWave), 9.dp.toPx(), middle, style = Stroke(3.dp.toPx()))
                for (i in 0 until 12) {
                    val angle = i / 12.0 * 2 * PI
                    val way = Offset(cos(angle).toFloat(), sin(angle).toFloat())
                    drawLine(Color(palette.rays[i % palette.rays.size]), middle + way * 14.dp.toPx(), middle + way * 20.dp.toPx(), 3.dp.toPx())
                }
            }
            LookKind.LANDING -> {
                val y = size.height * 0.68f
                drawRoundRect(Color(0xFF1A1A1C), Offset(8.dp.toPx(), y), Size(size.width - 16.dp.toPx(), 7.dp.toPx()), CornerRadius(4.dp.toPx()))
                when (look) {
                    Look.DUST -> for (side in listOf(-1, 1)) for (i in 0..2) {
                        drawCircle(
                            Color(.55f, .52f, .48f, .75f - i * 0.2f), (5 - i).dp.toPx(), Offset(middle.x + side * (9 + i * 6).dp.toPx(), y - (3 + i * 3).dp.toPx()),
                        )
                    }
                    Look.RIPPLE -> for (i in 1..2) {
                        val wide = Size((i * 22).dp.toPx(), (i * 8).dp.toPx())
                        drawOval(Color(.2f, .55f, .9f, 1f / i), Offset(middle.x - wide.width / 2, y - wide.height / 2), wide, style = Stroke(2.dp.toPx()))
                    }
                    else -> for (i in 0..4) {
                        val angle = PI * (i + 0.5) / 5
                        drawCircle(Ink.ringGold, 3.dp.toPx(), Offset(middle.x + cos(angle).toFloat() * 17.dp.toPx(), y - 3.dp.toPx() - sin(angle).toFloat() * 17.dp.toPx()))
                    }
                }
            }
            LookKind.BAR -> {
                val colors = barColors(look, onMap = false)
                val box = Size(size.width - 14.dp.toPx(), 13.dp.toPx())
                val at = Offset(7.dp.toPx(), middle.y - box.height / 2)
                val corner = CornerRadius(box.height / 2)
                drawRoundRect(Color(colors.shadow), at + Offset(0f, 3.dp.toPx()), box, corner)
                drawRoundRect(Color(colors.fill), at, box, corner)
                if (colors.edgeWidth > 0) drawRoundRect(Color(colors.edge), at, box, corner, style = Stroke(colors.edgeWidth.dp.toPx()))
            }
        }
    },
)
