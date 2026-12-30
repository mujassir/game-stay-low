package com.mujassir.staylow.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.Choice
import com.mujassir.staylow.FriendsPart
import com.mujassir.staylow.GameModel
import com.mujassir.staylow.R
import com.mujassir.staylow.SafetyPerson
import com.mujassir.staylow.Sheet
import com.mujassir.staylow.Together
import com.mujassir.staylow.net.Found
import com.mujassir.staylow.net.Friend
import com.mujassir.staylow.net.MyProfile
import com.mujassir.staylow.net.Person
import com.mujassir.staylow.net.PlayerProfile
import com.mujassir.staylow.net.Relation
import com.mujassir.staylow.net.RelayFailure
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

internal val blockedRed = Color(.80f, .16f, .24f)

/** Friends and recent players. "…" at the top right opens the rest. */
@Composable
fun FriendsPage(safe: SafeArea) {
    val game = LocalGame.current
    val together = game.together
    val player = together.player
    var part by remember(game.friendsPart) { mutableStateOf(game.friendsPart) }
    var reload by remember { mutableIntStateOf(0) }
    LaunchedEffect(player.me?.id, reload) {
        if (together.profile.state.value.me == null) together.profile.load()
        together.profile.loadAll()
        // Keeps the green dots right.
        while (true) {
            delay(ONLINE_MS)
            together.profile.refresh()
        }
    }
    fun back() {
        if (part == game.friendsPart) game.open(game.friendsReturn) else part = FriendsPart.FRIENDS
    }
    BackHandler(onBack = ::back)
    Page(
        part.title, safe, ::back, if (part == game.friendsPart) "Back" else "Back to Friends", TitleTint.ORANGE,
        corner = if (part != FriendsPart.FRIENDS || player.needsProfile) null else ({ PartsMenu(together, player.received.size, { part = it }) { reload++ } }),
    ) {
        if (player.needsProfile) {
            Empty("Make a player profile to add friends and play online.")
            SmallKey("Make a Profile", { together.sheet = Sheet.MakeProfile() }, Modifier.fillMaxWidth(), R.drawable.ic_person_add, primary = true)
        } else when (part) {
            FriendsPart.FRIENDS -> {
                FriendsList(together) { part = FriendsPart.FIND }
                val recent = player.recentStrangers
                if (recent.isNotEmpty()) People("Recently played", R.drawable.ic_schedule, ink.gold, recent, { ago(it.played) }, onOpen = { together.sheet = Sheet.Player(it) }) {
                    RelationButton(together, it)
                    SafetyMenu(together, SafetyPerson(it.id, it.name), it.id !in together.busy, profile = it)
                }
            }
            FriendsPart.FIND -> Search(together)
            FriendsPart.REQUESTS -> Requests(together)
            FriendsPart.BLOCKED -> when {
                player.blocked.isNotEmpty() -> People("Blocked players", R.drawable.ic_back_hand, blockedRed, player.blocked, { null }) {
                    Act(together, "Unblock", it.id, primary = false) { together.profile.unblock(it.id) }
                }
                player.friendsLoaded -> Empty("You haven’t blocked anyone. To block a player, tap … next to their name.")
                else -> Spinner(Modifier.padding(top = 40.dp), 28)
            }
        }
        ProfileProblem(together)
    }
}

@Composable
private fun PartsMenu(together: Together, waiting: Int, open: (FriendsPart) -> Unit, refresh: () -> Unit) = Box {
    IconKey(R.drawable.ic_more_horiz, if (waiting > 0) "More, ${count(waiting, "friend request")}" else "More", {
        together.sheet = Sheet.Menu(
            "Friends",
            listOf(
                Choice("Find Players", R.drawable.ic_search) { open(FriendsPart.FIND) },
                Choice(if (waiting > 0) "Friend Requests ($waiting)" else "Friend Requests", R.drawable.ic_mail) { open(FriendsPart.REQUESTS) },
                Choice("Blocked Players", R.drawable.ic_back_hand) { open(FriendsPart.BLOCKED) },
                Choice("Refresh", R.drawable.ic_replay, action = refresh),
            ),
        )
    })
    Badge(waiting, Modifier.align(Alignment.TopEnd).offset(6.dp, (-6).dp))
}

@Composable
private fun FriendsList(together: Together, onFind: () -> Unit) {
    val player = together.player
    if (player.friends.isNotEmpty()) {
        People("Your friends", R.drawable.ic_group, ink.accentInk, player.friends, { friend -> friend.name.takeIf { friend.nickname != null } }, onOpen = { together.sheet = Sheet.Player(it) }) { friend ->
            if (friend.pinned) Glyph(R.drawable.ic_keep, 18, ink.mutedText, label = "Pinned")
            SafetyMenu(
                together, SafetyPerson(friend.id, friend.shownName), friend.id !in together.busy, profile = friend,
                first = listOf(
                    Choice("Play Together", R.drawable.ic_play_arrow) { together.playWith(friend) },
                    Choice(if (friend.pinned) "Unpin" else "Pin to Top", if (friend.pinned) R.drawable.ic_keep_off else R.drawable.ic_keep) {
                        together.act(friend.id) { together.profile.edit(friend.id, pinned = !friend.pinned) }
                    },
                    Choice("Nickname", R.drawable.ic_edit) { together.sheet = Sheet.Nickname(friend) },
                    Choice("Remove Friend", R.drawable.ic_person_remove, isDanger = true) { together.sheet = Sheet.RemoveFriend(friend) },
                ),
            )
        }
    } else if (player.friendsLoaded) {
        Empty("No friends yet. Find players by name, or swap player IDs with a friend.")
        SmallKey("Find Players", onFind, Modifier.fillMaxWidth(), R.drawable.ic_search, primary = true)
    } else if (player.problem == null) {
        Spinner(Modifier.padding(top = 40.dp), 28)
    }
}

