package com.mujassir.staylow.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.R
import com.mujassir.staylow.progression.Hearts
import com.mujassir.staylow.progression.NotifyKind

val HeartRed = Color(.93f, .20f, .30f)

/** Hearts now, and "m:ss" until the next. */
@Composable
private fun rememberHearts(): Pair<Int, String?> {
    val now by rememberNow(1_000)
    val hearts = LocalGame.current.device.hearts
    return hearts.settled(now).count to hearts.untilNext(now)?.let { clock((it.coerceAtLeast(0) + 999) / 1_000) }
}

@Composable
fun HeartsBadge(modifier: Modifier = Modifier) {
    val (count, next) = rememberHearts()
    Row(
        modifier
            .background(Ink.key, CircleShape)
            .heightIn(min = 44.dp)
            .padding(horizontal = 14.dp)
            .clearAndSetSemantics { contentDescription = "$count of ${Hearts.MAX} hearts" + (next?.let { ", next in $it" } ?: "") },
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Glyph(if (count > 0) R.drawable.ic_favorite else R.drawable.ic_heart_broken, 20, HeartRed)
        Label("$count", Type.label(16))
        if (next != null) Label(next, Type.label(12), color = Ink.softText)
    }
}

@Composable
fun HeartsLine() {
    val (count, next) = rememberHearts()
    Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
        Glyph(if (count > 0) R.drawable.ic_favorite else R.drawable.ic_heart_broken, 18, HeartRed)
        val left = if (count == 0) "No hearts left" else "${count(count, "heart")} left"
        Label(left + (next?.let { " · next in $it" } ?: ""), Type.label(14), color = Ink.softText)
    }
}

@Composable
fun OutOfHearts(onClose: () -> Unit, onArcade: () -> Unit) {
    val game = LocalGame.current
    val (count, next) = rememberHearts()
    val price = Hearts.REFILL_GEMS
    val gems = game.progress.gems
    BackHandler(onBack = onClose)
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        Dim(0.45f, onClose)
        Box(Modifier.padding(24.dp).widthIn(max = 380.dp)) {
            Panel(spacing = 14) {
                Glyph(if (count > 0) R.drawable.ic_favorite else R.drawable.ic_heart_broken, 48, HeartRed)
                Label(if (count > 0) "Hearts are back" else "Out of hearts", Type.display(22), Modifier.semantics { heading() }, shrinkTo = 0.6f, caps = true)
                Label(if (count > 0 || next == null) "$count of ${Hearts.MAX} hearts" else "Next heart in $next", Type.label(16))
                Label(
                    "New levels from Zone 2 cost a heart. Pass the level and you get it back. Replays are free.", Type.text(14), color = Ink.softText,
                )
                if (count > 0) MenuButton("Back to the map", onClose, primary = true) else {
                    MenuButton(
                        "Refill", { if (game.profile.refillHearts()) onClose() }, primary = true, enabled = gems >= price,
                        label = "Refill for ${count(price, "gem")}",
                        trailing = {
                            Picture(Token.GEM, 20)
                            Label("$price", Type.display(16), color = Ink.onAccent)
                        },
                    )
                    if (gems < price) Label("You have ${count(gems, "gem")}", Type.label(12), color = Ink.mutedText)
                }
                MenuButton("Play Arcade", onArcade)
                val notifications = game.together.notifications
                if (count == 0) {
                    if (notifications.isOn(NotifyKind.HEARTS)) Label("We’ll tell you when they’re full", Type.label(13), Modifier.padding(vertical = 12.dp), Ink.softText)
                    else TextLink("Tell me when hearts are full", { notifications.set(NotifyKind.HEARTS, true) }, icon = R.drawable.ic_notifications)
                }
            }
            CloseButton(onClose, Modifier.align(Alignment.TopEnd).padding(10.dp))
        }
    }
}
