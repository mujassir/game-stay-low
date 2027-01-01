package com.mujassir.staylow.ui

import androidx.annotation.DrawableRes
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.GameModel
import com.mujassir.staylow.LessonOrigin
import com.mujassir.staylow.R
import com.mujassir.staylow.engine.LessonPhase
import com.mujassir.staylow.engine.LessonProgress
import com.mujassir.staylow.engine.LessonStep
import com.mujassir.staylow.progression.ControlStyle
import com.mujassir.staylow.progression.Economy
import kotlin.math.PI
import kotlin.math.min
import kotlin.math.sin

// Learn by playing: the goal, the hints, what went wrong after a fall and the end of a lesson, over the
// real play screen. The game under it decides when a goal is done (GameEngine).

private val pale = Color.White.copy(alpha = 0.75f)

/** Over the playfield in place of the usual HUD, at the HUD's scale. */
@Composable
fun LessonOverlay(game: GameModel, lesson: LessonProgress, safe: SafeArea, stripHeight: Float) = CompositionLocalProvider(LocalInk provides MenuDay) {
    val slides = game.progress.settings.controls == ControlStyle.ONE_THUMB
    val isPraise = lesson.phase == LessonPhase.PRAISE
    val isStarting = lesson.step == LessonStep.STAY_LOW && lesson.count < 2
    if (isStarting && !isPraise) RisingArrows()
    // The ball is behind the card, near the red line.
    val cardAlpha by animateFloatAsState(if (game.hud.inDanger && !isPraise) 0.25f else 1f, tween(200), label = "card")
    Box(Modifier.fillMaxSize().padding(top = safe.top.dp)) {
        Column(
            Modifier.fillMaxWidth().padding(horizontal = 16.dp).padding(top = 8.dp),
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                if (lesson.steps.size > 1) Goals(lesson)
                Spacer(Modifier.weight(1f))
                if (lesson.step == LessonStep.FREE_PLAY) {
                    val score = number(game.hud.score)
                    Label(
                        score, Type.label(18),
                        Modifier.background(pale, CircleShape).padding(horizontal = 12.dp, vertical = 6.dp).clearAndSetSemantics { contentDescription = "Score $score" },
                    )
                }
                SkipKey { game.leaveLesson(done = false) }
            }
            GoalCard(lesson, lesson.step.hint(slides, lesson.rollsRight), Modifier.graphicsLayer { alpha = cardAlpha })
        }
        if (isPraise) return@Box
        if (lesson.step == LessonStep.DROP || isStarting) Hands(slides, lesson.rollsRight, (if (game.hud.hasThumbStrip) 26f else 74f) + safe.bottom)
        if (lesson.step == LessonStep.BURST) BurstHint(game, safe, stripHeight)
    }
}

@Composable
private fun Goals(lesson: LessonProgress) = Row(
    Modifier.background(pale, CircleShape).height(36.dp).padding(horizontal = 9.dp)
        .clearAndSetSemantics { contentDescription = "Goal ${min(lesson.index + 1, lesson.steps.size)} of ${lesson.steps.size}" },
    // Close together, so a small phone has room for the score and Skip.
    horizontalArrangement = Arrangement.spacedBy(2.dp), verticalAlignment = Alignment.CenterVertically,
) {
    for (i in lesson.steps.indices) Box(Modifier.size(22.dp), Alignment.Center) {
        if (i < lesson.done) MenuIcon(R.drawable.ic_home_ring, 22) else Dot(14, Color.White, Color(0xFFA9B4CC))
    }
}

@Composable
private fun Dot(size: Int, fill: Color, rim: Color) =
    Spacer(Modifier.size(size.dp).background(rim, CircleShape).padding(2.5.dp).background(fill, CircleShape))

