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
import androidx.compose.foundation.text.BasicText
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
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.GameModel
import com.mujassir.staylow.R
import com.mujassir.staylow.SafetyPerson
import com.mujassir.staylow.Together
import com.mujassir.staylow.engine.HapticCue
import com.mujassir.staylow.engine.MatchMeasure
import com.mujassir.staylow.engine.MatchMode
import com.mujassir.staylow.engine.MatchOutcome
import com.mujassir.staylow.engine.MatchRules
import com.mujassir.staylow.engine.MatchVerdict
import com.mujassir.staylow.engine.ModeGroup
import com.mujassir.staylow.engine.measure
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
        Modifier.align(Alignment.TopCenter).padding(top = 58.dp, start = 10.dp, end = 10.dp),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Players(game, mode, match)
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

/** Shows or hides the other players' balls on this phone. */
@Composable
fun OthersBallsKey(game: GameModel) = Box(Modifier.size(48.dp), contentAlignment = Alignment.Center) {
    val shown = game.progress.settings.showsOthers
    RaisedKey(
        { game.profile.changeSettings { copy(showsOthers = !showsOthers) } }, Modifier.fillMaxSize().padding(horizontal = 4.dp, vertical = 3.dp), radius = 13, depth = 3,
        label = if (shown) "Hide other players’ balls" else "Show other players’ balls",
    ) {
        Box(
            Modifier.size(28.dp).drawBehind {
                val back = Offset(center.x + 5.5.dp.toPx(), center.y - 4.dp.toPx())
                if (shown) drawCircle(Ink.sky, 7.5.dp.toPx(), back)
                else drawCircle(Ink.mutedText, 6.7.dp.toPx(), back, style = Stroke(1.6.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(2.8.dp.toPx(), 2.2.dp.toPx()))))
                val front = Offset(center.x - 4.dp.toPx(), center.y + 3.dp.toPx())
                drawCircle(Ink.key, 9.8.dp.toPx(), front)
                drawCircle(ownBall, 8.dp.toPx(), front)
            },
        )
    }
}

private class Entry(val name: String, val ball: Int, val isMe: Boolean, val value: String, val isIn: Boolean, val spoken: String)

/**
 * Everyone's name and the number this game is about, up to two lines on each side. You are first
 * on the left; in 2 v 2 your team is on the left. In the middle: the time left, or ×1.2 while
 * both partners are in.
 */
@Composable
private fun Players(game: GameModel, mode: MatchMode, match: MatchState) {
    val hud = game.hud
    val amIn = match.myResult == null && match.myRescue == null
    fun value(score: Int, progress: Int, isIn: Boolean, isDown: Boolean, left: Boolean, lasted: Double?) = when {
        left -> "Left"
        isDown -> "Down"
        // "10,000/10K" is too long here.
        mode.measure == MatchMeasure.SCORE -> number(if (mode.target == null) score else progress)
        mode.measure != MatchMeasure.TIME -> mode.shown(score, progress)
        lasted != null -> MatchVerdict.clock(lasted)
        // This phone's clock stops when its own run does.
        amIn -> MatchVerdict.clock(hud.seconds.toDouble())
        else -> if (isIn) "Still in" else "Out"
    }
    val mine = value(hud.score, hud.matchProgress, amIn, match.myRescue != null, false, match.myResult?.elapsed)
    val me = Entry("You", match.myIndex, true, mine, amIn, "You, $mine")
    fun entry(player: Opponent): Entry {
        val shown = value(player.score, player.progress, player.inRun, player.rescue != null, player.gone, player.result?.elapsed)
        val out = if (player.inRun || player.gone || player.rescue != null) "" else ", out"
        return Entry(player.name, player.colorIndex, false, shown, player.inRun, "${player.name}, $shown$out")
    }
    val left: List<Entry>
    val right: List<Entry>
    if (mode == MatchMode.TAG_TEAM) {
        val (us, them) = match.opponents.partition { it.team == match.myTeam }
        left = listOf(me) + us.map(::entry)
        right = them.map(::entry)
    } else {
        val all = listOf(me) + match.opponents.map(::entry)
        left = all.take((all.size + 1) / 2)
        right = all.drop(left.size)
    }
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Box(Modifier.weight(1f)) { Side(left) }
        val middle = Modifier.background(Ink.key.copy(alpha = 0.92f), CircleShape).padding(horizontal = 10.dp, vertical = 5.dp)
        if (mode.timeLimit != null) {
            Label(clock(hud.timeLeft.toLong()), Type.label(15), middle, if (hud.timeLeft < 10) Ink.flame else Ink.text, lines = 1)
        } else if (match.bothInBonus) Bonus(middle)
        Box(Modifier.weight(1f), contentAlignment = Alignment.TopEnd) { Side(right) }
    }
    if (match.reconnecting) {
        Label("Reconnecting…", Type.label(13), Modifier.background(Ink.key.copy(alpha = 0.92f), CircleShape).padding(horizontal = 14.dp, vertical = 7.dp), Ink.flame, lines = 1, caps = true)
    }
}

