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
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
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
import com.mujassir.staylow.engine.MatchPlayer
import com.mujassir.staylow.engine.MatchRules
import com.mujassir.staylow.engine.ModeGroup
import com.mujassir.staylow.net.InviteAnswer
import com.mujassir.staylow.net.InviteCode
import com.mujassir.staylow.net.LinkInvite
import com.mujassir.staylow.net.MatchPhase
import com.mujassir.staylow.net.MatchProblem
import com.mujassir.staylow.net.MatchState
import com.mujassir.staylow.net.NearbyPlayer
import com.mujassir.staylow.net.PlayerName

// MARK: - On the Arcade page

/** The way into games with others. */
@Composable
fun TogetherCard(game: GameModel) {
    val together = game.together
    fun invite() {
        game.open(Screen.MULTIPLAYER)
        together.shareCode()
    }
    val shape = RoundedCornerShape(22.dp)
    Column(
        Modifier.fillMaxWidth().background(Brush.verticalGradient(listOf(Color(.91f, .88f, .99f), Color(.85f, .81f, .97f))), shape)
            .border(1.5.dp, Ink.gem.copy(alpha = 0.25f), shape).padding(18.dp),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        // The keys below do the same, so screen readers skip these.
        Row(Modifier.clearAndSetSemantics {}, horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
            AvatarView(together.player.me?.avatar, together.playerName, 56, Modifier.border(3.dp, Ink.gem.copy(alpha = 0.7f), CircleShape).padding(3.dp))
            repeat(MatchRules.MAX_PLAYERS - 1) {
                val source = remember { MutableInteractionSource() }
                Box(
                    Modifier.size(56.dp).press(source, action = ::invite).drawBehind {
                        drawCircle(Color.White.copy(alpha = 0.45f))
                        val line = 2.dp.toPx()
                        drawCircle(
                            Ink.softText.copy(alpha = 0.5f), (size.width - line) / 2,
                            style = Stroke(line, pathEffect = PathEffect.dashPathEffect(floatArrayOf(6.dp.toPx(), 5.dp.toPx()))),
                        )
                    },
                    contentAlignment = Alignment.Center,
                ) { Glyph(R.drawable.ic_add, 26, Ink.softText) }
            }
        }
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Label("Play Together", Type.display(24), Modifier.semantics { heading() }, shrinkTo = 0.7f, caps = true)
            Label("Up to ${MatchRules.MAX_PLAYERS} players, nearby or online.", Type.text(15), color = Ink.softText)
        }
        RaisedKey({ game.open(Screen.MULTIPLAYER) }, Modifier.fillMaxWidth().heightIn(min = 69.dp), Ink.accent, Ink.accentEdge, radius = 20, depth = 7, label = "Multiplayer") {
            Row(Modifier.padding(horizontal = 12.dp), horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                Glyph(R.drawable.ic_group, 24, Ink.onAccent)
                Label("Multiplayer", Type.display(20), Modifier.weight(1f, fill = false), Ink.onAccent, shrinkTo = 0.7f, caps = true)
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            SmallKey("Invite", ::invite, Modifier.weight(1f), R.drawable.ic_share)
            SmallKey("Enter Code", { game.open(Screen.MULTIPLAYER); together.enterCode() }, Modifier.weight(1f), R.drawable.ic_keyboard)
        }
    }
}

@Composable
fun GamesCard() = GameCard(spacing = 14) {
    Tag("Games to play together")
    GameLine("Survive", "Last one standing wins.", R.drawable.ic_shield, Ink.accentInk)
    GameLine("Sprint", "Best score, or first to the target.", R.drawable.ic_timer, Ink.gold)
    GameLine("Tag Team", "Rescue your partner with rings.", R.drawable.ic_group, Ink.gem)
}

@Composable
private fun GameLine(title: String, text: String, icon: Int, color: Color) = Row(
    Modifier.semantics(mergeDescendants = true) {}, horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically,
) {
    Glyph(icon, 26, color)
    Column(Modifier.weight(1f)) {
        Label(title, Type.label(15), align = TextAlign.Start, caps = true)
        Label(text, Type.text(14), color = Ink.mutedText, align = TextAlign.Start)
    }
}

