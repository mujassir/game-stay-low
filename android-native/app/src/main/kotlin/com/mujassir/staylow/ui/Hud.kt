package com.mujassir.staylow.ui

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.asComposePath
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.onLongClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.GameModel
import com.mujassir.staylow.R
import com.mujassir.staylow.engine.DoubleSpeedMode
import com.mujassir.staylow.engine.LessonPhase
import com.mujassir.staylow.engine.LessonStep
import com.mujassir.staylow.engine.LevelMap
import com.mujassir.staylow.engine.Lives
import com.mujassir.staylow.engine.RunState
import com.mujassir.staylow.engine.StarRating
import com.mujassir.staylow.game.burstStar
import com.mujassir.staylow.net.MatchState
import com.mujassir.staylow.progression.Doubler
import com.mujassir.staylow.progression.TimePass
import kotlinx.coroutines.delay

internal const val BUTTON = 52

/** Only what [read] takes from the match: another player's points then don't redo the caller. */
@Composable
fun <T> GameModel.matchPart(read: (MatchState) -> T): T = remember(this) { derivedStateOf { read(together.match) } }.value

/** Everything over the playfield in a run. Paused or counting down, only the bank counts stay. */
@Composable
fun Hud(game: GameModel, safe: SafeArea, stripHeight: Float) {
    // Down but not out, or watching the others.
    val watching = game.matchPart { (it.watching || it.myRescue != null) && !it.lobbyOpen } && game.hud.match != null && game.runState == RunState.DEAD
    val playing = game.runState == RunState.PLAY || watching
    val quiet = game.runState == RunState.PAUSED || game.runState == RunState.COUNTDOWN
    if (!playing && !quiet) return
    val lesson = game.hud.lesson
    if (lesson != null) {
        if (quiet || !lesson.isMoving) return
        Box(Modifier.fillMaxSize()) {
            // Only once there is something to burst.
            if ((lesson.step == LessonStep.BURST || lesson.step == LessonStep.FREE_PLAY) && lesson.phase == LessonPhase.DOING) PowerButtons(game, safe, stripHeight)
            LessonOverlay(game, lesson, safe, stripHeight)
        }
        return
    }
    Box(Modifier.fillMaxSize().padding(top = safe.top.dp)) {
        if (quiet) {
            if (game.hud.mapLevel == null) Counts(game, Modifier.padding(start = 16.dp, top = 18.dp))
            return@Box
        }
        Column(Modifier.padding(8.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                // Nobody can pause a match: the microphone has the place.
                if (game.hud.match != null) {
                    MicKey(game.together)
                    if (!watching) OthersBallsKey(game)
                } else PauseKey(game::pause)
                // Map levels: on the pause and result panels instead.
                if (game.hud.mapLevel == null) Counts(game)
            }
            // The players' names and numbers are here (MatchHud).
            if (game.hud.match != null) Spacer(Modifier.height(44.dp))
            if (game.hud.lives > 0) LivesRow(game.hud.lives)
            if (!watching) Timers(game)
        }
        if (game.hud.match != null) MatchHud(game, playing = !watching)
        if (game.hud.mapLevel != null) LevelHud(game, Modifier.padding(start = 62.dp, top = 8.dp, end = 12.dp)) else Score(game, Modifier.align(Alignment.TopEnd).padding(top = 18.dp, end = 14.dp))
        if (game.hud.mapLevel == null && !watching) PowerButtons(game, safe, stripHeight)
        if (game.hud.match == null && game.hud.mapLevel == null) RunNotes(game, Modifier.align(Alignment.TopCenter).padding(top = if (game.hud.lives > 0) 96.dp else 64.dp, start = 16.dp, end = 16.dp))
    }
}

