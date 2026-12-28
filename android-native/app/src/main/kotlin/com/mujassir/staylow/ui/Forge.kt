package com.mujassir.staylow.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.shape.RoundedCornerShape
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
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.zIndex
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

/** Where the bank pills are, from the middle of the furnace, in dp. Measured once they are drawn. */
private class ForgeRoute {
    var pills = Offset(80f, -220f) to Offset(150f, -220f)
    var rings = Offset.Zero
    var gems = Offset.Zero

    fun furnaceAt(center: Offset, density: Float) {
        if (rings != Offset.Zero && gems != Offset.Zero) pills = (rings - center) / density to (gems - center) / density
    }
}

@Composable
fun ForgePage(safe: SafeArea) {
    val game = LocalGame.current
    val progress = game.progress
    var count by remember { mutableIntStateOf(1) }
    val route = remember { ForgeRoute() }
    val density = LocalDensity.current.density
    var phase by remember { mutableStateOf(ForgePhase.IDLE) }
    var earned by remember { mutableIntStateOf(0) }
    var forges by remember { mutableIntStateOf(0) }
    var clock by remember { mutableFloatStateOf(0f) }
    val busy = phase != ForgePhase.IDLE && phase != ForgePhase.DONE
    val most = max(1, progress.rings / Economy.FORGE_RINGS)
    // While it runs, what went in stays on the card.
    val times = if (busy) count else count.coerceIn(1, most)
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
        count = times
        earned = game.profile.forge(times) ?: return
        clock = 0f
        phase = if (game.reduceMotion) ForgePhase.DONE else ForgePhase.DROPPING
        forges++
    }

    val works = busy || can
    Page(
        "Forge", safe, onBack = { game.open(game.forgeReturn) }, tint = TitleTint.FIRE,
        corner = {
            BankPills(
                gems = progress.gems - if (busy) earned else 0,
                ringsModifier = Modifier.onGloballyPositioned { route.rings = it.boundsInRoot().center },
                gemsModifier = Modifier.onGloballyPositioned { route.gems = it.boundsInRoot().center },
            )
        },
        footer = {
            RaisedKey(
                ::forge, Modifier.fillMaxWidth().heightIn(min = 68.dp), if (works) KeyColor.friends.first else ink.keyOff,
                if (works) KeyColor.friends.second else KeyColor.off.second, radius = 22, depth = 8, enabled = works, dimmed = 1f,
            ) { Label(if (busy) "Skip" else "Forge", Type.display(24), color = if (works) MenuText else Color(0xFF4F566B), caps = true) }
        },
        // Not in the part that scrolls, which would cut off what flies to and from the pills.
        pinned = {
            Furnace(phase, earned, can, hot, route, Modifier.onGloballyPositioned { route.furnaceAt(it.boundsInRoot().center, density) }) { clock }
        },
    ) {
        GameCard(padding = PaddingValues(horizontal = 14.dp, vertical = 10.dp), spacing = 9) {
            Row(
                Modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = "${number(cost)} rings for ${number(gems)} gems" },
                Arrangement.SpaceBetween, Alignment.CenterVertically,
            ) {
                Amount(R.drawable.ic_home_ring, cost, "rings in")
                Glyph(R.drawable.ic_arrow_forward, 30, KeyColor.friends.first)
                Amount(R.drawable.ic_home_gem, gems, if (gems == 1) "gem out" else "gems out")
            }
            if (!can && !busy) BallTrack(progress.rings / cost.toFloat(), Modifier.fillMaxWidth())
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                StepKey("−", "Fewer", times - 1, times, most, busy) { count = it }
                Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Label(count(times, "time"), Type.display(18))
                    Label(forgeNote(progress.rings, cost, progress.resumesEver), Type.text(13, FontWeight.SemiBold), color = ink.mutedText)
                }
                StepKey("+", "More", times + 1, times, most, busy) { count = it }
                StepKey("Max", "Most", most, times, most, busy) { count = it }
            }
        }
    }
}

@Composable
private fun Amount(icon: Int, amount: Int, name: String) = Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
    MenuIcon(icon, 32)
    Column {
        Label(number(amount), Type.display(22), lines = 1)
        Label(name, Type.text(13, FontWeight.SemiBold), color = ink.mutedText, lines = 1)
    }
}

