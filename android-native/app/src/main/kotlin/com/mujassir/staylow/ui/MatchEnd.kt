package com.mujassir.staylow.ui

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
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
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.GameModel
import com.mujassir.staylow.R
import com.mujassir.staylow.SafetyPerson
import com.mujassir.staylow.Together
import com.mujassir.staylow.engine.HapticCue
import com.mujassir.staylow.engine.MatchMode
import com.mujassir.staylow.engine.MatchOutcome
import com.mujassir.staylow.engine.MatchRules
import com.mujassir.staylow.engine.MatchRunResult
import com.mujassir.staylow.engine.ModeGroup
import com.mujassir.staylow.net.MatchState
import com.mujassir.staylow.net.Opponent
import com.mujassir.staylow.net.VoiceState
import com.mujassir.staylow.net.andList
import kotlinx.coroutines.delay

private const val FALL_MS = 700L
private const val CHEER_MS = 2_400L

// MARK: - In play

/** Mute and unmute, where Pause is in other runs. Only while voice chat is on. */
@Composable
fun MicKey(together: Together) {
    val talk = together.talk
    if (!talk.isActive) return
    val off = talk.isMuted || talk.micDenied
    Box(Modifier.size(48.dp), contentAlignment = Alignment.Center) {
        RaisedKey(
            { together.voice.setMuted(!talk.isMuted) }, Modifier.fillMaxSize().padding(horizontal = 4.dp, vertical = 3.dp), radius = 13, depth = 3,
            enabled = !talk.micDenied, dimmed = 1f, label = micLabel(talk),
        ) {
            Glyph(
                if (off) R.drawable.ic_mic_off else R.drawable.ic_mic, 22, if (off) Ink.mutedText else Ink.text,
                Modifier.alpha(if (talk.status == VoiceState.Status.CONNECTING) 0.5f else 1f),
            )
        }
    }
}

fun micLabel(talk: VoiceState): String = if (talk.micDenied) "Microphone not allowed" else if (talk.isMuted) "Unmute" else "Mute"

/** The others' scores, and warnings. */
@Composable
fun BoxScope.MatchHud(game: GameModel, playing: Boolean) {
    val hud = game.hud
    val mode = hud.match ?: return
    val match = game.together.match
    Column(
        Modifier.align(Alignment.TopCenter).padding(top = 64.dp, start = 12.dp, end = 12.dp),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        MatchChip(game, mode, match)
        val pop = scaleIn(swing(0.3f, 0.7f), 0.6f) + fadeIn()
        val attack = hud.attack
        AnimatedVisibility(playing && attack != null, enter = pop, exit = fadeOut() + scaleOut()) {
            // Kept while it fades out.
            val shown = remember { attack }
            if (shown != null) Warning(R.drawable.ic_warning, "${shown.title} incoming!", speak = true)
        }
        val high = hud.highTenths
        if (playing && high != null) Warning(R.drawable.ic_arrow_downward, "Get low! ${high / 10}.${high % 10}")
    }
    RescueHeart(match, Modifier.align(Alignment.TopEnd).padding(top = 112.dp, end = 14.dp))
}

@Composable
private fun Warning(icon: Int, text: String, speak: Boolean = false) = Row(
    Modifier.background(Ink.flame, CircleShape).padding(horizontal = 16.dp, vertical = 10.dp)
        .then(if (speak) Modifier.semantics { liveRegion = LiveRegionMode.Assertive } else Modifier),
    horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically,
) {
    Glyph(icon, 20, Color.White)
    Label(text, Type.label(15), color = Color.White, lines = 1, caps = true)
}