// MARK: - The page

/** Finding players, the team before a game, and the team again during and after a match. */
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
            inTeam -> if (match.isHost) "Battle Game" else "${match.hostName}’s Team"
            else -> "Multiplayer"
        },
        safe, ::back, if (inTeam && !showsPicker) "Leave team" else "Back",
        footer = if (!inTeam || showsPicker || match.phase == MatchPhase.JOINING) null else ({ TeamButton(together, match, lobby) }),
    ) {
        when {
            showsPicker -> ModePicker(match) { mode ->
                center.setMode(mode)
                picking = false
            }
            match.phase == MatchPhase.JOINING -> {
                Spinner(Modifier.padding(top = 60.dp), 32)
                val name = match.joiningName
                Label(if (name.startsWith("game ")) "Joining $name…" else "Joining $name’s game…", Type.text(16, FontWeight.SemiBold), color = Ink.softText)
            }
            lobby -> {
                MembersCard(together, match, lobby = true)
                Hint(lobbyHint(match))
                ModeCard(match, if (match.canPickGame) null else if (match.isHost) "You can change the game once the match is over." else "${match.hostName} picks the game.") { picking = true }
                if (match.reconnecting) Reconnecting()
            }
            match.phase == MatchPhase.HOST_LOBBY -> {
                MembersCard(together, match, lobby = false)
                Hint(startHint(match))
                if (match.reconnecting) Reconnecting()
                ModeCard(match, null) { picking = true }
                AddPlayers(together, match)
                if (match.hasRoom && center.canInviteOnline && !match.hasNearbyMembers) OnlineCard(together, match)
            }
            match.phase == MatchPhase.GUEST_LOBBY -> {
                MembersCard(together, match, lobby = false)
                ModeCard(match, "${match.hostName} picks the game.") {}
                Hint(
                    if (match.isReady) "Waiting for ${match.hostName} to start. Tap again if you’re not ready."
                    else "Tap Ready when you are. ${match.hostName} starts the game.",
                )
                if (match.reconnecting) Reconnecting()
                AddPlayers(together, match)
            }
            else -> Looking(game, together, match)
        }
    }
}

@Composable
private fun TeamButton(together: Together, match: MatchState, lobby: Boolean) {
    val center = together.center
    when {
        lobby && match.isHost ->
            MenuButton("Start Game", center::requestRematch, primary = true, enabled = match.phase == MatchPhase.RESULTS && match.canRematch && match.everyoneWantsRematch)
        lobby -> MenuButton(
            if (match.meWantsRematch) "Ready ✓" else "Ready", center::requestRematch, primary = !match.meWantsRematch,
            enabled = match.canRematch && !match.meWantsRematch,
        )
        match.isHost -> MenuButton("Start Game", center::startGame, primary = true, enabled = match.canStart)
        else -> MenuButton(if (match.isReady) "Ready ✓" else "Ready", center::toggleReady, primary = !match.isReady)
    }
}

@Composable
private fun Hint(text: String) = Label(text, Type.text(14), color = Ink.softText)

@Composable
private fun Reconnecting() = Label("Reconnecting…", Type.label(13), color = Ink.flame, caps = true)

/** Not at the game's size yet. */
private val MatchState.hasRoom: Boolean get() = members.size < (mode.requiredPlayers ?: MatchRules.MAX_PLAYERS)

// MARK: - Looking for players

@Composable
private fun Looking(game: GameModel, together: Together, match: MatchState) {
    match.linkInvite?.let { LinkCard(together, it) }
    match.problem?.let { ProblemCard(it, together.center::dismissProblem) }
    NameCard(game, together)
    FriendsRow(game)
    PlayersCard(together, match, "Players nearby", match.nearby, if (match.isLooking) "Looking for players…" else "Not looking right now.")
    Hint(
        if (match.nearby.isNotEmpty()) "Tap + to add a player. The first to add someone is the captain and picks the game."
        else "Other phones show up here when Stay Low is open, on the same Wi‑Fi or on one phone’s hotspot.",
    )
    if (together.center.canInviteOnline) OnlineCard(together, match)
}

