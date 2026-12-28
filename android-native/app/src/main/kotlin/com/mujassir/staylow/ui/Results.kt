package com.mujassir.staylow.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.GameModel
import com.mujassir.staylow.R
import com.mujassir.staylow.Screen
import com.mujassir.staylow.engine.HapticCue
import com.mujassir.staylow.engine.LevelMap
import com.mujassir.staylow.engine.LevelResult
import com.mujassir.staylow.engine.StarRating
import com.mujassir.staylow.progression.ControlStyle
import com.mujassir.staylow.progression.SlideArea
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.max
import kotlin.math.sin
import kotlin.random.Random
import kotlinx.coroutines.delay

/** From dying to the panel: the player sees the ball fall first. */
private const val FALL_MS = 700L

// MARK: - Before and between

@Composable
fun Countdown(game: GameModel) {
    val number = game.hud.countdown.coerceAtLeast(1)
    val scale = remember { Animatable(1f) }
    LaunchedEffect(number) {
        if (game.reduceMotion) return@LaunchedEffect
        scale.snapTo(1.35f)
        scale.animateTo(1f, swing(0.28f, 0.62f))
    }
    Box(Modifier.fillMaxSize().drawBehind { drawRect(Ink.canvas.copy(alpha = 0.55f)) }, contentAlignment = Alignment.Center) {
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            BlockText(
                "$number", 140, ink.accent, ink.accentEdge, 8,
                Modifier.graphicsLayer { scaleX = scale.value; scaleY = scale.value }.semantics { liveRegion = LiveRegionMode.Polite },
            )
            Label("Get ready", Type.display(18), caps = true)
        }
    }
}

@Composable
private fun Tiles(vararg tiles: Pair<String, String>) = Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
    for ((title, value) in tiles) StatTile(title, value, Modifier.weight(1f))
}

@Composable
fun PausePanel(game: GameModel, modifier: Modifier) {
    val hud = game.hud
    Scrim()
    Panel(modifier) {
        GameTitle("Paused", size = 34)
        val third = when {
            hud.isPractice -> "Time" to clock(hud.seconds.toLong())
            hud.mapLevel != null -> "Bars" to "${hud.barsPassed}/${LevelMap.level(hud.mapLevel!!).goalBars}"
            else -> "Score" to number(hud.score)
        }
        Tiles("Level" to "${hud.mapLevel ?: hud.level}", "Rings" to number(hud.rings), third)
        MenuButton("Resume", game::unpause, primary = true)
        when {
            hud.lesson != null -> MenuButton("Skip Lesson", { game.leaveLesson(done = false) })
            hud.isPractice -> MenuButton("End Practice", { game.leaveRun(Screen.PRACTICE) })
            hud.mapLevel != null -> MenuButton("Map", { game.leaveRun(Screen.MAP) })
            else -> MenuButton("Main Menu", { game.leaveRun(Screen.HOME) })
        }
    }
}

/** For a Two thumbs player who keeps dragging: shows that sliding is a choice. */
@Composable
fun SlidingPanel(game: GameModel, modifier: Modifier) {
    val settings = game.progress.settings
    Scrim()
    Panel(modifier.verticalScroll(rememberScrollState()), padding = PaddingValues(22.dp), spacing = 14) {
        GameTitle("Sliding?")
        Label("Two thumbs steers by holding a side. To steer by sliding, pick One thumb.", Type.text(15), color = ink.softText)
        Chips(ControlStyle.entries, settings.controls, { game.profile.changeSettings { copy(controls = it) } }, height = 40) { it.title }
        if (settings.controls == ControlStyle.ONE_THUMB) {
            Chips(SlideArea.entries, settings.slideArea, { game.profile.changeSettings { copy(slideArea = it) } }, height = 40) { it.title }
            Label("From the next run", Type.text(12, FontWeight.SemiBold), color = ink.mutedText)
        }
        ControlsPreview(settings)
        MenuButton("Resume", game::unpause, primary = true)
        Label("You can change this any time in Settings.", Type.text(12, FontWeight.SemiBold), color = ink.mutedText)
    }
}

// MARK: - Game Over