@Composable
private fun Requests(together: Together) {
    val player = together.player
    val none: (Friend) -> String? = { null }
    if (player.received.isNotEmpty()) People("Friend requests", R.drawable.ic_mail, ink.flame, player.received, none, below = { AnswerKeys(together, it) }) {
        SafetyMenu(together, SafetyPerson(it.id, it.name), it.id !in together.busy)
    }
    if (player.sent.isNotEmpty()) People("Waiting for an answer", R.drawable.ic_hourglass_top, ink.softText, player.sent, none) {
        Act(together, "Cancel", it.id, primary = false) { together.profile.remove(it.id) }
    }
    if (player.friendsLoaded && player.received.isEmpty() && player.sent.isEmpty()) Empty("No friend requests right now.")
}

@Composable
private fun AnswerKeys(together: Together, friend: Friend) {
    val free = friend.id !in together.busy
    Row(Modifier.padding(bottom = 4.dp, end = 4.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        SmallKey("Reject", { together.act(friend.id) { together.profile.remove(friend.id) } }, Modifier.weight(1f), enabled = free)
        SmallKey("Accept", { together.act(friend.id) { together.profile.add(friend.id) } }, Modifier.weight(1f), primary = true, enabled = free)
    }
}

@Composable
private fun Search(together: Together) {
    var query by remember { mutableStateOf("") }
    var found by remember { mutableStateOf<List<Found>?>(null) }
    var problem by remember { mutableStateOf<String?>(null) }
    var searching by remember { mutableStateOf(false) }
    val wanted = query.trim()
    LaunchedEffect(wanted) {
        problem = null
        found = null
        searching = wanted.length >= 2
        if (!searching) return@LaunchedEffect
        // A moment after the last letter, so typing a name is one search.
        delay(400)
        try {
            if (together.profile.state.value.me == null) together.profile.load()
            found = together.profile.search(wanted)
        } catch (e: RelayFailure) {
            problem = e.message
        }
        searching = false
    }
    val focus = remember { FocusRequester() }
    LaunchedEffect(Unit) { focus.requestFocus() }
    TintedCard {
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
            Glyph(R.drawable.ic_search, 22, ink.mutedText)
            GameField(
                query, { query = it.take(40) }, "Name or player ID", Modifier.weight(1f).focusRequester(focus), "Name or player ID",
                KeyboardCapitalization.None, ImeAction.Search,
            )
            if (searching) Spinner() else if (query.isNotEmpty()) IconTap(R.drawable.ic_close, "Clear search", { query = "" }, tint = ink.mutedText)
        }
        problem?.let { CardText(it) }
        val shown = found?.filter { player -> together.player.blocked.none { it.id == player.id } } ?: return@TintedCard
        if (shown.isEmpty()) CardText("No players found. Names can hide from search; a player ID always works.")
        for (player in shown) key(player.id) {
            Rule()
            PersonRow(player, null, null) { RelationButton(together, player) }
        }
    }
}

/** Add, Accept, or how things stand. The friends list knows better than an older answer. */
@Composable
private fun RelationButton(together: Together, person: Found) {
    val player = together.player
    val relation = if (player.friendsLoaded) player.people.firstOrNull { it.id == person.id }?.state ?: Relation.NONE else person.relation
    when (relation) {
        Relation.NONE -> Act(together, "Add", person.id) { together.profile.add(person.id) }
        Relation.RECEIVED -> Act(together, "Accept", person.id) { together.profile.add(person.id) }
        Relation.SENT -> Tag("Asked")
        Relation.FRIENDS -> Tag("Friends")
    }
}

@Composable
private fun Act(together: Together, text: String, id: String, primary: Boolean = true, work: suspend () -> Unit) =
    Pill(text, { together.act(id, work) }, primary, enabled = id !in together.busy)

@Composable
private fun <P : Person> People(title: String, icon: Int, color: Color, people: List<P>, detail: (P) -> String?, onOpen: ((P) -> Unit)? = null, below: @Composable (P) -> Unit = {}, trailing: @Composable RowScope.(P) -> Unit) =
    TintedCard {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            Glyph(icon, 20, color)
            Label(title, Type.label(14), Modifier.semantics { heading() }, color, caps = true)
        }
        people.forEachIndexed { i, person ->
            key(person.id) {
                if (i > 0) Rule()
                PersonRow(person, detail(person), onOpen?.let { { it(person) } }) { trailing(person) }
                below(person)
            }
        }
    }

