package com.mujassir.staylow.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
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

/** Today's gift and the 7-day streak. */
@Composable
fun DailyGiftPanel() {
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
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        Dim(0.55f, onTap = null)
        Panel(Modifier.padding(horizontal = 24.dp).widthIn(max = 340.dp).verticalScroll(rememberScrollState()), spacing = 16) {
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
                GameTitle("Welcome Back", size = 28)
                Label("Day ${shown.day} of ${DailyStreak.LENGTH}", Type.label(13), color = Ink.softText, caps = true)
            }
            Row(Modifier.clearAndSetSemantics {}, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                for (day in 1..DailyStreak.LENGTH) DayMark(day, isToday = day == shown.day, isDone = day < shown.day || (day == shown.day && claimed != null))
            }
            Box(contentAlignment = Alignment.Center) {
                Row(
                    Modifier.clearAndSetSemantics { contentDescription = count(shown.rings, "ring") },
                    horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically,
                ) {
                    Picture(Token.RING, 26)
                    Label(number(shown.rings), Type.display(36), color = Ink.gold)
                }
                if (claimed?.isFinalDay == true && !game.reduceMotion) RingBurst()
            }
            Label(giftMessage(offer, claimed), Type.text(14), color = Ink.dimText)
            if (claimed == null && offer.needsKeeping) {
                val can = game.progress.gems >= offer.keepGems
                MenuButton("Keep streak · ${offer.keepGems} gems", { claim(true) }, primary = true, enabled = can)
                if (!can) TextLink("You have ${number(game.progress.gems)}. Get gems in the Forge", game::openForgeFromGift, color = Ink.gem)
                MenuButton("Start over", { claim(false) })
                TextLink("Decide later", { game.closeGift(later = true) }, color = Ink.dimText)
            } else if (claimed == null) {
                MenuButton("Claim", { claim(false) }, primary = true)
            } else {
                MenuButton("Continue", { game.closeGift() }, primary = true)
            }
        }
    }
}

@Composable
private fun DayMark(day: Int, isToday: Boolean, isDone: Boolean) {
    val final = day == DailyStreak.LENGTH
    val size = if (final) 38 else 27
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(5.dp)) {
        Box(Modifier.height(38.dp), contentAlignment = Alignment.Center) {
            Box(
                Modifier
                    .size(size.dp)
                    .background(if (isDone) Ink.ringGold else Color.Transparent, CircleShape)
                    .border(if (isToday) 3.dp else 1.5.dp, if (isToday || isDone) Ink.ringGold else Ink.keyEdge, CircleShape),
                contentAlignment = Alignment.Center,
            ) {
                if (isDone) Glyph(R.drawable.ic_check, size * 6 / 10, Color.Black)
                else Label("$day", Type.label(size * 42 / 100), color = if (isToday) Ink.text else Ink.mutedText)
            }
        }
        if (final) Label("+${number(DailyStreak.FINAL_DAY_BONUS)}", Type.label(10), Modifier.requiredWidth(44.dp), Ink.softText, lines = 1)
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
