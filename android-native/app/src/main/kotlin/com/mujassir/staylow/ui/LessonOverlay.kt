package com.mujassir.staylow.ui

import androidx.annotation.DrawableRes
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.SizeTransform
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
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
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.GameModel
import com.mujassir.staylow.R
import com.mujassir.staylow.engine.LessonPhase
import com.mujassir.staylow.engine.LessonProgress
import com.mujassir.staylow.engine.LessonStep
import com.mujassir.staylow.progression.ControlStyle
import com.mujassir.staylow.progression.Economy
import kotlin.math.PI
import kotlin.math.min
import kotlin.math.sin
import kotlinx.coroutines.delay

// Learn by playing: the words, the hints and the end of a lesson, over the real play screen.
// The game under it decides when a step is done (GameEngine).

private val pale = Color.White.copy(alpha = 0.75f)

/** Over the playfield in place of the usual HUD, at the HUD's scale. */
@Composable
fun LessonOverlay(game: GameModel, lesson: LessonProgress, safe: SafeArea, stripHeight: Float) = CompositionLocalProvider(LocalInk provides MenuDay) {
    val slides = game.progress.settings.controls == ControlStyle.ONE_THUMB
    val isPraise = lesson.phase == LessonPhase.PRAISE
    val words = if (isPraise) lesson.step.praise else lesson.step.text(slides)
    // The last step's words leave the way free after a moment.
    var isAway by remember(lesson) { mutableStateOf(false) }
    LaunchedEffect(lesson) {
        if (lesson.step != LessonStep.RISE || isPraise) return@LaunchedEffect
        delay(4_000)
        isAway = true
    }
    val pointsAtBurst = lesson.step == LessonStep.BURST && !isPraise
    Box(Modifier.fillMaxSize().padding(top = safe.top.dp)) {
        Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp).padding(top = 8.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                Steps(lesson)
                Spacer(Modifier.weight(1f))
                val score = number(game.hud.score)
                Label(
                    score, Type.label(18),
                    Modifier.background(pale, CircleShape).padding(horizontal = 12.dp, vertical = 6.dp).clearAndSetSemantics { contentDescription = "Score $score" },
                )
                SkipKey { game.leaveLesson(done = false) }
            }
            AnimatedContent(
                words.takeUnless { isAway || pointsAtBurst }, Modifier.padding(top = 14.dp), label = "words", contentAlignment = Alignment.TopCenter,
                transitionSpec = { (fadeIn(tween(200)) + scaleIn(tween(200, easing = EaseOut), 0.8f)) togetherWith fadeOut(tween(150)) using SizeTransform(clip = false) },
            ) { if (it != null) Bubble(it, isPraise = it == lesson.step.praise) }
        }
        if (isPraise) return@Box
        when (lesson.step) {
            LessonStep.ROLL, LessonStep.DROP -> Hands(slides, if (game.hud.hasThumbStrip) 26f + safe.bottom else 74f + safe.bottom)
            LessonStep.BURST -> BurstHint(words, game, safe, stripHeight)
            else -> Unit
        }
    }
}

@Composable
private fun Steps(lesson: LessonProgress) = Row(
    Modifier.background(pale, CircleShape).height(36.dp).padding(horizontal = 9.dp)
        .clearAndSetSemantics { contentDescription = "Step ${min(lesson.index + 1, lesson.steps.size)} of ${lesson.steps.size}" },
    // Close together, so a small phone has room for the score and Skip.
    horizontalArrangement = Arrangement.spacedBy(2.dp), verticalAlignment = Alignment.CenterVertically,
) {
    for (i in lesson.steps.indices) Box(Modifier.size(22.dp), Alignment.Center) {
        if (i < lesson.done) MenuIcon(R.drawable.ic_home_ring, 22)
        else Spacer(Modifier.size(14.dp).background(Color(0xFFA9B4CC), CircleShape).padding(2.5.dp).background(Color.White, CircleShape))
    }
}

@Composable
private fun Bubble(text: String, isPraise: Boolean) = Label(
    text, Type.display(17),
    Modifier.widthIn(max = 310.dp).menuBox(if (isPraise) MenuDay.accent else Color.White, if (isPraise) MenuDay.accentEdge else MenuDay.keyEdge, 20, 5, 0f)
        .padding(start = 18.dp, top = 13.dp, end = 18.dp, bottom = 18.dp)
        .semantics { liveRegion = LiveRegionMode.Polite },
    MenuText,
)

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
private fun BoxScope.Hands(slides: Boolean, bottom: Float) = Row(
    Modifier.align(Alignment.BottomCenter).fillMaxWidth().padding(horizontal = 62.dp).padding(bottom = bottom.dp).clearAndSetSemantics {},
    if (slides) Arrangement.Center else Arrangement.SpaceBetween,
) {
    if (slides) Hand(R.drawable.ic_pan_tool_alt, isOn = true, sways = true) else {
        Hand(R.drawable.ic_arrow_back, isOn = false)
        Hand(R.drawable.ic_arrow_forward, isOn = true)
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
private fun BoxScope.BurstHint(words: String, game: GameModel, safe: SafeArea, stripHeight: Float) {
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
        Bubble(words, isPraise = false)
        Box(Modifier.padding(end = if (hasStrip && onRight) (BUTTON + 12).dp else 0.dp).width(BUTTON.dp), Alignment.Center) {
            Glyph(R.drawable.ic_arrow_downward, 34, HomeInk, Modifier.graphicsLayer { translationY = 5.dp.toPx() * sin(time() * 6).toFloat() })
        }
    }
}

// MARK: - The end

/** On the first launch it ends with the welcome gift and leads into a run. */
@Composable
fun BoxScope.LessonEnd(game: GameModel, lesson: LessonProgress, modifier: Modifier) {
    val first = game.tutorial == true
    if (!game.reduceMotion) Confetti()
    Panel(modifier.align(Alignment.Center), padding = PaddingValues(20.dp), scrolls = true) {
        GameTitle("You’re ready!", size = 30, tint = TitleTint.GREEN)
        LessonClipView(LessonClips.combo, Modifier.background(MenuDay.keyEdge, RoundedCornerShape(18.dp)).padding(2.dp).clip(RoundedCornerShape(16.dp)))
        if (first) WelcomeGift() else Label("Drop often, drop far, and land in the lower half.", Type.text(16), color = ink.softText)
        MenuButton(if (first) "Let’s Begin" else "Done", { game.leaveLesson(done = true) }, primary = true)
        if (!first) MenuButton("Play Again", { game.startLesson(lesson.steps) })
    }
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
