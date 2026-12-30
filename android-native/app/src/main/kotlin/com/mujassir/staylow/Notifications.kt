package com.mujassir.staylow

import android.content.Context
import android.content.Intent
import android.os.Build
import android.provider.Settings
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.app.NotificationManagerCompat
import com.mujassir.staylow.device.HeartsAlarm
import com.mujassir.staylow.device.PushAddress
import com.mujassir.staylow.engine.RunState
import com.mujassir.staylow.net.PlayerName
import com.mujassir.staylow.net.PlayerProfile
import com.mujassir.staylow.net.RelayFailure
import com.mujassir.staylow.progression.NotifyKind
import com.mujassir.staylow.progression.NotifyState
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch

/**
 * Notifications while Stay Low is closed: game invites and friend requests, pushed by the relay
 * (Server/relay/src/push.ts), and full hearts, set on this phone. An open game shows its own prompts
 * instead. Which ones to get belongs to this phone and isn't synced.
 */
@Stable
class Notifications(
    private val game: GameModel,
    private val context: Context,
    private val scope: CoroutineScope,
    private val profile: PlayerProfile,
    /** Null in a build without Firebase: hearts only. */
    private val push: PushAddress?,
) {
    private val saved get() = game.profile.device.notify
    private fun change(edit: NotifyState.() -> NotifyState) = game.profile.changeNotify(edit)

    /** Android's word on it. Before Android 13 it allows them from the start. */
    var isAllowed by mutableStateOf(allowedNow())
        private set
    private fun allowedNow() = NotificationManagerCompat.from(context).areNotificationsEnabled()

    /** Android hasn't asked yet. After its question, only its settings can allow them. */
    private val canAsk get() = !isAllowed && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU && !saved.asked
    val isRefused get() = !isAllowed && !canAsk

    /** Show Android's question now. */
    var asksAndroid by mutableStateOf(false)
        private set

    /** "Know when friends invite you?" waits to be asked, before Android asks its own question. */
    var isOffering by mutableStateOf(false)
        private set

    /** Whose invite the player tapped in a notification: asked first, over a paused run too. */
    var tappedInvite by mutableStateOf<String?>(null)
        private set

    /** The name of someone whose invite was over by the time it was tapped. */
    var endedInvite by mutableStateOf<String?>(null)
        private set
    private var opening: Job? = null

    /** The switches in Settings. Only players with a profile can be invited. */
    val kinds get() = NotifyKind.entries.filter { it == NotifyKind.HEARTS || push != null && !game.together.player.needsProfile }

    // Newest wins, one at a time.
    private val syncs = Channel<Unit>(Channel.CONFLATED)
    private var heartsAt: Long? = null

    init {
        if (push != null) {
            scope.launch { for (sync in syncs) sendAddress(push) }
            scope.launch { profile.state.map { it.me?.id to it.needsProfile }.distinctUntilChanged().collect { syncs.trySend(Unit) } }
            scope.launch { push.changes.collect { syncs.trySend(Unit) } }
        }
    }

    // MARK: - Permission and choices

    fun isOn(kind: NotifyKind) = isAllowed && game.device.notify.wants(kind)

    /** A switch in Settings, or the offer when hearts run out. */
    fun set(kind: NotifyKind, on: Boolean) {
        change { with(kind, on) }
        if (on && !isAllowed) allow() else changed()
    }

    private fun allow() {
        if (canAsk) asksAndroid = true else context.startActivity(
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
    }

    /** Android's question was answered. */
    fun answered() {
        asksAndroid = false
        change { copy(asked = true) }
        refresh()
    }

    private fun refresh() {
        isAllowed = allowedNow()
        changed()
    }

    private fun changed() {
        planHearts()
        syncs.trySend(Unit)
    }

    /** The player may have changed it in Android's settings. The game shows what still waits. */
    fun enterForeground() {
        HeartsAlarm.isGameOpen = true
        NotificationManagerCompat.from(context).cancelAll()
        refresh()
    }

    fun enterBackground() {
        HeartsAlarm.isGameOpen = false
    }

    // MARK: - The offer

    /** The player added a friend or asked one into a game: a good moment to ask. */
    fun offer() {
        if (push != null && canAsk && saved.mayOffer(game.profile.nowMs)) isOffering = true
    }

    fun answerOffer(yes: Boolean) {
        isOffering = false
        change { copy(offers = offers + 1, offeredAt = game.profile.nowMs) }
        if (yes) allow()
    }

    // MARK: - The relay

    /**
     * Tells the relay where to reach this phone and about what, or that it shouldn't any more. Quiet:
     * what failed is sent the next time the game opens.
     */
    private suspend fun sendAddress(push: PushAddress) {
        val state = profile.state.value
        val me = state.me
        if (me == null || state.needsProfile) {
            // A deleted profile took its phones along.
            change { copy(sent = null) }
            return
        }
        try {
            if (NotifyKind.entries.any { it != NotifyKind.HEARTS && isOn(it) }) {
                val token = push.token() ?: return
                val target = PlayerProfile.PushTarget(token, isOn(NotifyKind.INVITES), isOn(NotifyKind.FRIENDS), isOn(NotifyKind.STRANGERS))
                val sending = "${BuildConfig.RELAY_URL} ${me.id} $target"
                val now = game.profile.nowMs
                // Again after a week, so the relay knows the phone still has the game.
                if (saved.sent == sending && now - saved.sentAt in 0 until SEND_AGAIN_MS) return
                profile.setPush(target)
                change { copy(sent = sending, sentAt = now) }
            } else if (saved.sent != null) {
                profile.setPush(null)
                change { copy(sent = null) }
            }
        } catch (_: RelayFailure) {
            // Next time.
        }
    }

    /** Another player takes over: the phone hears of theirs only, and gets this one's back when they play again. */
    fun close() {
        HeartsAlarm.set(context, null)
        if (saved.sent == null) return
        change { copy(sent = null) }
        // Outlives this player's own work.
        MainScope().launch {
            try {
                profile.setPush(null)
            } catch (_: RelayFailure) {
                // The relay moves the phone's address to whoever plays next anyway.
            }
        }
    }

    // MARK: - Hearts

    /** Called whenever the player's data changes. */
    fun planHearts() {
        val at = if (isOn(NotifyKind.HEARTS)) game.profile.hearts.fullAt(game.profile.nowMs) else null
        if (at == heartsAt) return
        heartsAt = at
        HeartsAlarm.set(context, at)
    }

    // MARK: - A tapped notification

    /** Any app can open ours with these, so they only lead to a page or a question. */
    fun open(kind: String?, player: String?, name: String?) {
        val id = PlayerProfile.cleanId(player ?: return) ?: return
        opening?.cancel()
        endedInvite = null
        when (kind) {
            // It asks its question as usual, if it still stands.
            "invite" -> {
                tappedInvite = id
                opening = scope.launch {
                    repeat(TRIES) {
                        if (profile.checkWaiting()) {
                            if (profile.state.value.gameInvites.none { it.id == id }) endedInvite = PlayerName.shown(PlayerName.cut(name.orEmpty()))
                            return@launch
                        }
                        delay(1_000)
                    }
                }
            }
            // The list has the request with its buttons, and the new friend with Invite.
            "request", "accepted" -> if (game.runState == RunState.TITLE && game.tutorial == null && game.together.canBeInvited) game.open(Screen.NOTIFICATIONS)
        }
    }

    fun closeEnded() {
        endedInvite = null
    }

    private companion object {
        const val SEND_AGAIN_MS = 7 * 24 * 60 * 60 * 1000L
        const val TRIES = 5
    }
}
