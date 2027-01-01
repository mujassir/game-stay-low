package com.mujassir.staylow.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.zIndex
import com.mujassir.staylow.Choice
import com.mujassir.staylow.FriendsPart
import com.mujassir.staylow.GameModel
import com.mujassir.staylow.R
import com.mujassir.staylow.SafetyPerson
import com.mujassir.staylow.Screen
import com.mujassir.staylow.Sheet
import com.mujassir.staylow.Together
import com.mujassir.staylow.engine.MatchMode
import com.mujassir.staylow.engine.MatchRules
import com.mujassir.staylow.engine.ModeGroup
import com.mujassir.staylow.net.Found
import com.mujassir.staylow.net.Friend
import com.mujassir.staylow.net.InviteCode
import com.mujassir.staylow.net.MatchPhase
import com.mujassir.staylow.net.MatchState
import com.mujassir.staylow.net.Person
import com.mujassir.staylow.net.PlayerProfile
import com.mujassir.staylow.net.ProfileState
import com.mujassir.staylow.net.TeamState
import com.mujassir.staylow.net.andList
import com.mujassir.staylow.net.team
import kotlinx.coroutines.delay

/** How often the green dots are looked up again. */
const val ONLINE_MS = 15_000L

private enum class PlayersTab(val title: String) { FRIENDS("Friends"), RECENT("Recently Played") }

/**
 * Home → Play with Friends: everyone to play with. + on a player makes an online
 * game with them in it, on its own card above the list. Also where a player
 * out of an online match waits: then only that card, as nobody can join until the match is over.
 */
@Composable
fun ArcadePage(safe: SafeArea) {
    val game = LocalGame.current
    val together = game.together
    val match = together.match
    val player = together.player
    val lobby = match.inMatchLobby
    LaunchedEffect(player.me?.id) {
        val profile = together.profile
        if (profile.state.value.me == null) profile.load()
        // Nothing here works without a profile, but Not Now still leads to Play Offline.
        val now = together.center.state.value
        if (profile.state.value.needsProfile && together.sheet == null && !now.inTeam && !now.isInMatch) together.online {}
        profile.loadAll()
        // Keeps the green dots right.
        while (true) {
            delay(ONLINE_MS)
            profile.refresh()
        }
    }
    // Who's a friend already, for the menus: again when someone joins.
    LaunchedEffect(match.profileIds) { if (match.profileIds.isNotEmpty()) together.profile.loadFriends() }

    // Leaving mid-match stays here, for another game.
    val back = { together.keepingTeam { game.open(if (lobby) Screen.ARCADE else Screen.HOME) } }
    BackHandler(lobby, back)
    Page("Play with Friends", safe, back, tint = TitleTint.ORANGE, corner = if (lobby) null else ({ ArcadeMenu(game) }), middle = { PlayerId(player) }) {
        if (lobby) {
            TeamCard(together, match)
            return@Page
        }
        val problem = match.problem
        if (match.inTeam) {
            TeamCard(together, match)
        } else {
            match.linkInvite?.let { LinkCard(together, it) }
            if (problem != null) ProblemCard(problem, together.center::dismissProblem)
            if (!match.isInMatch) Bench(player, together.photos.photo, together::shareCode)
        }
        PlayersCard(game, match, player)
        // Few players to tap: a code reaches everyone else.
        val offersCode = !match.inTeam && !match.isInMatch && (player.needsProfile || player.friendsLoaded) &&
            player.friends.size + player.recentStrangers.size < MatchRules.MAX_PLAYERS
        if (offersCode) ShareCodeKey(together)
    }
}

/** Between Back and the menu, for a friend to type in Find Players. A long press copies it. */
@Composable
private fun PlayerId(player: ProfileState) {
    val id = player.me?.id?.takeIf { !player.needsProfile } ?: return
    Column(horizontalAlignment = Alignment.CenterHorizontally) {
        Label("Player ID", Type.text(12, FontWeight.SemiBold), Modifier.clearAndSetSemantics {}, ink.mutedText, lines = 1)
        SelectionContainer {
            Label(
                PlayerProfile.formatted(id), Type.label(17).copy(letterSpacing = 0.6.sp),
                Modifier.semantics { contentDescription = "Player ID " + id.toList().joinToString(" ") }, lines = 1,
            )
        }
    }
}