@Composable
private fun Side(entries: List<Entry>) = Column(
    Modifier.widthIn(max = 136.dp).padding(horizontal = 8.dp, vertical = 5.dp),
    verticalArrangement = Arrangement.spacedBy(3.dp),
) {
    for (entry in entries) {
        Row(
            Modifier.fillMaxWidth().alpha(if (entry.isIn) 1f else 0.5f).clearAndSetSemantics { contentDescription = entry.spoken },
            horizontalArrangement = Arrangement.spacedBy(5.dp), verticalAlignment = Alignment.CenterVertically,
        ) {
            PlayerBall(entry.ball, isMe = entry.isMe, size = 11)
            Outlined(entry.name, Type.text(12, FontWeight.SemiBold), Modifier.weight(1f))
            Outlined(entry.value, Type.label(13), color = if (entry.isMe) Ink.accentInk else Ink.text)
        }
    }
}

/** Bars pass right behind the names: a light edge around the letters keeps them readable. */
@Composable
private fun Outlined(text: String, style: TextStyle, modifier: Modifier = Modifier, color: Color = Ink.text) = Box(modifier) {
    val edge = with(LocalDensity.current) { 3.dp.toPx() }
    Label(text, style.copy(drawStyle = Stroke(edge, join = StrokeJoin.Round)), color = Ink.key, align = TextAlign.Start, lines = 1)
    Label(text, style, color = color, align = TextAlign.Start, lines = 1)
}

@Composable
private fun Bonus(modifier: Modifier) = Label("×1.2", Type.label(12), modifier.semantics { contentDescription = "Points times 1.2" }, Ink.gold, lines = 1)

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
        won && !cheered -> Winner(game, MatchVerdict(mode, match.runs(mode)).title)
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
private fun Winner(game: GameModel, reason: String) {
    val size = remember { Animatable(if (game.reduceMotion) 1f else 0.4f) }
    LaunchedEffect(Unit) { size.animateTo(1f, spring(0.5f, 200f)) }
    Column(
        Modifier.graphicsLayer { scaleX = size.value; scaleY = size.value }.semantics { liveRegion = LiveRegionMode.Assertive },
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        PlaceTrophy(1, 110)
        BlockText("YOU WIN!", 52, Ink.accent, Ink.accentEdge, 5)
        Label(reason, Type.label(17), Modifier.padding(horizontal = 24.dp), caps = true)
    }
}

@Composable
private fun LobbyAndExit(game: GameModel) = TouchGuard {
    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        MenuButton("Lobby", game.together.center::openLobby, Modifier.weight(1f))
        MenuButton("Exit", game::exitMatch, Modifier.weight(1f))
    }
}

