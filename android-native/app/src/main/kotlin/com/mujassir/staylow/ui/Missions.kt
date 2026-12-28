package com.mujassir.staylow.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.R
import com.mujassir.staylow.engine.HapticCue
import com.mujassir.staylow.progression.Metric
import com.mujassir.staylow.progression.Mission
import com.mujassir.staylow.progression.MissionGroup
import com.mujassir.staylow.progression.Missions
import com.mujassir.staylow.progression.Period
import java.time.LocalDate
import kotlin.random.Random
import kotlinx.coroutines.delay

private const val PAD_TOP = 46

/** A spiral notepad: a red top with the rings, and the list on its paper. */
@Composable
private fun Notepad(title: String, content: @Composable ColumnScope.() -> Unit) {
    val colors = ink
    Column(
        Modifier.padding(top = 18.dp).fillMaxWidth().drawBehind {
            menuBox(colors.card, colors.cardEdge, 20f, 5f, 0f)
            val line = 3.dp.toPx()
            val red = PAD_TOP.dp.toPx()
            val round = CornerRadius(17.dp.toPx())
            drawPath(Path().apply { addRoundRect(RoundRect(Rect(line, line, size.width - line, red), round, round)) }, Color(0xFFFF4D57))
            drawRect(HomeInk, Offset(line, red), Size(size.width - 2 * line, line))
            for (i in 0..6) {
                val x = 34.dp.toPx() + i * (size.width - 68.dp.toPx()) / 6
                drawLine(HomeInk, Offset(x, (-11).dp.toPx()), Offset(x, 9.dp.toPx()), 9.dp.toPx(), StrokeCap.Round)
                drawLine(Color(0xFFE8EDF6), Offset(x, (-11).dp.toPx()), Offset(x, 9.dp.toPx()), 4.dp.toPx(), StrokeCap.Round)
            }
        }.padding(bottom = 9.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Box(Modifier.height((PAD_TOP + 3).dp).padding(top = 14.dp), contentAlignment = Alignment.Center) {
            Label(title, Type.label(14), Modifier.semantics { heading() }, MenuText, shrinkTo = 0.7f)
        }
        content()
    }
}

/** Rings and gems flying from a Claim button to their pill, which fills as each one lands. */
@Stable
class RewardFlights {
    class Piece(val token: Token, val from: Offset, val amount: Int, val delay: Int, val bow: Float)

    val pieces = mutableStateListOf<Piece>()
    val targets = HashMap<Token, Offset>()
    var origin = Offset.Zero
    var ringsBump by mutableIntStateOf(0)
    var gemsBump by mutableIntStateOf(0)

    /** Claimed, but still in the air. */
    fun inAir(token: Token) = pieces.sumOf { if (it.token == token) it.amount else 0 }

    fun launch(token: Token, total: Int, from: Offset) {
        if (total <= 0) return
        val count = total.coerceAtMost(if (token == Token.RING) 8 else 5)
        repeat(count) { i ->
            val spread = if (count == 1) 0f else i / (count - 1f) - 0.5f
            pieces += Piece(token, from, total / count + if (i < total % count) 1 else 0, i * 70, spread * 160 + Random.nextFloat() * 40 - 20)
        }
    }

    fun land(piece: Piece) {
        pieces -= piece
        if (piece.token == Token.RING) ringsBump++ else gemsBump++
    }
}

@Composable
private fun Flights(flights: RewardFlights) = Box(Modifier.fillMaxSize().onGloballyPositioned { flights.origin = it.positionInRoot() }) {
    for (piece in flights.pieces) key(piece) {
        val pop = remember { Animatable(0f) }
        val way = remember { Animatable(0f) }
        LaunchedEffect(Unit) {
            delay(piece.delay.toLong())
            pop.animateTo(1f, tween(120))
            way.animateTo(1f, tween(550, easing = { it * it }))
            flights.land(piece)
        }
        val density = LocalDensity.current.density
        Picture(
            piece.token, 24,
            Modifier.graphicsLayer {
                val to = flights.targets[piece.token] ?: piece.from
                val control = piece.from + Offset(piece.bow, 30f) * density
                val t = way.value
                val at = piece.from.lerpTo(control, t).lerpTo(control.lerpTo(to, t), t) - flights.origin
                translationX = at.x - size.width / 2
                translationY = at.y - size.height / 2
                scaleX = (0.2f + 0.8f * pop.value) * (1 - 0.35f * t)
                scaleY = scaleX
                alpha = pop.value
            },
        )
    }
}

@Composable
fun MissionsPage(safe: SafeArea) {
    val game = LocalGame.current
    val profile = game.profile
    var period by remember { mutableStateOf(Period.DAILY) }
    var group by remember { mutableStateOf(MissionGroup.LEVELS) }
    val flights = remember { RewardFlights() }
    val missions = game.progress.missions
    val list = if (period == Period.OVERALL) Mission.list(group) else Mission.list(period)
    Page(
        "Missions", safe, tint = TitleTint.BLUE,
        corner = {
            fun target(token: Token) = Modifier.onGloballyPositioned { flights.targets[token] = it.boundsInRoot().center }
            BankPills(
                rings = game.progress.rings - flights.inAir(Token.RING), gems = game.progress.gems - flights.inAir(Token.GEM),
                ringsBump = flights.ringsBump, gemsBump = flights.gemsBump, ringsModifier = target(Token.RING), gemsModifier = target(Token.GEM),
            )
        },
        pinned = {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                for (tab in Period.entries) Tab(tab.title, tab == period, profile.claimableMissions(Mission.list(tab)), 15, null, Modifier.weight(1f)) { period = tab }
            }
            if (period == Period.OVERALL) {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    for (tab in MissionGroup.entries) {
                        Tab(tab.title, tab == group, profile.claimableMissions(Mission.list(tab)), 12, tab.spokenTitle, Modifier.weight(1f)) { group = tab }
                    }
                }
            }
        },
    ) {
        Notepad(
            when (period) {
                Period.DAILY -> "New missions at midnight"
                Period.WEEKLY -> "New missions every Monday"
                Period.OVERALL -> "Claim each one once"
            },
        ) {
            list.forEachIndexed { i, mission ->
                key(mission.id) {
                    if (i > 0) Spacer(Modifier.padding(horizontal = 14.dp).fillMaxWidth().height(2.dp).background(ink.divider))
                    MissionRow(mission, missions, profile.today) { from ->
                        if (profile.claim(mission)) {
                            game.haptics.play(HapticCue.BURST)
                            if (!game.reduceMotion) {
                                flights.launch(Token.RING, mission.rings, from)
                                flights.launch(Token.GEM, mission.gems, from)
                            }
                        }
                    }
                }
            }
        }
    }
    Flights(flights)
}