/** What to do, and how much of it is done. */
@Composable
private fun GoalCard(lesson: LessonProgress, hint: String, modifier: Modifier) {
    val step = lesson.step
    val isPraise = lesson.phase == LessonPhase.PRAISE
    val isTimed = step == LessonStep.FREE_PLAY
    Column(
        modifier.widthIn(max = 400.dp).fillMaxWidth()
            .menuBox(if (isPraise) MenuDay.accent else Color.White, if (isPraise) MenuDay.accentEdge else MenuDay.keyEdge, 20, 5, 0f)
            .padding(start = 16.dp, top = 12.dp, end = 16.dp, bottom = 17.dp)
            .clearAndSetSemantics {
                contentDescription = if (isPraise) step.praise else "${step.title}. $hint"
                stateDescription = if (isTimed) "${lesson.secondsLeft} seconds left" else "${lesson.count} of ${step.target}"
                // Every second would be read aloud.
                if (!isTimed) liveRegion = LiveRegionMode.Polite
            },
        verticalArrangement = Arrangement.spacedBy(5.dp),
    ) {
        Label(if (isPraise) step.praise else step.title, Type.display(18), color = MenuText, align = TextAlign.Start, shrinkTo = 0.7f)
        Row(horizontalArrangement = Arrangement.spacedBy(5.dp), verticalAlignment = Alignment.CenterVertically) {
            Label(hint, Type.text(15, FontWeight.SemiBold), Modifier.weight(1f), MenuText.copy(alpha = 0.8f), TextAlign.Start, shrinkTo = 0.7f)
            if (isTimed) Label("${lesson.secondsLeft} sec", Type.label(16), color = MenuText, lines = 1)
            else for (i in 0 until step.target) {
                if (i < lesson.count) Dot(17, Color(0xFF4CC23A), Color(0xFF2A7A1C)) else Dot(17, Color.White, Color(0xFFA9B4CC))
            }
        }
    }
}

/** The bars carry the ball up. */
@Composable
private fun RisingArrows() {
    val painter = painterResource(R.drawable.ic_arrow_downward)
    val time = rememberTime(0.5)
    Spacer(
        Modifier.fillMaxSize().drawBehind {
            val side = 38.dp.toPx()
            for (i in 0..2) {
                val share = ((time() / 2.4 + i * 0.37) % 1).toFloat()
                val x = size.width * arrowPlaces[i]
                val y = size.height * (0.85f - 0.5f * share)
                rotate(180f, Offset(x, y)) { icon(painter, x, y, side, ColorFilter.tint(Color.White), 0.9f * sin(share * PI).toFloat()) }
            }
        },
    )
}

private val arrowPlaces = floatArrayOf(0.12f, 0.88f, 0.5f)

/** Seconds since it came up; [still] with reduced motion. Read it only while drawing. */
@Composable
private fun rememberTime(still: Double): () -> Double {
    val game = LocalGame.current
    val stands = game.reduceMotion
    val fps = game.graphics.pictureFrames
    var time by remember { mutableDoubleStateOf(still) }
    LaunchedEffect(stands, fps) {
        if (stands) return@LaunchedEffect
        val start = withFrameNanos { it }
        eachFrame(fps) { time = (it - start) / 1e9 }
    }
    return { time }
}

/** Where the thumbs go. Touches pass through to the game. */
@Composable
private fun BoxScope.Hands(slides: Boolean, rollsRight: Boolean, bottom: Float) = Row(
    Modifier.align(Alignment.BottomCenter).fillMaxWidth().padding(horizontal = 62.dp).padding(bottom = bottom.dp).clearAndSetSemantics {},
    if (slides) Arrangement.Center else Arrangement.SpaceBetween,
) {
    if (slides) Hand(R.drawable.ic_pan_tool_alt, isOn = true, sways = true) else {
        Hand(R.drawable.ic_arrow_back, isOn = !rollsRight)
        Hand(R.drawable.ic_arrow_forward, isOn = rollsRight)
    }
}

@Composable
private fun Hand(@DrawableRes icon: Int, isOn: Boolean, sways: Boolean = false) {
    val painter: Painter = painterResource(icon)
    val time = rememberTime(0.3)
    Spacer(
        Modifier.size(64.dp).graphicsLayer { if (sways) translationX = 44.dp.toPx() * sin(time() * 2.4).toFloat() }.drawBehind {
            val dp = 1.dp.toPx()
            val pulse = (time() / 1.1 % 1).toFloat()
            if (isOn) drawCircle(MenuDay.accent.copy(alpha = 0.75f * (1 - pulse)), (32 + 20 * pulse) * dp)
            val press = if (isOn) 1 - 0.07f * sin(pulse * PI).toFloat() else 1f
            val alpha = if (isOn) 1f else 0.5f
            drawCircle(Color(0xFF8FA3C0).copy(alpha = alpha), 31 * dp * press, center.copy(y = center.y + 3 * dp))
            drawCircle(Color.White.copy(alpha = alpha), 31 * dp * press)
            drawCircle(Color(0xFFEAF0FA).copy(alpha = alpha), 28.5f * dp * press)
            icon(painter, center.x, center.y, 34 * dp, ColorFilter.tint(HomeInk), alpha)
        },
    )
}

