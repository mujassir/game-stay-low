package com.mujassir.staylow.ui

import androidx.annotation.DrawableRes
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.R
import com.mujassir.staylow.engine.ArcadeRoom
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

class Decor(@param:DrawableRes val icon: Int, val color: Color)

/** A zone's scene: sky, ground and what lives there. [ribbon] is for ground too pale to carry white text. */
class ZoneLook(val top: Color, val bottom: Color, val ground: Color, val ribbon: Color = ground, vararg val decor: Decor)

private val cloud = Decor(R.drawable.ic_cloud, Color.White)

private val looks = listOf(
    ZoneLook(
        Color(.45f, .78f, 1f), Color(.68f, .90f, 1f), Color(.42f, .80f, .35f),
        decor = arrayOf(cloud, cloud, Decor(R.drawable.ic_sunny, Color(1f, .85f, .2f)), Decor(R.drawable.ic_raven, Color(.4f, .58f, .85f))),
    ),
    ZoneLook(
        Color(.55f, .62f, .86f), Color(.72f, .76f, .92f), Color(.42f, .45f, .62f),
        decor = arrayOf(Decor(R.drawable.ic_landscape, Color(.4f, .43f, .6f)), Decor(R.drawable.ic_flag, Color(1f, .4f, .35f)), cloud),
    ),
    ZoneLook(
        Color(.62f, .88f, 1f), Color(.86f, .96f, 1f), Color(.92f, .97f, 1f), ribbon = Color(.2f, .48f, .8f),
        decor = arrayOf(
            Decor(R.drawable.ic_ac_unit, Color(.3f, .62f, .9f)), Decor(R.drawable.ic_landscape, Color(.45f, .64f, .84f)),
            Decor(R.drawable.ic_ac_unit, Color(.2f, .5f, .85f)),
        ),
    ),
    ZoneLook(
        Color(1f, .72f, .86f), Color(.82f, .95f, .62f), Color(.45f, .78f, .3f),
        decor = arrayOf(
            Decor(R.drawable.ic_local_florist, Color(1f, .35f, .6f)), Decor(R.drawable.ic_eco, Color(.3f, .7f, .25f)),
            Decor(R.drawable.ic_local_florist, Color(1f, .8f, .2f)), Decor(R.drawable.ic_bug_report, Color(.9f, .2f, .2f)),
        ),
    ),
    ZoneLook(
        Color(1f, .8f, .5f), Color(1f, .9f, .68f), Color(.92f, .66f, .35f),
        decor = arrayOf(
            Decor(R.drawable.ic_air, Color.White), Decor(R.drawable.ic_sunny, Color(1f, .6f, .15f)), Decor(R.drawable.ic_tornado, Color(.85f, .6f, .35f)),
        ),
    ),
    ZoneLook(
        Color(.86f, .68f, .52f), Color(.94f, .82f, .68f), Color(.6f, .42f, .28f),
        decor = arrayOf(
            Decor(R.drawable.ic_account_balance, Color(.6f, .45f, .32f)), Decor(R.drawable.ic_landscape, Color(.66f, .48f, .34f)),
            Decor(R.drawable.ic_construction, Color(.5f, .36f, .26f)),
        ),
    ),
    ZoneLook(
        Color(.62f, .72f, .4f), Color(.76f, .82f, .52f), Color(.42f, .36f, .2f),
        decor = arrayOf(
            Decor(R.drawable.ic_water_drop, Color(.45f, .38f, .22f)), Decor(R.drawable.ic_park, Color(.3f, .48f, .2f)),
            Decor(R.drawable.ic_bubble_chart, Color(.85f, .9f, .6f)),
        ),
    ),
    ZoneLook(
        Color(.28f, .2f, .52f), Color(.48f, .34f, .72f), Color(.2f, .14f, .38f),
        decor = arrayOf(
            Decor(R.drawable.ic_star, Color(1f, .95f, .6f)), Decor(R.drawable.ic_bedtime, Color(1f, .9f, .5f)), Decor(R.drawable.ic_bolt, Color(.75f, .6f, 1f)),
        ),
    ),
    ZoneLook(
        Color(.18f, .62f, .72f), Color(.10f, .42f, .58f), Color(.05f, .3f, .45f),
        decor = arrayOf(
            Decor(R.drawable.ic_set_meal, Color(1f, .65f, .3f)), Decor(R.drawable.ic_waves, Color(.6f, .9f, 1f)),
            Decor(R.drawable.ic_bubble_chart, Color(.75f, .95f, 1f)), Decor(R.drawable.ic_set_meal, Color(1f, .9f, .4f)),
        ),
    ),
    ZoneLook(
        Color(.32f, .08f, .12f), Color(.6f, .16f, .14f), Color(.2f, .05f, .08f), ribbon = Color(.5f, .1f, .12f),
        decor = arrayOf(
            Decor(R.drawable.ic_crown, Color(1f, .82f, .2f)), Decor(R.drawable.ic_local_fire_department, Color(1f, .5f, .15f)),
            Decor(R.drawable.ic_bolt, Color(1f, .9f, .4f)), Decor(R.drawable.ic_local_fire_department, Color(1f, .35f, .2f)),
        ),
    ),
)