/** Continues the run, for rings or gems. */
@Composable
fun ResumeButton(game: GameModel, modifier: Modifier = Modifier) {
    val price = game.session.resumePrice
    val bank = if (price.usesRings) game.progress.rings else game.progress.gems
    val short = max(0, price.cost - bank)
    val can = short == 0
    val unit = if (price.usesRings) "ring" else "gem"
    val missing = "Need ${number(short)} more ${if (short == 1) unit else unit + "s"}"
    val fill: Color
    val edge: Color
    val ink: Color
    if (price.usesRings) {
        fill = if (can) Color(1f, .96f, .80f) else Color(.96f, .94f, .88f)
        edge = if (can) Color(1f, .84f, .18f) else Color(.87f, .82f, .64f)
        ink = Color(.42f, .25f, 0f)
    } else {
        fill = if (can) Color(.95f, .89f, 1f) else Color(.93f, .91f, .96f)
        edge = if (can) Color(.54f, .16f, .86f) else Color(.78f, .71f, .87f)
        ink = Color(.30f, .05f, .52f)
    }
    val color = if (can) ink else ink.copy(alpha = 0.6f)
    RaisedKey(
        game::resumeAfterDeath, modifier.fillMaxWidth().heightIn(min = 59.dp), fill, edge, enabled = can, dimmed = 1f, outline = edge,
        label = "Resume for ${count(price.cost, unit)}" + if (can) "" else ". $missing",
    ) {
        Column(Modifier.padding(vertical = 8.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                Label("Resume", Type.display(16), color = color, caps = true)
                Picture(if (price.usesRings) Token.RING else Token.GEM, if (can) 24 else 20)
                Label(number(price.cost), Type.display(18), color = color)
            }
            if (!can) Label(missing, Type.label(12), color = ink.copy(alpha = 0.8f))
        }
    }
}

/** A free resume after quick deaths in a row, else the paid one. */
@Composable
private fun ResumeOrFree(game: GameModel) =
    if (game.session.freeResume) MenuButton("Resume · Free", game::resumeAfterDeath, primary = true) else ResumeButton(game)

@Composable
fun GameOver(game: GameModel, modifier: Modifier) {
    val still = game.reduceMotion
    val score = game.hud.score
    val newBest = game.session.beatBest
    var stage by remember { mutableIntStateOf(0) }
    var unlocked by remember { mutableStateOf(false) }
    val entry = remember { Animatable(0f) }
    val shown = remember { Animatable(0f) }
    LaunchedEffect(Unit) {
        delay(FALL_MS)
        stage = 1
        if (still) {
            shown.snapTo(1f)
            stage = 3
            entry.animateTo(1f, tween(250))
            return@LaunchedEffect
        }
        entry.animateTo(1f, swing(0.4f, 0.72f))
    }
    LaunchedEffect(Unit) {
        if (still) return@LaunchedEffect
        delay(1_050)
        stage = 2
        if (newBest) game.haptics.play(HapticCue.CELEBRATE)
        shown.animateTo(1f, tween(550, easing = EaseOut))
    }
    LaunchedEffect(Unit) {
        delay(1_650)
        stage = 3
    }
    BackHandler { if (unlocked) game.leaveRun(Screen.HOME) }
    Scrim(stage > 0)
    if (stage > 0) {
        Panel(
            modifier.offset(y = (-24).dp).entering(entry.value, still, rise = 100, from = 0.8f),
            stroke = ink.gameOverStroke, padding = PaddingValues(horizontal = 22.dp, vertical = 24.dp), spacing = 14,
        ) {
            NewBestTitle(newBest, still)
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Label("Score", Type.label(13), color = ink.mutedText, caps = true)
                val size = if (score >= 100_000_000) 34 else if (score >= 10_000_000) 38 else if (score >= 1_000_000) 44 else 54
                Label(
                    number((score * shown.value.toDouble()).toInt()), Type.display(size),
                    Modifier.clearAndSetSemantics { contentDescription = "Score ${number(score)}" }, shrinkTo = 0.5f,
                )
                toBest(score, game.session.bestBefore)?.let { Label(it, Type.label(14), color = ink.gold) }
            }
            PopIn(stage >= 2, 0) { Tiles("Level" to "${game.hud.level}", "Rings" to number(game.hud.rings)) }
            PopIn(stage >= 2, 1) { BankPills() }
            PopIn(stage >= 3) {
                if (stage >= 3) TouchGuard(onUnlock = { unlocked = true }) {
                    val tip = game.session.helpTip
                    MenuButton("Play Again", game::startArcade, primary = tip == null)
                    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        GameTile("Leaderboard", R.drawable.ic_trophy, ink.gold, { game.leaveRun(Screen.LEADERBOARD) }, Modifier.weight(1f), 70)
                        GameTile("Main Menu", R.drawable.ic_home, ink.sky, { game.leaveRun(Screen.HOME) }, Modifier.weight(1f), 70)
                    }
                    if (tip != null) Label(tip, Type.text(14, FontWeight.SemiBold), color = ink.softText)
                    ResumeOrFree(game)
                    if (tip != null) TextLink("Go to Practice", { game.leaveRun(Screen.PRACTICE) }, icon = R.drawable.ic_arrow_forward)
                }
            }
        }
    }
    if (newBest && stage >= 2 && !still) Confetti()
}