@Composable
private fun MatchChip(game: GameModel, mode: MatchMode, match: MatchState) = Row(
    Modifier.background(Ink.key.copy(alpha = 0.92f), CircleShape).padding(horizontal = 14.dp, vertical = 8.dp),
    horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically,
) {
    val hud = game.hud
    @Composable
    fun Line() = Spacer(Modifier.size(1.dp, 16.dp).background(Ink.divider))
    val target = mode.target
    if (target != null) {
        val unit = when (mode) {
            MatchMode.RINGS_100 -> "rings"
            MatchMode.BARS_100 -> "bars"
            else -> "pts"
        }
        Label("${minOf(hud.matchProgress, target)}/$target $unit", Type.label(14), color = Ink.accentInk, lines = 1)
        Line()
    }
    if (mode.timeLimit != null) {
        Label(clock(hud.timeLeft.toLong()), Type.label(14), color = if (hud.timeLeft < 10) Ink.flame else Ink.text, lines = 1)
        Line()
    }
    val partner = match.partner
    val only = match.opponents.singleOrNull()
    when {
        match.reconnecting -> Label("Reconnecting…", Type.label(13), color = Ink.flame, lines = 1, caps = true)
        mode == MatchMode.TAG_TEAM -> {
            val ours = hud.score + (partner?.score ?: 0)
            Label("Team ${number(ours)}", Type.label(14), color = Ink.accentInk, lines = 1)
            if (match.bothInBonus) Bonus()
            Line()
            Label("Them ${number(match.opponents.filter { it.team != match.myTeam }.sumOf { it.score })}", Type.label(14), lines = 1)
        }
        mode == MatchMode.TAG_DUO && partner != null -> {
            if (match.bothInBonus) {
                Bonus()
                Line()
            }
            PlayerBall(partner.colorIndex)
            val text = when {
                partner.gone -> "${partner.name} left"
                partner.rescue != null -> "${partner.name} is down"
                !partner.alive -> "${partner.name} is out"
                else -> "With ${partner.name}"
            }
            Label(text, Type.label(13), Modifier.weight(1f, fill = false), if (partner.inRun) Ink.mutedText else Ink.flame, lines = 1, caps = true)
        }
        only != null -> {
            PlayerBall(only.colorIndex)
            Label(standing(only, mode), Type.label(13), Modifier.weight(1f, fill = false), if (only.alive) Ink.mutedText else Ink.accentInk, lines = 1, caps = true)
            Label(mode.shown(only.score, only.progress), Type.label(14), lines = 1)
        }
        else -> for (player in match.opponents) {
            val shown = mode.shown(player.score, player.progress)
            Row(
                Modifier.alpha(if (player.inRun) 1f else 0.45f)
                    .clearAndSetSemantics { contentDescription = "${player.name}, $shown" + if (player.alive) "" else ", out" },
                horizontalArrangement = Arrangement.spacedBy(5.dp), verticalAlignment = Alignment.CenterVertically,
            ) {
                PlayerBall(player.colorIndex)
                Label(shown, Type.label(14), lines = 1)
            }
        }
    }
}

@Composable
private fun Bonus() = Label("×1.2", Type.label(12), Modifier.semantics { contentDescription = "Points times 1.2" }, Ink.gold, lines = 1)

private fun standing(player: Opponent, mode: MatchMode): String {
    val survive = mode.group == ModeGroup.SURVIVE
    return when {
        player.gone -> "${player.name} left"
        player.rescue != null -> "${player.name} is down!"
        player.alive -> "vs ${player.name}"
        player.result?.finished == true -> if (survive) "${player.name} wins!" else "${player.name} finished!"
        else -> if (survive) "${player.name} is out!" else "${player.name} done"
    }
}

/** Tag Team: fills as the partner collects rings. Both partners see the same heart. */
@Composable
private fun RescueHeart(match: MatchState, modifier: Modifier) {
    val partner = match.partner ?: return
    val mine = match.myRescue
    val rescue = mine ?: partner.rescue?.takeIf { match.myResult == null } ?: return
    val caption = if (mine != null) "You’re down, ${partner.name} is collecting rings" else "Rescue ${partner.name}, pick up rings"
    val filled by animateFloatAsState(rescue.fraction, swing(0.3f, 0.7f), label = "heart")
    Row(
        modifier.background(Ink.key.copy(alpha = 0.92f), CircleShape).padding(horizontal = 10.dp, vertical = 6.dp)
            .clearAndSetSemantics { contentDescription = "$caption. ${rescue.got} of ${rescue.need} rings." },
        horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically,
    ) {
        Box {
            Glyph(R.drawable.ic_favorite, 24, Ink.flame.copy(alpha = 0.25f))
            Glyph(
                R.drawable.ic_favorite, 24, Ink.flame,
                Modifier.drawWithContent { clipRect(top = size.height * (1 - filled)) { this@drawWithContent.drawContent() } },
            )
        }
        Label("${rescue.got}/${rescue.need}", Type.label(14), lines = 1)
    }
}

// MARK: - After the run

