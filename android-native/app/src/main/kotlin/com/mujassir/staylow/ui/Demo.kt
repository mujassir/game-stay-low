package com.mujassir.staylow.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.ClipOp
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.R
import com.mujassir.staylow.engine.FieldSize
import com.mujassir.staylow.engine.PickupKind
import com.mujassir.staylow.game.Effects
import com.mujassir.staylow.game.Sprites
import com.mujassir.staylow.progression.LookKind
import kotlin.math.PI
import kotlin.math.min
import kotlin.math.sin

private val burstButton = Offset(46f, DemoWorld.HEIGHT - 120)
private val doubleButton = Offset(46f, DemoWorld.HEIGHT - 54)

/** A power-up explained by a playfield that plays itself. Nothing here touches the real run. */
@Composable
fun PowerUpDemo(power: PowerUp, safe: SafeArea, onClose: () -> Unit) {
    val game = LocalGame.current
    var run by remember { mutableIntStateOf(0) }
    val effects = remember {
        Effects(game.fieldText).apply {
            field = FieldSize(DemoWorld.WIDTH.toDouble(), DemoWorld.HEIGHT.toDouble())
            reduceMotion = game.reduceMotion
            looks = LookKind.entries.associateWith { game.progress.shop.worn(it, game.profile.nowMs) }
        }
    }
    val player = remember(run) { effects.clear(); DemoPlayer(power.script, effects::play) }
    var world by remember(run) { mutableStateOf(player.world) }
    var caption by remember(run) { mutableStateOf(player.caption) }
    var finished by remember(run) { mutableStateOf(false) }
    var seconds by remember(run) { mutableStateOf(0.0) }
    LaunchedEffect(run) {
        var last = 0L
        while (!player.finished || effects.isActive) withFrameNanos {
            val dt = if (last == 0L) 0.0 else ((it - last) / 1e9).coerceAtMost(0.1)
            last = it
            player.advance(dt.toFloat())
            world = player.world
            effects.update(dt, world.ballX.toDouble(), world.ballTop.toDouble())
            caption = player.caption
            finished = player.finished
            seconds += dt
        }
    }
    BackHandler(onBack = onClose)
    Column(
        Modifier.fillMaxSize().backdrop().padding(top = (safe.top + 8).dp, bottom = (safe.bottom + 16).dp),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Box(Modifier.fillMaxWidth().padding(horizontal = 20.dp), contentAlignment = Alignment.Center) {
            GameTitle(power.title, Modifier.padding(horizontal = 60.dp), size = 24)
            IconKey(R.drawable.ic_chevron_left, "Close demo", onClose, Modifier.align(Alignment.CenterStart))
            Label("Demo", Type.display(13), Modifier.align(Alignment.CenterEnd), ink.softText, caps = true)
        }
        BoxWithConstraints(Modifier.weight(1f).fillMaxWidth().padding(horizontal = 16.dp).clearAndSetSemantics {}, contentAlignment = Alignment.Center) {
            val scale = min(maxWidth.value / DemoWorld.WIDTH, (maxHeight.value - 6) / DemoWorld.HEIGHT)
            CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density * scale, 1f)) {
                DemoField(world, player.spot, effects) { seconds }
            }
        }
        Box(
            Modifier
                .padding(horizontal = 20.dp)
                .widthIn(max = 460.dp)
                .fillMaxWidth()
                .background(ink.key, RoundedCornerShape(18.dp))
                .heightIn(min = 84.dp)
                .padding(horizontal = 18.dp, vertical = 10.dp)
                .semantics { liveRegion = LiveRegionMode.Polite },
            contentAlignment = Alignment.Center,
        ) { Crossfade(caption, animationSpec = tween(250), label = "caption") { Box(Modifier.fillMaxWidth(), Alignment.Center) { Label(it, Type.text(17, FontWeight.SemiBold), lines = 3) } } }
        // Keeps its place while the demo plays, so nothing moves when it ends.
        Box(Modifier.padding(horizontal = 24.dp).widthIn(max = 460.dp).heightIn(min = 64.dp)) {
            if (finished) MenuButton("Replay", { run++ }, primary = true)
        }
    }
}

