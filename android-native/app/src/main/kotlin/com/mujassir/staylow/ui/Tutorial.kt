package com.mujassir.staylow.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.State
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.asComposePath
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.R
import com.mujassir.staylow.engine.HapticCue
import com.mujassir.staylow.game.Sprites
import com.mujassir.staylow.game.burstStar
import com.mujassir.staylow.progression.Economy
import kotlinx.coroutines.launch

private enum class TutorialPage(val title: String, val text: String) {
    RISE(
        "Stay low",
        "Bars rise forever and carry you up with them. Touch the red line at the top or the saw at the bottom and it’s game over.",
    ),
    MOVE("Hold to move", "Hold the left or right half of the screen to roll that way. Let go to stop."),
    DROP("Walk off to drop", "Roll off the edge of a bar to fall to a lower one. Each landing is +100, or +200 in the green zone."),
    RINGS(
        "Rings and combos",
        "Rings are +25 each, and +100 for all 3 or 4 on a bar. Fall past several bars for a combo, double from the lower half. Land safely to keep it.",
    ),
    POWER_UPS("Power-ups", "Use these to get out of trouble and score bigger."),
}

/** Five pages. On the [first] launch it ends with a welcome gift and leads into a run. */
@Composable
fun Tutorial(safe: SafeArea, first: Boolean, onDone: () -> Unit) {
    val game = LocalGame.current
    val pages = TutorialPage.entries
    val pager = rememberPagerState { pages.size }
    val scope = rememberCoroutineScope()
    var demo by remember { mutableStateOf<PowerUp?>(null) }
    val isLast = pager.targetPage == pages.lastIndex
    fun go(by: Int) {
        scope.launch { pager.animateScrollToPage((pager.targetPage + by).coerceIn(pages.indices), animationSpec = tween(250, easing = EaseInOut)) }
    }
    BackHandler { if (pager.targetPage > 0) go(-1) else if (!first) onDone() }
    Box(Modifier.fillMaxSize().blockTaps()) { MenuPlace() }
    Column(Modifier.fillMaxSize().padding(top = (safe.top + 8).dp, bottom = (safe.bottom + 20).dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).padding(horizontal = 16.dp), Arrangement.End, Alignment.CenterVertically) {
            if (!isLast) {
                RaisedKey(onDone, Modifier.heightIn(min = 48.dp), radius = 15, depth = 4) { Label("Skip", Type.label(15), Modifier.padding(horizontal = 18.dp)) }
            }
        }
        GameTitle("How to Play", Modifier.padding(horizontal = 20.dp), 30, tint = TitleTint.GOLD)
        HorizontalPager(pager, Modifier.weight(1f).fillMaxWidth()) { index ->
            val page = pages[index]
            Box(
                Modifier.fillMaxSize().then(
                    if (page == pages.last()) Modifier else Modifier.pointerInput(Unit) { detectTapGestures { game.haptics.play(HapticCue.UI); go(1) } },
                ),
                contentAlignment = Alignment.Center,
            ) { PageView(page, first) { demo = it } }
        }
        Row(Modifier.padding(bottom = 20.dp).clearAndSetSemantics {}, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            for (i in pages.indices) {
                val here = i == pager.targetPage
                Box(Modifier.size(20.dp), contentAlignment = Alignment.Center) {
                    if (here) MenuIcon(R.drawable.ic_home_ring, 20) else Spacer(Modifier.size(12.dp).background(HomeInk, CircleShape).padding(3.dp).background(Color.White, CircleShape))
                }
            }
        }
        Box(Modifier.padding(horizontal = 28.dp).widthIn(max = 420.dp)) {
            MenuButton(if (!isLast) "Next" else if (first) "Let’s Begin" else "Back", { if (isLast) onDone() else go(1) }, primary = true)
        }
    }
    AnimatedVisibility(demo != null, enter = fadeIn(tween(250)), exit = fadeOut(tween(250))) {
        val power = remember { demo }
        if (power != null) CompositionLocalProvider(LocalInk provides MenuDay) { PowerUpDemo(power, safe) { demo = null } }
    }
}

