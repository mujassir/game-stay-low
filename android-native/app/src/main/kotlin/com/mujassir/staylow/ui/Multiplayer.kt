package com.mujassir.staylow.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.Choice
import com.mujassir.staylow.GameModel
import com.mujassir.staylow.R
import com.mujassir.staylow.SafetyPerson
import com.mujassir.staylow.Screen
import com.mujassir.staylow.Sheet
import com.mujassir.staylow.Together
import com.mujassir.staylow.engine.MatchMode
import com.mujassir.staylow.engine.MatchRules
import com.mujassir.staylow.engine.ModeGroup
import com.mujassir.staylow.net.Friend
import com.mujassir.staylow.net.InviteAnswer
import com.mujassir.staylow.net.InviteCode
import com.mujassir.staylow.net.LinkInvite
import com.mujassir.staylow.net.MatchPhase
import com.mujassir.staylow.net.MatchProblem
import com.mujassir.staylow.net.MatchState
import com.mujassir.staylow.net.NearbyPlayer
import com.mujassir.staylow.net.PlayerName
import com.mujassir.staylow.net.Person
import com.mujassir.staylow.net.Relation
import com.mujassir.staylow.net.andList

// MARK: - The page

/** Offline games: finding players, the team before a game, and the team again during and after a match. */
@Composable
fun MultiplayerPage(safe: SafeArea) {
    val game = LocalGame.current
    val together = game.together
    val center = together.center
    val match = together.match
    var picking by remember { mutableStateOf(false) }
    val showsPicker = picking && match.canPickGame
    val lobby = match.isInMatch
    val inTeam = lobby || match.phase == MatchPhase.HOST_LOBBY || match.phase == MatchPhase.GUEST_LOBBY || match.phase == MatchPhase.JOINING
    LaunchedEffect(match.phase) { picking = false }
    LaunchedEffect(Unit) { together.profile.load() }
    // Who we asked to be friends, for the "…" menus: again when someone joins.
    LaunchedEffect(match.profileIds) { if (match.profileIds.isNotEmpty()) together.profile.loadFriends() }

    fun back() {
        when {
            showsPicker -> picking = false
            inTeam -> center.leave()
            else -> game.open(Screen.ARCADE)
        }
    }
    BackHandler(onBack = ::back)
    Page(
        title = when {
            showsPicker -> "Pick a Game"
            match.phase == MatchPhase.JOINING -> "Joining"
            inTeam -> if (match.isHost) "Your Team" else "${match.hostName}’s Team"
            else -> "Nearby"
        },
        safe, ::back, if (inTeam && !showsPicker) "Leave team" else "Back", TitleTint.ORANGE,
        corner = { if (!showsPicker) Connection(match) },
        footer = if (!inTeam || showsPicker || match.phase == MatchPhase.JOINING) null else ({
            // What Start or Ready waits for, right above it.
            Label(footerHint(match, lobby), Type.text(14), Modifier.padding(bottom = 10.dp), ink.softText)
            TeamButton(together, match, lobby)
        }),
    ) {
        when {
            showsPicker -> ModePicker(match) { mode ->
                center.setMode(mode)
                picking = false
            }
            match.phase == MatchPhase.JOINING -> {
                Spinner(Modifier.padding(top = 60.dp), 32)
                val name = match.joiningName
                Label(if (name.startsWith("game ")) "Joining $name…" else "Joining $name’s game…", Type.text(16, FontWeight.SemiBold), color = ink.softText)
            }
            lobby -> {
                TeamGameRow(match) { picking = true }
                MembersCard(together, match)
                if (match.reconnecting) Reconnecting()
            }
            match.phase == MatchPhase.HOST_LOBBY -> {
                TeamGameRow(match) { picking = true }
                MembersCard(together, match)
                match.problem?.let { ProblemCard(it, center::dismissProblem) }
                if (match.reconnecting) Reconnecting()
                AddPlayers(together, match)
            }
            match.phase == MatchPhase.GUEST_LOBBY -> {
                TeamGameRow(match) {}
                MembersCard(together, match)
                if (match.reconnecting) Reconnecting()
                AddPlayers(together, match)
            }
            else -> Looking(game, together, match)
        }
    }
}

