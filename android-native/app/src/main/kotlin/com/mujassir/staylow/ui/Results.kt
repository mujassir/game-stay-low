package com.mujassir.staylow.ui

import androidx.activity.compose.BackHandler
import androidx.annotation.DrawableRes
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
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
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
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
import com.mujassir.staylow.engine.NewPlayerHelp
import com.mujassir.staylow.engine.SoundCue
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
import kotlinx.coroutines.launch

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

private fun levelName(number: Int) = if (LevelMap.isBoss(number)) "Boss $number" else "Level $number"

@Composable
fun PausePanel(game: GameModel, modifier: Modifier) {
    val hud = game.hud
    Scrim()
    Panel(modifier) {
        val number = hud.mapLevel
        if (number == null) GameTitle("Paused", size = 34)
        else GameTitle(levelName(number), size = 34, tint = if (LevelMap.isBoss(number)) TitleTint.RED else TitleTint.BLUE)
        val third = when {
            hud.isPractice -> "Time" to clock(hud.seconds.toLong())
            else -> "Score" to number(hud.score)
        }
        if (number != null) Tiles("Bars" to "${hud.barsPassed}/${LevelMap.level(number).goalBars}", "Rings" to number(hud.rings))
        else Tiles("Level" to "${hud.level}", "Rings" to number(hud.rings), third)
        MenuButton("Resume", game::unpause, primary = true)
        when {
            hud.lesson != null -> MenuButton("Skip Lesson", { game.leaveLesson(done = false) })
            hud.isPractice -> MenuButton("End Practice", { game.leaveRun(game.practiceReturn) })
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
fun ResumeButton(game: GameModel, modifier: Modifier = Modifier, losesStar: Boolean = false) {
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
        label = "Resume for ${count(price.cost, unit)}" + (if (losesStar) ", rules out 3 stars" else "") + if (can) "" else ". $missing",
    ) {
        Column(Modifier.padding(horizontal = 10.dp, vertical = 8.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                Label("Resume", Type.display(16), Modifier.weight(1f, fill = false), color, shrinkTo = 0.6f, caps = true)
                Picture(if (price.usesRings) Token.RING else Token.GEM, if (can) 24 else 20)
                Label(number(price.cost), Type.display(18), color = color)
                if (losesStar) MenuIcon(R.drawable.ic_menu_star_lost, 26, Modifier.padding(start = 2.dp))
            }
            if (!can) Label(missing, Type.label(15), color = ink.copy(alpha = 0.8f))
        }
    }
}

/** What ended the last runs, and practice on it. */
@Composable
private fun PracticeCard(game: GameModel, tip: NewPlayerHelp.Tip) = Column(
    Modifier.fillMaxWidth().background(ink.sky.copy(alpha = 0.18f), RoundedCornerShape(18.dp)).padding(14.dp),
    horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp),
) {
    Label(tip.title, Type.display(18))
    Label(tip.text, Type.text(16, FontWeight.SemiBold), color = ink.softText)
    RaisedKey({ game.practise(tip) }, Modifier.fillMaxWidth().heightIn(min = 59.dp), Color(0xFF5CC4F7), Color(0xFF1F7FB8)) {
        Label("Practice This", Type.display(17), Modifier.padding(horizontal = 10.dp), MenuText, caps = true)
    }
}

/** After a few quick deaths in a row: what went wrong with practice on it, and one free resume. Nothing else, so a new player sees what to do. */
@Composable
private fun QuickDeathHelp(game: GameModel, tip: NewPlayerHelp.Tip) {
    PracticeCard(game, tip)
    MenuButton("Resume · Free", game::resumeAfterDeath, primary = true)
    TextLink("Back to Home", { game.leaveRun(Screen.HOME) }, color = ink.sky)
}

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
            stroke = ink.gameOverStroke, padding = PaddingValues(horizontal = 22.dp, vertical = 20.dp), spacing = 12, scrolls = true,
        ) {
            NewBestTitle(newBest, still)
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Label("Score", Type.label(15), color = ink.mutedText, caps = true)
                val size = if (score >= 100_000_000) 34 else if (score >= 10_000_000) 38 else if (score >= 1_000_000) 44 else 54
                Label(
                    number((score * shown.value.toDouble()).toInt()), Type.display(size),
                    Modifier.clearAndSetSemantics { contentDescription = "Score ${number(score)}" }, shrinkTo = 0.5f,
                )
                toBest(score, game.session.bestBefore)?.let { Label(it, Type.label(16), color = ink.gold) }
            }
            val tip = game.session.helpTip
            if (tip != null) {
                PopIn(stage >= 3) { if (stage >= 3) TouchGuard(onUnlock = { unlocked = true }) { QuickDeathHelp(game, tip) } }
                return@Panel
            }
            PopIn(stage >= 2, 0) { Tiles("Level" to "${game.hud.level}", "Rings" to number(game.hud.rings)) }
            // Career and season: what the run gives. Kept when the player leaves this screen.
            val reward = remember { game.session.ladderReward }
            if (reward != null) PopIn(stage >= 2, 1) { LadderRewardRows(reward, shown = stage >= 2) }
            val deathBar = reward?.deathBar
            if (deathBar != null) PopIn(stage >= 2, 2) { HurdleDeathCard(game, deathBar) }
            PopIn(stage >= 2, 2) { BankPills() }
            PopIn(stage >= 3) {
                if (stage >= 3) TouchGuard(onUnlock = { unlocked = true }) {
                    MenuButton("Play Again", game::startArcade, primary = true)
                    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        GameTile("Leaderboard", R.drawable.ic_trophy, ink.gold, { game.leaveRun(Screen.LEADERBOARD) }, Modifier.weight(1f), 70)
                        GameTile("Main Menu", R.drawable.ic_home, ink.sky, { game.leaveRun(Screen.HOME) }, Modifier.weight(1f), 70)
                    }
                    ResumeButton(game)
                    // The picture moves, so it takes a moment to make.
                    TextLink(
                        if (game.together.sharing) "Making your picture…" else "Share Score",
                        { game.together.share(ShareCard.Score(score, game.hud.bars, game.season.rank, newBest)) }, icon = R.drawable.ic_share,
                    )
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
    val tip = game.session.helpTip
    Panel(modifier.entering(entry.value, game.reduceMotion, rise = 80, from = 1f), stroke = ink.gameOverStroke, spacing = 14, scrolls = tip != null) {
        val passed = game.hud.barsPassed
        val left = max(1, level.goalBars - passed)
        val share = passed / level.goalBars.toFloat()
        val close = share >= 0.8f
        GameTitle(if (close) "So close!" else levelName(number), size = 34, tint = if (close) TitleTint.ORANGE else TitleTint.RED)
        Label(
            if (close) "Just ${count(left, "bar")} to go" else "$passed / ${level.goalBars} bars", Type.display(if (close) 20 else 26), shrinkTo = 0.6f,
        )
        // On the map only saw bars end a run by themselves.
        game.session.engine.deathBar?.let { Label(it.deathLine, Type.text(15, FontWeight.SemiBold), color = ink.softText) }
        // The ball rolls as far as it got.
        val rolled = remember { Animatable(if (game.reduceMotion) share else 0f) }
        LaunchedEffect(Unit) { rolled.animateTo(share, tween(700, 250, EaseOut)) }
        BallTrack(rolled.value, Modifier.widthIn(max = 270.dp).fillMaxWidth(), ball = 30, height = 16)
        val costsHeart = game.profile.costsHeart(number)
        if (costsHeart) HeartsRow()
        TouchGuard(onUnlock = { unlocked = true }) {
            if (tip != null) PracticeCard(game, tip)
            PlayButton("Retry", costsHeart) { game.startLevel(number) }
            MenuButton("Map", { game.leaveRun(Screen.MAP) })
            if (game.session.freeResume) MenuButton("Resume · Free", game::resumeAfterDeath) else ResumeButton(game, losesStar = true)
        }
    }
}