/** − and + change how many times to forge; Max is as many as the rings allow. */
@Composable
private fun StepKey(text: String, name: String, to: Int, now: Int, most: Int, busy: Boolean, onStep: (Int) -> Unit) {
    val works = !busy && to in 1..most && to != now
    RaisedKey(
        { onStep(to) }, Modifier.size(48.dp, 49.dp), if (works) ink.key else ink.keyOff, if (works) ink.keyEdge else KeyColor.off.second,
        radius = 14, enabled = works, dimmed = 1f, label = name,
    ) { Label(text, if (text.length > 1) Type.label(14) else Type.display(22), color = if (works) MenuText else Color(0xFF6B7288), lines = 1) }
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
private fun Furnace(phase: ForgePhase, earned: Int, can: Boolean, hot: Boolean, route: ForgeRoute, modifier: Modifier, clock: () -> Float) {
    val flaring = phase == ForgePhase.GLOWING || phase == ForgePhase.EJECTING
    val heat by animateFloatAsState(if (flaring) 1f else if (hot || phase != ForgePhase.IDLE) 0.75f else 0.35f, tween(350), label = "heat")
    val wide by animateFloatAsState(if (phase == ForgePhase.GLOWING) 1.07f else if (phase == ForgePhase.EJECTING) 0.97f else 1f, swing(0.3f, 0.5f), label = "wide")
    val tall by animateFloatAsState(if (phase == ForgePhase.GLOWING) 0.95f else if (phase == ForgePhase.EJECTING) 1.04f else 1f, swing(0.3f, 0.5f), label = "tall")
    val glow by animateFloatAsState(if (flaring) 1f else 0f, tween(350), label = "glow")
    val small by animateFloatAsState(if (flaring) 56f else 42f, tween(350), label = "small")
    val big by animateFloatAsState(if (flaring) 86f else 64f, tween(350), label = "big")
    val brush = remember { SpriteBrush() }
    fun Modifier.sprites(draw: (sprite: (android.graphics.Bitmap, Float, Float, Float, Float, Float) -> Unit) -> Unit) = drawBehind {
        val unit = 1.dp.toPx()
        withTransform({ translate(size.width / 2, size.height / 2); scale(unit, unit, Offset.Zero) }) {
            draw { bitmap, x, y, side, spin, alpha -> drawIntoCanvas { brush.draw(it.nativeCanvas, bitmap, x, y, side, spin, alpha) } }
        }
    }
    Box(modifier.padding(top = 26.dp, bottom = 6.dp).fillMaxWidth().height(216.dp), contentAlignment = Alignment.Center) {
        // Behind the chimney, so rings sink out of sight into it.
        Spacer(
            Modifier.fillMaxSize().sprites { sprite ->
                if (phase == ForgePhase.IDLE) for (i in 0..2) sprite(Sprites.ring, (i - 1) * 18f, -112f - i % 2 * 7, 20f, 0f, if (can) 1f else 0.25f)
                if (phase == ForgePhase.DROPPING) for (i in 0 until RINGS_IN) {
                    val t = clock() - 0.01f - i * 0.08f
                    if (t < 0 || t > 0.56f) continue
                    val side = (i % 3 - 1) * 12f
                    val up = smooth(t / 0.36f)
                    val down = smooth((t - 0.36f) / 0.2f)
                    val from = route.pills.first
                    sprite(
                        Sprites.ring, mix(from.x, side, up), mix(mix(from.y, -136f, up), -64f, down), 20 * mix(mix(0.6f, 1f, up), 0.85f, down),
                        300 * t / 0.56f, min(1f, t / 0.06f),
                    )
                }
            },
        )
        Oven(heat, glow, small, big, Modifier.graphicsLayer { scaleX = wide; scaleY = tall; transformOrigin = TransformOrigin(0.5f, 1f) })
        HotNote(hot, Modifier.offset(y = 98.dp))
        if (phase == ForgePhase.EJECTING) Spacer(
            Modifier.fillMaxSize().sprites { sprite ->
                val count = earned.coerceIn(1, GEMS_OUT)
                val to = route.pills.second
                for (i in 0 until count) {
                    val t = clock() - 2f - 0.01f - i * 0.05f
                    if (t < 0 || t > 1.08f) continue
                    val spread = if (count == 1) 0f else (i / (count - 1f) - 0.5f) * 230
                    val home = smooth((t - 0.64f) / 0.42f)
                    val rise = smooth(t / 0.2f)
                    val peak = -16f - i % 2 * 22
                    val y = mix(mix(mix(38f, peak, rise), 66f, smooth((t - 0.2f) / 0.24f)), to.y, home)
                    sprite(
                        Sprites.gem, mix(spread * min(1f, t / 0.44f), to.x, home), y, 28 * mix(mix(0.2f, 1f, rise), 0.6f, home),
                        spread * 0.12f * (1 - home), min(1f, t / 0.05f),
                    )
                }
            },
        )
        if (phase == ForgePhase.DONE) {
            val pop = remember { Animatable(0.2f) }
            LaunchedEffect(Unit) { pop.animateTo(1f, swing(0.35f, 0.55f)) }
            Row(
                Modifier
                    .offset(y = (-112).dp)
                    .graphicsLayer { scaleX = pop.value; scaleY = pop.value }
                    .clearAndSetSemantics { contentDescription = "Forged ${count(earned, "gem")}"; liveRegion = LiveRegionMode.Polite },
                horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically,
            ) {
                MenuIcon(R.drawable.ic_home_gem, 34)
                Label("+$earned", Type.display(24))
            }
        }
    }
}

@Composable
private fun HotNote(hot: Boolean, modifier: Modifier) = Row(
    modifier.height(34.dp).menuBox(if (hot) MenuDay.accent else KeyColor.off.first, if (hot) MenuDay.accentEdge else MenuDay.keyEdge, 17, 3, isKey = true)
        .padding(start = 14.dp, end = 14.dp, bottom = 3.dp),
    horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically,
) {
    MenuIcon(R.drawable.ic_menu_flame, 20, Modifier.alpha(if (hot) 1f else 0.35f))
    Label(if (hot) "Hot: ${Economy.HOT_FORGE_GEMS} gems for today’s first forge" else "Hot again tomorrow", Type.label(13), color = MenuText, shrinkTo = 0.75f)
}

/** The brick oven, with the fire in its mouth. */
@Composable
private fun Oven(heat: Float, glow: Float, small: Float, big: Float, modifier: Modifier) = Box(
    modifier.fillMaxSize().drawBehind {
        val unit = 1.dp.toPx()
        val line = 2.dp.toPx()
        fun box(width: Float, height: Float, y: Float) = Rect(Offset(center.x - width / 2 * unit, center.y + (y - height / 2) * unit), Size(width * unit, height * unit))
        if (glow > 0) {
            val fire = Color(1f, .45f, .08f)
            drawCircle(Brush.radialGradient(listOf(fire.copy(alpha = 0.7f * glow), fire.copy(alpha = 0f)), center, 165 * unit), 165 * unit, center)
        }
        // Chimney and its rim.
        val chimney = box(78f, 44f, -66f)
        drawRect(
            Brush.horizontalGradient(0f to Color(0xFFB3BFD6), 0.35f to Color(0xFFE9EEF9), 1f to Color(0xFF8D9ABA), startX = chimney.left, endX = chimney.right),
            chimney.topLeft, chimney.size,
        )
        val rim = box(100f, 20f, -90f)
        menuBox(Color(0xFFCDD6E8), Color(0xFF7E8CAC), 9f, 4f, topLeft = rim.topLeft, size = rim.size)
        // The brick wall.
        val wall = box(232f, 142f, 22f)
        val round = CornerRadius(28 * unit)
        val foot = CornerRadius(6 * unit)
        val shape = Path().apply { addRoundRect(RoundRect(wall.deflate(line / 2), round, round, foot, foot)) }
        drawPath(shape, Color(0xFFC9705E))
        clipPath(shape) {
            for (row in 0..6) for (column in -1..6) {
                val x = column * 44f - if (row % 2 == 0) 0f else 22f
                val light = (row * 3 + column * 5).mod(4) == 0
                drawRoundRect(
                    Color(if (light) 0xFFF5AB97 else 0xFFEC8D77), wall.topLeft + Offset(x * unit, row * 22 * unit), Size(41.5f * unit, 19.5f * unit), CornerRadius(4 * unit),
                )
                drawRoundRect(
                    Color.White.copy(alpha = 0.28f), wall.topLeft + Offset((x + 5) * unit, (row * 22 + 3) * unit), Size(20 * unit, 2.5f * unit), CornerRadius(1.25f * unit),
                )
            }
        }
        drawPath(shape, Color.White, style = Stroke(line))
    },
    contentAlignment = Alignment.Center,
) {
    val mouth = RoundedCornerShape(topStart = 58.dp, topEnd = 58.dp)
    Box(
        Modifier.offset(y = 24.dp).size(126.dp, 88.dp).clip(mouth).background(Color(0xFF3A0F12)).drawBehind {
            val foot = Offset(size.width / 2, size.height)
            val reach = (70 + 40 * glow).dp.toPx()
            drawCircle(Brush.radialGradient(listOf(Color(0xFFFF8A1F), Color(0x00FF5A1F)), foot, reach), reach, foot, alpha = heat)
        }.border(1.5.dp, Color.White, mouth).border(8.dp, Color(0xFFD5DDEC), mouth).border(9.5.dp, Color(0xFF9AA6C2), mouth),
        contentAlignment = Alignment.BottomCenter,
    ) {
        Row(
            Modifier.wrapContentWidth(unbounded = true).offset(y = 2.dp).alpha(if (heat < 0.5f) 0.75f else 1f), Arrangement.spacedBy((-14).dp), Alignment.Bottom,
        ) {
            MenuIcon(R.drawable.ic_menu_flame, small.toInt())
            MenuIcon(R.drawable.ic_menu_flame, big.toInt(), Modifier.zIndex(1f))
            MenuIcon(R.drawable.ic_menu_flame, small.toInt())
        }
    }
    Spacer(Modifier.offset(y = 72.dp).size(154.dp, 18.dp).menuBox(Color(0xFFD5DDEC), Color(0xFF7E8CAC), 7, 4))
}