/** In place of Game Over: the wait for the others, then the result. */
@Composable
fun MatchEnd(game: GameModel, modifier: Modifier) {
    val match = game.together.match
    val mode = game.hud.match ?: return
    // Down, but a partner is on the way.
    if (match.myRescue != null) return
    val won = match.outcome == MatchOutcome.WIN && !match.cancelled
    var fell by remember { mutableStateOf(false) }
    var cheered by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        delay(FALL_MS)
        fell = true
    }
    LaunchedEffect(won, fell) {
        if (!won || !fell || cheered) return@LaunchedEffect
        game.haptics.play(HapticCue.CELEBRATE)
        delay(CHEER_MS)
        cheered = true
    }
    if (match.watching && !won) return Box(Modifier.fillMaxSize()) { WatchingBar(game.together, Modifier.align(Alignment.BottomCenter)) }
    if (!fell) return
    // Who's a friend already, for the "…" menus.
    LaunchedEffect(match.profileIds) { if (match.profileIds.isNotEmpty()) game.together.profile.loadFriends() }
    Scrim()
    when {
        won && !cheered -> Winner(game)
        else -> Panel(modifier, padding = PaddingValues(horizontal = 18.dp, vertical = 28.dp), scrolls = true) {
            when {
                match.cancelled -> {
                    GameTitle("Match Ended")
                    Label("The host left, so this match doesn’t count.", Type.text(15, FontWeight.SemiBold), color = Ink.softText)
                    LobbyAndExit(game)
                }
                match.outcome != null -> Results(game, match, mode, match.outcome!!)
                else -> Waiting(game, match, mode)
            }
        }
    }
    if (won && !game.reduceMotion) Confetti()
}

@Composable
private fun Winner(game: GameModel) {
    val size = remember { Animatable(if (game.reduceMotion) 1f else 0.4f) }
    LaunchedEffect(Unit) { size.animateTo(1f, spring(0.5f, 200f)) }
    Column(
        Modifier.graphicsLayer { scaleX = size.value; scaleY = size.value }.semantics { liveRegion = LiveRegionMode.Assertive },
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Glyph(R.drawable.ic_trophy, 110, Ink.ringGold)
        BlockText("YOU WIN!", 52, Ink.accent, Ink.accentEdge, 5)
    }
}

@Composable
private fun LobbyAndExit(game: GameModel) = TouchGuard {
    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        MenuButton("Lobby", game.together.center::openLobby, Modifier.weight(1f))
        MenuButton("Exit", game::exitMatch, Modifier.weight(1f))
    }
}

private class Line(val id: String, val name: String, val ball: Int, val detail: String, val value: String, val place: Int? = null)

@Composable
private fun Table(together: Together, match: MatchState, lines: List<Line>) = Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp)).background(Ink.key)) {
    val people = lines.associate { it.id to if (it.id == ME) null else match.profileId(it.id) }
    val anyMenu = people.values.any { it != null }
    lines.forEachIndexed { i, line ->
        if (i > 0) Rule()
        Row(
            Modifier.fillMaxWidth().then(if (line.id == ME) Modifier.background(Ink.accent.copy(alpha = 0.14f)) else Modifier)
                .heightIn(min = 66.dp).padding(start = 12.dp, end = if (anyMenu) 2.dp else 14.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            PlayerLine(together, match, line, Modifier.weight(1f))
            val id = people[line.id]
            if (id != null) SafetyMenu(together, SafetyPerson(id, line.name), isOnline = line.id in match.playerIds)
            // Keeps the scores in one column.
            else if (anyMenu) Spacer(Modifier.width(40.dp))
        }
    }
}

/**
 * Avatar with a trophy (before the places are known, their ball), then the place and time under
 * the name, so the score always has its own room.
 */
@Composable
private fun PlayerLine(together: Together, match: MatchState, line: Line, modifier: Modifier) = BoxWithConstraints(modifier.semantics(mergeDescendants = true) {}) {
    // On the narrowest phones a huge score gets smaller before the name and time go.
    val room = (maxWidth - (42 + 13 + 10 + 60).dp).coerceAtLeast(40.dp)
    val isMe = line.id == ME
    val member = match.members.firstOrNull { it.id == if (isMe) match.myId else line.id }
    Row(verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.padding(end = 13.dp)) {
            AvatarView(if (isMe) together.avatar else member?.avatar, member?.name ?: line.name, 42)
            Box(Modifier.align(Alignment.BottomEnd).offset(6.dp, 4.dp)) {
                if (line.place == null) PlayerBall(line.ball, isMe = isMe, size = 18) else TrophyBadge(line.place)
            }
        }
        Column(Modifier.weight(1f)) {
            Label(line.name, Type.text(17, FontWeight.SemiBold), align = TextAlign.Start, lines = 1)
            Row {
                if (line.place != null) Label(ordinal(line.place), Type.label(13), color = if (line.place == 1) Ink.accentInk else Ink.mutedText, lines = 1)
                Label(if (line.place != null) " · ${line.detail}" else line.detail, Type.text(13, FontWeight.SemiBold), Modifier.weight(1f, fill = false), Ink.mutedText, TextAlign.Start, shrinkTo = 0.65f)
            }
        }
        Label(line.value, Type.label(19), Modifier.padding(start = 10.dp).widthIn(max = room), align = TextAlign.End, shrinkTo = 0.5f)
    }
}

