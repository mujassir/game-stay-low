package com.mujassir.staylow.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.R
import com.mujassir.staylow.engine.HapticCue
import com.mujassir.staylow.game.SpriteBrush
import com.mujassir.staylow.game.Sprites
import com.mujassir.staylow.progression.Economy
import kotlin.math.max
import kotlin.math.min
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** Rings fly in, the fire flares, gems shoot out, then the total pops up. */
private enum class ForgePhase { IDLE, DROPPING, GLOWING, EJECTING, DONE }

private const val RINGS_IN = 10
private const val GEMS_OUT = 8

/** The bank pills, from the middle of the furnace. */
private val ringPill = Offset(-44f, -178f)
private val gemPill = Offset(48f, -178f)

@Composable
fun ForgePage(safe: SafeArea) {
    val game = LocalGame.current
    val progress = game.progress
    var batch by remember { mutableIntStateOf(0) }
    var phase by remember { mutableStateOf(ForgePhase.IDLE) }
    var earned by remember { mutableIntStateOf(0) }
    var forges by remember { mutableIntStateOf(0) }
    var clock by remember { mutableFloatStateOf(0f) }
    val busy = phase != ForgePhase.IDLE && phase != ForgePhase.DONE
    val times = when (batch) { 0 -> 1; 1 -> 5; else -> max(1, progress.rings / Economy.FORGE_RINGS) }
    val cost = times * Economy.FORGE_RINGS
    val hot = game.profile.forgeIsHot
    val gems = Economy.forgeGems(times, hot)
    val can = progress.rings >= cost

    LaunchedEffect(forges) {
        // The exchange is already made: this is only for show.
        if (forges == 0 || phase != ForgePhase.DROPPING) return@LaunchedEffect
        val time = launch {
            val start = withFrameNanos { it }
            while (true) withFrameNanos { clock = (it - start) / 1e9f }
        }
        delay(550)
        repeat(RINGS_IN) {
            game.haptics.play(HapticCue.RING)
            delay(80)
        }
        phase = ForgePhase.GLOWING
        delay(650)
        game.haptics.play(HapticCue.BURST)
        phase = ForgePhase.EJECTING
        delay(1_550)
        phase = ForgePhase.DONE
        time.cancel()
    }

    fun forge() {
        if (busy) {
            game.haptics.play(HapticCue.BURST)
            phase = ForgePhase.DONE
            forges++
            return
        }
        earned = game.profile.forge(times) ?: return
        clock = 0f
        phase = if (game.reduceMotion) ForgePhase.DONE else ForgePhase.DROPPING
        forges++
    }

    Page("Forge", safe, onBack = { game.open(game.forgeReturn) }) {
        BankPills(gems = progress.gems - if (busy) earned else 0)
        Furnace(phase, earned, can, hot) { clock }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            for ((i, name) in listOf("×1", "×5", "Max").withIndex()) {
                GameChip(name, i == batch, { batch = i }, Modifier.weight(1f), size = 15, enabled = !busy)
            }
        }
        Row(
            Modifier.clearAndSetSemantics { contentDescription = "${number(cost)} rings for ${number(gems)} gems" },
            horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically,
        ) {
            Picture(Token.RING, 20)
            Label(number(cost), Type.display(22))
            Glyph(R.drawable.ic_arrow_forward, 22, Ink.mutedText)
            Picture(Token.GEM, 22)
            Label(number(gems), Type.display(22))
        }
        Label(
            if (hot) "Hot: ${Economy.HOT_FORGE_GEMS} gems for today’s first forge" else "Hot again tomorrow", Type.label(13),
            color = if (hot) Ink.flame else Ink.mutedText,
        )
        if (!can && !busy) GameProgressBar(progress.rings / cost.toFloat(), Ink.ringGold, Modifier.fillMaxWidth())
        Note(forgeNote(progress.rings, cost, progress.resumesEver))
        MenuButton(if (busy) "Skip" else "Forge", ::forge, primary = true, enabled = busy || can)
    }
}

internal fun forgeNote(rings: Int, cost: Int, resumesEver: Int): String {
    if (rings < cost) return "${number(rings)} / ${number(cost)} rings"
    val left = rings - cost
    // Without ring resumes left to pay for, the rest is only for forging.
    if (resumesEver >= Economy.RING_RESUMES) return "Leaves ${number(left)} rings."
    return "Leaves ${number(left)} rings: enough for ${count(Economy.ringResumes(left, resumesEver), "resume")}."
}

private fun smooth(t: Float) = t.coerceIn(0f, 1f).let { it * it * (3 - 2 * it) }
private fun mix(a: Float, b: Float, t: Float) = a + (b - a) * t