/** Keeps the panel's final size from the start: hidden parts already take their space. */
private fun Modifier.entering(p: Float, still: Boolean, rise: Int, from: Float) = graphicsLayer {
    alpha = p.coerceIn(0f, 1f)
    if (still) return@graphicsLayer
    scaleX = from + (1 - from) * p
    scaleY = scaleX
    translationY = rise.dp.toPx() * (1 - p)
}

/** Only when the run came close to the best: nothing discouraging otherwise. */
internal fun toBest(score: Int, best: Int): String? = when {
    best <= 0 || score < best * 0.8 -> null
    score > best -> "Congrats! ${number(score - best)} over your old best"
    score == best -> "You matched your best"
    else -> "${number(best - score)} to beat your best"
}

@Composable
private fun NewBestTitle(newBest: Boolean, still: Boolean) {
    val stamp = remember { Animatable(if (still) 1f else 1.6f) }
    LaunchedEffect(Unit) { stamp.animateTo(1f, swing(0.4f, 0.72f)) }
    val throb = if (newBest && !still) {
        rememberInfiniteTransition(label = "best").animateFloat(1f, 1.08f, infiniteRepeatable(tween(800, easing = EaseInOut), RepeatMode.Reverse), label = "best")
    } else {
        null
    }
    RaisedTitle(
        if (newBest) "New Best!" else "Game Over", 34, if (newBest) TitleTint.GOLD else TitleTint.RED,
        Modifier.graphicsLayer { scaleX = stamp.value * (throb?.value ?: 1f); scaleY = scaleX },
    )
}

// MARK: - Map levels

@Composable
fun LevelDeath(game: GameModel, modifier: Modifier) {
    val number = game.hud.mapLevel ?: return
    val level = LevelMap.level(number)
    val entry = remember { Animatable(0f) }
    var unlocked by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        delay(FALL_MS)
        entry.animateTo(1f, if (game.reduceMotion) tween(250) else swing(0.4f, 0.8f))
    }
    BackHandler { if (unlocked) game.leaveRun(Screen.MAP) }
    val visible = entry.value > 0
    Scrim(visible)
    if (!visible) return
    Panel(modifier.entering(entry.value, game.reduceMotion, rise = 80, from = 1f), stroke = ink.gameOverStroke, spacing = 14) {
        GameTitle(if (level.isBoss) "Boss · Level $number" else "Level $number", tint = TitleTint.RED)
        Label("${game.hud.barsPassed} / ${level.goalBars} bars", Type.display(26), shrinkTo = 0.6f)
        GameProgressBar(game.hud.barsPassed / level.goalBars.toFloat(), ink.flame, Modifier.widthIn(max = 220.dp).fillMaxWidth())
        if (game.profile.costsHeart(number)) HeartsLine()
        val best = game.progress.map.stars(number)
        if (best > 0) {
            Row(
                Modifier.clearAndSetSemantics { contentDescription = "Best $best of 3 stars" },
                horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically,
            ) {
                Label("Best", Type.label(13), color = ink.mutedText, caps = true)
                Stars(best, 18, spacing = 1)
            }
        }
        TouchGuard(onUnlock = { unlocked = true }) {
            MenuButton("Retry", { game.startLevel(number) }, primary = true)
            MenuButton("Map", { game.leaveRun(Screen.MAP) })
            ResumeOrFree(game)
            Row(verticalAlignment = Alignment.CenterVertically) {
                StarText("Resuming rules out ★★★", Type.text(12, FontWeight.SemiBold), ink.mutedText)
            }
        }
    }
}

