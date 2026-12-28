package com.mujassir.staylow.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.R
import com.mujassir.staylow.engine.HapticCue
import com.mujassir.staylow.progression.DailyClaim
import com.mujassir.staylow.progression.DailyStreak
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

internal fun giftMessage(offer: DailyClaim, claimed: DailyClaim?): String = when {
    claimed != null -> "Come back tomorrow for ${number(DailyStreak.rings(if (claimed.isFinalDay) 1 else claimed.day + 1))} rings."
    offer.needsKeeping -> {
        val missed = if (offer.missedDays == 1) "a day" else "${offer.missedDays} days"
        "You missed $missed. Keep your streak for ${offer.keepGems} gems?"
    }
    else -> "Your daily gift is ready."
}

/** Today's gift and the 7-day streak, on a page of its own over the menus. */
@Composable
fun DailyGiftPage(safe: SafeArea) {
    val game = LocalGame.current
    val offer = remember { game.profile.nextGift } ?: return
    var claimed by remember { mutableStateOf<DailyClaim?>(null) }
    val shown = claimed ?: offer
    fun claim(keep: Boolean) {
        val result = game.profile.claimGift(keep) ?: return game.closeGift()
        game.haptics.play(if (result.isFinalDay) HapticCue.BURST else HapticCue.CELEBRATE)
        claimed = result
    }
    // Back answers like the least costly button; an unclaimed gift is offered again later.
    BackHandler { game.closeGift(later = claimed == null) }
    Box(Modifier.fillMaxSize().blockTaps(), contentAlignment = Alignment.TopCenter) {
        MenuPlace()
        Column(
            Modifier.fillMaxSize().widthIn(max = 460.dp).padding(horizontal = 16.dp).padding(top = (safe.top + 36).dp, bottom = (safe.bottom + 20).dp),
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            GameTitle("Welcome Back", size = 34)
            Box(Modifier.weight(1f).heightIn(max = 480.dp).fillMaxWidth()) { Road(shown, claimed != null) }
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Label("Day ${shown.day} of ${DailyStreak.LENGTH}", Type.display(18))
                Label(giftMessage(offer, claimed), Type.text(15, FontWeight.SemiBold), color = ink.softText)
            }
            if (claimed == null && offer.needsKeeping) {
                val can = game.progress.gems >= offer.keepGems
                MenuButton("Keep streak · ${offer.keepGems} gems", { claim(true) }, primary = true, enabled = can, greysOut = true)
                if (!can) TextLink("You have ${number(game.progress.gems)}. Get gems in the Forge", game::openForgeFromGift, color = ink.gem)
                MenuButton("Start over", { claim(false) })
                TextLink("Decide later", { game.closeGift(later = true) }, color = ink.text)
            } else if (claimed == null) {
                MenuButton("Claim", { claim(false) }, primary = true)
            } else {
                MenuButton("Continue", { game.closeGift() }, primary = true)
            }
        }
    }
}

/** How far across the page each day is. */
private val places = listOf(0.14f, 0.33f, 0.58f, 0.77f, 0.53f, 0.27f, 0.56f)