@Composable
private fun DemoField(world: DemoWorld, spot: Spot?, effects: Effects, seconds: () -> Double) {
    val game = LocalGame.current
    val still = game.reduceMotion
    val shape = RoundedCornerShape(24.dp)
    Box(Modifier.requiredSize(DemoWorld.WIDTH.dp, DemoWorld.HEIGHT.dp)) {
        Box(Modifier.fillMaxSize().offset(y = 6.dp).background(ink.keyEdge, shape))
        Box(Modifier.fillMaxSize().clip(shape).background(ink.field)) {
            Box(Modifier.fillMaxSize().drawBehind { game.artist.canvas(this, DemoWorld.WIDTH) { field(game.artist, world, effects, seconds(), still) } })
            if (world.slowLeft != null) {
                Label(
                    "${world.slowLeft} s", Type.label(13),
                    Modifier.offset(14.dp, 19.dp).background(Color(.55f, .90f, .95f), CircleShape).padding(horizontal = 8.dp, vertical = 3.dp), Color(.02f, .30f, .36f),
                )
            }
            Row(
                Modifier.align(Alignment.TopEnd).padding(top = 17.dp, end = 14.dp), horizontalArrangement = Arrangement.spacedBy(6.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                if (world.doubles) Label("×2", Type.label(13), Modifier.background(ink.accent, CircleShape).padding(horizontal = 6.dp, vertical = 2.dp), ink.onAccent)
                Label(number(world.score), Type.display(22))
            }
            // The game's own buttons.
            Box(Modifier.offset((burstButton.x - 26).dp, (burstButton.y - 28).dp)) { BurstButton(world.charge, DemoWorld.CAPACITY) {} }
            Box(Modifier.offset((doubleButton.x - 26).dp, (doubleButton.y - 28).dp)) { DoubleSpeedButton(world.doubleSpeed, {}, {}) }
            if (spot != null) Box(Modifier.fillMaxSize().drawBehind { game.artist.canvas(this, DemoWorld.WIDTH) { spotlight(spot, world, seconds(), still) } })
            world.tapOn?.let {
                val at = if (it == Spot.BURST_BUTTON) burstButton else doubleButton
                TapFinger(world.taps, Modifier.offset((at.x - 4).dp, (at.y - 2).dp))
            }
            // Keeps taps away from the buttons.
            Box(Modifier.fillMaxSize().blockTouches())
            Box(Modifier.fillMaxSize().border(5.dp, Ink.key, shape))
        }
    }
}

private fun DrawScope.field(art: Artist, world: DemoWorld, effects: Effects, seconds: Double, still: Boolean) {
    val area = Size(DemoWorld.WIDTH, DemoWorld.HEIGHT)
    if (world.showsZone) {
        drawRect(Ink.accent.copy(alpha = if (world.doubles) 0.22f else 0.10f), Offset(0f, DemoWorld.ZONE_TOP), Size(area.width, area.height - DemoWorld.ZONE_TOP))
        drawRect(Ink.accentInk.copy(alpha = 0.6f), Offset(0f, DemoWorld.ZONE_TOP), Size(area.width, 2f))
    }
    if (world.slowLeft != null) drawRect(Color(.30f, .80f, .90f, .14f), size = area)
    drawRect(Brush.verticalGradient(listOf(FieldDanger.copy(alpha = 0.22f), Color.Transparent), 0f, 50f), size = Size(area.width, 50f))
    for (bar in world.bars) art.bar(this, bar.x, bar.y - world.rise, bar.width)
    for (ring in world.rings) if (ring.taken < 1) art.sprite(this, Sprites.ring, ring.x, ring.y - world.rise, 18 * (1 - 0.6f * ring.taken), alpha = 1 - ring.taken)
    if (world.pickup != null && world.pickupShown > 0) {
        val magnet = world.pickup == PickupKind.MAGNET
        art.sprite(
            this, if (magnet) Sprites.magnet else Sprites.slowdown, world.pickupX, world.pickupY - world.rise,
            (if (magnet) 30 else 38) * (0.3f + 0.7f * world.pickupShown), alpha = world.pickupShown,
        )
    }
    val canvas = drawContext.canvas.nativeCanvas
    effects.draw(canvas, 0..9)
    art.sprite(this, if (world.magnetOn) Sprites.magnetBall else Sprites.ball, world.ballX, world.ballTop, 24f)
    drawRect(FieldDanger, size = Size(area.width, 10f))
    art.saw(this, area.width, area.height, seconds, !still)
    effects.draw(canvas, 10..100)
    if (effects.flash > 0) drawRect(Color(effects.flashColor).copy(alpha = effects.flash * 0.3f), size = area)
}

/** Dims all but the thing explained, with a gold ring around it. */
private fun DrawScope.spotlight(spot: Spot, world: DemoWorld, seconds: Double, still: Boolean) {
    val center = when (spot) {
        Spot.BURST_BUTTON -> burstButton
        Spot.DOUBLE_BUTTON -> doubleButton
        else -> Offset(world.pickupX, world.pickupY - world.rise)
    }
    val radius = if (spot == Spot.PICKUP) 28f else 38f
    val hole = Path().apply {
        if (spot == Spot.ZONE) addRect(Rect(0f, DemoWorld.ZONE_TOP, DemoWorld.WIDTH, DemoWorld.HEIGHT)) else addOval(Rect(center, radius))
    }
    clipPath(hole, ClipOp.Difference) { drawRect(Color.Black.copy(alpha = 0.3f), size = Size(DemoWorld.WIDTH, DemoWorld.HEIGHT)) }
    if (spot == Spot.ZONE) return
    val grown = if (still) 0.25f else ((1 - kotlin.math.cos(seconds * PI / 0.6)) / 2).toFloat()
    drawCircle(Ink.ringGold.copy(alpha = 1 - 0.3f * grown), radius * (0.96f + 0.16f * grown) - 1.5f, center, style = Stroke(3f))
}

@Composable
private fun TapFinger(taps: Int, modifier: Modifier) {
    val still = LocalGame.current.reduceMotion
    var time by remember(taps) { mutableStateOf(0f) }
    LaunchedEffect(taps) {
        val start = withFrameNanos { it }
        while (time < taps * 0.28f) withFrameNanos { time = (it - start) / 1e9f }
    }
    Box(
        modifier.size(40.dp).graphicsLayer {
            val press = if (still || time >= taps * 0.28f) 0f else sin((time / 0.28f % 1) * PI).toFloat()
            scaleX = 1 - 0.18f * press
            scaleY = scaleX
        },
    ) {
        Glyph(R.drawable.ic_pan_tool_alt, 42, Color.White, Modifier.align(Alignment.Center))
        Glyph(R.drawable.ic_pan_tool_alt, 36, Color(.12f, .10f, .24f), Modifier.align(Alignment.Center))
    }
}