@Composable
fun LevelComplete(game: GameModel, modifier: Modifier) {
    val result = game.session.levelResult ?: return
    val level = LevelMap.level(result.level)
    val still = game.reduceMotion
    val entry = remember { Animatable(0f) }
    val stars = remember { List(3) { Animatable(0f) } }
    val rewards = remember { Animatable(0f) }
    val buttons = remember { Animatable(0f) }
    var ready by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) { entry.animateTo(1f, if (still) tween(250) else swing(0.4f, 0.75f)) }
    LaunchedEffect(Unit) {
        if (still) {
            stars.take(result.stars).forEach { it.snapTo(1f) }
            rewards.snapTo(1f)
            buttons.snapTo(1f)
            ready = true
            return@LaunchedEffect
        }
        delay(450)
        for (i in 0 until result.stars) {
            game.haptics.play(HapticCue.RING)
            stars[i].animateTo(1f, swing(0.3f, 0.5f))
        }
        if (result.stars == 3 || result.reward.bonusGems > 0) game.haptics.play(HapticCue.CELEBRATE)
        rewards.animateTo(1f, tween(350))
        delay(50)
        ready = true
        buttons.animateTo(1f, swing(0.4f, 0.75f))
    }
    BackHandler { if (ready) game.showPassOnMap(opensNext = false) }
    Scrim()
    Panel(
        modifier.entering(entry.value, still, rise = 0, from = 0.85f).verticalScroll(rememberScrollState()),
        padding = PaddingValues(horizontal = 22.dp, vertical = 26.dp), spacing = 14,
    ) {
        GameTitle(
            if (level.isBoss) "Boss beaten!" else "Level ${result.level} passed", size = 26, tint = if (level.isBoss) TitleTint.FIRE else TitleTint.GREEN,
        )
        Row(
            Modifier.clearAndSetSemantics { contentDescription = "${result.stars} of 3 stars" }, horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            for (i in 0..2) Box(Modifier.offset(y = if (i == 1) (-8).dp else 0.dp)) {
                StarMark(false, 52)
                StarMark(
                    true, 52,
                    Modifier.graphicsLayer {
                        val p = stars[i].value
                        alpha = p.coerceIn(0f, 1f)
                        scaleX = 0.3f + 0.7f * p
                        scaleY = scaleX
                    },
                )
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
            Picture(Token.RING, 18)
            Label("Rings ${(result.ringShare * 100).toInt()}%", Type.label(16), color = ink.gold, caps = true)
        }
        StarRating.missedReason(result.level, result.ringShare, result.usedResume, result.starGoal, result.feats)?.let {
            StarText(it, Type.text(13, FontWeight.SemiBold), ink.softText)
        }
        Column(
            Modifier.graphicsLayer { alpha = rewards.value },
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            Rewards(result, level.isBoss)
            BankPills()
        }
        Column(
            Modifier.graphicsLayer { alpha = buttons.value.coerceIn(0f, 1f); translationY = 16.dp.toPx() * (1 - buttons.value) },
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            MenuButton("Next", { game.showPassOnMap(opensNext = true) }, primary = true, enabled = ready)
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                MenuButton("Replay", { game.startLevel(result.level) }, Modifier.weight(1f), enabled = ready)
                MenuButton("Map", { game.showPassOnMap(opensNext = false) }, Modifier.weight(1f), enabled = ready)
            }
        }
    }
}

@Composable
private fun Rewards(result: LevelResult, boss: Boolean) {
    val reward = result.reward
    val rows = buildList {
        if (boss && result.stars >= 2) {
            val parts = listOfNotNull(
                reward.extraRings.takeIf { it > 0 }?.let { "+${count(it, "ring")}" },
                reward.extraGems.takeIf { it > 0 }?.let { "+${count(it, "gem")}" },
            )
            add("Boss ×2" to parts.joinToString(", ").ifEmpty { "nothing collected" })
        }
        if (reward.bonusGems > 0) add("Bonus" to "+${count(reward.bonusGems, "gem")}")
        if (reward.newStarRings > 0) add("New stars" to "+${count(reward.newStarRings, "ring")}")
    }
    if (rows.isEmpty()) return
    Column(Modifier.fillMaxWidth().background(ink.well, RoundedCornerShape(14.dp)).padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        for ((name, value) in rows) Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            Label(name, Type.label(14), color = ink.softText)
            Label(value, Type.label(14), color = if ("gem" in value && "ring" !in value) ink.gem else ink.gold)
        }
    }
}

