package com.mujassir.staylow.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.Choice
import com.mujassir.staylow.FriendsPart
import com.mujassir.staylow.R
import com.mujassir.staylow.Screen
import com.mujassir.staylow.Sheet
import com.mujassir.staylow.net.PlayerProfile
import com.mujassir.staylow.progression.Notice
import com.mujassir.staylow.progression.NoticeKind
import com.mujassir.staylow.progression.NoticeLog
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

private val InviteColor = Color(0xFF7A3CF0)
private val AskColor = Color(0xFFFF9433)
private val RequestColor = Color(0xFF17A2E6)

/**
 * Home's bell: what waits for an answer, with its buttons, then what happened earlier ([NoticeLog]).
 * The prompts in the middle of the screen ask as before; this is where to find the same things again.
 */
@Composable
fun NotificationsPage(safe: SafeArea) {
    val game = LocalGame.current
    val together = game.together
    val player = together.player
    val notices = game.device.notices.list
    val invites = together.waitingInvites
    val asks = together.waitingAsks
    val requests = if (player.needsProfile) emptyList() else player.received
    val waiting = invites.size + asks.size + requests.size

    LaunchedEffect(player.me?.id) {
        if (!player.needsProfile) together.profile.loadFriends()
    }
    // Unread when the list opened, and what comes while it is open. They keep their dot, though all are read now.
    var fresh by remember { mutableStateOf(emptySet<String>()) }
    LaunchedEffect(game.device.notices.unread) {
        fresh = fresh + notices.filter { !it.read }.map { it.id }
        game.profile.changeNotices { read() }
    }
    // The ages move on while the list is open.
    var now by remember { mutableLongStateOf(game.profile.nowMs) }
    LaunchedEffect(Unit) {
        while (true) {
            delay(60_000)
            now = game.profile.nowMs
        }
    }
    BackHandler { game.open(Screen.HOME) }

    Page("Notifications", safe, tint = TitleTint.GOLD) {
        if (waiting > 0) Section("Waiting for you · $waiting", R.drawable.ic_notifications, ink.flame) {
            invites.forEachIndexed { i, invite ->
                key("game ${invite.id}") {
                    if (i > 0) Rule()
                    Question(
                        invite.name, invite.avatar, R.drawable.ic_play_arrow, InviteColor, "${invite.name} invites you to play",
                        if (invite.friend == false) "From your recent games" else "Online game", free = invite.id !in together.busy,
                        no = "Decline" to { together.act(invite.id) { together.profile.answered(invite, declined = true) } }, yes = "Join" to { game.join(invite) },
                    )
                }
            }
            asks.forEachIndexed { i, ask ->
                key("join ${ask.id}") {
                    if (i > 0 || invites.isNotEmpty()) Rule()
                    Question(
                        ask.name, ask.avatar, R.drawable.ic_person_add, AskColor, "${ask.name} wants to join your team",
                        if (ask.friend) null else "From your recent games", free = ask.id !in together.busy,
                        no = "Not Now" to { together.act(ask.id) { together.profile.answer(ask, yes = false) } }, yes = "Let In" to { together.letIn(ask) },
                    )
                }
            }
            requests.forEachIndexed { i, request ->
                key("friend ${request.id}") {
                    if (i > 0 || invites.isNotEmpty() || asks.isNotEmpty()) Rule()
                    Question(
                        request.name, request.avatar, R.drawable.ic_group, RequestColor, "${request.name} wants to be friends",
                        PlayerProfile.formatted(request.id), free = request.id !in together.busy,
                        no = "Reject" to { together.act(request.id) { together.profile.remove(request.id) } },
                        yes = "Accept" to { together.act(request.id) { together.profile.add(request.id) } },
                        // Report and block are on the Friends pages.
                        more = {
                            together.sheet = Sheet.Menu(request.name, listOf(Choice("See in Friends", R.drawable.ic_group) { game.openFriends(FriendsPart.REQUESTS) }))
                        },
                    )
                }
            }
        }
        if (notices.isNotEmpty()) Section("Earlier", R.drawable.ic_schedule, ink.softText) {
            notices.forEachIndexed { i, notice ->
                key(notice.id) {
                    if (i > 0) Rule()
                    Earlier(notice, notice.id in fresh, now)
                }
            }
        }
        if (waiting == 0 && notices.isEmpty()) {
            Glyph(R.drawable.ic_notifications, 40, ink.mutedText, Modifier.padding(top = 24.dp))
            Label("Nothing new", Type.label(17))
            Label("Game invites, friend requests and your medals show up here.", Type.text(14), Modifier.padding(horizontal = 8.dp), ink.mutedText)
            if (!player.needsProfile) SmallKey("Find Friends", { game.openFriends(FriendsPart.FIND) }, Modifier.fillMaxWidth(), R.drawable.ic_search, primary = true)
        }
    }
}