@Composable
private fun TintedCard(content: @Composable () -> Unit) =
    GameCard(padding = PaddingValues(start = 16.dp, top = 14.dp, end = 12.dp, bottom = 10.dp), spacing = 8) { content() }

/** [onOpen]: a tap on the picture or the name shows their profile. */
@Composable
private fun PersonRow(person: Person, detail: String?, onOpen: (() -> Unit)?, trailing: @Composable RowScope.() -> Unit) = Row(
    Modifier.fillMaxWidth().heightIn(min = 48.dp), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically,
) {
    val isOnline = person.online == true
    Row(
        Modifier.weight(1f).heightIn(min = 48.dp).opensProfile(onOpen).online(isOnline), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically,
    ) {
        AvatarView(person.avatar, person.shownName, 36, isOnline = isOnline)
        Column {
            Label(person.shownName, Type.text(17, FontWeight.SemiBold), align = TextAlign.Start, lines = 1)
            Label(listOfNotNull(detail, PlayerProfile.formatted(person.id)).joinToString(" · "), Type.text(13), color = ink.mutedText, align = TextAlign.Start, lines = 1)
        }
    }
    trailing()
}

@Composable
private fun Empty(text: String) = Label(text, Type.text(15), Modifier.padding(horizontal = 8.dp, vertical = 12.dp), ink.softText)

@Composable
private fun ProfileProblem(together: Together) {
    val problem = together.player.problem ?: return
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Label(problem, Type.text(14), Modifier.weight(1f), ink.mutedText, TextAlign.Start)
        TextLink("Try again", {
            together.scope.launch {
                together.profile.load()
                together.profile.loadAll()
            }
        }, color = ink.text)
    }
}

/** "2 hr ago". */
fun ago(played: Double): String {
    val minutes = ((System.currentTimeMillis() - played) / 60_000).toLong().coerceAtLeast(0)
    return when {
        minutes < 1 -> "now"
        minutes < 60 -> "$minutes min ago"
        minutes < 24 * 60 -> "${minutes / 60} hr ago"
        minutes < 48 * 60 -> "yesterday"
        else -> "${minutes / (24 * 60)} days ago"
    }
}

// MARK: - The player's card in Settings

@Composable
fun PlayerCard(game: GameModel) {
    val together = game.together
    val player = together.player
    LaunchedEffect(Unit) {
        together.profile.load()
        together.profile.loadFriends()
    }
    GameCard(spacing = 14, padding = PaddingValues(16.dp)) {
        val me = player.me
        if (player.needsProfile) {
            CardText(
                if (player.isDeleted) "You deleted your profile. Make a new one to have a player ID and friends."
                else "Make a profile to have a player ID, add friends and play online.",
            )
            SmallKey("Make a Profile", { together.sheet = Sheet.MakeProfile() }, Modifier.fillMaxWidth(), R.drawable.ic_person_add, primary = true)
            return@GameCard
        }
        if (me != null) MyCard(together, me) else if (player.problem == null) Spinner(Modifier.align(Alignment.CenterHorizontally))
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            val waiting = player.received.size
            Box(Modifier.weight(1f)) {
                SmallKey(
                    "Friends", { game.openFriends() }, Modifier.fillMaxWidth(), R.drawable.ic_group, primary = true,
                    label = if (waiting > 0) "Friends, ${count(waiting, "request")} waiting" else "Friends",
                )
                Badge(waiting, Modifier.align(Alignment.TopEnd).offset(4.dp, (-6).dp))
            }
            // The share sheet has Copy too.
            if (me != null) SmallKey("Share ID", {
                together.share("Add me on Stay Low! My player ID is ${PlayerProfile.formatted(me.id)}. In the game, open Play with Friends (Arcade in older versions), tap … and Find Players.")
            }, Modifier.weight(1f), R.drawable.ic_share, label = "Share player ID")
        }
        ProfileProblem(together)
    }
}

@Composable
private fun MyCard(together: Together, me: MyProfile) {
    Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
        AvatarView(me.avatar, me.name, 50)
        Column(Modifier.weight(1f)) {
            Label(me.name, Type.text(19, FontWeight.Bold), align = TextAlign.Start, lines = 1)
            SelectionContainer {
                Label(PlayerProfile.formatted(me.id), Type.text(15, FontWeight.SemiBold), Modifier.semantics { contentDescription = "Player ID " + me.id.toList().joinToString(" ") }, ink.mutedText)
            }
        }
        val source = remember { MutableInteractionSource() }
        Box(
            Modifier.size(48.dp).press(source) { together.sheet = Sheet.EditPlayer }.semantics { contentDescription = "Edit player" }.padding(2.dp)
                .background(ink.gem.copy(alpha = 0.12f), CircleShape),
            contentAlignment = Alignment.Center,
        ) { Glyph(R.drawable.ic_edit, 22, ink.gem) }
    }
    if (me.nameRefused) CardText("That name isn’t allowed, so other players see “${me.name}”. Tap the pencil to pick another.")
}
