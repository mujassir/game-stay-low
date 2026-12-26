package com.mujassir.staylow.ui

import android.Manifest
import android.os.Build
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.GameModel
import com.mujassir.staylow.Notifications
import com.mujassir.staylow.R
import com.mujassir.staylow.Together
import com.mujassir.staylow.engine.RunState
import com.mujassir.staylow.net.MatchPhase
import com.mujassir.staylow.net.PlayerProfile
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** After a run its result comes first. */
private const val RESULT_MS = 2_600L
private const val NOTE_MS = 3_500L
private const val ALERT_MS = 4_000L

/** A question from another player, or one of our own: yes, and one or more ways to say no. The first [others] is also Back. */
private class Ask(val name: String, val avatar: String?, val title: String, val detail: String, val yes: Pair<String, () -> Unit>, val others: List<Pair<String, () -> Unit>>,
    /** Our own question: a symbol in place of a player. */
    val icon: Int? = null,
)

private data class RunNote(val id: String, val name: String, val avatar: String?, val text: String)

/**
 * Someone asks this player into a game, or to be friends. In the middle of the screen on the menus
 * and after a run; during one only a small note, which touches go through.
 */
@Composable
fun BoxScope.PlayerAsks(game: GameModel, safe: SafeArea) {
    val together = game.together
    val isPlaying = game.matchPart { it.phase == MatchPhase.PLAYING }
    val player = together.player
    val state = game.runState
    var resultSeen by remember(state) { mutableStateOf(false) }
    LaunchedEffect(state) {
        if (state != RunState.DEAD && state != RunState.CLEARED) return@LaunchedEffect
        delay(RESULT_MS)
        resultSeen = true
    }
    val inCentre = game.tutorial == null && (state == RunState.TITLE || resultSeen && !isPlaying || state == RunState.PAUSED && asksInPause(together))

    val nudge = game.matchPart { m -> m.nudge?.let { RunNote("ready $it", m.hostName, m.members.firstOrNull()?.avatar, "${m.hostName} is waiting for you to get ready") } }
    val notes = listOfNotNull(nudge) + player.gameInvites.map { RunNote("game ${it.id} ${it.code}", it.name, it.avatar, "${it.name} invites you to play") } +
        listOfNotNull(together.joinAsk?.let { RunNote("join ${it.id}", it.name, it.avatar, "${it.name} wants to join your team") }) +
        player.newRequests.map { RunNote("friend ${it.id}", it.name, it.avatar, "${it.name} wants to be friends") }
    // Each one is noted once, and not after it was asked in the middle.
    val noted = remember { HashSet<String>() }
    var note by remember { mutableStateOf<RunNote?>(null) }
    LaunchedEffect(notes, inCentre) {
        val new = notes.filter { noted.add(it.id) }
        if (inCentre) note = null else new.firstOrNull()?.let { note = it }
    }
    LaunchedEffect(note) {
        if (note == null) return@LaunchedEffect
        delay(NOTE_MS)
        note = null
    }

    val ask = if (inCentre && together.sheet == null) question(game) else null
    // Both are kept while they go away.
    val lastAsk = remember { arrayOfNulls<Ask>(1) }
    if (ask != null) lastAsk[0] = ask
    AnimatedVisibility(ask != null, enter = fadeIn() + scaleIn(swing(0.35f, 0.85f), 0.92f), exit = fadeOut() + scaleOut(targetScale = 0.92f)) {
        lastAsk[0]?.let { AskPrompt(it) }
    }
    val lastNote = remember { arrayOfNulls<RunNote>(1) }
    note?.let { lastNote[0] = it }
    AnimatedVisibility(
        !inCentre && note != null, Modifier.align(Alignment.TopCenter).padding(top = (safe.top + 8).dp),
        enter = slideInVertically { -it } + fadeIn(), exit = slideOutVertically { -it } + fadeOut(),
    ) { lastNote[0]?.let { NotePill(it) } }

    // What came of asking to join a team, on any screen.
    val told = player.askNote
    LaunchedEffect(told) {
        if (told == null) return@LaunchedEffect
        delay(ALERT_MS)
        together.profile.askNoteSeen()
    }
    val lastTold = remember { arrayOfNulls<String>(1) }
    if (told != null) lastTold[0] = told
    AnimatedVisibility(
        told != null, Modifier.align(Alignment.TopCenter).padding(top = (safe.top + 8).dp, start = 20.dp, end = 20.dp),
        enter = slideInVertically { -it } + fadeIn(), exit = slideOutVertically { -it } + fadeOut(),
    ) { lastTold[0]?.let { TopAlert(it) } }
}

@Composable
private fun TopAlert(text: String) {
    val shape = RoundedCornerShape(20.dp)
    Row(
        Modifier.widthIn(max = 340.dp).background(Ink.canvas, shape).border(1.5.dp, Ink.sky.copy(alpha = 0.5f), shape)
            .padding(horizontal = 16.dp, vertical = 12.dp).semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite },
        horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically,
    ) {
        Glyph(R.drawable.ic_groups, 22, Ink.sky)
        Label(text, Type.text(15, FontWeight.SemiBold), Modifier.weight(1f, fill = false), align = TextAlign.Start)
    }
}