@Composable
private fun Section(title: String, icon: Int, color: Color, rows: @Composable () -> Unit) =
    GameCard(padding = PaddingValues(start = 16.dp, top = 14.dp, end = 12.dp, bottom = 10.dp), spacing = 8) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            Glyph(icon, 20, color)
            Label(title, Type.label(14), Modifier.semantics { heading() }, color, caps = true)
        }
        rows()
    }

/** Someone's question, with its two answers underneath. */
@Composable
private fun Question(
    name: String, avatar: String?, icon: Int, color: Color, text: String, detail: String?, free: Boolean,
    no: Pair<String, () -> Unit>, yes: Pair<String, () -> Unit>, more: (() -> Unit)? = null,
) {
    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp), horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
        Face(avatar, name, icon, color)
        Words(text, detail, Modifier.weight(1f))
        if (more != null) IconKey(R.drawable.ic_more_horiz, "More for $name", more, width = 44, height = 40)
    }
    Row(Modifier.padding(bottom = 4.dp, end = 4.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        SmallKey(no.first, no.second, Modifier.weight(1f), enabled = free, label = "${no.first} $name")
        SmallKey(yes.first, yes.second, Modifier.weight(1f), primary = true, enabled = free, label = "${yes.first} $name")
    }
}

@Composable
private fun Earlier(notice: Notice, isNew: Boolean, now: Long) {
    val game = LocalGame.current
    val together = game.together
    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp), horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
        Box {
            val (icon, color) = when (notice.kind) {
                NoticeKind.FRIENDS -> R.drawable.ic_group to Color(0xFF12A8A4)
                NoticeKind.MISSED_INVITE -> R.drawable.ic_schedule to Color(0xFF8E9AB5)
                NoticeKind.SEASON_ENDED -> R.drawable.ic_crown to Color(0xFFF2B400)
                NoticeKind.RANK_UP -> R.drawable.ic_shield to Color(0xFF3D4A86)
            }
            if (notice.player != null) Face(notice.avatar, notice.name, icon, color) else Mark(icon, color, 40)
            if (isNew) Box(
                Modifier.align(Alignment.TopStart).offset((-2).dp, (-2).dp).background(Color.White, CircleShape).padding(1.5.dp).size(8.dp)
                    .background(ink.badge, CircleShape).semantics { contentDescription = "New" },
            )
        }
        Words(notice.text, listOfNotNull(NoticeLog.age(notice.at, now), notice.detail).joinToString(" · "), Modifier.weight(1f))
        when (notice.kind) {
            // Only friends can be invited.
            NoticeKind.FRIENDS, NoticeKind.MISSED_INVITE -> together.player.friends.firstOrNull { it.id == notice.player }?.let { friend ->
                val title = if (notice.kind == NoticeKind.FRIENDS) "Invite" else "Invite Back"
                Pill(title, { together.playWith(friend) }, label = "$title, ${friend.shownName}")
            }
            NoticeKind.SEASON_ENDED, NoticeKind.RANK_UP -> Pill("View", { game.openRanks() }, primary = false, label = "View, ${notice.text}")
        }
    }
}

/** The player's picture with what it's about in the corner. */
@Composable
private fun Face(avatar: String?, name: String, icon: Int, color: Color) = Box {
    AvatarView(avatar, name, 40)
    Box(Modifier.align(Alignment.BottomEnd).offset(4.dp, 3.dp).background(Color.White, CircleShape).padding(1.5.dp)) { Mark(icon, color, 18) }
}

@Composable
private fun Mark(icon: Int, color: Color, size: Int) = Box(Modifier.size(size.dp).background(color, CircleShape), contentAlignment = Alignment.Center) {
    Glyph(icon, (size * 0.6f).toInt(), Color.White)
}

@Composable
private fun Words(text: String, detail: String?, modifier: Modifier) = Column(modifier.semantics(mergeDescendants = true) {}) {
    Label(text, Type.text(16, FontWeight.SemiBold), align = TextAlign.Start)
    if (!detail.isNullOrEmpty()) Label(detail, Type.text(13), color = ink.mutedText, align = TextAlign.Start, lines = 1)
}
