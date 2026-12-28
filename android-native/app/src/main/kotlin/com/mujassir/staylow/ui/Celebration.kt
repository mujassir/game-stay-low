package com.mujassir.staylow.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.R
import com.mujassir.staylow.engine.HapticCue
import com.mujassir.staylow.engine.MapZone
import com.mujassir.staylow.engine.SoundCue
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.sin
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

// Short bursts of light for good moments: a star landing, a boss beaten, a new zone. Each ends by
// itself, takes no touches, and is left out with animations off by whoever shows it.

private val BurstOut = CubicBezierEasing(0.1f, 0.7f, 0.3f, 1f)
internal val SparkGold = listOf(Color(0xFFFFD21F), Color.White, Color(0xFFFFA800))

/** Dots thrown out of the middle, once. */
@Composable
fun SparkBurst(count: Int, reach: Int, modifier: Modifier = Modifier, colors: List<Color> = SparkGold) {
    val progress = remember { Animatable(0f) }
    LaunchedEffect(Unit) { progress.animateTo(1f, tween(650, easing = BurstOut)) }
    Spacer(
        modifier.size(1.dp).drawBehind {
            val p = progress.value
            if (p <= 0f || p >= 1f) return@drawBehind
            for (i in 0 until count) {
                val angle = i * 2 * PI / count
                // Uneven, but the same each time.
                val far = reach.dp.toPx() * (0.65 + 0.35 * abs(sin(i * 2.4))).toFloat() * p
                drawCircle(colors[i % colors.size], (5 + 1.5f * (i % 3)).dp.toPx() * (1 - p), center + Offset(cos(angle).toFloat(), sin(angle).toFloat()) * far)
            }
        },
    )
}

/** Beams of light that open behind something and stay. Takes no room. */
@Composable
fun LightRays(color: Color, size: Int, modifier: Modifier = Modifier) {
    val open = remember { Animatable(0f) }
    LaunchedEffect(Unit) { open.animateTo(1f, tween(1_100, easing = EaseOut)) }
    Spacer(
        modifier.size(1.dp).drawBehind {
            val p = open.value
            val radius = size.dp.toPx() / 2
            val light = Brush.radialGradient(listOf(color.copy(alpha = 0.55f * p), color.copy(alpha = 0f)), center, radius)
            val corner = center - Offset(radius, radius)
            scale(0.3f + 0.7f * p, center) {
                rotate(-20 + 44 * p, center) { for (i in 0 until 14) drawArc(light, i * 360f / 14, 11f, true, corner, Size(2 * radius, 2 * radius)) }
            }
        },
    )
}

/** Shakes from side to side as [shake] goes from 0 to 1. */
fun Modifier.rattle(shake: () -> Float) = graphicsLayer { translationX = 8.dp.toPx() * sin(shake() * PI * 6).toFloat() }

/** A new zone: its lock breaks open over the zone's own sky. A tap ends it early. */
@Composable
internal fun ZoneUnlockMoment(zone: MapZone, onSkip: () -> Unit) {
    val game = LocalGame.current
    val look = zoneLook(zone.number)
    val wash = remember { Animatable(0f) }
    val shake = remember { Animatable(0f) }
    val title = remember { Animatable(0f) }
    var opened by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        launch { wash.animateTo(1f, tween(450, easing = EaseOut)) }
        delay(250)
        game.haptics.play(HapticCue.LAND)
        shake.animateTo(1f, tween(350, easing = LinearEasing))
        delay(50)
        opened = true
        game.haptics.play(HapticCue.CELEBRATE)
        game.sounds?.play(SoundCue.WIN)
        title.animateTo(1f, swing(0.4f, 0.55f))
    }
    BackHandler(onBack = onSkip)
    Box(
        Modifier
            .fillMaxSize()
            .pointerInput(Unit) { detectTapGestures { onSkip() } }
            .clearAndSetSemantics {
                contentDescription = "Zone ${zone.number} unlocked: ${zone.name}"
                onClick("Continue") { onSkip(); true }
            }
            .drawBehind {
                val circle = Path().apply {
                    addOval(Rect(center, hypot(size.width, size.height) / 2 * wash.value))
                }
                clipPath(circle) { drawRect(Brush.verticalGradient(listOf(look.top, look.bottom))) }
            },
        contentAlignment = Alignment.Center,
    ) {
        if (opened) LightRays(Color.White, 520)
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(18.dp)) {
            Box(Modifier.height(140.dp), contentAlignment = Alignment.Center) {
                if (opened) {
                    SparkBurst(24, 170, colors = listOf(Color.White, Color(0xFFFFD21F), look.ground))
                    MenuIcon(R.drawable.ic_home_map, 130, Modifier.graphicsLayer { scaleX = 0.2f + 0.8f * title.value; scaleY = scaleX })
                } else MenuIcon(R.drawable.ic_menu_lock, 110, Modifier.rattle(shake::value))
            }
            RaisedTitle(
                "Zone ${zone.number}: ${zone.name}", 32, TitleTint.GOLD,
                Modifier.padding(horizontal = 24.dp).graphicsLayer {
                    alpha = title.value.coerceIn(0f, 1f)
                    scaleX = 0.5f + 0.5f * title.value
                    scaleY = scaleX
                },
            )
        }
    }
}