private class Line(val id: String, val name: String, val ball: Int, val detail: String?, val value: String, val place: Int? = null)

@Composable
private fun Table(together: Together, match: MatchState, mode: MatchMode, lines: List<Line>) = Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp)).background(Ink.key)) {
    val people = lines.associate { it.id to if (it.id == ME) null else match.profileId(it.id) }
    val anyMenu = people.values.any { it != null }
    Row(
        Modifier.fillMaxWidth().padding(start = 14.dp, end = if (anyMenu) 42.dp else 14.dp, top = 7.dp, bottom = 7.dp).clearAndSetSemantics {},
        horizontalArrangement = Arrangement.SpaceBetween,
    ) {
        Label("Player", Type.label(11), color = Ink.mutedText, lines = 1, caps = true)
        Label(mode.measure.title, Type.label(11), color = Ink.mutedText, lines = 1, caps = true)
    }
    lines.forEach { line ->
        Rule()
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

/** Their cup, avatar (with their ball until the places are known) and name, then the game's number. */
@Composable
private fun PlayerLine(together: Together, match: MatchState, line: Line, modifier: Modifier) = BoxWithConstraints(modifier.semantics(mergeDescendants = true) {}) {
    // On the narrowest phones a huge score gets smaller before the name goes.
    val room = (maxWidth - ((if (line.place == null) 0 else 40) + 40 + 10 + 10 + 60).dp).coerceAtLeast(40.dp)
    val isMe = line.id == ME
    val member = match.members.firstOrNull { it.id == if (isMe) match.myId else line.id }
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        if (line.place != null) PlaceTrophy(line.place, 30)
        Box {
            AvatarView(if (isMe) together.avatar else member?.avatar, member?.name ?: line.name, 40)
            if (line.place == null) Box(Modifier.align(Alignment.BottomEnd).offset(6.dp, 4.dp)) { PlayerBall(line.ball, isMe = isMe, size = 18) }
        }
        Column(Modifier.weight(1f)) {
            Label(line.name, Type.text(17, FontWeight.SemiBold), align = TextAlign.Start, lines = 1)
            val detail = listOfNotNull(line.place?.let(::ordinal), line.detail).joinToString(" · ")
            if (detail.isNotEmpty()) {
                Label(detail, Type.text(13, FontWeight.SemiBold), color = if (line.place == 1) Ink.accentInk else Ink.mutedText, align = TextAlign.Start, shrinkTo = 0.65f)
            }
        }
        Label(line.value, Type.label(19), Modifier.widthIn(max = room), align = TextAlign.End, shrinkTo = 0.5f)
    }
}

/** The cup for a place: gold, silver or bronze with its number, and just the number after that. */
@Composable
private fun PlaceTrophy(place: Int, size: Int) = Box(Modifier.size(size.dp).clearAndSetSemantics {}, contentAlignment = Alignment.Center) {
    val colors = when (place) {
        1 -> listOf(Color(1f, .82f, .24f), Color(.90f, .56f, .04f))
        2 -> listOf(Color(.74f, .77f, .82f), Color(.48f, .52f, .59f))
        3 -> listOf(Color(.90f, .58f, .34f), Color(.62f, .34f, .15f))
        else -> null
    }
    // Sized with the cup, so a large font setting can't push the number out of the cup.
    val digit = with(LocalDensity.current) { (size * if (colors == null) 0.62f else 0.40f).dp.toSp() }
    if (colors != null) {
        Glyph(
            R.drawable.ic_trophy, size, Color.White,
            Modifier.graphicsLayer(compositingStrategy = CompositingStrategy.Offscreen)
                .drawWithContent {
                    drawContent()
                    drawRect(Brush.verticalGradient(colors), blendMode = BlendMode.SrcIn)
                },
        )
    }
    BasicText(
        "$place",
        if (colors == null) Modifier else Modifier.align(Alignment.TopCenter).offset(y = (size * 0.13f).dp),
        TextStyle(color = if (colors == null) Ink.mutedText else Color.White, fontSize = digit, lineHeight = digit, fontWeight = FontWeight.Black),
    )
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
        game.together, match, mode,
        listOf(Line(ME, "You", match.myIndex, "Out", soFar(mode, mine?.score ?: game.hud.score, mine?.progress ?: 0, mine?.elapsed ?: game.hud.seconds.toDouble()))) +
            match.opponents.map {
                val detail = if (it.gone) "Left" else if (it.result != null) "Out" else if (match.reconnecting) "Reconnecting…" else "Playing"
                Line(it.id, it.name, it.colorIndex, detail, soFar(mode, it.score, it.progress, it.result?.elapsed))
            },
    )
    Spinner()
    TouchGuard { MenuButton("Watch", game.together.center::watch, primary = true) }
    LobbyAndExit(game)
}