/** The main button of a level, with the heart it costs. */
@Composable
internal fun PlayButton(text: String, costsHeart: Boolean, onClick: () -> Unit) = MenuButton(
    text, onClick, primary = true, label = if (costsHeart) "$text, costs 1 heart, given back when you pass" else null,
    trailing = if (!costsHeart) null else ({
        Row(Modifier.padding(start = 4.dp), horizontalArrangement = Arrangement.spacedBy(7.dp), verticalAlignment = Alignment.CenterVertically) {
            MenuIcon(R.drawable.ic_menu_heart, 28)
            Label("1", Type.display(20), color = ink.onAccent)
        }
    }),
)

/** The stars land one by one, each harder, then what the pass paid flies to the bank. A tap shows the end at once. */
@Composable
fun LevelComplete(game: GameModel, modifier: Modifier) {
    val result = game.session.levelResult ?: return
    val level = LevelMap.level(result.level)
    val still = game.reduceMotion
    val rings = result.reward.extraRings + result.reward.newStarRings
    val gems = result.reward.extraGems + result.reward.bonusGems
    val great = result.stars == 3 || level.isBoss
    val entry = remember { Animatable(0f) }
    val stars = remember { List(3) { Animatable(0f) } }
    val meter = remember { Animatable(0f) }
    val shake = remember { Animatable(0f) }
    val crown = remember { Animatable(0f) }
    val rewards = remember { Animatable(0f) }
    val flights = remember { RewardFlights() }
    var landed by remember { mutableIntStateOf(0) }
    var bossDown by remember { mutableStateOf(false) }
    var celebrates by remember { mutableStateOf(false) }
    var ready by remember { mutableStateOf(false) }
    var skipped by remember { mutableStateOf(still) }
    /** Paid already, but not yet on its way to the pills. */
    var waiting by remember { mutableStateOf(!still) }
    var from by remember { mutableStateOf(Offset.Zero) }
    LaunchedEffect(Unit) { entry.animateTo(1f, if (still) tween(250) else swing(0.4f, 0.75f)) }
    LaunchedEffect(skipped) {
        if (skipped) {
            celebrates = false
            flights.pieces.clear()
            stars.take(result.stars).forEach { it.snapTo(1f) }
            meter.snapTo(1f)
            crown.snapTo(1f)
            rewards.snapTo(1f)
            bossDown = true
            waiting = false
            ready = true
            return@LaunchedEffect
        }
        delay(400)
        // Never waits for the stars; only for the thumb to leave the playfield.
        ready = true
        if (level.isBoss) {
            game.haptics.play(HapticCue.LAND)
            shake.animateTo(1f, tween(400, easing = LinearEasing))
            bossDown = true
            game.haptics.play(HapticCue.BURST)
            launch { crown.animateTo(1f, swing(0.4f, 0.55f)) }
            delay(300)
        }
        launch { meter.animateTo(1f, tween(200 + 300 * result.stars, easing = EaseOut)) }
        for (i in 0 until result.stars) {
            landed = i + 1
            game.haptics.play(listOf(HapticCue.STAR_1, HapticCue.STAR_2, HapticCue.STAR_3)[i])
            game.sounds?.play(listOf(SoundCue.STAR_1, SoundCue.STAR_2, SoundCue.STAR_3)[i])
            launch { stars[i].animateTo(1f, swing(0.28f, 0.5f)) }
            delay(300)
        }
        if (great) {
            celebrates = true
            game.haptics.play(HapticCue.CELEBRATE)
            game.sounds?.play(SoundCue.WIN)
        }
        launch { rewards.animateTo(1f, swing(0.35f, 0.6f)) }
        delay(350)
        flights.launch(Token.RING, rings, from)
        flights.launch(Token.GEM, gems, from)
        waiting = false
    }
    BackHandler { if (ready) game.showPassOnMap(opensNext = false) }
    Scrim()
    Panel(
        modifier.pointerInput(Unit) { detectTapGestures { skipped = true } }.entering(entry.value, still, rise = 0, from = 0.85f).verticalScroll(rememberScrollState()),
        padding = PaddingValues(horizontal = 20.dp, vertical = 24.dp), spacing = 14,
    ) {
        if (level.isBoss) BossMark(result.level, bossDown, shake::value, crown::value, sparks = !skipped)
        GameTitle(
            if (level.isBoss) "Boss beaten!" else "Level ${result.level} passed", size = 27, tint = if (level.isBoss) TitleTint.FIRE else TitleTint.GREEN,
        )
        BoxWithConstraints(Modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = "${result.stars} of 3 stars" }, contentAlignment = Alignment.Center) {
            val fit = (maxWidth.value / 264).coerceAtMost(1f)
            if (celebrates) LightRays(Color(0xFFFFC930), 340)
            Row(horizontalArrangement = Arrangement.spacedBy(2.dp), verticalAlignment = Alignment.Bottom) {
                for (i in 0..2) {
                    val size = ((if (i == 1) 98 else 80) * fit).toInt()
                    Box(Modifier.padding(bottom = if (i == 1) 10.dp else 0.dp), contentAlignment = Alignment.Center) {
                        MenuIcon(R.drawable.ic_menu_star_off, size)
                        if (i < landed && !skipped) SparkBurst(10 + 7 * i, 74 + 26 * i)
                        MenuIcon(
                            R.drawable.ic_menu_star, size,
                            Modifier.graphicsLayer {
                                val p = stars[i].value
                                alpha = p.coerceIn(0f, 1f)
                                scaleX = 2.1f - 1.1f * p
                                scaleY = scaleX
                            },
                        )
                    }
                }
            }
        }
        RingMeter(result.level, result.ringShare, filled = meter::value)
        val appears = Modifier.graphicsLayer {
            alpha = rewards.value.coerceIn(0f, 1f)
            scaleX = 0.6f + 0.4f * rewards.value
            scaleY = scaleX
        }
        StarRating.missing(result.level, result.ringShare, result.usedResume, result.starGoal, result.feats)?.let { missing ->
            val spoken = StarRating.missedReason(result.level, result.ringShare, result.usedResume, result.starGoal, result.feats)
                .orEmpty().replace("★★★", "3 stars").replace("★★", "2 stars")
            Row(
                appears.background(ink.well, RoundedCornerShape(24.dp)).clearAndSetSemantics { contentDescription = spoken }.padding(horizontal = 15.dp, vertical = 8.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically,
            ) {
                MenuIcon(missing.icon, 26)
                Label("Next time: ${missing.text}", Type.label(16), Modifier.weight(1f, fill = false))
            }
        }
        if (rings > 0 || gems > 0) Gains(rings, gems, result.reward.doubled, appears.onGloballyPositioned { from = it.boundsInRoot().center })
        fun target(token: Token) = Modifier.onGloballyPositioned { flights.targets[token] = it.boundsInRoot().center }
        BankPills(
            rings = game.progress.rings - flights.inAir(Token.RING) - if (waiting) rings else 0,
            gems = game.progress.gems - flights.inAir(Token.GEM) - if (waiting) gems else 0,
            ringsBump = flights.ringsBump, gemsBump = flights.gemsBump, ringsModifier = target(Token.RING), gemsModifier = target(Token.GEM),
        )
        Row(
            Modifier.graphicsLayer { alpha = if (ready) 1f else 0.35f }, horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically,
        ) {
            PictureKey(R.drawable.ic_menu_replay, "Replay") { if (ready) game.startLevel(result.level) }
            MenuButton("Next", { if (ready) game.showPassOnMap(opensNext = true) }, Modifier.weight(1f), primary = true)
            PictureKey(R.drawable.ic_home_map, "Map") { if (ready) game.showPassOnMap(opensNext = false) }
        }
    }
    Flights(flights)
    if (celebrates) Confetti()
}