/** Start Game for the captain, Ready for the others. [orange] on Play with Friends, like Home's key. */
@Composable
fun TeamButton(together: Together, match: MatchState, lobby: Boolean, orange: Boolean = false) {
    val center = together.center
    val key = @Composable { text: String, action: () -> Unit, primary: Boolean, enabled: Boolean, greysOut: Boolean ->
        if (orange && primary) OrangeKey(text, action, enabled) else MenuButton(text, action, primary = primary, enabled = enabled, greysOut = greysOut)
    }
    when {
        lobby && match.isHost -> key("Start Game", center::requestRematch, true, match.canStartAgain, true)
        lobby -> key(
            if (match.meWantsRematch) "Ready ✓" else "Ready", center::requestRematch, !match.meWantsRematch,
            match.canRematch && !match.meWantsRematch, !match.meWantsRematch,
        )
        match.isHost -> key("Start Game", center::startGame, true, match.canStart, true)
        else -> key(if (match.isReady) "Ready ✓" else "Ready", center::toggleReady, !match.isReady, true, false)
    }
}

/** The team's big key: pale until it can be tapped. */
@Composable
private fun OrangeKey(text: String, onClick: () -> Unit, enabled: Boolean) {
    val (fill, edge) = if (enabled) KeyColor.friends else KeyColor.friendsOff
    RaisedKey(onClick, Modifier.fillMaxWidth().heightIn(min = 59.dp), fill, edge, enabled = enabled, dimmed = 1f) {
        Label(
            text, Type.display(20), Modifier.padding(horizontal = 12.dp, vertical = 8.dp), MenuText.copy(alpha = if (enabled) 1f else 0.65f),
            shrinkTo = 0.6f, caps = true,
        )
    }
}

/** How the team is connected, or that the search is on. */
@Composable
private fun Connection(match: MatchState) {
    val isOnline = match.isOnlineGame
    val text = when {
        isOnline -> "Online game"
        match.isInMatch || match.phase == MatchPhase.HOST_LOBBY || match.phase == MatchPhase.GUEST_LOBBY -> "Offline game"
        match.isLooking && match.phase == MatchPhase.DISCOVERING -> "Looking…"
        else -> return
    }
    val color = if (isOnline) ink.gem else ink.sky
    Label(text, Type.text(14, FontWeight.Bold), Modifier.background(ink.pill, CircleShape).padding(horizontal = 13.dp, vertical = 7.dp), color, lines = 1)
}

@Composable
private fun Hint(text: String) = Label(text, Type.text(14), color = ink.softText)

@Composable
private fun Reconnecting() = Label("Reconnecting…", Type.label(13), color = ink.flame, caps = true)

/** Not at the game's size yet. */
private val MatchState.hasRoom: Boolean get() = members.size < (mode.requiredPlayers ?: MatchRules.MAX_PLAYERS)

// MARK: - Looking for players

@Composable
private fun Looking(game: GameModel, together: Together, match: MatchState) {
    match.linkInvite?.let { LinkCard(together, it) }
    match.problem?.let { ProblemCard(it, together.center::dismissProblem) }
    NameCard(game, together)
    PlayersCard(together, match, "Players nearby", match.nearby, if (match.isLooking) "Looking for players…" else "Not looking right now.")
    Hint(
        if (match.nearby.isNotEmpty()) "Tap + to add a player. You become the captain and pick the game."
        else "Open Stay Low on the other phone, on the same Wi‑Fi. No internet needed.\n\nNo Wi‑Fi? Turn on the hotspot on one phone, and join it from the other.",
    )
}