/** While others play on: the game's number so far. A time only counts once it has stopped. */
private fun soFar(mode: MatchMode, score: Int, progress: Int, elapsed: Double?) =
    if (mode.measure == MatchMeasure.TIME) elapsed?.let(MatchVerdict::clock) ?: "–" else mode.shown(score, progress)

@Composable
internal fun Results(game: GameModel, match: MatchState, mode: MatchMode, outcome: MatchOutcome) {
    val runs = remember(match.opponents, match.myResult, mode) { match.runs(mode) }
    val verdict = remember(runs) { MatchVerdict(mode, runs) }
    val duo = mode == MatchMode.TAG_DUO
    val headline = when (outcome) {
        MatchOutcome.WIN -> if (mode == MatchMode.TAG_TEAM) "Your Team Wins!" else "You Win!"
        MatchOutcome.DRAW -> if (duo) "Game Over" else "Draw"
        MatchOutcome.LOSE -> if (mode == MatchMode.TAG_TEAM) "Your Team Lost" else if (verdict.isLast) "You Lose" else "${ordinal(match.place)} Place"
    }
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        verdict.lines.first().place?.takeIf { it <= 3 }?.let { PlaceTrophy(it, 72) }
        GameTitle(headline, size = 34, color = if (outcome == MatchOutcome.WIN) Ink.accentInk else Ink.text)
        Tag(mode.title)
    }
    // Why it ended this way, so a winner with fewer rings makes sense.
    Column(
        Modifier.semantics(mergeDescendants = true) {},
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(5.dp),
    ) {
        Label(verdict.title, Type.label(15), caps = true)
        if (verdict.detail.isNotEmpty()) Label(verdict.detail, Type.text(14, FontWeight.SemiBold), color = Ink.softText)
    }
    Table(game.together, match, mode, ranked(match, mode, runs, verdict))
    if (mode.isTeam) Label("Your team made ${count(match.teamRescues, "rescue")}.", Type.text(15, FontWeight.SemiBold), color = Ink.softText)
    if (match.gemsWon > 0) {
        val reasons = buildList {
            if (match.gemsWon > match.teamGemsWon + match.rescueGemsWon) add("the win")
            if (match.rescueGemsWon > 0) add("rescues")
            if (match.teamGemsWon > 0) add("a team score of ${number(runs.filter { it.team == runs[0].team }.sumOf { it.result.score })}")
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

/** Best first. Every phone ranks the same way. */
private fun ranked(match: MatchState, mode: MatchMode, runs: List<MatchVerdict.Player>, verdict: MatchVerdict): List<Line> =
    runs.zip(verdict.lines).mapIndexed { i, (run, line) ->
        val player = match.opponents.getOrNull(i - 1)
        val detail = if (mode == MatchMode.TAG_TEAM) listOfNotNull("Team ${run.team + 1}", line.status).joinToString(" · ") else line.status
        Line(player?.id ?: ME, run.name, player?.colorIndex ?: match.myIndex, detail, line.value, line.place)
    }.sortedBy { it.place ?: 0 }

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