/** A small trophy for the top three, on a corner of the avatar. */
@Composable
private fun TrophyBadge(place: Int) {
    val color = when (place) {
        1 -> Color(.93f, .66f, .10f)
        2 -> Color(.62f, .66f, .72f)
        3 -> Color(.74f, .44f, .22f)
        else -> return
    }
    Box(Modifier.size(22.dp).background(Ink.key, CircleShape).border(1.dp, Ink.divider, CircleShape), contentAlignment = Alignment.Center) {
        Glyph(R.drawable.ic_trophy, 15, color)
    }
}

@Composable
private fun Waiting(game: GameModel, match: MatchState, mode: MatchMode) {
    val mine = match.myResult
    val survive = mode.group == ModeGroup.SURVIVE
    val limit = mode.timeLimit
    GameTitle(
        when {
            mine?.finished == true -> if (survive) "Last One Standing!" else "Finished!"
            mode.target != null && match.opponents.any { it.result?.finished == true } -> "Race Over"
            limit != null && mine != null && mine.elapsed >= limit - 0.01 -> "Time’s Up"
            else -> "You’re Out"
        },
    )
    val playing = match.stillPlaying
    Label(
        when (playing.size) {
            0 -> "Finishing…"
            1 -> "${playing[0].name} is still playing."
            else -> "${playing.size} players are still playing."
        },
        Type.text(15, FontWeight.SemiBold), color = Ink.softText,
    )
    Table(
        game.together, match,
        listOf(Line(ME, "You", match.myIndex, time(mine?.elapsed ?: game.hud.seconds.toDouble()), mode.shown(mine?.score ?: game.hud.score, mine?.progress ?: 0))) +
            match.opponents.map {
                val detail = it.result?.let { result -> time(result.elapsed) } ?: if (it.gone) "Left" else if (match.reconnecting) "Reconnecting…" else "Playing"
                Line(it.id, it.name, it.colorIndex, detail, mode.shown(it.score, it.progress))
            },
    )
    Spinner()
    TouchGuard { MenuButton("Watch", game.together.center::watch, primary = true) }
    LobbyAndExit(game)
}

@Composable
private fun Results(game: GameModel, match: MatchState, mode: MatchMode, outcome: MatchOutcome) {
    val duo = mode == MatchMode.TAG_DUO
    val headline = when (outcome) {
        MatchOutcome.WIN -> if (mode == MatchMode.TAG_TEAM) "Your Team Wins!" else "You Win!"
        MatchOutcome.DRAW -> if (duo) "Game Over" else "Draw"
        MatchOutcome.LOSE -> if (mode == MatchMode.TAG_TEAM) "Your Team Lost" else if (match.opponents.size > 1) "${ordinal(match.place)} Place" else "You Lose"
    }
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        GameTitle(headline, size = 34, color = if (outcome == MatchOutcome.WIN) Ink.accentInk else Ink.text)
        Tag(mode.title)
    }
    val mine = match.myResult ?: MatchRunResult(game.hud.score, game.hud.seconds.toDouble(), atBottom = false)
    Table(game.together, match, ranked(match, mode, mine))
    if (mode.isTeam) Label(teamSummary(match, mode, mine), Type.text(15, FontWeight.SemiBold), color = Ink.softText)
    if (match.gemsWon > 0) {
        val reasons = buildList {
            if (match.gemsWon > match.teamGemsWon + match.rescueGemsWon) add("the win")
            if (match.rescueGemsWon > 0) add("rescues")
            if (match.teamGemsWon > 0) add("team score")
        }
        Row(
            Modifier.background(Ink.key, CircleShape).padding(horizontal = 16.dp, vertical = 7.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically,
        ) {
            Picture(Token.GEM, 20)
            Label("+${count(match.gemsWon, "gem")} for ${andList(reasons)}", Type.text(15, FontWeight.Bold), Modifier.weight(1f, fill = false))
        }
    }
    if (match.winGemsMissed) Label("Clear ${MatchRules.WIN_GEM_MIN_BARS} bars to earn gems for a win.", Type.text(14, FontWeight.SemiBold), color = Ink.mutedText)
    rematchNote(match)?.let { Label(it, Type.text(14, FontWeight.SemiBold), color = if (match.canRematch) Ink.accentInk else Ink.mutedText) }
    TouchGuard {
        MenuButton(
            if (match.meWantsRematch) "Waiting…" else "Rematch", game.together.center::requestRematch, primary = true,
            enabled = match.canRematch && !match.meWantsRematch,
        )
    }
    LobbyAndExit(game)
}