/** The player tapped an invite's notification, and comes back to a paused run. */
private fun asksInPause(together: Together): Boolean {
    val tapped = together.notifications.tappedInvite
    return together.notifications.endedInvite != null || together.canBeInvited && together.player.gameInvites.any { it.id == tapped }
}

/** Someone nearby first, then a friend's game, then a friend request: a game won't wait. */
private fun question(game: GameModel): Ask? {
    val together = game.together
    val profile = together.profile
    val notifications = together.notifications
    notifications.endedInvite?.let {
        return Ask(it, null, "$it’s invite has ended", "Ask them to invite you again", "OK" to notifications::closeEnded, emptyList(), R.drawable.ic_hourglass_top)
    }
    together.match.pendingInvite?.let {
        return Ask(
            it.hostName, null, "${it.hostName} invites you to play", "${it.mode.title} · ${it.mode.summary}",
            "Join" to game::acceptInvite, listOf("Not Now" to together.center::declineInvite),
        )
    }
    val match = together.match
    if (match.nudge != null) {
        return Ask(
            match.hostName, match.members.firstOrNull()?.avatar, "${match.hostName} is waiting for you", "Get ready to play ${match.mode.title}",
            "I’m Ready" to { together.center.answerNudge(true) }, listOf("Not Now" to { together.center.answerNudge(false) }),
        )
    }
    together.joinAsk?.let {
        return Ask(
            it.name, it.avatar, "${it.name} wants to join your team", if (it.friend) match.mode.title else "From your recent games",
            "Let Them In" to { together.letIn(it) }, listOf("Not Now" to { together.scope.launch { profile.answer(it, yes = false) } }),
        )
    }
    if (together.acceptedInvite == null) together.player.gameInvites.run { firstOrNull { it.id == notifications.tappedInvite } ?: firstOrNull() }?.takeIf { together.canBeInvited }?.let {
        return Ask(
            it.name, it.avatar, "${it.name} invites you to play", if (it.friend == false) "From your recent games" else "Online game",
            "Join" to { game.join(it) }, listOf("Not Now" to { together.scope.launch { profile.answered(it, declined = true) } }),
        )
    }
    together.player.newRequests.firstOrNull()?.let {
        return Ask(
            it.name, it.avatar, "${it.name} wants to be friends", PlayerProfile.formatted(it.id),
            "Accept" to { together.scope.launch { profile.answer(it, accept = true) } },
            listOf("Later" to { profile.putOff(it) }, "Reject" to { together.scope.launch { profile.answer(it, accept = false) } }),
        )
    }
    if (notifications.isOffering && game.runState == RunState.TITLE && together.canBeInvited) {
        return Ask(
            "", null, "Know when friends invite you?", "Get a notification for game invites and friend requests while Stay Low is closed",
            "Turn On" to { notifications.answerOffer(true) }, listOf("Not Now" to { notifications.answerOffer(false) }), R.drawable.ic_notifications,
        )
    }
    return null
}

@Composable
private fun AskPrompt(ask: Ask) = Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
    BackHandler { (ask.others.firstOrNull() ?: ask.yes).second() }
    Dim(0.5f, null)
    Panel(
        Modifier.padding(horizontal = 28.dp).widthIn(max = 380.dp).blockTaps().semantics { liveRegion = LiveRegionMode.Polite },
        padding = PaddingValues(22.dp), spacing = 20,
    ) {
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (ask.icon != null) Glyph(ask.icon, 48, Ink.accentInk, Modifier.padding(bottom = 6.dp)) else AvatarView(ask.avatar, ask.name, 76, Modifier.padding(bottom = 6.dp))
            Label(ask.title, Type.text(21, FontWeight.Bold))
            Label(ask.detail, Type.text(15), color = Ink.mutedText)
        }
        MenuButton(ask.yes.first, ask.yes.second, primary = true)
        if (ask.others.isNotEmpty()) Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            for ((text, action) in ask.others) SmallKey(text, action, Modifier.weight(1f))
        }
    }
}

/** See-through, as the ball can be behind it, and narrow enough to leave Pause clear. */
@Composable
private fun NotePill(note: RunNote) = Row(
    Modifier.widthIn(max = 250.dp).background(Ink.canvas.copy(alpha = 0.55f), CircleShape).border(1.dp, Ink.gem.copy(alpha = 0.5f), CircleShape)
        .padding(start = 4.dp, end = 12.dp, top = 4.dp, bottom = 4.dp).semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite },
    horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically,
) {
    AvatarView(note.avatar, note.name, 24)
    Label(note.text, Type.text(13, FontWeight.SemiBold), Modifier.weight(1f, fill = false), lines = 1)
}

/** Android's own question, whichever switch or prompt led to it. */
@Composable
fun AskAndroidForNotifications(notifications: Notifications) {
    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { notifications.answered() }
    if (Build.VERSION.SDK_INT >= 33 && notifications.asksAndroid) LaunchedEffect(Unit) { launcher.launch(Manifest.permission.POST_NOTIFICATIONS) }
}