/** You and three empty places: tapping one makes a game and shares its code. */
@Composable
private fun Bench(player: ProfileState, photo: ImageBitmap?, onAdd: () -> Unit) = Row(
    Modifier.fillMaxWidth().menuBox(ink.team, ink.teamEdge, 22, 7, 0.25f).padding(start = 12.dp, end = 12.dp, top = 13.dp, bottom = 17.dp),
    horizontalArrangement = Arrangement.spacedBy(8.dp),
) {
    BenchPlace("You", Modifier.weight(1f).clearAndSetSemantics { contentDescription = "You" }) {
        AvatarView(player.me?.avatar, player.me?.name ?: "You", 54, Modifier.border(2.5.dp, Color.White, CircleShape), photo = photo)
    }
    repeat(3) { place ->
        val source = remember { MutableInteractionSource() }
        val spoken = if (place > 0) Modifier.clearAndSetSemantics {} else Modifier.clearAndSetSemantics {
            contentDescription = "Add a player"
            role = Role.Button
            onClick("Make an online game and share its code") { onAdd(); true }
        }
        BenchPlace("Add", Modifier.weight(1f).press(source, action = onAdd).then(spoken)) {
            Box(
                Modifier.size(54.dp).drawBehind {
                    drawCircle(Color.White.copy(alpha = 0.3f))
                    drawCircle(
                        Color.White, size.width / 2 - 1.5.dp.toPx(),
                        style = Stroke(2.5.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(6.dp.toPx(), 5.dp.toPx()))),
                    )
                },
                contentAlignment = Alignment.Center,
            ) { Glyph(R.drawable.ic_add, 30, HomeInk) }
        }
    }
}

@Composable
private fun BenchPlace(name: String, modifier: Modifier, face: @Composable () -> Unit) = Column(modifier, horizontalAlignment = Alignment.CenterHorizontally) {
    face()
    Spacer(Modifier.offset(y = (-7).dp).zIndex(-1f).widthIn(max = 74.dp).fillMaxWidth().height(17.dp).drawBehind { plate(Color(0xFFEAF6FF), Color(0xFF6FA9CF)) })
    Label(name, Type.label(14), Modifier, ink.text, lines = 1)
}

@Composable
private fun ShareCodeKey(together: Together) = RaisedKey(
    together::shareCode, Modifier.fillMaxWidth().heightIn(min = 42.dp), ink.accent, ink.accentEdge, radius = 15, depth = 5, label = "Share Game Code",
) {
    Row(Modifier.padding(horizontal = 12.dp), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
        Glyph(R.drawable.ic_share, 18, ink.onAccent)
        Label("Share Game Code", Type.display(14), Modifier.weight(1f, fill = false), ink.onAccent, shrinkTo = 0.7f, caps = true)
    }
}

/** "…" on Play with Friends, with a red count while friend requests wait. */
@Composable
private fun ArcadeMenu(game: GameModel) = Box {
    val together = game.together
    val waiting = together.player.received.size
    IconKey(R.drawable.ic_more_horiz, if (waiting > 0) "More, ${count(waiting, "friend request")}" else "More", {
        together.sheet = Sheet.Menu(
            "Play with Friends",
            listOf(
                Choice("Join with Code", R.drawable.ic_keyboard) { together.leavingFirst(together::enterCode) },
                Choice("Share Game Code", R.drawable.ic_share, action = together::shareCode),
                Choice("Find Players", R.drawable.ic_search) { game.openFriends(FriendsPart.FIND) },
                Choice("All Friends", R.drawable.ic_group) { game.openFriends() },
                Choice(if (waiting > 0) "Friend Requests ($waiting)" else "Friend Requests", R.drawable.ic_mail) { game.openFriends(FriendsPart.REQUESTS) },
                Choice("Blocked Players", R.drawable.ic_back_hand) { game.openFriends(FriendsPart.BLOCKED) },
                Choice("Play Offline (Nearby)", R.drawable.ic_mobile_sound) { together.leavingFirst { game.open(Screen.MULTIPLAYER) } },
            ),
        )
    })
    Badge(waiting, Modifier.align(Alignment.TopEnd).offset(6.dp, (-6).dp))
}

// MARK: - Players