@Composable
fun LinkCard(together: Together, invite: LinkInvite) = GameCard(outline = ink.accentEdge, padding = PaddingValues(20.dp), spacing = 12, align = Alignment.CenterHorizontally) {
    Glyph(R.drawable.ic_drafts, 34, ink.accentInk)
    Label(invite.from?.let { "$it invited you to race" } ?: "You’re invited to race", Type.text(20, FontWeight.Bold))
    Label("Game ${InviteCode.formatted(invite.code)} · over the internet", Type.text(14), color = ink.mutedText)
    SmallKey("Join", together::joinLinkedGame, Modifier.fillMaxWidth(), R.drawable.ic_group, primary = true)
    TextLink("Not now", together.center::dismissLinkInvite)
}

val MatchProblem.text: String
    get() = when (this) {
        MatchProblem.VersionMismatch -> "The phones have different versions of Stay Low. Update them all, then try again."
        MatchProblem.ConnectionLost -> "The connection was lost. Make sure the phones are near each other and try again."
        MatchProblem.HostLeft -> "The host left the game."
        is MatchProblem.Refused -> reason
    }

@Composable
fun ProblemCard(problem: MatchProblem, onClose: () -> Unit) = GameCard(outline = ink.flame, padding = PaddingValues(start = 16.dp, top = 6.dp, end = 4.dp, bottom = 6.dp)) {
    Row(Modifier.heightIn(min = 44.dp), verticalAlignment = Alignment.CenterVertically) {
        Label(
            problem.text, Type.text(15, FontWeight.SemiBold), Modifier.weight(1f), align = TextAlign.Start,
        )
        IconTap(R.drawable.ic_close, "Close", onClose, tint = ink.mutedText)
    }
}

@Composable
private fun NameCard(game: GameModel, together: Together) = GameCard(padding = PaddingValues(horizontal = 16.dp, vertical = 10.dp), spacing = 0) {
    Tag("Your name")
    var typing by remember { mutableStateOf(false) }
    GameField(
        game.device.together.name, together::typeName, "Your name",
        Modifier.onFocusChanged {
            if (typing && !it.isFocused) together.nameTyped()
            typing = it.isFocused
        },
        hint = PlayerName.shown(together.player.me?.name.orEmpty()),
    )
}

@Composable
private fun PlayersCard(together: Together, match: MatchState, title: String, players: List<NearbyPlayer>, empty: String) =
    GameCard(padding = PaddingValues(horizontal = 16.dp, vertical = 12.dp), spacing = 4) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Tag(title)
            Box(Modifier.weight(1f))
            if (match.isLooking) Spinner(size = 18)
        }
        if (players.isEmpty()) Label(empty, Type.text(15), Modifier.padding(vertical = 12.dp), ink.mutedText, TextAlign.Start)
        players.forEachIndexed { i, player ->
            if (i > 0) Rule()
            Row(Modifier.fillMaxWidth().heightIn(min = 56.dp), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                Glyph(R.drawable.ic_mobile_sound, 24, ink.sky)
                Label(player.name, Type.text(17, FontWeight.SemiBold), Modifier.weight(1f), align = TextAlign.Start, lines = 1)
                PlayerAction(together, match, player)
            }
        }
    }