/** The week as a road like the level map's: paved up to today, where the ball is, and the gift at its end. */
@Composable
private fun Road(shown: DailyClaim, isClaimed: Boolean) = BoxWithConstraints(
    Modifier.fillMaxSize().clearAndSetSemantics { contentDescription = count(shown.rings, "ring") },
) {
    val last = DailyStreak.LENGTH
    val top = 48.dp
    val step = (maxHeight - top - 34.dp) / (last - 1)
    // Smaller where a short phone leaves little room.
    val disc = (step * 0.95f).coerceIn(30.dp, 52.dp)
    fun x(day: Int) = 24.dp + (maxWidth - 48.dp) * places[day - 1]
    fun y(day: Int) = top + step * (day - 1)
    val width = disc * 0.5f
    Spacer(
        Modifier.fillMaxSize().drawBehind {
            fun way(from: Int, to: Int) = Path().apply { for (day in from..to) if (day == from) moveTo(x(day).toPx(), y(day).toPx()) else lineTo(x(day).toPx(), y(day).toPx()) }
            fun road(path: Path, fill: Color, edge: Color, line: Color) {
                translate(0f, 4.dp.toPx()) { drawPath(path, edge, style = Stroke(width.toPx(), join = StrokeJoin.Round)) }
                drawPath(path, fill, style = Stroke(width.toPx(), join = StrokeJoin.Round))
                drawPath(path, line, style = Stroke(3.dp.toPx(), cap = StrokeCap.Round, pathEffect = PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 8.dp.toPx()))))
            }
            road(way(1, last), Color(0xFFFFF4DC), Color(0xFFD2B788), Color(0xFFD3B682))
            if (shown.day > 1) road(way(1, shown.day), Color(0xFFFFC930), Color(0xFFD9950F), Color(0xFFFFEDB0))
        },
    )
    for (day in 1..last) {
        val isToday = day == shown.day
        val isDone = day < shown.day || isToday && isClaimed
        val isGift = day == last && !isDone
        val side = if (day == last) disc * 1.25f else disc
        val face = if (isDone) KeyColor.done else if (isToday) MenuDay.accent to MenuDay.accentEdge else if (isGift) Color(0xFFE64A9F) to Color(0xFFA82A70) else KeyColor.bar
        if (isToday) Spacer(Modifier.offset(x(day) - side / 2 - 6.dp, y(day) - side / 2 - 6.dp).size(side + 12.dp).background(Color.White.copy(alpha = 0.5f), CircleShape))
        Box(
            Modifier.offset(x(day) - side / 2, y(day) - side / 2).size(side, side + 4.dp).menuBox(face.first, face.second, 40, 4).padding(bottom = 4.dp), contentAlignment = Alignment.Center,
        ) {
            if (isDone) Glyph(R.drawable.ic_check, (side.value * 0.6f).toInt(), Color.White)
            else if (isGift) MenuIcon(R.drawable.ic_menu_gift, (side.value * 0.72f).toInt())
            else Label("$day", Type.display((side.value * 0.44f).toInt()), color = MenuText, lines = 1)
        }
        // Beside its place, on the side with room. On a short phone the ball is where yesterday's would be.
        if (day == shown.day - 1 && step < 58.dp) continue
        val onRight = day <= 2 || day >= 6
        val gap = side / 2 + 10.dp
        Box(
            if (onRight) Modifier.offset(x(day) + gap, y(day) - 21.dp).height(42.dp)
            else Modifier.width(x(day) - gap).offset(y = y(day) - 21.dp).height(42.dp),
            contentAlignment = if (onRight) Alignment.CenterStart else Alignment.CenterEnd,
        ) { DayReward(day, shown, isToday, isClaimed) }
        if (isToday && !isGift) MenuIcon(R.drawable.ic_menu_ball, 30, Modifier.offset(x(day) - 15.dp, y(day) - side / 2 - 25.dp))
    }
}

@Composable
private fun DayReward(day: Int, shown: DailyClaim, isToday: Boolean, isClaimed: Boolean) = Box(contentAlignment = Alignment.Center) {
    Row(
        Modifier.height(if (isToday) 40.dp else 32.dp).menuBox(Color.White, MenuDay.keyEdge, 20, 3, 0f).padding(start = 9.dp, end = 12.dp, bottom = 3.dp),
        horizontalArrangement = Arrangement.spacedBy(5.dp), verticalAlignment = Alignment.CenterVertically,
    ) {
        MenuIcon(R.drawable.ic_home_ring, if (isToday) 25 else 20)
        if (isToday) Label("+${number(shown.rings)}", Type.display(18), color = MenuText, lines = 1)
        else Label(number(DailyStreak.rings(day)), Type.label(15), color = MenuText, lines = 1)
    }
    if (isToday && isClaimed && shown.isFinalDay && !LocalGame.current.reduceMotion) RingBurst()
}

@Composable
private fun RingBurst() {
    val out = remember { Animatable(0f) }
    LaunchedEffect(Unit) { out.animateTo(1f, tween(900, easing = EaseOut)) }
    for (i in 0 until 14) {
        val angle = i / 14.0 * 2 * PI
        Picture(
            Token.RING, 14,
            Modifier.graphicsLayer {
                translationX = (cos(angle) * 120 * out.value).toFloat() * density
                translationY = (sin(angle) * 90 * out.value).toFloat() * density
                alpha = 1 - out.value
            },
        )
    }
}