@Composable
private fun Furnace(phase: ForgePhase, earned: Int, can: Boolean, hot: Boolean, clock: () -> Float) {
    val flaring = phase == ForgePhase.GLOWING || phase == ForgePhase.EJECTING
    val heat by animateFloatAsState(if (flaring) 1f else if (hot || phase != ForgePhase.IDLE) 0.75f else 0.35f, tween(350), label = "heat")
    val wide by animateFloatAsState(if (phase == ForgePhase.GLOWING) 1.07f else if (phase == ForgePhase.EJECTING) 0.97f else 1f, swing(0.3f, 0.5f), label = "wide")
    val tall by animateFloatAsState(if (phase == ForgePhase.GLOWING) 0.95f else if (phase == ForgePhase.EJECTING) 1.04f else 1f, swing(0.3f, 0.5f), label = "tall")
    val glow by animateFloatAsState(if (flaring) 1f else 0f, tween(350), label = "glow")
    val brush = remember { SpriteBrush() }
    Box(Modifier.fillMaxWidth().padding(top = 24.dp).height(216.dp), contentAlignment = Alignment.Center) {
        Box(
            Modifier.fillMaxWidth().height(216.dp).offset(y = 14.dp).drawBehind {
                val unit = 1.dp.toPx()
                withTransform({ translate(size.width / 2, size.height / 2); scale(unit, unit, Offset.Zero) }) {
                    fun sprite(bitmap: android.graphics.Bitmap, x: Float, y: Float, side: Float, spin: Float, alpha: Float) =
                        drawIntoCanvas { brush.draw(it.nativeCanvas, bitmap, x, y, side, spin, alpha) }
                    if (phase == ForgePhase.IDLE) {
                        for (i in 0..2) sprite(Sprites.ring, (i - 1) * 18f, -104f - i % 2 * 8, 18f, 0f, if (can) 1f else 0.25f)
                    }
                    if (phase == ForgePhase.DROPPING) {
                        for (i in 0 until RINGS_IN) {
                            val t = clock() - 0.01f - i * 0.08f
                            if (t < 0 || t > 0.56f) continue
                            val side = (i % 3 - 1) * 12f
                            val up = smooth(t / 0.36f)
                            val down = smooth((t - 0.36f) / 0.2f)
                            sprite(
                                Sprites.ring, mix(ringPill.x, side, up), mix(mix(ringPill.y, -128f, up), -58f, down), 20 * mix(mix(0.6f, 1f, up), 0.85f, down),
                                300 * t / 0.56f, min(1f, t / 0.06f),
                            )
                        }
                    }
                    withTransform({ scale(wide, tall, Offset(0f, 75f)) }) { furnaceBody(heat, glow) }
                    if (phase == ForgePhase.EJECTING) {
                        val count = earned.coerceIn(1, GEMS_OUT)
                        for (i in 0 until count) {
                            val t = clock() - 2f - 0.01f - i * 0.05f
                            if (t < 0 || t > 1.08f) continue
                            val spread = if (count == 1) 0f else (i / (count - 1f) - 0.5f) * 230
                            val home = smooth((t - 0.64f) / 0.42f)
                            val rise = smooth(t / 0.2f)
                            val peak = -16f - i % 2 * 22
                            val y = mix(mix(mix(38f, peak, rise), 66f, smooth((t - 0.2f) / 0.24f)), gemPill.y, home)
                            sprite(
                                Sprites.gem, mix(spread * min(1f, t / 0.44f), gemPill.x, home), y, 28 * mix(mix(0.2f, 1f, rise), 0.6f, home),
                                spread * 0.12f * (1 - home), min(1f, t / 0.05f),
                            )
                        }
                    }
                }
            },
        )
        if (phase == ForgePhase.DONE) {
            val pop = remember { Animatable(0.2f) }
            LaunchedEffect(Unit) { pop.animateTo(1f, swing(0.35f, 0.55f)) }
            Row(
                Modifier
                    .offset(y = (-94).dp)
                    .graphicsLayer { scaleX = pop.value; scaleY = pop.value }
                    .clearAndSetSemantics { contentDescription = "Forged ${count(earned, "gem")}"; liveRegion = LiveRegionMode.Polite },
                horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically,
            ) {
                Picture(Token.GEM, 34)
                Label("+$earned", Type.display(24))
            }
        }
    }
}

/** Bricks and fire, around the middle of the furnace. */
private fun DrawScope.furnaceBody(heat: Float, glow: Float) {
    val brick = Color(.36f, .27f, .25f)
    val dark = Color(.24f, .18f, .17f)
    if (glow > 0) {
        val center = Offset(0f, 8f)
        drawCircle(Brush.radialGradient(listOf(Color(1f, .45f, .08f, .6f * glow), Color(1f, .45f, .08f, 0f)), center, 130f), 130f, center)
    }
    fun block(color: Color, width: Float, height: Float, y: Float, radius: Float) =
        drawRoundRect(color, Offset(-width / 2, y - height / 2), Size(width, height), CornerRadius(radius))
    block(dark, 62f, 34f, -62f, 4f)
    block(brick, 80f, 12f, -82f, 5f)
    block(brick, 148f, 112f, 8f, 18f)
    block(dark, 168f, 14f, 68f, 4f)
    fun mouth(width: Float, height: Float, y: Float, radius: Float) = Path().apply {
        val round = CornerRadius(radius)
        addRoundRect(RoundRect(Rect(-width / 2, y - height / 2, width / 2, y + height / 2), round, round, CornerRadius.Zero, CornerRadius.Zero))
    }
    drawPath(mouth(88f, 74f, 24f, 38f), Color(.09f, .05f, .05f))
    drawPath(
        mouth(78f, 66f, 28f, 34f),
        Brush.radialGradient(listOf(Color(1f, .90f, .40f), Color(1f, .45f, .08f), Color(.55f, .10f, .04f)), Offset(0f, 61f), 72f + 38f * glow),
        alpha = heat,
    )
}