fun zoneLook(zone: Int): ZoneLook = looks[zone.coerceIn(1, looks.size) - 1]

/** Rolling hills, [height] tall, standing on the bottom of a [size] area. */
fun hills(size: Size, height: Float, bumps: Int, phase: Double) = Path().apply {
    val top = size.height - height
    moveTo(0f, size.height)
    for (i in 0..48) {
        val t = i / 48.0
        val wave = (sin(t * PI * bumps + phase) + 1) / 2
        lineTo((size.width * t).toFloat(), (top + height * (0.15 + 0.85 * (1 - wave) * 0.7)).toFloat())
    }
    lineTo(size.width, size.height)
    close()
}

fun DrawScope.icon(painter: Painter, x: Float, y: Float, side: Float, filter: ColorFilter, alpha: Float = 1f) =
    translate(x - side / 2, y - side / 2) { with(painter) { draw(Size(side, side), alpha, filter) } }

/** Pictures down both edges, away from the middle. */
class Scenery(zone: Int, private val painters: List<Painter>) {
    private val number = zone
    private val filters = zoneLook(zone).decor.map { ColorFilter.tint(it.color) }

    /** Spread over [top] to [bottom]; [edge] and [spread] are shares of the width, [size] and [vary] are in px. */
    fun draw(scope: DrawScope, count: Int, top: Float, bottom: Float, edge: Float, right: Float, spread: Float, size: Float, vary: Float, alpha: Float) {
        for (i in 0 until count) {
            val seed = i * 97.0 + number * 31
            val jitter = ((sin(seed) + 1) / 2).toFloat()
            val x = scope.size.width * ((if (i % 2 == 0) edge else right) + spread * jitter)
            val y = top + (bottom - top) * (i + 0.5f) / count
            val which = (i + number) % painters.size
            scope.icon(painters[which], x, y, size + vary * ((cos(seed * 1.7) + 1) / 2).toFloat(), filters[which], alpha)
        }
    }
}

@Composable
fun rememberScenery(zone: Int): Scenery {
    val painters = zoneLook(zone).decor.map { painterResource(it.icon) }
    return remember(zone, painters) { Scenery(zone, painters) }
}

/** The zone's scene behind a map level, faint enough for the bars to stand out. */
@Composable
fun ZoneBackdrop(zone: Int) {
    val scenery = rememberScenery(zone)
    val shown = remember(zone) { Animatable(0f) }
    LaunchedEffect(zone) { shown.animateTo(1f, tween(350)) }
    Box(
        Modifier.fillMaxSize().graphicsLayer { alpha = shown.value }.drawWithCache {
            val look = zoneLook(zone)
            val sky = Brush.verticalGradient(listOf(look.top, look.bottom))
            val back = hills(size, 90.dp.toPx(), 3, zone.toDouble())
            val front = hills(size, 62.dp.toPx(), 2, zone * 2.1)
            onDrawBehind {
                drawRect(sky, Offset.Zero, alpha = 0.5f)
                scenery.draw(this, 8, size.height * 0.16f, size.height * 0.82f, 0.05f, 0.89f, 0.06f, 26.dp.toPx(), 16.dp.toPx(), 0.3f)
                drawPath(back, look.ground.copy(alpha = 0.28f))
                drawPath(front, look.ground.copy(alpha = 0.4f))
            }
        },
    )
}

/** The steel room behind Arcade, Practice and matches (#99). [wide]: the drawing for tablets. */
@Composable
fun RoomBackdrop(room: ArcadeRoom, wide: Boolean) {
    val shown = remember(room) { Animatable(0f) }
    LaunchedEffect(room) { shown.animateTo(1f, tween(350)) }
    Image(
        painterResource(roomDrawing(room, wide)),
        contentDescription = null,
        Modifier.fillMaxSize().graphicsLayer { alpha = shown.value },
        contentScale = ContentScale.Crop,
    )
}

/** Made by Docs/Art/arcade_backgrounds.py. */
@DrawableRes
private fun roomDrawing(room: ArcadeRoom, wide: Boolean): Int = when (room) {
    ArcadeRoom.STEEL_PANELS -> if (wide) R.drawable.arcade_steel_panels_tablet else R.drawable.arcade_steel_panels
    ArcadeRoom.FACTORY_HALL -> if (wide) R.drawable.arcade_factory_hall_tablet else R.drawable.arcade_factory_hall
    ArcadeRoom.PIPE_ROOM -> if (wide) R.drawable.arcade_pipe_room_tablet else R.drawable.arcade_pipe_room
    ArcadeRoom.GEAR_WORKS -> if (wide) R.drawable.arcade_gear_works_tablet else R.drawable.arcade_gear_works
    ArcadeRoom.VAULT -> if (wide) R.drawable.arcade_vault_tablet else R.drawable.arcade_vault
}
