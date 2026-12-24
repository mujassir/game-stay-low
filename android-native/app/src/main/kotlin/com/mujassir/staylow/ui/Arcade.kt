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
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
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
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.Choice
import com.mujassir.staylow.FriendsPart
import com.mujassir.staylow.GameModel
import com.mujassir.staylow.R
import com.mujassir.staylow.SafetyPerson
import com.mujassir.staylow.Screen
import com.mujassir.staylow.Sheet
import com.mujassir.staylow.Together
import com.mujassir.staylow.engine.MatchMode
import com.mujassir.staylow.engine.MatchPlayer
import com.mujassir.staylow.engine.MatchRules
import com.mujassir.staylow.engine.ModeGroup
import com.mujassir.staylow.net.Friend
import com.mujassir.staylow.net.Found
import com.mujassir.staylow.net.InviteCode
import com.mujassir.staylow.net.MatchPhase
import com.mujassir.staylow.net.MatchState
import com.mujassir.staylow.net.Person
import com.mujassir.staylow.net.ProfileState
import com.mujassir.staylow.net.andList
import kotlinx.coroutines.delay

/** How often the green dots are looked up again. */
const val ONLINE_MS = 15_000L

private enum class PlayersTab(val title: String) { FRIENDS("Friends"), RECENT("Recently Played") }