/** Add, Join, or what the player is doing. */
@Composable
private fun PlayerAction(together: Together, match: MatchState, player: NearbyPlayer) {
    val team = match.games.firstOrNull { it.host.id == player.id }
    if (player.canBeAsked) {
        // A member asks the captain, who asks the player.
        val answer = if (match.phase == MatchPhase.GUEST_LOBBY) InviteAnswer.ASKED.takeIf { player.id in match.askedCaptain } else match.invites[player.id]
        if (answer == InviteAnswer.ASKED) return Tag("Asked…")
        if (answer == InviteAnswer.DECLINED) Tag("Said no")
        if (answer == InviteAnswer.NO_ANSWER) Tag("No answer")
        val source = remember { MutableInteractionSource() }
        Box(
            Modifier.size(48.dp).press(source, match.members.size < MatchRules.MAX_PLAYERS) { together.center.add(player) }
                .semantics { contentDescription = "Add ${player.name}" },
            contentAlignment = Alignment.Center,
        ) { FaceKey(ink.accent to ink.accentEdge, R.drawable.ic_add, MenuText) }
    } else if (team != null && !team.isFull && match.phase == MatchPhase.DISCOVERING) {
        Tag("Captain · ${team.mode.option}")
        Pill("Join", { together.center.join(team) }, label = "Join ${player.name}’s team")
    } else {
        Tag(
            when (val status = player.status) {
                NearbyPlayer.Status.Free -> "Looking"
                NearbyPlayer.Status.Away -> "Home"
                NearbyPlayer.Status.SettingUp -> "Starting a game"
                is NearbyPlayer.Status.Hosting -> "Captain · ${status.count}/${MatchRules.MAX_PLAYERS}"
                is NearbyPlayer.Status.InGame ->
                    if (status.hostId == match.myId) "Joined" else match.nearby.firstOrNull { it.id == status.hostId }?.let { "In ${it.name}’s game" } ?: "In a game"
                NearbyPlayer.Status.Playing -> "Playing"
            },
        )
    }
}

@Composable
private fun AddPlayers(together: Together, match: MatchState) {
    if (!match.hasRoom) return
    val members = match.members.map { it.id }
    PlayersCard(together, match, "Add players", match.nearby.filter { it.id !in members }, "No one else nearby right now.")
}

// MARK: - The team

@Composable
private fun MembersCard(together: Together, match: MatchState) = GameCard(padding = PaddingValues(horizontal = 14.dp), spacing = 0) {
    Row(Modifier.fillMaxWidth().padding(top = 10.dp), horizontalArrangement = Arrangement.SpaceBetween) {
        Tag("Players")
        // 2-player Tag Team is always two: no count.
        if (match.mode != MatchMode.TAG_DUO) Tag("${match.members.size}/${MatchRules.MAX_PLAYERS}")
    }
    TeamPlayers(together, match)
}

/** The player's own microphone, or whether they hear someone on this phone. */
@Composable
fun VoiceKey(together: Together, member: String, isMe: Boolean) {
    val talk = together.talk
    if (member !in talk.inVoice) return
    if (isMe) {
        val off = talk.isMuted || talk.micDenied
        IconTap(
            if (off) R.drawable.ic_mic_off else R.drawable.ic_mic, if (talk.micDenied) "Turn on microphone" else micLabel(talk),
            { if (talk.micDenied) together.turnOnMic() else together.voice.setMuted(!talk.isMuted) },
            tint = if (off) ink.mutedText else ink.accentInk,
        )
    } else {
        val off = member in talk.silenced
        IconTap(
            if (off) R.drawable.ic_volume_off else R.drawable.ic_volume_up, if (off) "Hear this player" else "Stop hearing this player",
            { together.voice.setSilenced(member, !off) }, tint = if (off) ink.mutedText else ink.accentInk,
        )
    }
}

/**
 * Add Friend, or how things stand; then Report and Block. Those two are for online games: over
 * Wi‑Fi they're in the room with you.
 */
fun safetyChoices(together: Together, person: SafetyPerson, isOnline: Boolean = true): List<Choice> = listOfNotNull(
    when (together.player.relation(person.id)) {
        Relation.NONE -> Choice("Add Friend", R.drawable.ic_person_add) { together.addFriend(person) }
        Relation.RECEIVED -> Choice("Accept Friend Request", R.drawable.ic_person_add) { together.addFriend(person) }
        Relation.SENT -> Choice("Cancel Friend Request", R.drawable.ic_person_remove) { together.act(person.id) { together.profile.remove(person.id) } }
        Relation.FRIENDS -> Choice("Friends", R.drawable.ic_group, enabled = false) {}
    },
    if (isOnline) reportChoice(together, person) else null,
    if (isOnline) blockChoice(together, person) else null,
)