/** Points at the Burst button, which is in its usual place (Hud). */
@Composable
private fun BoxScope.BurstHint(game: GameModel, safe: SafeArea, stripHeight: Float) {
    val onRight = game.progress.settings.buttonsOnRight
    val hasStrip = game.hud.hasThumbStrip
    val side = if (onRight) Alignment.End else Alignment.Start
    val time = rememberTime(0.0)
    Column(
        Modifier.align(if (onRight) Alignment.BottomEnd else Alignment.BottomStart).padding(horizontal = (if (hasStrip) 18 else 14).dp)
            // 2×'s place is below Burst; in the strip it is on its right.
            .padding(bottom = if (hasStrip) (stripHeight + 2).dp else (22 + 2 * (BUTTON + 4) + 12 + 6 + safe.bottom).dp),
        horizontalAlignment = side, verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Label(
            "Full! Tap it", Type.display(17),
            Modifier.menuBox(Color.White, MenuDay.keyEdge, 18, 5, 0f).padding(start = 16.dp, top = 10.dp, end = 16.dp, bottom = 15.dp).clearAndSetSemantics {}, MenuText,
        )
        Box(Modifier.padding(end = if (hasStrip && onRight) (BUTTON + 12).dp else 0.dp).width(BUTTON.dp), Alignment.Center) {
            Glyph(R.drawable.ic_arrow_downward, 34, HomeInk, Modifier.graphicsLayer { translationY = 5.dp.toPx() * sin(time() * 6).toFloat() })
        }
    }
}

// MARK: - Cards

/** The game stands still behind it: the controls question, what went wrong, or the end. */
@Composable
fun BoxScope.LessonCard(game: GameModel, lesson: LessonProgress, modifier: Modifier) {
    val isOver = lesson.phase == LessonPhase.FINISHED
    if (isOver && !game.reduceMotion) Confetti()
    Panel(modifier.align(Alignment.Center), padding = PaddingValues(20.dp), spacing = 15, scrolls = true) {
        when (lesson.phase) {
            LessonPhase.CONTROLS -> Controls(game)
            LessonPhase.TOO_HIGH, LessonPhase.TOO_LOW -> Fell(game, lesson)
            else -> Finished(game, lesson)
        }
    }
}

@Composable
private fun Say(text: String, size: Int = 17) = Label(text, Type.text(size, FontWeight.SemiBold), Modifier.semantics { liveRegion = LiveRegionMode.Polite })

@Composable
private fun Controls(game: GameModel) {
    GameTitle("Nice drops!", size = 28, tint = TitleTint.GREEN)
    Say("How do you want to play?")
    for (style in ControlStyle.entries) ControlChoice(style, isPicked = game.progress.settings.controls == style) { game.pickLessonControls(style) }
    Say("You can change it any time in Settings.", 15)
}

/** Two thumbs or One thumb, with a small picture of each. */
@Composable
private fun ControlChoice(style: ControlStyle, isPicked: Boolean, onClick: () -> Unit) {
    val slides = style == ControlStyle.ONE_THUMB
    val text = when {
        slides -> if (isPicked) "Slide it. You’re using this now." else "Slide it. The ball follows."
        else -> if (isPicked) "Hold a side. You’re using this now." else "Hold the left or right side."
    }
    val round = RoundedCornerShape(18.dp)
    Row(
        Modifier.fillMaxWidth().press(remember { MutableInteractionSource() }, action = onClick)
            .semantics { contentDescription = "${style.title}. $text"; selected = isPicked }
            .background(Color(if (isPicked) 0xFFFFF1B8 else 0xFFEEF4FB), round)
            .border(2.5.dp, Color(if (isPicked) 0xFFF7B500 else 0xFFA9B4CC), round).padding(12.dp),
        horizontalArrangement = Arrangement.spacedBy(13.dp), verticalAlignment = Alignment.CenterVertically,
    ) {
        Row(
            Modifier.size(84.dp, 60.dp).background(Color(0xFFBDEBFF), RoundedCornerShape(12.dp)),
            Arrangement.spacedBy(if (slides) 2.dp else 6.dp, Alignment.CenterHorizontally), Alignment.CenterVertically,
        ) {
            if (slides) {
                Glyph(R.drawable.ic_chevron_left, 22, MenuText)
                Spacer(Modifier.size(26.dp).background(MenuDay.accent, CircleShape))
                Glyph(R.drawable.ic_chevron_right, 22, MenuText)
            } else {
                Thumb(R.drawable.ic_arrow_back, Color.White)
                Spacer(Modifier.size(2.dp, 36.dp).background(MenuText.copy(alpha = 0.35f)))
                Thumb(R.drawable.ic_arrow_forward, MenuDay.accent)
            }
        }
        Column(Modifier.weight(1f).clearAndSetSemantics {}, verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Label(style.title, Type.display(17), color = MenuText, align = TextAlign.Start)
            Label(text, Type.text(15, FontWeight.SemiBold), color = MenuText.copy(alpha = 0.8f), align = TextAlign.Start)
        }
    }
}