/**
 * The endless game alone at the top, then everyone to play with. + on a player makes an online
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
    Page("Arcade", safe, back, corner = if (lobby) null else ({ ArcadeMenu(game) })) {
        if (lobby) {
            TeamCard(together, match)
            return@Page
        }
        SinglePlayerKey(game)
        val problem = match.problem
        if (match.inTeam) {
            TeamCard(together, match)
        } else {
            match.linkInvite?.let { LinkCard(together, it) }
            if (problem != null) ProblemCard(problem, together.center::dismissProblem)
        }
        PlayersCard(game, match, player)
        // Few players to tap: a code reaches everyone else.
        val offersCode = !match.inTeam && !match.isInMatch && (player.needsProfile || player.friendsLoaded) &&
            player.friends.size + player.recentStrangers.size < MatchRules.MAX_PLAYERS
        if (offersCode) ShareCodeKey(together)
    }
}

@Composable
private fun SinglePlayerKey(game: GameModel) {
    val best = game.progress.bestScore
    RaisedKey(
        { game.together.keepingTeam(game::startArcade) }, Modifier.fillMaxWidth().heightIn(min = 60.dp), Ink.key, Ink.keyEdge, radius = 16, depth = 6,
        label = if (best > 0) "Single Player, best ${number(best)}" else "Single Player",
    ) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 18.dp), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            Glyph(R.drawable.ic_person, 22, Ink.text)
            Label("Single Player", Type.label(15), Modifier.weight(1f), align = TextAlign.Start, shrinkTo = 0.7f, caps = true)
            if (best > 0) {
                Glyph(R.drawable.ic_crown, 16, Ink.gold)
                Label("Best ${number(best)}", Type.label(13), color = Ink.gold)
            }
            Glyph(R.drawable.ic_chevron_right, 22, Ink.mutedText)
        }
    }
}

@Composable
private fun ShareCodeKey(together: Together) = RaisedKey(
    together::shareCode, Modifier.fillMaxWidth().heightIn(min = 58.dp), Ink.accent, Ink.accentEdge, radius = 18, depth = 6, label = "Share Game Code",
) {
    Row(Modifier.padding(horizontal = 12.dp), horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
        Glyph(R.drawable.ic_share, 22, Ink.onAccent)
        Label("Share Game Code", Type.display(17), Modifier.weight(1f, fill = false), Ink.onAccent, shrinkTo = 0.7f, caps = true)
    }
}

/** "…" on Arcade, with a red count while friend requests wait. */
@Composable
private fun ArcadeMenu(game: GameModel) = Box {
    val together = game.together
    val waiting = together.player.received.size
    IconKey(R.drawable.ic_more_horiz, if (waiting > 0) "More, ${count(waiting, "friend request")}" else "More", {
        together.sheet = Sheet.Menu(
            "Arcade",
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
    Row(Modifier.fillMaxWidth().background(Ink.divider, RoundedCornerShape(15.dp)).padding(4.dp), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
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
        player.friendsLoaded -> Label("Players from your online games show up here.", Type.text(15), Modifier.fillMaxWidth().padding(vertical = 16.dp), Ink.mutedText)
        player.problem != null -> Nobody("Couldn’t load your friends.", "Open Friends", R.drawable.ic_group) { game.openFriends() }
        else -> Spinner(Modifier.align(Alignment.CenterHorizontally).padding(12.dp), 28)
    }
}

/** How many are on a tab; never more than "10+". */
internal fun tabCount(size: Int): String = if (size > 10) "10+" else "$size"

@Composable
private fun RowScope.TabKey(title: String, size: Int?, isOpen: Boolean, share: Float, onOpen: () -> Unit) {
    val source = remember { MutableInteractionSource() }
    val shape = RoundedCornerShape(11.dp)
    Row(
        Modifier.weight(share).heightIn(min = 44.dp).press(source, action = onOpen)
            .then(if (isOpen) Modifier.shadow(3.dp, shape).background(Color.White, shape) else Modifier)
            .semantics { selected = isOpen }.padding(horizontal = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(5.dp, Alignment.CenterHorizontally), verticalAlignment = Alignment.CenterVertically,
    ) {
        val color = if (isOpen) Ink.accentInk else Ink.mutedText
        Label(title, Type.label(12), Modifier.weight(1f, fill = false), color, shrinkTo = 0.7f, caps = true)
        if (size != null) {
            Label(
                tabCount(size), Type.label(11),
                Modifier.background(if (isOpen) Ink.accent.copy(alpha = 0.25f) else Ink.softText.copy(alpha = 0.16f), CircleShape).padding(horizontal = 7.dp, vertical = 2.dp),
                color, lines = 1,
            )
        }
    }
}

@Composable
private fun Nobody(text: String, button: String, icon: Int, action: () -> Unit) {
    Label(text, Type.text(15), Modifier.fillMaxWidth().padding(vertical = 6.dp), Ink.mutedText)
    SmallKey(button, action, Modifier.fillMaxWidth(), icon)
}

@Composable
private fun PlayerRow(content: @Composable RowScope.() -> Unit) = Row(
    Modifier.fillMaxWidth().heightIn(min = 52.dp), horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically, content = content,
)

@Composable
private fun FriendRow(together: Together, match: MatchState, friend: Friend) = PlayerRow {
    val isOnline = friend.online == true
    AvatarView(friend.avatar, friend.shownName, 40, isOnline = isOnline)
    Label(friend.shownName, Type.text(17, FontWeight.SemiBold), Modifier.weight(1f).online(isOnline), align = TextAlign.Start, lines = 1)
    PlusKey(together, match, friend)
}

/** + asks them into the game, as with a friend; "…" has Add Friend, Report and Block. */
@Composable
private fun RecentRow(together: Together, match: MatchState, person: Found) = PlayerRow {
    val isOnline = person.online == true
    AvatarView(person.avatar, person.name, 40, isOnline = isOnline)
    Column(Modifier.weight(1f).online(isOnline)) {
        Label(person.name, Type.text(17, FontWeight.SemiBold), align = TextAlign.Start, lines = 1)
        Label(ago(person.played), Type.text(13), color = Ink.mutedText, align = TextAlign.Start, lines = 1)
    }
    PlusKey(together, match, person)
    SafetyMenu(together, SafetyPerson(person.id, person.name), person.id !in together.busy)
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
        Box(Modifier.size(40.dp).background(if (isIn) Ink.gem else Ink.accent, CircleShape), contentAlignment = Alignment.Center) {
            Glyph(if (isIn) R.drawable.ic_check else R.drawable.ic_add, 26, if (isIn) Color.White else Ink.onAccent)
        }
    }
}

// MARK: - The team

/**
 * An online game before it starts and between its matches: the game, who's in or invited, the code to share and Start or
 * Ready. Everyone sees the same; only the leader (the captain) can change the game and take
 * players off.
 */
@Composable
private fun TeamCard(together: Together, match: MatchState) {
    val shape = RoundedCornerShape(22.dp)
    val lobby = match.inMatchLobby
    Column(
        Modifier.fillMaxWidth().background(Brush.verticalGradient(listOf(Color(.91f, .88f, .99f), Color(.85f, .81f, .97f))), shape)
            .border(1.5.dp, Ink.gem.copy(alpha = 0.25f), shape).padding(14.dp).animateContentSize(),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        if (match.phase == MatchPhase.JOINING) {
            Row(Modifier.heightIn(min = 80.dp), horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                Spinner()
                Label("Joining…", Type.text(17, FontWeight.SemiBold))
            }
            return@Column
        }
        GameRow(together, match)
        Column {
            match.members.forEachIndexed { i, member -> key(member.id) { MemberRow(together, match, member, i) } }
            for (friend in match.waiting) if (!match.isMember(friend.id)) key(friend.id) {
                PlayerRow {
                    AvatarView(friend.avatar, friend.name, 38, Modifier.alpha(0.5f))
                    Label(friend.name, Type.text(17, FontWeight.SemiBold), Modifier.weight(1f).alpha(0.65f), align = TextAlign.Start, lines = 1)
                    Tag("Waiting")
                    if (match.isHost) RemoveKey("Take back the invite to ${friend.name}") { together.center.stopWaiting(friend.id) }
                }
            }
        }
        Spacer(Modifier.fillMaxWidth().height(1.dp).background(Ink.gem.copy(alpha = 0.2f)))
        if (!lobby) CodeRow(together, match)
        val problem = match.problem
        (problem?.text ?: match.friendsNote ?: if (lobby && !match.reconnecting) lobbyHint(match) else teamHint(match))?.let {
            Label(it, Type.text(14), Modifier.fillMaxWidth(), if (problem == null) Ink.mutedText else Ink.text)
        }
        TeamButton(together, match, lobby)
        if (match.isInOnlineTeam) TextLink("Leave Game", { together.leavingFirst {} })
    }
}

private val ModeGroup.icon: Int
    get() = when (this) {
        ModeGroup.SURVIVE -> R.drawable.ic_shield
        ModeGroup.SPRINT -> R.drawable.ic_timer
        ModeGroup.TEAM -> R.drawable.ic_group
    }

@Composable
private fun GameRow(together: Together, match: MatchState) {
    val note = if (match.canPickGame) null else if (match.isHost) "You can change the game once the match is over." else "${match.hostName} picks the game."
    val content = @Composable {
        Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 10.dp), horizontalArrangement = Arrangement.spacedBy(11.dp), verticalAlignment = Alignment.CenterVertically) {
            Glyph(match.mode.group.icon, 24, Ink.accentInk)
            Column(Modifier.weight(1f)) {
                Label(match.mode.title, Type.text(16, FontWeight.Bold), align = TextAlign.Start, shrinkTo = 0.8f)
                Label(note ?: match.mode.summary, Type.text(13), color = Ink.mutedText, align = TextAlign.Start, lines = 2)
            }
            if (note == null) {
                Label("Change", Type.label(12), color = Ink.gem, caps = true)
                Glyph(R.drawable.ic_chevron_right, 18, Ink.gem)
            }
        }
    }
    if (note == null) RaisedKey({ together.sheet = Sheet.PickGame }, Modifier.fillMaxWidth(), radius = 14, depth = 4, label = "Change the game, ${match.mode.title}") { content() }
    else Box(Modifier.fillMaxWidth().background(Color.White.copy(alpha = 0.45f), RoundedCornerShape(14.dp)).semantics(mergeDescendants = true) {}) { content() }
}

/** Avatar and name. Someone else's opens Add Friend, and in online games Report and Block. */
@Composable
fun MemberName(together: Together, match: MatchState, member: MatchPlayer, modifier: Modifier) {
    val isMe = member.id == match.myId
    val id = if (isMe) null else match.profileId(member.id)
    val source = remember { MutableInteractionSource() }
    val menu = if (id == null) Modifier else {
        val person = SafetyPerson(id, member.name)
        Modifier.press(source) { together.sheet = Sheet.Menu(member.name, safetyChoices(together, person, isOnline = member.id in match.playerIds)) }
            .semantics { contentDescription = "More for ${member.name}" }
    }
    Row(modifier.heightIn(min = 48.dp).then(menu), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
        AvatarView(if (isMe) together.avatar else member.avatar, member.name, 38)
        Label(if (isMe) "${member.name} (you)" else member.name, Type.text(17, FontWeight.SemiBold), Modifier.weight(1f, fill = false), align = TextAlign.Start, lines = 1)
        if (match.members.firstOrNull()?.id == member.id) Glyph(R.drawable.ic_crown, 16, Ink.gold, label = "Leader")
        if (id != null) Glyph(R.drawable.ic_chevron_right, 16, Ink.mutedText, Modifier.rotate(90f))
    }
}

@Composable
private fun MemberRow(together: Together, match: MatchState, member: MatchPlayer, place: Int) = PlayerRow {
    val isMe = member.id == match.myId
    MemberName(together, match, member, Modifier.weight(1f))
    val gone = match.isInMatch && !isMe && match.opponents.firstOrNull { it.id == member.id }?.gone != false
    if (!gone) VoiceKey(together, member.id, isMe)
    if (match.isInOnlineTeam && match.isHost && place > 0 && member.id !in match.readyIds) Notify(together, match, member, place)
    else MemberStatus(together, match, member, place, match.inMatchLobby)
    if (match.canRemovePlayers && !isMe && !gone) RemoveKey("Remove ${member.name} from the game") { together.center.remove(member.id) }
}

/** Captain: not Ready yet. Notify shows them that we're waiting, whatever screen they're on. */
@Composable
private fun Notify(together: Together, match: MatchState, member: MatchPlayer, place: Int) {
    if (match.mode == MatchMode.TAG_TEAM) Tag("Team ${MatchRules.team(place, match.mode) + 1}")
    if (member.id in match.nudged) Tag("Notified")
    else Pill("Notify", { together.center.remindToReady(member.id) }, label = "Notify ${member.name} to get ready")
}

@Composable
fun RemoveKey(label: String, onRemove: () -> Unit) {
    val source = remember { MutableInteractionSource() }
    Box(Modifier.size(40.dp, 44.dp).press(source, action = onRemove).semantics { contentDescription = label }, contentAlignment = Alignment.Center) {
        Box(Modifier.size(28.dp).background(Color.White.copy(alpha = 0.6f), CircleShape), contentAlignment = Alignment.Center) { Glyph(R.drawable.ic_close, 16, Ink.mutedText) }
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
            Label("Getting your code…", Type.text(15), Modifier.weight(1f), Ink.mutedText, TextAlign.Start)
        }
        else -> {
            // The room didn't open; the note says why.
            Label("No code yet", Type.text(15), Modifier.weight(1f), Ink.mutedText, TextAlign.Start)
            CodeKey("Try Again", R.drawable.ic_replay, "Try again", together::createGame)
        }
    }
}

@Composable
private fun CodeKey(text: String, icon: Int, label: String, action: () -> Unit) = RaisedKey(action, Modifier.heightIn(min = 46.dp), radius = 12, depth = 4, label = label) {
    Row(Modifier.padding(horizontal = 16.dp), horizontalArrangement = Arrangement.spacedBy(7.dp), verticalAlignment = Alignment.CenterVertically) {
        Glyph(icon, 18, Ink.text)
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
            Glyph(group.icon, 18, Ink.mutedText)
            Label(group.title, Type.label(14), color = Ink.mutedText, caps = true)
        }
        for (modes in MatchMode.entries.filter { it.group == group }.chunked(3)) Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            for (mode in modes) GameChip(mode.option, mode == match.mode, { onPick(mode) }, Modifier.weight(1f), size = 12)
            repeat(3 - modes.size) { Box(Modifier.weight(1f)) }
        }
    }
}