@Composable
private fun PictureKey(@DrawableRes icon: Int, label: String, onClick: () -> Unit) =
    RaisedKey(onClick, Modifier.size(62.dp, 62.dp), radius = 22, label = label) { MenuIcon(icon, 34) }

/** The boss's badge breaks, and a crown drops in its place. */
@Composable
private fun BossMark(level: Int, down: Boolean, shake: () -> Float, crown: () -> Float, sparks: Boolean) = Box(
    Modifier.height(78.dp).clearAndSetSemantics {}, contentAlignment = Alignment.Center,
) {
    if (!down) {
        Box(Modifier.rattle(shake).size(84.dp, 72.dp).menuBox(Color(0xFFEE4B52), Color(0xFFB3262F), 26, 6).padding(bottom = 6.dp), contentAlignment = Alignment.Center) {
            Label("$level", Type.display(26), color = Color.White)
        }
        return@Box
    }
    if (sparks) SparkBurst(22, 130, colors = listOf(Color(0xFFEE4B52), Color(0xFFFF9C96), Color(0xFFFFD21F)))
    MenuIcon(R.drawable.ic_menu_crown, 78, Modifier.graphicsLayer { alpha = (crown() * 2).coerceIn(0f, 1f); translationY = -160.dp.toPx() * (1 - crown()) })
}