@Composable
private fun Tab(title: String, selected: Boolean, count: Int, size: Int, spoken: String?, modifier: Modifier, onClick: () -> Unit) = Box(modifier) {
    val name = spoken ?: title
    GameChip(
        title, selected, onClick, Modifier.fillMaxWidth(), size = size, picked = KeyColor.missions.first, pickedEdge = KeyColor.missions.second,
        label = if (count > 0) "$name, $count to claim" else name,
    )
    Badge(count, Modifier.align(Alignment.TopEnd).offset(4.dp, (-6).dp))
}

internal fun missionTitle(mission: Mission, missions: Missions) =
    if (mission.metric == Metric.NEXT_MAX_LEVEL) "${mission.title}: reach level ${missions.target(mission)}" else mission.title

internal fun missionProgress(mission: Mission, missions: Missions, today: LocalDate): String {
    val value = missions.value(mission, today)
    val target = missions.target(mission)
    fun hours(seconds: Int) = (seconds / 360).let { if (it % 10 == 0) "${it / 10}" else "${it / 10}.${it % 10}" }
    return when (mission.metric) {
        Metric.PLAY_SECONDS -> when {
            target <= 60 -> "$value / $target s"
            target < 3_600 -> "${value / 60} / ${target / 60} min"
            else -> "${hours(value)} / ${target / 3_600} h"
        }
        Metric.DAYS_IN_A_ROW, Metric.PLAY_DAYS, Metric.DAYS_SINCE_INSTALL -> "$value / $target days"
        Metric.NEXT_MAX_LEVEL -> "Today $value / $target · Max ${missions.maxLevel}"
        Metric.BEAT_MAX_LEVEL -> "$value / $target · Max ${missions.maxLevel}"
        else -> "${number(value)} / ${number(target)}"
    }
}