@Composable
private fun LinkCard(together: Together, invite: LinkInvite) = GameCard(outline = Ink.accentEdge, padding = PaddingValues(20.dp), spacing = 12, align = Alignment.CenterHorizontally) {
    Glyph(R.drawable.ic_drafts, 34, Ink.accentInk)
    Label(invite.from?.let { "$it invited you to race" } ?: "You’re invited to race", Type.text(20, FontWeight.Bold))
    Label("Game ${InviteCode.formatted(invite.code)} · over the internet", Type.text(14), color = Ink.mutedText)
    SmallKey("Join", { together.online(together.center::joinLinkedGame) }, Modifier.fillMaxWidth(), R.drawable.ic_group, primary = true)
    TextLink("Not now", together.center::dismissLinkInvite)
}

@Composable
private fun ProblemCard(problem: MatchProblem, onClose: () -> Unit) = GameCard(outline = Ink.flame, padding = PaddingValues(start = 16.dp, top = 6.dp, end = 4.dp, bottom = 6.dp)) {
    Row(Modifier.heightIn(min = 44.dp), verticalAlignment = Alignment.CenterVertically) {
        Label(
            when (problem) {
                MatchProblem.VersionMismatch -> "The phones have different versions of Stay Low. Update them all, then try again."
                MatchProblem.ConnectionLost -> "The connection was lost. Make sure the phones are near each other and try again."
                MatchProblem.HostLeft -> "The host left the game."
                is MatchProblem.Refused -> problem.reason
            },
            Type.text(15, FontWeight.SemiBold), Modifier.weight(1f), align = TextAlign.Start,
        )
        IconTap(R.drawable.ic_close, "Close", onClose, tint = Ink.mutedText)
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
        if (players.isEmpty()) Label(empty, Type.text(15), Modifier.padding(vertical = 12.dp), Ink.mutedText, TextAlign.Start)
        players.forEachIndexed { i, player ->
            if (i > 0) Rule()
            Row(Modifier.fillMaxWidth().heightIn(min = 56.dp), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                Glyph(R.drawable.ic_mobile_sound, 24, Ink.sky)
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
        ) { Box(Modifier.size(40.dp).background(Ink.accent, CircleShape), contentAlignment = Alignment.Center) { Glyph(R.drawable.ic_add, 26, Ink.onAccent) } }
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

/** Friends anywhere, by link or code. */
@Composable
private fun OnlineCard(together: Together, match: MatchState) = GameCard(padding = PaddingValues(18.dp)) {
    Tag("Friends anywhere")
    Label("Play over the internet. Share a link on WhatsApp or Messages, or enter a friend’s code.", Type.text(14), color = Ink.mutedText, align = TextAlign.Start)
    val code = match.hostCode
    if (code != null) {
        Row(Modifier.fillMaxWidth().heightIn(min = 36.dp), verticalAlignment = Alignment.CenterVertically) {
            Label("Your code", Type.text(14, FontWeight.SemiBold), Modifier.weight(1f), Ink.mutedText, TextAlign.Start)
            if (match.roomOpen) SelectionContainer { Label(InviteCode.formatted(code), Type.label(20)) } else Spinner()
        }
    }
    SmallKey(if (code == null) "Share Invite Link" else "Share Again", together::shareCode, Modifier.fillMaxWidth(), R.drawable.ic_share, primary = true)
    if (code == null && !match.isHost) SmallKey("Enter Code", together::enterCode, Modifier.fillMaxWidth(), R.drawable.ic_keyboard)
}

// MARK: - The team

@Composable
private fun MembersCard(together: Together, match: MatchState, lobby: Boolean) =
    GameCard(outline = Ink.accentEdge, padding = PaddingValues(start = 16.dp, top = 12.dp, end = 8.dp, bottom = 6.dp), spacing = 4) {
        Tag(if (match.mode == MatchMode.TAG_DUO) match.mode.title else "${match.mode.title} · ${match.members.size}/${MatchRules.MAX_PLAYERS}")
        match.members.forEachIndexed { i, member ->
            if (i > 0) Rule()
            val isMe = member.id == match.myId
            Row(Modifier.fillMaxWidth().heightIn(min = 56.dp), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                PlayerBall(i, isMe, 28, i + 1)
                Label(if (isMe) "${member.name} (you)" else member.name, Type.text(17, FontWeight.SemiBold), Modifier.weight(1f), align = TextAlign.Start, lines = 1)
                VoiceKey(together, member.id, isMe)
                MemberStatus(together, match, member, i, lobby)
                val id = match.playerIds[member.id]
                // Nearby players are in the room with you: nothing to report to.
                if (!isMe && id != null) SafetyMenu(together, SafetyPerson(id, member.name)) else Box(Modifier.size(4.dp))
            }
        }
    }

@Composable
private fun MemberStatus(together: Together, match: MatchState, member: MatchPlayer, place: Int, lobby: Boolean) {
    val isMe = member.id == match.myId
    val them = match.opponents.firstOrNull { it.id == member.id }
    if (lobby && match.phase == MatchPhase.PLAYING && them != null && them.result == null && !them.gone) {
        Tag("Playing", Ink.accentInk)
        return Pill("Watch", together.center::watch, label = "Watch ${member.name}")
    }
    val ready = when {
        place == 0 || member.id == match.hostId -> true
        !lobby -> member.id in match.readyIds
        isMe -> match.meWantsRematch
        else -> them?.wantsRematch == true
    }
    val gone = lobby && !isMe && (them == null || them.gone)
    val text = if (gone) "Left" else if (ready) "Ready" else "Not ready"
    val team = if (match.mode == MatchMode.TAG_TEAM && !lobby) " · Team ${MatchRules.team(place, match.mode) + 1}" else ""
    Tag(text + team, if (ready && !gone) Ink.accentInk else Ink.mutedText)
}

/** The player's own microphone, or whether they hear someone on this phone. */
@Composable
private fun VoiceKey(together: Together, member: String, isMe: Boolean) {
    val talk = together.talk
    if (member !in talk.inVoice) return
    if (isMe) {
        val off = talk.isMuted || talk.micDenied
        IconTap(
            if (off) R.drawable.ic_mic_off else R.drawable.ic_mic, micLabel(talk), { together.voice.setMuted(!talk.isMuted) },
            tint = if (off) Ink.mutedText else Ink.accentInk, enabled = !talk.micDenied,
        )
    } else {
        val off = member in talk.silenced
        IconTap(
            if (off) R.drawable.ic_volume_off else R.drawable.ic_volume_up, if (off) "Hear this player" else "Stop hearing this player",
            { together.voice.setSilenced(member, !off) }, tint = if (off) Ink.mutedText else Ink.accentInk,
        )
    }
}

/** "…": [first], then Report and Block. */
@Composable
fun SafetyMenu(together: Together, person: SafetyPerson, enabled: Boolean = true, first: List<Choice> = emptyList()) = IconTap(
    R.drawable.ic_more_horiz, "More for ${person.name}",
    {
        together.sheet = Sheet.Menu(
            person.name,
            first + Choice("Report", R.drawable.ic_feedback) { together.sheet = Sheet.Report(person) } +
                Choice("Block", R.drawable.ic_back_hand, isDanger = true) { together.sheet = Sheet.Block(person) },
        )
    },
    enabled = enabled,
)

/** The chosen game. Without a [note], the captain can tap it to change the game. */
@Composable
private fun ModeCard(match: MatchState, note: String?, onPick: () -> Unit) {
    val source = remember { MutableInteractionSource() }
    GameCard(
        if (note == null) Modifier.press(source, action = onPick) else Modifier.semantics(mergeDescendants = true) {},
        outline = Ink.accentEdge, padding = PaddingValues(16.dp),
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Tag("Game")
                Label(match.mode.title, Type.text(20, FontWeight.Bold), align = TextAlign.Start)
                Label(match.mode.summary, Type.text(14), color = Ink.mutedText, align = TextAlign.Start)
                Label(note ?: "Tap to change the game.", Type.text(13), color = Ink.mutedText, align = TextAlign.Start)
            }
            if (note == null) Glyph(R.drawable.ic_chevron_right, 26, Ink.mutedText)
        }
    }
}

@Composable
private fun ModePicker(match: MatchState, onPick: (MatchMode) -> Unit) {
    for (group in ModeGroup.entries) {
        val active = match.mode.group == group
        GameCard(outline = if (active) Ink.accentEdge else Color.Transparent, padding = PaddingValues(16.dp)) {
            Tag(group.title)
            // Survive's names are long.
            val row = if (group == ModeGroup.SURVIVE) 2 else 3
            for (modes in MatchMode.entries.filter { it.group == group }.chunked(row)) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    for (mode in modes) GameChip(mode.option, mode == match.mode, { onPick(mode) }, Modifier.weight(1f), size = 13)
                    repeat(row - modes.size) { Box(Modifier.weight(1f)) }
                }
            }
            Label(if (active) match.mode.summary else group.summary, Type.text(14), color = Ink.mutedText, align = TextAlign.Start)
        }
    }
}