@Composable
private fun Gains(rings: Int, gems: Int, doubled: Boolean, modifier: Modifier) {
    val spoken = "You earned " + listOfNotNull(
        rings.takeIf { it > 0 }?.let { count(it, "ring") }, gems.takeIf { it > 0 }?.let { count(it, "gem") },
    ).joinToString(" and ") + if (doubled) ", doubled for the boss" else ""
    val both = rings > 0 && gems > 0
    // Wraps when long numbers meet a small phone.
    FlowRow(
        modifier.clearAndSetSemantics { contentDescription = spoken }, horizontalArrangement = Arrangement.spacedBy(12.dp, Alignment.CenterHorizontally),
        verticalArrangement = Arrangement.spacedBy(6.dp), itemVerticalAlignment = Alignment.CenterVertically,
    ) {
        for ((icon, amount, color) in listOf(Triple(R.drawable.ic_home_ring, rings, ink.gold), Triple(R.drawable.ic_home_gem, gems, ink.gem))) {
            if (amount > 0) Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                MenuIcon(icon, if (both) 28 else 32)
                Label("+${number(amount)}", Type.display(if (both) 22 else 26), color = color, lines = 1)
            }
        }
        if (doubled) Label("×2", Type.display(18), Modifier.background(Color(0xFFD93A42), RoundedCornerShape(16.dp)).padding(horizontal = 10.dp, vertical = 4.dp), Color.White)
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
    BackHandler { if (unlocked) game.leaveRun(game.practiceReturn) }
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
            MenuButton("End Practice", { game.leaveRun(game.practiceReturn) })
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
    val fps = LocalGame.current.graphics.confettiFrames
    LaunchedEffect(Unit) {
        var start = 0L
        eachFrame(fps, { time < length }) {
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