@Composable
private fun Thumb(@DrawableRes icon: Int, fill: Color) = Box(Modifier.size(27.dp).background(fill, CircleShape), Alignment.Center) { Glyph(icon, 18, MenuText) }

@Composable
private fun Fell(game: GameModel, lesson: LessonProgress) {
    val isLow = lesson.phase == LessonPhase.TOO_LOW
    GameTitle(if (isLow) "Too low!" else "Too high!", size = 32, tint = TitleTint.RED)
    Say(
        if (isLow) "You dropped onto the saw. Wait for a bar to rise below you."
        else "The bar carried you into the red line. Roll off the edge sooner.",
    )
    Label(
        if (lesson.falls < 3) "We’ll slow the bars for you" else "Take your time. Falling is free", Type.text(16, FontWeight.Bold),
        Modifier.fillMaxWidth().background(Color(0xFFDDF6D3), RoundedCornerShape(14.dp)).padding(horizontal = 14.dp, vertical = 10.dp), Color(0xFF1F5E14),
    )
    MenuButton("Continue", game::continueLesson, primary = true)
    TextLink("Skip lesson", { game.leaveLesson(done = false) }, color = Color(0xFF1457B8))
}

/** What was learned, and on the first launch the welcome gift, before it leads into the game. */
@Composable
private fun Finished(game: GameModel, lesson: LessonProgress) {
    GameTitle(if (LessonStep.FREE_PLAY in lesson.steps) "You’re ready!" else "Well done!", size = 30, tint = TitleTint.GREEN)
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        for (step in lesson.steps) {
            // All of it: dropping is in every line already.
            val learned = step.learned.takeIf { step != LessonStep.DROP || lesson.steps.size < 4 } ?: continue
            Row(horizontalArrangement = Arrangement.spacedBy(11.dp), verticalAlignment = Alignment.CenterVertically) {
                MenuIcon(R.drawable.ic_menu_check, 28)
                Label(learned, Type.text(17, FontWeight.Bold), align = TextAlign.Start)
            }
        }
    }
    val origin = game.lessonOrigin
    if (origin.isNewPlayer && !game.progress.welcomeClaimed) WelcomeGift()
    val next = when (origin) {
        LessonOrigin.GUIDE -> "Done"
        LessonOrigin.LEVEL -> "Play Level ${game.progress.map.currentLevel}"
        LessonOrigin.ARCADE -> "Play Arcade"
        LessonOrigin.GAME_OVER -> "Play"
    }
    MenuButton(next, { game.leaveLesson(done = true) }, primary = true)
    if (!origin.isNewPlayer) MenuButton("Practice Again", { game.startLesson(lesson.steps, origin) })
}

@Composable
private fun WelcomeGift() = Column(
    Modifier.menuBox(ink.well, ink.ringGold, 18, 5, 0f).padding(start = 28.dp, end = 28.dp, top = 14.dp, bottom = 19.dp)
        .clearAndSetSemantics { contentDescription = "Welcome bonus, ${Economy.WELCOME_RINGS} rings and ${Economy.WELCOME_GEMS} gems" },
    horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp),
) {
    Label("Welcome Bonus", Type.display(13), caps = true)
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
        Picture(Token.RING, 24)
        Label("${Economy.WELCOME_RINGS}", Type.display(24), Modifier.padding(end = 12.dp), ink.gold)
        Picture(Token.GEM, 24)
        Label("${Economy.WELCOME_GEMS}", Type.display(24), color = ink.gem)
    }
}