/** A new kind of bar, or the day's free ability: shown for a few seconds, the bar first. */
@Composable
private fun RunNotes(game: GameModel, modifier: Modifier) {
    val bar = game.hud.newBar
    val taste = game.hud.taste
    var barShown by remember { mutableStateOf(false) }
    var tasteShown by remember { mutableStateOf(false) }
    LaunchedEffect(bar) {
        barShown = bar != null
        delay(4_000)
        barShown = false
    }
    LaunchedEffect(taste) {
        tasteShown = taste != null && !game.hud.isPractice
        delay(4_000)
        tasteShown = false
    }
    AnimatedVisibility(barShown || tasteShown, modifier, enter = fadeIn(tween(200)), exit = fadeOut(tween(300))) {
        // Kept while it fades out.
        val shown = remember(barShown, tasteShown) { if (barShown) bar to null else null to taste }
        if (shown.first != null || shown.second != null) RunSkillNote(shown.first, shown.second)
    }
}

@Composable
private fun PauseKey(onClick: () -> Unit) = Box(Modifier.size(48.dp), contentAlignment = Alignment.Center) {
    // The whole 48 dp square takes the tap, so a hurried thumb doesn't miss.
    RaisedKey(onClick, Modifier.fillMaxSize().padding(horizontal = 4.dp, vertical = 3.dp), radius = 13, depth = 3, label = "Pause") {
        Row(horizontalArrangement = Arrangement.spacedBy(5.dp)) {
            repeat(2) { Box(Modifier.size(5.dp, 16.dp).background(Ink.text, CircleShape)) }
        }
    }
}

/** Bars pass behind the HUD: a light halo keeps dark text readable on them. */
private fun halo(style: TextStyle) = style.copy(shadow = Shadow(Ink.field, Offset.Zero, 10f))

@Composable
private fun Counts(game: GameModel, modifier: Modifier = Modifier) {
    val gems = if (game.hud.isPractice) game.hud.practiceGems else game.progress.gems
    val both: @Composable () -> Unit = {
        // Matches have no gems.
        if (game.hud.match == null) Count(Token.GEM, gems, Ink.gem, "Gems")
        Count(Token.RING, game.hud.rings, Ink.gold, "Rings")
    }
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) { both() }
}

@Composable
private fun Count(token: Token, amount: Int, color: Color, name: String) = Row(
    Modifier.clearAndSetSemantics { contentDescription = "$name ${number(amount)}" },
    horizontalArrangement = Arrangement.spacedBy(4.dp),
    verticalAlignment = Alignment.CenterVertically,
) {
    Picture(token, 14)
    Label(number(amount), halo(Type.label(15)), color = color)
}

@Composable
private fun Score(game: GameModel, modifier: Modifier) =
    if (game.hud.isPractice) Label("Practice", halo(Type.label(14)), modifier, caps = true) else {
        val score = number(game.hud.score)
        Label(
            score, halo(Type.display(20)), modifier.widthIn(max = 130.dp).clearAndSetSemantics { contentDescription = "Score $score" },
            align = TextAlign.End, shrinkTo = 0.6f,
        )
    }

/** One ball for each life, the one in play included. Lost ones leave a faint ball, up to the three a run starts with. */
@Composable
private fun LivesRow(lives: Int) = Row(
    Modifier.padding(start = 6.dp).background(Ink.key.copy(alpha = 0.9f), CircleShape).padding(horizontal = 9.dp, vertical = 6.dp)
        .clearAndSetSemantics { contentDescription = if (lives == 1) "1 life" else "$lives lives" },
    horizontalArrangement = Arrangement.spacedBy(4.dp),
) {
    for (i in 0 until maxOf(lives, Lives.START)) Picture(Token.BALL, 13, Modifier.graphicsLayer { alpha = if (i < lives) 1f else 0.2f })
}

@Composable
private fun Timers(game: GameModel) {
    val hud = game.hud
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Timer(hud.magnetSeconds > 0, Token.MAGNET, Ink.magnetTimer, "Magnet ${hud.magnetSeconds} seconds") { hud.magnetShare.toFloat() }
        Timer(hud.slowdownSeconds > 0, Token.SLOWDOWN, Ink.slowdownTimer, "Slowdown ${hud.slowdownSeconds} seconds") { hud.slowdownShare.toFloat() }
        Timer(hud.shieldSeconds > 0, Token.SHIELD, Ink.shieldTimer, "Shield ${hud.shieldSeconds} seconds", 22) { hud.shieldShare.toFloat() }
        if (!hud.isPractice) DoublerBadges(game)
    }
}