@Composable
private fun PlayersCard(game: GameModel, match: MatchState, player: ProfileState) = GameCard(padding = PaddingValues(horizontal = 16.dp, vertical = 12.dp), spacing = 8) {
    val together = game.together
    val friends = player.friends
    val recent = player.recentStrangers
    // The one tapped; until then whichever has players.
    var picked by remember { mutableStateOf<PlayersTab?>(null) }
    val tab = picked ?: if (player.friendsLoaded && friends.isEmpty() && recent.isNotEmpty()) PlayersTab.RECENT else PlayersTab.FRIENDS
    Row(Modifier.fillMaxWidth().padding(bottom = 4.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        for (choice in PlayersTab.entries) {
            val size = if (choice == PlayersTab.FRIENDS) friends.size else recent.size
            // Recently Played is the longer one.
            TabKey(choice.title, size.takeIf { player.friendsLoaded && !player.needsProfile }, tab == choice, if (choice == PlayersTab.FRIENDS) 2f else 3f) { picked = choice }
        }
    }
    when {
        player.needsProfile -> Nobody("Make a player profile to play with friends.", "Make a Profile", R.drawable.ic_person_add) { together.online {} }
        tab == PlayersTab.FRIENDS && friends.isNotEmpty() -> friends.forEachIndexed { i, friend ->
            key(friend.id) {
                if (i > 0) Rule()
                FriendRow(together, match, friend)
            }
        }
        tab == PlayersTab.RECENT && recent.isNotEmpty() -> recent.forEachIndexed { i, person ->
            key(person.id) {
                if (i > 0) Rule()
                RecentRow(together, match, person)
            }
        }
        player.friendsLoaded && tab == PlayersTab.FRIENDS ->
            Nobody("No friends yet. Add some to play together.", "Find Players", R.drawable.ic_search) { game.openFriends(FriendsPart.FIND) }
        player.friendsLoaded -> Label("Players from your online games show up here.", Type.text(15), Modifier.fillMaxWidth().padding(vertical = 16.dp), ink.mutedText)
        player.problem != null -> Nobody("Couldn’t load your friends.", "Open Friends", R.drawable.ic_group) { game.openFriends() }
        else -> Spinner(Modifier.align(Alignment.CenterHorizontally).padding(12.dp), 28)
    }
}

/** How many are on a tab; never more than "10+". */
internal fun tabCount(size: Int): String = if (size > 10) "10+" else "$size"

@Composable
private fun RowScope.TabKey(title: String, size: Int?, isOpen: Boolean, share: Float, onOpen: () -> Unit) {
    val source = remember { MutableInteractionSource() }
    Row(
        Modifier.weight(share).heightIn(min = 48.dp).press(source, action = onOpen)
            .menuBox(if (isOpen) ink.accent else ink.key, if (isOpen) ink.accentEdge else ink.keyEdge, 14, 4)
            .semantics { selected = isOpen }.padding(start = 10.dp, end = 10.dp, bottom = 4.dp),
        horizontalArrangement = Arrangement.spacedBy(5.dp, Alignment.CenterHorizontally), verticalAlignment = Alignment.CenterVertically,
    ) {
        Label(title, Type.label(14), Modifier.weight(1f, fill = false), MenuText, shrinkTo = 0.7f)
        if (size != null) {
            Label(
                tabCount(size), Type.label(11),
                Modifier.background(MenuText.copy(alpha = 0.14f), CircleShape).padding(horizontal = 7.dp, vertical = 2.dp),
                MenuText, lines = 1,
            )
        }
    }
}

@Composable
private fun Nobody(text: String, button: String, icon: Int, action: () -> Unit) {
    Label(text, Type.text(15), Modifier.fillMaxWidth().padding(vertical = 6.dp), ink.mutedText)
    SmallKey(button, action, Modifier.fillMaxWidth(), icon)
}

@Composable
private fun PlayerRow(content: @Composable RowScope.() -> Unit) = Row(
    Modifier.fillMaxWidth().heightIn(min = 52.dp), horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically, content = content,
)

/** The picture and the name: a tap shows their profile. */
@Composable
private fun RowScope.ProfileTap(together: Together, person: Person, content: @Composable RowScope.() -> Unit) = Row(
    Modifier.weight(1f).heightIn(min = 52.dp).opensProfile { together.sheet = Sheet.Player(person) }.online(person.online == true),
    horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically, content = content,
)

@Composable
private fun FriendRow(together: Together, match: MatchState, friend: Friend) = PlayerRow {
    ProfileTap(together, friend) {
        AvatarView(friend.avatar, friend.shownName, 40, isOnline = friend.online == true)
        Label(friend.shownName, Type.text(17, FontWeight.SemiBold), align = TextAlign.Start, lines = 1)
    }
    AddKey(together, match, friend)
}

/** + asks them into the game, as with a friend; "…" has Add Friend, Report and Block. */
@Composable
private fun RecentRow(together: Together, match: MatchState, person: Found) = PlayerRow {
    ProfileTap(together, person) {
        AvatarView(person.avatar, person.name, 40, isOnline = person.online == true)
        Column {
            Label(person.name, Type.text(17, FontWeight.SemiBold), align = TextAlign.Start, lines = 1)
            Label(ago(person.played), Type.text(13), color = ink.mutedText, align = TextAlign.Start, lines = 1)
        }
    }
    AddKey(together, match, person)
    SafetyMenu(together, SafetyPerson(person.id, person.name), person.id !in together.busy, profile = person)
}

/** Someone in a team already, while we're in none: ask to join them. */
@Composable
private fun AddKey(together: Together, match: MatchState, person: Person) {
    val team = person.team
    if (team == null || match.inTeam || match.isInMatch) PlusKey(together, match, person) else JoinKey(together, person, team)
}

/** The group with a + asks, the hourglass waits (and takes it back), and a lock shows a full team. */
@Composable
private fun JoinKey(together: Together, person: Person, team: TeamState) {
    val asking = together.player.asking?.takeIf { it.id == person.id }
    val name = person.shownName
    val isFull = asking == null && team == TeamState.FULL
    val source = remember { MutableInteractionSource() }
    Box(
        Modifier.size(48.dp).press(source, !isFull) { if (asking == null) together.askToJoin(person) else together.stopAsking() }.semantics {
            contentDescription = when {
                isFull -> "$name’s team is full"
                asking == null -> "Ask to join $name’s team"
                else -> "Asked to join $name’s team. Take it back"
            }
            if (asking?.waitsForMatch ?: (team == TeamState.PLAYING)) stateDescription = "In a match"
        },
        contentAlignment = Alignment.Center,
    ) {
        val face = if (isFull) KeyColor.off else if (asking == null) KeyColor.missions else KeyColor.arcade
        FaceKey(face, if (asking == null) R.drawable.ic_groups else R.drawable.ic_hourglass_top, if (isFull) Color(0xFF4F566B) else Color.White)
        if (asking == null) {
            Box(Modifier.align(Alignment.TopEnd).size(18.dp).background(Color.White, CircleShape).padding(1.5.dp).background(if (isFull) Color(0xFF4F566B) else ink.accent, CircleShape), contentAlignment = Alignment.Center) {
                Glyph(if (isFull) R.drawable.ic_lock else R.drawable.ic_add, if (isFull) 11 else 14, if (isFull) Color.White else ink.onAccent)
            }
        }
    }
}

/**
 * + asks them in, making the game first if there is none. A tick once they're asked or in; the
 * leader's tick takes an invite back.
 */
@Composable
private fun PlusKey(together: Together, match: MatchState, person: Person) {
    val isWaiting = match.inTeam && match.waiting.any { it.id == person.id }
    val isIn = isWaiting || match.inTeam && match.isMember(person.id)
    val enabled = if (isIn) match.isHost && isWaiting else !match.inTeam || match.openSeats > 0 && match.members.isNotEmpty()
    val source = remember { MutableInteractionSource() }
    Box(
        Modifier.size(48.dp).alpha(if (enabled || isIn) 1f else 0.4f)
            .press(source, enabled) { if (isWaiting) together.center.stopWaiting(person.id) else together.invite(person) }
            .semantics {
                contentDescription = if (isIn) "${person.shownName} is in the game" else "Add ${person.shownName} to the game"
                selected = isIn
            },
        contentAlignment = Alignment.Center,
    ) {
        FaceKey(if (isIn) KeyColor.done else ink.accent to ink.accentEdge, if (isIn) R.drawable.ic_check else R.drawable.ic_add, MenuText)
    }
}

/** A small key at the end of a player's row. */
@Composable
internal fun FaceKey(face: Pair<Color, Color>, icon: Int, tint: Color) = Box(
    Modifier.size(42.dp).menuBox(face.first, face.second, 14, 4).padding(bottom = 4.dp), contentAlignment = Alignment.Center,
) { Glyph(icon, 24, tint) }

// MARK: - The team

/**
 * An online game before it starts and between its matches: the game, who's in or invited, the code to share and Start or
 * Ready. Everyone sees the same; only the leader (the captain) can change the game and take
 * players off.
 */
@Composable
private fun TeamCard(together: Together, match: MatchState) {
    val lobby = match.inMatchLobby
    Column(
        Modifier.fillMaxWidth().menuBox(ink.team, ink.teamEdge, 24, 7, 0.25f)
            .padding(start = 14.dp, end = 14.dp, top = 15.dp, bottom = 21.dp).animateContentSize(),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        if (match.phase == MatchPhase.JOINING) {
            Row(Modifier.heightIn(min = 80.dp), horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                Spinner()
                Label("Joining…", Type.text(17, FontWeight.SemiBold))
            }
            return@Column
        }
        TeamGameRow(match) { together.sheet = Sheet.PickGame }
        GameCard(padding = PaddingValues(horizontal = 12.dp), spacing = 0) { TeamPlayers(together, match) }
        Spacer(Modifier)
        if (!lobby) CodeRow(together, match)
        val problem = match.problem
        (problem?.text ?: match.friendsNote ?: if (lobby && !match.reconnecting) lobbyHint(match) else teamHint(match))?.let {
            Label(it, Type.text(14, FontWeight.SemiBold), Modifier.fillMaxWidth(), ink.text)
        }
        TeamButton(together, match, lobby, orange = true)
        if (match.isInOnlineTeam) LeaveKey { together.leavingFirst {} }
    }
}

@Composable
private fun LeaveKey(onClick: () -> Unit) = RaisedKey(onClick, Modifier.padding(top = 2.dp).heightIn(min = 44.dp), radius = 12, depth = 4) {
    Row(Modifier.padding(horizontal = 18.dp), horizontalArrangement = Arrangement.spacedBy(7.dp), verticalAlignment = Alignment.CenterVertically) {
        Glyph(R.drawable.ic_logout, 19, TitleTint.RED.main)
        Label("Leave Game", Type.label(14), lines = 1)
    }
}

@Composable
private fun CodeRow(together: Together, match: MatchState) = PlayerRow {
    val code = match.joinCode ?: match.hostCode?.takeIf { match.roomOpen }
    when {
        code != null -> {
            val shown = InviteCode.formatted(code)
            SelectionContainer(Modifier.weight(1f)) { Label(shown, Type.label(23), Modifier.semantics { contentDescription = "Game code $shown" }, align = TextAlign.Start, shrinkTo = 0.7f) }
            CodeKey("Share", R.drawable.ic_share, "Share game code", together::shareCode)
        }
        match.hostCode != null -> {
            Spinner()
            Label("Getting your code…", Type.text(15), Modifier.weight(1f), ink.softText, TextAlign.Start)
        }
        else -> {
            // The room didn't open; the note says why.
            Label("No code yet", Type.text(15), Modifier.weight(1f), ink.softText, TextAlign.Start)
            CodeKey("Try Again", R.drawable.ic_replay, "Try again", together::createGame)
        }
    }
}

@Composable
private fun CodeKey(text: String, icon: Int, label: String, action: () -> Unit) = RaisedKey(action, Modifier.heightIn(min = 46.dp), radius = 12, depth = 4, label = label) {
    Row(Modifier.padding(horizontal = 16.dp), horizontalArrangement = Arrangement.spacedBy(7.dp), verticalAlignment = Alignment.CenterVertically) {
        Glyph(icon, 18, ink.text)
        Label(text, Type.label(13), caps = true, lines = 1)
    }
}

/** Why Start or Ready isn't the next thing to do. */
private fun teamHint(match: MatchState): String? {
    val needed = match.mode.requiredPlayers
    return when {
        match.reconnecting -> "Reconnecting…"
        !match.isHost -> if (match.isReady) "Waiting for ${match.hostName} to start." else null
        match.members.size < 2 -> null
        needed != null && match.members.size != needed -> "${match.mode.title} needs $needed players (${match.members.size}/$needed)."
        match.notReady.isNotEmpty() -> "Waiting for ${andList(match.notReady.map { it.name })} to tap Ready."
        else -> null
    }
}

/** The leader's list of games: one tap picks, and everyone sees it. */
@Composable
fun ColumnScope.GamePicker(match: MatchState, onPick: (MatchMode) -> Unit) {
    for (group in ModeGroup.entries) {
        Row(Modifier.align(Alignment.Start), horizontalArrangement = Arrangement.spacedBy(7.dp), verticalAlignment = Alignment.CenterVertically) {
            Glyph(group.icon, 18, ink.mutedText)
            Label(group.title, Type.label(14), color = ink.mutedText, caps = true)
        }
        for (modes in MatchMode.entries.filter { it.group == group }.chunked(3)) Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            for (mode in modes) GameChip(mode.option, mode == match.mode, { onPick(mode) }, Modifier.weight(1f), size = 12)
            repeat(3 - modes.size) { Box(Modifier.weight(1f)) }
        }
    }
}