/** Everyone, best first. Every phone ranks the same way. */
private fun ranked(match: MatchState, mode: MatchMode, mine: MatchRunResult): List<Line> {
    class Entry(val id: String, val name: String, val ball: Int, val team: Int, val result: MatchRunResult)

    val entries = listOf(Entry(ME, "You", match.myIndex, match.myTeam, mine)) + match.opponents.map {
        Entry(it.id, it.name, it.colorIndex, it.team, it.result ?: MatchRunResult(it.score, 0.0, atBottom = false, forfeit = true))
    }
    return entries.map { entry ->
        var place = MatchRules.place(mode, entry.result, entries.filter { it !== entry }.map { it.result })
        var detail = if (entry.result.forfeit) "Left" else time(entry.result.elapsed)
        if (mode == MatchMode.TAG_TEAM) {
            val (us, them) = entries.partition { it.team == entry.team }
            place = if (MatchRules.teamOutcome(us.map { it.result }, them.map { it.result }) == MatchOutcome.LOSE) 2 else 1
            detail = "Team ${entry.team + 1} · $detail"
        }
        Line(entry.id, entry.name, entry.ball, detail, mode.shown(entry.result.score, entry.result.progress), place)
    }.sortedBy { it.place }
}

private fun teamSummary(match: MatchState, mode: MatchMode, mine: MatchRunResult): String {
    fun score(players: List<Opponent>) = players.sumOf { it.result?.score ?: it.score }
    val (us, them) = match.opponents.partition { it.team == match.myTeam }
    val rescues = count(match.teamRescues, "rescue")
    if (mode == MatchMode.TAG_DUO) {
        val lasted = (match.opponents.mapNotNull { it.result?.elapsed } + mine.elapsed).max()
        return "Team score ${number(mine.score + score(us))} · Lasted ${time(lasted)} · $rescues"
    }
    return "Your team ${number(mine.score + score(us))} · Them ${number(score(them))} · $rescues"
}

private fun rematchNote(match: MatchState): String? {
    val (gone, staying) = match.opponents.partition { it.gone }
    if (!match.canRematch) {
        if (staying.isEmpty()) return match.opponents.singleOrNull()?.let { "${it.name} left the match." } ?: "Everyone else left."
        return if (match.captainLeft) "The host left the match." else "${andList(gone.map { it.name })} left."
    }
    val asking = staying.filter { it.wantsRematch }.map { it.name }
    return when {
        asking.isNotEmpty() && !match.meWantsRematch -> "${andList(asking)} ${if (asking.size == 1) "wants" else "want"} a rematch!"
        gone.isNotEmpty() -> "${andList(gone.map { it.name })} left."
        else -> null
    }
}

private fun time(seconds: Double) = clock(seconds.toLong())

@Composable
private fun WatchingBar(together: Together, modifier: Modifier) {
    val still = together.match.stillPlaying
    Row(
        modifier.padding(horizontal = 20.dp, vertical = 16.dp).widthIn(max = 420.dp).background(Ink.key.copy(alpha = 0.95f), CircleShape)
            .padding(start = 18.dp, end = 8.dp, top = 2.dp, bottom = 2.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically,
    ) {
        Glyph(R.drawable.ic_visibility, 20, Ink.mutedText)
        Label(
            when (still.size) {
                0 -> "Finishing…"
                1 -> "Watching ${still[0].name}"
                else -> "Watching · ${still.size} still in"
            },
            Type.label(13), Modifier.weight(1f), align = TextAlign.Start, lines = 1, caps = true,
        )
        Pill("Options", together.center::stopWatching)
    }
}

// MARK: - Asked to join

private const val ME = "me"