private fun reportChoice(together: Together, person: SafetyPerson) = Choice("Report", R.drawable.ic_feedback) { together.sheet = Sheet.Report(person) }
private fun blockChoice(together: Together, person: SafetyPerson) = Choice("Block", R.drawable.ic_back_hand, isDanger = true) { together.sheet = Sheet.Block(person) }

/** "…": what can be done with a player. On a friend, [first] and then Report and Block. [profile] can be opened from here too. */
@Composable
fun SafetyMenu(together: Together, person: SafetyPerson, enabled: Boolean = true, isOnline: Boolean = true, profile: Person? = null, first: List<Choice>? = null) = IconTap(
    R.drawable.ic_more_horiz, "More for ${person.name}", {
        together.sheet = Sheet.Menu(
            person.name,
            listOfNotNull(profile?.let { Choice("View Profile", R.drawable.ic_person) { together.sheet = Sheet.Player(it) } }) +
                if (first == null) safetyChoices(together, person, isOnline) else first + reportChoice(together, person) + blockChoice(together, person),
        )
    },
    enabled = enabled,
)

@Composable
private fun ModePicker(match: MatchState, onPick: (MatchMode) -> Unit) {
    for (group in ModeGroup.entries) {
        val active = match.mode.group == group
        GameCard(outline = if (active) ink.accentEdge else Color.Transparent, padding = PaddingValues(16.dp)) {
            Tag(group.title)
            // Survive's names are long.
            val row = if (group == ModeGroup.SURVIVE) 2 else 3
            for (modes in MatchMode.entries.filter { it.group == group }.chunked(row)) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    for (mode in modes) GameChip(mode.option, mode == match.mode, { onPick(mode) }, Modifier.weight(1f), size = 13)
                    repeat(row - modes.size) { Box(Modifier.weight(1f)) }
                }
            }
            Label(if (active) match.mode.summary else group.summary, Type.text(14), color = ink.mutedText, align = TextAlign.Start)
        }
    }
}

private fun footerHint(match: MatchState, lobby: Boolean) = when {
    lobby -> lobbyHint(match)
    match.isHost -> startHint(match)
    match.isReady -> "Waiting for ${match.hostName} to start. Tap again if you’re not ready."
    else -> "Tap Ready when you are. ${match.hostName} starts the game."
}

private fun startHint(match: MatchState): String {
    val needed = match.mode.requiredPlayers
    return when {
        match.members.size < 2 && match.hostCode != null -> "Waiting for friends to join. Up to ${MatchRules.MAX_PLAYERS} players."
        match.members.size < 2 -> "Add players below with +. Up to ${MatchRules.MAX_PLAYERS}."
        needed != null && match.members.size != needed -> "${match.mode.title} needs $needed players (${match.members.size}/$needed)."
        match.notReady.isNotEmpty() -> "Waiting for ${andList(match.notReady.map { it.name })} to tap Ready."
        match.mode == MatchMode.TAG_TEAM -> "Everyone’s ready. Teams: 1st and 3rd against 2nd and 4th."
        else -> "Everyone’s ready."
    }
}

fun lobbyHint(match: MatchState): String {
    val still = match.stillPlaying.map { it.name }
    val waiting = match.staying.filter { !it.wantsRematch && it.id != match.hostId }.map { it.name }
    return when {
        still.isNotEmpty() ->
            "${andList(still)} still playing. " + if (match.isHost) "Start the next game once they’re out and Ready." else "Tap Ready for the next game."
        !match.canRematch -> if (match.isHost) "No one left to play. Go back to ${if (match.isOnlineGame) "start a new game" else "add players"}." else "${match.hostName} left the team."
        match.isHost -> if (waiting.isNotEmpty()) "Waiting for ${andList(waiting)} to tap Ready." else "Everyone’s ready."
        match.meWantsRematch -> "Waiting for ${match.hostName} to start."
        else -> "Tap Ready when you are. ${match.hostName} starts the game."
    }
}
