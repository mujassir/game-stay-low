package com.mujassir.staylow.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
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
            Box(Modifier.weight(1f).heightIn(max = 480.dp).fillMaxWidth()) { Stairs(shown, claimed != null) }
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

private const val STEP = 80

/** One bar a day, stepping down to the present, with the ball on today's. */
@Composable
private fun Stairs(shown: DailyClaim, isClaimed: Boolean) = BoxWithConstraints(
    Modifier.fillMaxSize().clearAndSetSemantics { contentDescription = count(shown.rings, "ring") },
) {
    val last = DailyStreak.LENGTH
    val step = (maxHeight - 74.dp) / (last - 1)
    fun x(day: Int) = (maxWidth - STEP.dp) * (day - 1) / (last - 1)
    fun y(day: Int) = 44.dp + step * (day - 1)
    for (day in 1..last) {
        val isToday = day == shown.day
        val face = when {
            day < shown.day || isToday && isClaimed -> KeyColor.done
            isToday -> MenuDay.accent to MenuDay.accentEdge
            day == last -> Color(0xFFE7A6FF) to Color(0xFF9B4DCC)
            else -> KeyColor.bar
        }
        Box(
            Modifier.offset(x(day), y(day)).size(STEP.dp, 28.dp).menuBox(face.first, face.second, 14, 3).padding(bottom = 3.dp), contentAlignment = Alignment.Center,
        ) { Label("Day $day", Type.label(14), color = MenuText, lines = 1) }
        // Beside its bar, on the side with room.
        Box(
            if (day <= 4) Modifier.offset(x(day) + (STEP + 10).dp, y(day) - 7.dp).height(42.dp)
            else Modifier.width(x(day) - 10.dp).offset(y = y(day) - 7.dp).height(42.dp),
            contentAlignment = if (day <= 4) Alignment.CenterStart else Alignment.CenterEnd,
        ) { DayReward(day, shown, isToday, isClaimed) }
        if (day == last && !(isToday && isClaimed)) MenuIcon(R.drawable.ic_menu_gift, 50, Modifier.offset(x(day) + 15.dp, y(day) - 44.dp))
    }
    if (shown.day != last || isClaimed) MenuIcon(R.drawable.ic_menu_ball, 32, Modifier.offset(x(shown.day) + 24.dp, y(shown.day) - 30.dp))
}

@Composable
private fun DayReward(day: Int, shown: DailyClaim, isToday: Boolean, isClaimed: Boolean) {
    if (isToday) {
        Box(contentAlignment = Alignment.Center) {
            Row(
                Modifier.height(42.dp).menuBox(Color.White, Color.White, 21, 0, 0f).padding(horizontal = 12.dp),
                horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically,
            ) {
                MenuIcon(R.drawable.ic_home_ring, 26)
                Label("+${number(shown.rings)}", Type.display(20), color = MenuText, lines = 1)
            }
            if (isClaimed && shown.isFinalDay && !LocalGame.current.reduceMotion) RingBurst()
        }
    } else {
        Row(horizontalArrangement = Arrangement.spacedBy(5.dp), verticalAlignment = Alignment.CenterVertically) {
            MenuIcon(if (day < shown.day) R.drawable.ic_menu_check else R.drawable.ic_home_ring, 20)
            Label(number(DailyStreak.rings(day)), Type.label(15), lines = 1)
        }
    }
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