@Composable
private fun Timer(shown: Boolean, token: Token, color: Color, label: String, icon: Int = 18, share: () -> Float) = AnimatedVisibility(
    shown, enter = fadeIn(tween(200)) + scaleIn(tween(200)), exit = fadeOut(tween(200)) + scaleOut(tween(200)),
) {
    Box(
        Modifier.size(44.dp).semantics { contentDescription = label }.drawBehind {
            drawCircle(Ink.key.copy(alpha = 0.9f))
            val inset = 4.dp.toPx()
            val line = Stroke(3.2.dp.toPx(), cap = StrokeCap.Round)
            val box = Size(size.width - 2 * inset, size.height - 2 * inset)
            drawArc(color.copy(alpha = 0.22f), 0f, 360f, false, Offset(inset, inset), box, style = line)
            drawArc(color, -90f, 360 * share(), false, Offset(inset, inset), box, style = line)
        },
        contentAlignment = Alignment.Center,
    ) { Picture(token, icon) }
}

/** The time now, read again every [everyMs]. */
@Composable
fun rememberNow(everyMs: Long): State<Long> {
    val game = LocalGame.current
    val now = remember { mutableLongStateOf(game.profile.nowMs) }
    LaunchedEffect(everyMs) {
        while (true) {
            now.longValue = game.profile.nowMs
            delay(everyMs)
        }
    }
    return now
}

@Composable
private fun DoublerBadges(game: GameModel) {
    val now by rememberNow(30_000)
    for (doubler in Doubler.entries) {
        val left = game.progress.shop.remaining(doubler, now)
        if (left <= 0) continue
        val time = TimePass.remainingText(left)
        Label(
            "2× ${if (doubler == Doubler.RINGS) "rings" else "gems"} · $time",
            Type.label(11),
            Modifier
                .background(Ink.key.copy(alpha = 0.9f), CircleShape)
                .padding(horizontal = 8.dp, vertical = 4.dp)
                .semantics { contentDescription = "${doubler.title}, $time left" },
            if (doubler == Doubler.RINGS) Ink.gold else Ink.gem,
        )
    }
}

// MARK: - Map levels

/** One bar to the finish with the count inside, and the stars a pass would earn now. */
@Composable
private fun LevelHud(game: GameModel, modifier: Modifier) {
    val hud = game.hud
    val level = LevelMap.level(hud.mapLevel ?: return)
    val goal = level.starGoal
    val goalMet = goal?.isMet(hud.feats) ?: true
    val goalLost = goal?.isLost(hud.feats) ?: false
    val stars = StarRating.stars(level.number, hud.ringShare, hud.usedResume, goalMet)
    val thirdLost = hud.usedResume || goalLost
    // A star only flashes the first time, and not while the share still swings.
    val best = remember { mutableIntStateOf(1) }
    val flash = remember { Animatable(0f) }
    LaunchedEffect(stars) {
        if (stars <= best.intValue || hud.barsPassed < 5) return@LaunchedEffect
        best.intValue = stars
        if (game.reduceMotion) return@LaunchedEffect
        flash.animateTo(1f, tween(120))
        flash.animateTo(0f, swing(0.35f, 0.5f))
    }
    val spoken = buildString {
        append("Level ${level.number}, ${hud.barsPassed} of ${level.goalBars} bars, ${hud.ringPercent} percent of rings, $stars of 3 stars")
        if (goal != null) append(if (goalLost) ", three star goal missed" else if (goalMet) ", three star goal done" else ", three stars need ${goal.text}")
        if (hud.usedResume) append(", three stars no longer possible")
    }
    Column(modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = spoken }, horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(Modifier.height(48.dp), horizontalArrangement = Arrangement.spacedBy(9.dp), verticalAlignment = Alignment.CenterVertically) {
            LevelBar(hud.barsPassed, level.goalBars, level.isBoss, Modifier.weight(1f))
            Row {
                for (i in 0..2) MenuIcon(
                    if (i < stars) R.drawable.ic_menu_star else if (i == 2 && thirdLost) R.drawable.ic_menu_star_lost else R.drawable.ic_menu_star_off, 27,
                    Modifier.graphicsLayer { if (i == stars - 1) { scaleX = 1 + 0.55f * flash.value; scaleY = scaleX } },
                )
            }
        }
        if (goal != null) {
            val done = goalMet && !goalLost
            Row(
                Modifier.background(if (done) Color(0xFFDDF5D8) else Color.White.copy(alpha = 0.9f), CircleShape).padding(horizontal = 10.dp, vertical = 4.dp),
                horizontalArrangement = Arrangement.spacedBy(5.dp), verticalAlignment = Alignment.CenterVertically,
            ) {
                MenuIcon(if (done) R.drawable.ic_menu_check else goal.icon, 18)
                Label(goal.chip(hud.feats), Type.label(15).copy(textDecoration = if (goalLost) TextDecoration.LineThrough else null))
            }
        }
    }
}