@Composable
fun PracticeDeath(game: GameModel, modifier: Modifier) {
    val entry = remember { Animatable(0f) }
    var unlocked by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        delay(FALL_MS)
        entry.animateTo(1f, tween(250))
    }
    BackHandler { if (unlocked) game.leaveRun(Screen.PRACTICE) }
    val visible = entry.value > 0
    Scrim(visible)
    if (!visible) return
    Panel(modifier.graphicsLayer { alpha = entry.value }) {
        GameTitle("Practice", size = 32, tint = TitleTint.SKY)
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            StatTile("Time", clock(game.hud.seconds.toLong()), Modifier.weight(1f))
            StatTile("Deaths", number(game.hud.practiceDeaths), Modifier.weight(1f), ink.flame)
        }
        TouchGuard(onUnlock = { unlocked = true }) {
            MenuButton("Continue", game::resumeAfterDeath, primary = true)
            MenuButton("End Practice", { game.leaveRun(Screen.PRACTICE) })
        }
    }
}

// MARK: - Confetti

private class Confetto(val fromLeft: Boolean, val delay: Float, colors: List<Color>, i: Int) {
    private val speed = Random.nextDouble(1500.0, 2150.0)
    private val angle = Math.toRadians(Random.nextDouble(58.0, 80.0))
    val vx = (cos(angle) * speed * if (fromLeft) 1 else -1).toFloat()
    val vy = (-sin(angle) * speed).toFloat()
    val spin = Random.nextDouble(-9.0, 9.0).toFloat()
    val flutter = Random.nextDouble(7.0, 13.0).toFloat()
    val phase = Random.nextDouble(0.0, 6.28).toFloat()
    val round = i % 7 == 0
    val width = Random.nextDouble(7.0, 11.0).toFloat()
    val height = if (round) width else Random.nextDouble(10.0, 16.0).toFloat()
    val color = colors[i % colors.size]
}

/** Two cannons at the bottom corners, then gone after a few seconds. */
@Composable
fun Confetti() {
    val pieces = remember {
        val colors = listOf(Ink.accent, Ink.ringGold, Ink.sky, Ink.gem, Ink.flame)
        List(110) { Confetto(it % 2 == 0, it / 2 * 0.006f + if (it % 5 == 0) 0.25f else 0f, colors, it) }
    }
    val length = 4.2f
    var time by remember { mutableStateOf(0f) }
    LaunchedEffect(Unit) {
        var start = 0L
        while (time < length) withFrameNanos {
            if (start == 0L) start = it
            time = (it - start) / 1e9f
        }
    }
    if (time >= length) return
    Box(
        Modifier.fillMaxSize().drawBehind {
            val fade = ((length - time) / 0.6f).coerceIn(0f, 1f)
            val dp = density
            val width = size.width / dp
            val height = size.height / dp
            for (piece in pieces) {
                val t = time - piece.delay
                if (t <= 0) continue
                // Drag eases the launch; the pieces then drift down.
                val decay = (1 - exp(-2.2f * t)) / 2.2f
                val x = (if (piece.fromLeft) -10f else width + 10) + piece.vx * decay
                val y = height + 10 + piece.vy * decay + 99 * t * t / (1 + 0.35f * t) + sin(t * piece.flutter * 0.5f + piece.phase) * 6
                if (y > height + 40) continue
                val turn = cos(t * piece.flutter + piece.phase)
                withTransform({
                    translate(x * dp, y * dp)
                    rotate(Math.toDegrees((piece.spin * t + piece.phase).toDouble()).toFloat(), Offset.Zero)
                    scale(max(0.15f, abs(turn)), 1f, Offset.Zero)
                }) {
                    val box = Size(piece.width * dp, piece.height * dp)
                    val corner = if (piece.round) box.width else 2 * dp
                    drawRoundRect(piece.color.copy(alpha = fade * if (turn < 0) 0.8f else 1f), Offset(-box.width / 2, -box.height / 2), box, CornerRadius(corner))
                }
            }
        },
    )
}