@Composable
private fun MissionRow(mission: Mission, missions: Missions, today: LocalDate, onClaim: (Offset) -> Unit) {
    val claimed = missions.isClaimed(mission)
    val ready = missions.canClaim(mission, today)
    val share = missions.value(mission, today) / missions.target(mission).toFloat()
    val title = missionTitle(mission, missions)
    var button by remember { mutableStateOf(Offset.Zero) }
    val spokenReward = "Reward " + if (mission.rings > 0) count(mission.rings, "ring") else count(mission.gems, "gem")
    Row(
        Modifier.fillMaxWidth().alpha(if (claimed) 0.75f else 1f).padding(horizontal = 13.dp, vertical = 12.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically,
    ) {
        CheckBox(ready || claimed, if (claimed) "Claimed" else if (ready) "Done" else "Not done yet")
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Label(title, Type.text(16, FontWeight.ExtraBold), align = TextAlign.Start)
            BallTrack(share, Modifier.fillMaxWidth())
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                Label(
                    missionProgress(mission, missions, today), Type.text(13, FontWeight.SemiBold), Modifier.weight(1f), ink.mutedText, TextAlign.Start, shrinkTo = 0.7f,
                )
                if (ready) Rewards(mission, 16, 14, Modifier.clearAndSetSemantics { contentDescription = spokenReward })
            }
        }
        Box(Modifier.width(78.dp), contentAlignment = Alignment.Center) {
            if (ready) {
                RaisedKey(
                    { onClaim(button) }, Modifier.size(78.dp, 47.dp).onGloballyPositioned { button = it.boundsInRoot().center },
                    ink.accent, ink.accentEdge, radius = 14, label = "Claim $title",
                ) { Label("Claim", Type.label(15), color = ink.onAccent) }
            } else {
                Rewards(mission, 23, 17, Modifier.alpha(if (claimed) 0.6f else 1f).clearAndSetSemantics { contentDescription = spokenReward })
            }
        }
    }
}

@Composable
private fun CheckBox(done: Boolean, spoken: String) = Box(Modifier.size(30.dp).clearAndSetSemantics { contentDescription = spoken }) {
    Spacer(Modifier.fillMaxSize().menuBox(if (done) Color.White else ink.well, Color.White, 9, 0, 0f))
    if (done) MenuIcon(R.drawable.ic_menu_check, 32, Modifier.offset(1.dp, (-3).dp))
}

@Composable
private fun Rewards(mission: Mission, icon: Int, size: Int, modifier: Modifier) = Column(modifier, horizontalAlignment = Alignment.CenterHorizontally) {
    if (mission.rings > 0) Reward(R.drawable.ic_home_ring, mission.rings, icon, size)
    if (mission.gems > 0) Reward(R.drawable.ic_home_gem, mission.gems, icon, size)
}

@Composable
private fun Reward(token: Int, amount: Int, icon: Int, size: Int) = Row(horizontalArrangement = Arrangement.spacedBy(5.dp), verticalAlignment = Alignment.CenterVertically) {
    MenuIcon(token, icon)
    Label(number(amount), Type.label(size), lines = 1)
}