@Composable
private fun LevelBar(passed: Int, goal: Int, boss: Boolean, modifier: Modifier) = Box(
    modifier.height(32.dp).drawBehind {
        val round = CornerRadius(size.height)
        drawRoundRect(Ink.text.copy(alpha = 0.16f), Offset(0f, 2.dp.toPx()), size, round)
        drawRoundRect(Color.White, cornerRadius = round)
        val share = (passed / goal.toFloat()).coerceIn(0f, 1f)
        if (share <= 0) return@drawBehind
        val rim = 3.dp.toPx()
        val tall = size.height - 2 * rim
        val colors = if (boss) listOf(Color(0xFFFF9C96), Color(0xFFF4656A)) else listOf(Color(0xFFFFE06A), Color(0xFFFFC51D))
        drawRoundRect(Brush.verticalGradient(colors), Offset(rim, rim), Size(((size.width - 2 * rim) * share).coerceAtLeast(tall), tall), round)
    },
    contentAlignment = Alignment.Center,
) { Label("$passed / $goal", Type.display(16), shrinkTo = 0.7f) }

// MARK: - Burst and 2×

@Composable
private fun BoxScope.PowerButtons(game: GameModel, safe: SafeArea, stripHeight: Float) {
    val settings = game.progress.settings
    val hud = game.hud
    val ownsDoubleSpeed = game.progress.shop.ownsDoubleSpeed
    val burst = @Composable {
        BurstButton(hud.burstCharge, hud.burstCost, badge = hud.autoBurstBadge) { game.engine.burst() }
    }
    val speed = @Composable {
        // Keeps its place before it is unlocked, in a match and in a lesson, so Burst doesn't move.
        if (ownsDoubleSpeed && hud.match == null && hud.lesson == null) DoubleSpeedButton(hud.doubleSpeed, game.engine::tapDoubleSpeed, game.engine::armDoubleSpeed)
        else Box(Modifier.size(BUTTON.dp, (BUTTON + 4).dp))
    }
    if (hud.hasThumbStrip) {
        Row(
            Modifier
                .align(if (settings.buttonsOnRight) Alignment.BottomEnd else Alignment.BottomStart)
                .height(stripHeight.dp)
                .padding(bottom = safe.bottom.dp, start = 18.dp, end = 18.dp),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            burst()
            speed()
        }
    } else {
        Column(
            Modifier
                .align(if (settings.buttonsOnRight) Alignment.BottomEnd else Alignment.BottomStart)
                .padding(horizontal = 14.dp)
                .padding(bottom = (22 + safe.bottom).dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            burst()
            speed()
        }
    }
}

private val BurstGold = listOf(Color(1f, .90f, .36f), Color(1f, .56f, .06f))

/** Fills with gold from the bottom as rings come in; pulses when it is ready. */
@Composable
fun BurstButton(charge: Int, cost: Int, modifier: Modifier = Modifier, badge: String? = null, onBurst: () -> Unit) {
    val still = LocalGame.current.reduceMotion
    val ready = charge >= cost
    val share by animateFloatAsState((charge / cost.toFloat()).coerceIn(0f, 1f), swing(0.35f, 0.7f), label = "charge")
    val burst by rememberUpdatedState(onBurst)
    val spoken = if (ready) "Burst ready" else "Burst charge $charge of $cost"
    val auto = when (badge) {
        null -> ""
        "∞" -> ", Auto Burst on"
        else -> ", Auto Burst, ${badge.drop(1)} saves"
    }
    Box(modifier.size(BUTTON.dp, (BUTTON + 4).dp)) {
        if (ready && !still) ReadyHalo()
        val pulse = if (ready && !still) readyPulse() else null
        Box(
            Modifier
                .fillMaxSize()
                .pointerInput(ready) {
                    // Fires as the finger lands: there is no time to wait for a tap to finish.
                    if (ready) detectTapGestures(onPress = { burst() })
                }
                .clearAndSetSemantics {
                    contentDescription = spoken + auto
                    role = Role.Button
                    if (ready) onClick { burst(); true } else disabled()
                }
                .drawWithCache {
                    val side = size.width
                    val lip = 4.dp.toPx()
                    val line = 2.5.dp.toPx()
                    val circle = Path().apply { addOval(androidx.compose.ui.geometry.Rect(0f, 0f, side, side)) }
                    val gold = Brush.verticalGradient(BurstGold, 0f, side)
                    val star = burstStar(side / 2, side / 2, 13.dp.toPx()).asComposePath()
                    onDrawBehind {
                        drawCircle(if (ready) Color(.70f, .34f, 0f) else Ink.keyEdge, side / 2, Offset(side / 2, side / 2 + lip))
                        drawCircle(Ink.key, side / 2, Offset(side / 2, side / 2))
                        clipPath(circle) { drawRect(gold, Offset(0f, side * (1 - share)), Size(side, side * share)) }
                        drawCircle(if (ready) Color.White.copy(alpha = 0.85f) else Ink.keyEdge, (side - line) / 2, Offset(side / 2, side / 2), style = Stroke(line))
                        val scale = pulse?.value ?: 1f
                        scale(scale, Offset(side / 2, side / 2)) {
                            if (ready) translate(top = 1.5.dp.toPx()) { drawPath(star, Color(.62f, .26f, 0f, .7f)) }
                            drawPath(star, if (ready) Color.White else Ink.text.copy(alpha = 0.30f + 0.35f * share))
                        }
                    }
                },
        )
        if (badge != null) {
            Label(
                badge, Type.label(12),
                Modifier.align(Alignment.TopEnd).offset(8.dp, (-4).dp).background(Ink.accentEdge, CircleShape).padding(horizontal = 6.dp, vertical = 2.dp).clearAndSetSemantics {},
                Color.White,
            )
        }
    }
}

@Composable
private fun readyPulse(): State<Float> = rememberInfiniteTransition(label = "ready").animateFloat(
    0.95f, 1.22f, infiniteRepeatable(tween(400, easing = EaseInOut), RepeatMode.Reverse), label = "ready",
)

@Composable
private fun ReadyHalo() {
    val grown by rememberInfiniteTransition(label = "halo").animateFloat(
        0f, 1f, infiniteRepeatable(tween(800, easing = EaseOut)), label = "halo",
    )
    Box(
        Modifier.size(BUTTON.dp).drawBehind {
            drawCircle(Color(1f, .62f, .08f).copy(alpha = 0.9f * (1 - grown)), size.width / 2 * (1 + 0.5f * grown), style = Stroke(4.dp.toPx()))
        },
    )
}

/**
 * Off, on (lime) or auto (blue). A tap acts at once and a second quick tap turns it into auto, so a single tap
 * never waits to see whether another follows.
 */
@Composable
fun DoubleSpeedButton(mode: DoubleSpeedMode, onTap: () -> Unit, onAuto: () -> Unit, modifier: Modifier = Modifier) {
    val current by rememberUpdatedState(mode)
    val tap by rememberUpdatedState(onTap)
    val auto by rememberUpdatedState(onAuto)
    val fill = when (mode) {
        DoubleSpeedMode.OFF -> Ink.key
        DoubleSpeedMode.MANUAL -> Ink.accent
        DoubleSpeedMode.AUTO -> Color(.06f, .46f, .86f)
    }
    val edge = when (mode) {
        DoubleSpeedMode.OFF -> Ink.keyEdge
        DoubleSpeedMode.MANUAL -> Ink.accentEdge
        DoubleSpeedMode.AUTO -> Color(.02f, .26f, .56f)
    }
    val ink = when (mode) {
        DoubleSpeedMode.OFF -> Ink.softText
        DoubleSpeedMode.MANUAL -> Ink.onAccent
        DoubleSpeedMode.AUTO -> Color.White
    }
    var lastTap by remember { mutableLongStateOf(0L) }
    var beforeTap by remember { mutableStateOf(mode) }
    Box(
        modifier
            .size(BUTTON.dp, (BUTTON + 4).dp)
            .pointerInput(Unit) {
                detectTapGestures(
                    onLongPress = { auto() },
                    onTap = {
                        val now = android.os.SystemClock.uptimeMillis()
                        if (now - lastTap < 300) {
                            lastTap = 0
                            // Two taps on auto turn it off, which the first one already did.
                            if (beforeTap != DoubleSpeedMode.AUTO) auto()
                        } else {
                            lastTap = now
                            beforeTap = current
                            tap()
                        }
                    },
                )
            }
            .clearAndSetSemantics {
                contentDescription = "2x speed ${mode.name.lowercase()}"
                role = Role.Button
                onClick("Manual 2x in the lower 75 percent") { tap(); true }
                onLongClick("Auto 2x, which comes back by itself") { auto(); true }
            }
            .drawBehind {
                val side = size.width
                val line = 2.5.dp.toPx()
                val center = Offset(side / 2, side / 2)
                drawCircle(edge, side / 2, center.copy(y = side / 2 + 4.dp.toPx()))
                drawCircle(fill, side / 2, center)
                drawCircle(if (mode == DoubleSpeedMode.OFF) Ink.keyEdge else Color.White.copy(alpha = 0.75f), (side - line) / 2, center, style = Stroke(line))
            },
        contentAlignment = Alignment.TopCenter,
    ) {
        Column(Modifier.size(BUTTON.dp), Arrangement.Center, Alignment.CenterHorizontally) {
            Glyph(R.drawable.ic_fast_forward, 17, ink)
            Label("2×", Type.label(16), color = ink)
        }
        if (mode != DoubleSpeedMode.OFF) {
            Label(
                if (mode == DoubleSpeedMode.AUTO) "AUTO" else "ON", Type.label(10),
                Modifier.align(Alignment.BottomCenter).offset(y = 6.dp).background(edge, CircleShape).padding(horizontal = 6.dp, vertical = 2.dp),
                Color.White, lines = 1,
            )
        }
    }
}

/** The thumb's own place below the playfield. */
@Composable
fun ThumbStrip(size: ScreenSize, modifier: Modifier = Modifier) = Box(
    modifier.fillMaxWidth().height(size.stripHeight.dp).background(Ink.canvas).drawBehind {
        drawRect(Ink.divider, size = Size(this.size.width, 2.dp.toPx()))
    },
    contentAlignment = Alignment.Center,
) {
    Row(
        Modifier.padding(bottom = size.safeBottom.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        val tint = Ink.softText.copy(alpha = 0.35f)
        Glyph(R.drawable.ic_chevron_left, 26, tint)
        Box(Modifier.size(10.dp).clip(CircleShape).background(tint))
        Glyph(R.drawable.ic_chevron_right, 26, tint)
    }
}