@Composable
private fun PageView(page: TutorialPage, first: Boolean, onWatch: (PowerUp) -> Unit) = Column(
    Modifier.verticalScroll(rememberScrollState()).padding(bottom = 40.dp, top = 8.dp), horizontalAlignment = Alignment.CenterHorizontally,
    verticalArrangement = Arrangement.spacedBy(22.dp),
) {
    val isPowerUps = page == TutorialPage.POWER_UPS
    if (isPowerUps) PowerUpTiles(onWatch)
    Column(
        Modifier.padding(horizontal = 16.dp).widthIn(max = 420.dp).fillMaxWidth().menuBox(ink.card, ink.cardEdge, 24, 6, 0f).padding(start = 3.dp, top = 3.dp, end = 3.dp, bottom = 9.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        if (!isPowerUps) Illustration(page)
        Column(
            Modifier.padding(horizontal = 20.dp, vertical = 18.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Label(page.title, Type.display(22), Modifier.semantics { heading() })
            if (isPowerUps && first) WelcomeGift() else Label(page.text, Type.text(16, FontWeight.Medium), color = ink.softText)
        }
    }
}

@Composable
private fun WelcomeGift() = Box(Modifier.semantics(mergeDescendants = true) {
    contentDescription = "Welcome bonus, ${Economy.WELCOME_RINGS} rings and ${Economy.WELCOME_GEMS} gems"
}) {
    Column(
        Modifier.menuBox(ink.well, ink.ringGold, 18, 5, 0f).padding(start = 28.dp, end = 28.dp, top = 14.dp, bottom = 19.dp).clearAndSetSemantics {},
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Label("Welcome Bonus", Type.display(13), caps = true)
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            Picture(Token.RING, 24)
            Label("${Economy.WELCOME_RINGS}", Type.display(24), Modifier.padding(end = 12.dp), ink.gold)
            Picture(Token.GEM, 24)
            Label("${Economy.WELCOME_GEMS}", Type.display(24), color = ink.gem)
        }
    }
}

// MARK: - Illustrations

private const val WIDTH = 260f
private const val HEIGHT = 190f

private class Arrows(val up: Painter, val left: Painter, val right: Painter, val hand: Painter)

@Composable
private fun loop(millis: Int, mode: RepeatMode, still: Float): State<Float> =
    if (LocalGame.current.reduceMotion) remember { mutableFloatStateOf(still) } else {
        rememberInfiniteTransition(label = "art").animateFloat(0f, 1f, infiniteRepeatable(tween(millis, easing = LinearEasing), mode), label = "art")
    }

@Composable
private fun Illustration(page: TutorialPage) {
    val game = LocalGame.current
    val time = when (page) {
        TutorialPage.RISE -> loop(1_400, RepeatMode.Reverse, 0f)
        TutorialPage.MOVE -> loop(1_100, RepeatMode.Reverse, 0f)
        else -> loop(1_600, RepeatMode.Restart, 1f)
    }
    val icons = Arrows(
        painterResource(R.drawable.ic_arrow_forward), painterResource(R.drawable.ic_arrow_back),
        painterResource(R.drawable.ic_arrow_forward), painterResource(R.drawable.ic_pan_tool_alt),
    )
    Box(
        Modifier.fillMaxWidth().aspectRatio(WIDTH / HEIGHT).clip(RoundedCornerShape(topStart = 21.dp, topEnd = 21.dp))
            .background(Brush.verticalGradient(listOf(Color(0xFFA6E6FF), Color(0xFFE6F8FF)))).clearAndSetSemantics {}.drawBehind {
                val art = game.artist
                art.canvas(this, WIDTH) {
                    if (page == TutorialPage.DROP) drawRect(FieldGreen.copy(alpha = 0.18f), Offset(0f, HEIGHT * 0.64f), Size(WIDTH, HEIGHT * 0.36f))
                    drawRect(Brush.verticalGradient(listOf(FieldDanger.copy(alpha = 0.22f), Color.Transparent), 0f, 40f), size = Size(WIDTH, 40f))
                    when (page) {
                        TutorialPage.RISE -> rise(art, eased(time.value), icons)
                        TutorialPage.MOVE -> move(art, eased(time.value), icons)
                        TutorialPage.DROP -> drop(art, time.value, icons)
                        else -> rings(art)
                    }
                    drawRect(FieldDanger, size = Size(WIDTH, 11f))
                    drawRect(HomeInk, Offset(0f, HEIGHT - 2.2f), Size(WIDTH, 2.2f))
                }
            },
    )
}

private fun DrawScope.rise(art: Artist, t: Float, icons: Arrows) {
    translate(top = -16 * t) {
        art.bar(this, 64f, 82f, 80f, 0.35f)
        art.bar(this, 188f, 118f, 86f, 0.6f)
        art.bar(this, 100f, 156f, 112f)
        art.ball(this, 100f, 138f)
    }
    for (x in listOf(60f, 200f)) withRotation(-90f, x, 46f) { art.glyph(this, icons.up, x, 46f, 18f, FieldDanger, 0.5f) }
    drawRoundRect(FieldDanger, Offset(76f, 17f), Size(108f, 21f), CornerRadius(11f))
    art.word(this, "DON’T TOUCH", 130f, 27.5f, 9.5f, Color.White)
    art.saw(this, WIDTH, HEIGHT + 2, 0.0, spins = false)
}

private inline fun DrawScope.withRotation(degrees: Float, x: Float, y: Float, content: DrawScope.() -> Unit) {
    drawContext.canvas.save()
    drawContext.transform.rotate(degrees, Offset(x, y))
    content()
    drawContext.canvas.restore()
}

private fun DrawScope.move(art: Artist, right: Float, icons: Arrows) {
    val left = 1 - right
    drawRect(MenuDay.accent.copy(alpha = 0.28f * left), size = Size(WIDTH / 2, HEIGHT))
    drawRect(MenuDay.accent.copy(alpha = 0.28f * right), Offset(WIDTH / 2, 0f), Size(WIDTH / 2, HEIGHT))
    drawRoundRect(FieldInk.copy(alpha = 0.18f), Offset(129f, 23f), Size(2f, 110f), CornerRadius(1f))
    for ((x, pressed, name) in listOf(Triple(68f, left, "LEFT"), Triple(192f, right, "RIGHT"))) {
        drawCircle(MenuDay.text.copy(alpha = 0.14f * pressed), 23f, Offset(x - 2, 52f))
        art.glyph(this, icons.hand, x, 66f, 42f - 4 * pressed, MenuDay.text, 0.25f + 0.75f * pressed)
        art.word(this, name, x, 101f, 11f, MenuDay.text, 0.45f + 0.55f * pressed)
    }
    art.bar(this, 130f, 164f, 190f)
    art.ball(this, 82 + 96 * right, 146f)
    art.glyph(this, icons.left, 54f, 146f, 18f, MenuDay.accentInk, left)
    art.glyph(this, icons.right, 206f, 146f, 18f, MenuDay.accentInk, right)
}

/** Waits, falls, then rests on the lower bar before the loop starts again. */
private fun DrawScope.drop(art: Artist, time: Float, icons: Arrows) {
    val t = ((time - 0.15f) / 0.5f).coerceIn(0f, 1f)
    val fallen = t * t
    art.bar(this, 78f, 76f, 110f, 0.6f)
    art.bar(this, 162f, 166f, 120f)
    drawCircle(FieldInk.copy(alpha = 0.35f), 11f, Offset(112f, 58f), style = Stroke(1.5f, pathEffect = PathEffect.dashPathEffect(floatArrayOf(3f, 3f))))
    art.glyph(this, icons.right, 134f, 58f, 16f, FieldInk, 0.4f)
    val y = 72 + 76 * fallen
    art.streaks(this, 162f, y - 26, if (t < 1) 1f else 0f)
    art.ball(this, 162f, y)
    art.word(this, "+100", 48f, 52f, 13f, FieldInk, 0.6f)
    art.word(this, "+200", 214f, 140f, 17f, FieldGreen, if (t >= 1) 1f else 0f)
}

private fun DrawScope.rings(art: Artist) {
    art.bar(this, 202f, 58f, 74f, 0.35f)
    art.bar(this, 58f, 92f, 74f, 0.35f)
    art.bar(this, 202f, 126f, 74f, 0.35f)
    art.streaks(this, 130f, 76f)
    art.word(this, "3x Combo", 130f, 108f, 15f, FieldGreen)
    art.bar(this, 130f, 168f, 170f)
    art.ball(this, 130f, 150f)
    for (x in listOf(72f, 96f, 164f, 188f)) art.sprite(this, Sprites.ring, x, 148f, 18f)
    art.word(this, "+25", 228f, 148f, 13f, MenuDay.gold)
}

// MARK: - Power-up tiles

@Composable
private fun PowerUpTiles(onWatch: (PowerUp) -> Unit) {
    val pulse = loop(800, RepeatMode.Reverse, 0.5f)
    Column(Modifier.widthIn(max = 390.dp).padding(horizontal = 20.dp).padding(top = 20.dp), verticalArrangement = Arrangement.spacedBy(30.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            PowerUpTile(
                PowerUp.BURST, "Button", "Fill it with rings, tap to clear every bar.", Color(.75f, .36f, 0f), Color(.70f, .34f, 0f),
                listOf(Color(1f, .90f, .36f), Color(1f, .56f, .06f)), onWatch, Modifier.weight(1f),
            ) {
                Box(
                    Modifier.size(36.dp).graphicsLayer { scaleX = 0.95f + 0.2f * eased(pulse.value); scaleY = scaleX }.drawBehind {
                        val star = burstStar(size.width / 2, size.height / 2, size.width / 2).asComposePath()
                        translate(top = 2.dp.toPx()) { drawPath(star, Color(.62f, .26f, 0f, .7f)) }
                        drawPath(star, Color.White)
                    },
                )
            }
            PowerUpTile(
                PowerUp.DOUBLE_SPEED, "Button", "Faster rise. Double points down low.", ink.accentInk, ink.accentEdge, listOf(ink.accent, ink.accent),
                onWatch, Modifier.weight(1f),
            ) {
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Glyph(R.drawable.ic_fast_forward, 19, ink.onAccent, Modifier.graphicsLayer { translationX = (-2 + 5 * eased(pulse.value)).dp.toPx() })
                    Label("2×", Type.label(18), color = ink.onAccent)
                }
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            PowerUpTile(
                PowerUp.MAGNET, "From level 3", "Pulls in all rings above the ball.", Color(.78f, .12f, .15f), Color(.62f, .08f, .10f),
                listOf(Color(1f, .80f, .78f), Color(.98f, .60f, .58f)), onWatch, Modifier.weight(1f),
            ) { Picture(Token.MAGNET, 38, Modifier.graphicsLayer { rotationZ = -10 + 20 * eased(pulse.value) }) }
            PowerUpTile(
                PowerUp.SLOWDOWN, "From level 10", "Slows the game for 10 seconds.", Color(.03f, .44f, .50f), Color(.05f, .50f, .57f),
                listOf(Color(.55f, .90f, .95f), Color(.40f, .82f, .90f)), onWatch, Modifier.weight(1f),
            ) { Picture(Token.SLOWDOWN, 50, Modifier.graphicsLayer { translationX = (-1.5f + 3 * eased(pulse.value)).dp.toPx() }) }
        }
    }
}

@Composable
private fun PowerUpTile(
    power: PowerUp, tag: String, text: String, tint: Color, edge: Color, fill: List<Color>, onWatch: (PowerUp) -> Unit, modifier: Modifier, icon: @Composable () -> Unit,
) = Box(modifier) {
    RaisedKey(
        { onWatch(power) }, Modifier.fillMaxWidth().heightIn(min = 145.dp).semantics { onClick("Play a short demo", null) }, radius = 20,
        label = "${power.title}, $tag. $text",
    ) {
        Column(
            Modifier.fillMaxWidth().padding(start = 10.dp, end = 10.dp, top = 46.dp, bottom = 10.dp), horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Label(power.title, Type.display(15), shrinkTo = 0.7f, caps = true)
            Label(tag, Type.label(10), Modifier.background(tint.copy(alpha = 0.12f), CircleShape).padding(horizontal = 8.dp, vertical = 2.dp), tint, caps = true)
            Label(text, Type.text(13), color = ink.softText)
        }
        Glyph(R.drawable.ic_play_arrow, 22, tint, Modifier.align(Alignment.TopEnd).padding(7.dp))
    }
    Box(
        Modifier.align(Alignment.TopCenter).offset(y = (-20).dp).size(58.dp, 62.dp).drawBehind {
            val r = size.width / 2
            drawCircle(edge, r, Offset(r, r + 4.dp.toPx()))
            drawCircle(Brush.verticalGradient(fill, 0f, size.width), r, Offset(r, r))
            drawCircle(Color.White.copy(alpha = 0.85f), r - 1.25.dp.toPx(), Offset(r, r), style = Stroke(2.5.dp.toPx()))
        }.clearAndSetSemantics {},
        contentAlignment = Alignment.TopCenter,
    ) { Box(Modifier.size(58.dp), contentAlignment = Alignment.Center) { icon() } }
}