private fun startHint(match: MatchState): String {
    val needed = match.mode.requiredPlayers
    return when {
        match.members.size < 2 -> "Add players below with +. Up to ${MatchRules.MAX_PLAYERS}."
        needed != null && match.members.size != needed -> "${match.mode.title} needs $needed players (${match.members.size}/$needed)."
        match.notReady.isNotEmpty() -> "Waiting for ${listed(match.notReady.map { it.name })} to tap Ready."
        match.mode == MatchMode.TAG_TEAM -> "Everyone’s ready. Teams: 1st and 3rd against 2nd and 4th."
        else -> "Everyone’s ready."
    }
}

private fun lobbyHint(match: MatchState): String {
    val still = match.stillPlaying.map { it.name }
    val waiting = match.staying.filter { !it.wantsRematch && it.id != match.hostId }.map { it.name }
    return when {
        still.isNotEmpty() ->
            "${listed(still)} still playing. " + if (match.isHost) "Start the next game once they’re out and Ready." else "Tap Ready for the next game."
        !match.canRematch -> if (match.isHost) "No one left to play. Go back to add players." else "${match.hostName} left the team."
        match.isHost -> if (waiting.isNotEmpty()) "Waiting for ${listed(waiting)} to tap Ready." else "Everyone’s ready."
        match.meWantsRematch -> "Waiting for ${match.hostName} to start."
        else -> "Tap Ready when you are. ${match.hostName} starts the game."
    }
}

/** Opens Friends, with a red count while requests wait. */
@Composable
fun FriendsRow(game: GameModel, primary: Boolean = false) {
    val together = game.together
    val waiting = together.player.received.size
    LaunchedEffect(Unit) { together.profile.loadFriends() }
    Box(Modifier.fillMaxWidth()) {
        RaisedKey(
            { game.open(Screen.FRIENDS) }, Modifier.fillMaxWidth().heightIn(min = 54.dp), if (primary) Ink.accent else Ink.key, if (primary) Ink.accentEdge else Ink.keyEdge,
            radius = 14, depth = 4, label = if (waiting > 0) "Friends, ${count(waiting, "request")} waiting" else "Friends",
        ) {
            val color = if (primary) Ink.onAccent else Ink.text
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                Glyph(R.drawable.ic_group, 22, color)
                Label("Friends", Type.label(15), color = color, caps = true)
            }
        }
        Badge(waiting, Modifier.align(Alignment.TopEnd).offset(4.dp, (-6).dp))
    }
}
