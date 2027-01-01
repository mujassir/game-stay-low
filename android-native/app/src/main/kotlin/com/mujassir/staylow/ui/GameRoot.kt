package com.mujassir.staylow.ui

import androidx.activity.compose.BackHandler
import androidx.activity.compose.LocalActivity
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.displayCutout
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsIgnoringVisibility
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.BuildConfig
import com.mujassir.staylow.GameModel
import com.mujassir.staylow.Screen
import com.mujassir.staylow.engine.LessonPhase
import com.mujassir.staylow.engine.LevelMap
import com.mujassir.staylow.engine.RunState
import com.mujassir.staylow.net.MatchPhase
import kotlin.math.min
import kotlinx.coroutines.delay

/** Space the cutout and the gesture bar take, in dp. */
data class SafeArea(val top: Float, val bottom: Float)

/** The playfield with every menu, the HUD and every panel on top. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun GameRoot(game: GameModel) = CompositionLocalProvider(LocalGame provides game) {
    val density = LocalDensity.current
    // The game draws its own sizes; menus follow the phone's text size up to a point.
    val phoneText = density.fontScale
    val fixed = Density(density.density, density.fontScale.coerceIn(1f, 1.15f))
    val cutout = WindowInsets.displayCutout
    // The bar is hidden, but swipes up from it still belong to the phone.
    val bar = WindowInsets.navigationBarsIgnoringVisibility
    val safe = with(density) {
        SafeArea(cutout.getTop(this).toDp().value, maxOf(cutout.getBottom(this), bar.getBottom(this)).toDp().value.coerceAtMost(34f))
    }
    CompositionLocalProvider(LocalPhoneText provides phoneText, LocalDensity provides fixed) {
        BoxWithConstraints(Modifier.fillMaxSize().background(Ink.field)) {
            val size = remember(maxWidth, maxHeight, safe) { ScreenSize(maxWidth.value, maxHeight.value, safe.bottom) }
            game.size = size

            FrameLoop(game)
            val zone = game.hud.mapLevel?.let(LevelMap::zoneNumber)
            if (game.runState != RunState.TITLE) {
                if (zone != null) ZoneBackdrop(zone) else RoomBackdrop(game.hud.room, wide = maxWidth > maxHeight * 0.56f)
            }
            PlayfieldView(game)
            Overlay(game, size, safe)
        }
    }
}

@Composable
private fun FrameLoop(game: GameModel) {
    val fps = game.graphics.runFrames
    LaunchedEffect(game.runState, fps) {
        var last = 0L
        eachFrame(fps, { game.isMoving }) { now ->
            if (last != 0L) game.advance((now - last) / 1e9)
            last = now
        }
    }
}

@Composable
private fun PlayfieldView(game: GameModel) = Box(
    Modifier.fillMaxSize().drawBehind {
        game.frame
        if (game.runState == RunState.TITLE) return@drawBehind
        drawIntoCanvas {
            val canvas = it.nativeCanvas
            val field = game.engine.field
            // Fixed for a run; if the window changes under it, the whole field still fits.
            val scale = min(size.width / field.width, size.height / field.height).toFloat()
            canvas.save()
            canvas.translate((size.width - field.width.toFloat() * scale) / 2, (size.height - field.height.toFloat() * scale) / 2)
            canvas.scale(scale, scale)
            game.playfield.draw(canvas, game.part)
            canvas.restore()
        }
    },
)

/** Everything inside is drawn [scale] times larger, touch areas and text too. */
@Composable
fun Scaled(scale: Float, content: @Composable () -> Unit) {
    val density = LocalDensity.current
    if (scale == 1f) content() else CompositionLocalProvider(LocalDensity provides Density(density.density * scale, density.fontScale), content)
}

@Composable
private fun BoxScope.Overlay(game: GameModel, size: ScreenSize, safe: SafeArea) {
    val state = game.runState
    val inRun = state != RunState.TITLE
    BackActions(game)
    LaunchedEffect(game.tutorial, state, size, game.together.sheet == null) {
        // Once the window has its final size: a run keeps the one it starts with.
        repeat(2) { withFrameNanos {} }
        game.beginFirstLesson()
    }

    if (inRun) {
        if (state == RunState.PLAY && game.hud.inDanger) {
            Box(
                Modifier.fillMaxWidth().height(48.dp).drawWithCache {
                    val brush = Brush.verticalGradient(listOf(Ink.danger, Color.Transparent))
                    onDrawBehind { drawRect(brush) }
                },
            )
        }
        val hudSafe = SafeArea(safe.top / size.hudScale, safe.bottom / size.hudScale)
        if (game.hud.hasThumbStrip) ThumbStrip(size, Modifier.align(Alignment.BottomCenter))
        // A card of the lesson is up: it takes the touches meant for the game.
        val hasCard = game.hud.lesson?.isMoving == false
        if (hasCard && state == RunState.PLAY) Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.42f)).blockTaps())
        if (state == RunState.PLAY && !hasCard) TouchPad(game, Modifier.fillMaxSize())
        Scaled(size.hudScale) {
            // The HUD keeps its size whatever the phone's text size is, so nothing in it moves in a run.
            val density = LocalDensity.current
            CompositionLocalProvider(LocalDensity provides Density(density.density, 1f)) {
                Hud(game, hudSafe, stripHeight = size.stripHeight / size.hudScale)
            }
        }
    }

    Scaled(size.menuScale) {
        val menuSafe = SafeArea(safe.top / size.menuScale, safe.bottom / size.menuScale)
        val lobbyOpen = game.matchPart { it.lobbyOpen }
        val isOnline = game.matchPart { it.isOnlineGame }
        val time = homeTime()
        // Over a run it's always day, as the playfield is light.
        val colors = if (time == HomeTime.DAY || inRun && !lobbyOpen) MenuDay else MenuNight
        when {
            !inRun -> Menu(game, menuSafe, colors)
            lobbyOpen -> CompositionLocalProvider(LocalInk provides colors) {
                Box(Modifier.fillMaxSize().blockTaps()) {
                    MenuPlace()
                    if (isOnline) ArcadePage(menuSafe) else MultiplayerPage(menuSafe)
                }
            }
            else -> RunPanels(game, menuSafe)
        }
        CompositionLocalProvider(LocalInk provides colors) {

        val release = game.whatsNew
        AnimatedVisibility(
            game.showsGift && !inRun && game.tutorial == null && release == null, enter = fadeIn(tween(200)), exit = fadeOut(tween(200)),
        ) { DailyGiftPage(menuSafe) }
        AppearingPanel(release != null && !inRun && game.tutorial == null) {
            // Kept while the panel fades out.
            val shown = remember { release }
            if (shown != null) WhatsNewPanel(shown, game::closeWhatsNew)
        }
        // A new player's first lesson is about to start.
        if (game.tutorial == true && !inRun) Box(Modifier.fillMaxSize().blockTaps()) { MenuPlace() }
        // Away while a lesson from it is played.
        AnimatedVisibility(game.tutorial == false && !inRun, enter = fadeIn(tween(200)), exit = fadeOut(tween(200))) { HowToPlay(menuSafe) }
        // Never over a run in play: they wait for Game Over or the menus.
        val calm = (state == RunState.TITLE || state == RunState.DEAD || state == RunState.CLEARED) && game.tutorial == null && !game.showsGift && release == null
        val seasonRank = game.newSeasonRank
        val title = game.newTitle
        val recap = game.seasonRecap
        AppearingPanel(calm && recap != null) {
            val shown = remember { recap }
            if (shown != null) SeasonRecapPopup(game, shown)
        }
        AppearingPanel(calm && recap == null && seasonRank != null) {
            val shown = remember { seasonRank }
            if (shown != null) NewSeasonRankPopup(game, shown)
        }
        AppearingPanel(calm && recap == null && seasonRank == null && title != null) {
            val shown = remember { title }
            if (shown != null) NewTitlePopup(game, shown)
        }
        PlayerAsks(game, menuSafe)
        Sheets(game.together, menuSafe)
        AskAndroidForNotifications(game.together.notifications)
        }
    }
}

@Composable
private fun AppearingPanel(visible: Boolean, content: @Composable () -> Unit) = AnimatedVisibility(
    visible,
    enter = fadeIn(tween(220, easing = EaseOut)) + scaleIn(tween(220, easing = EaseOut), 0.96f),
    exit = fadeOut(tween(180)) + scaleOut(tween(180), 0.96f),
) { content() }

/** Where the phone's Back goes when no panel or sheet has its own answer. */
@Composable
private fun BackActions(game: GameModel) {
    val target: (() -> Unit)? = when (game.runState) {
        RunState.TITLE -> when (game.screen) {
            Screen.HOME -> null
            Screen.FORGE -> ({ game.open(game.forgeReturn) })
            Screen.FRIENDS -> ({ game.open(game.friendsReturn) })
            Screen.MULTIPLAYER -> ({ game.open(Screen.ARCADE) })
            Screen.RANKS -> game::leaveRanks
            Screen.ARCADE -> ({ game.together.keepingTeam { game.open(Screen.HOME) } })
            else -> ({ game.open(Screen.HOME) })
        }
        RunState.PLAY, RunState.COUNTDOWN -> when (game.hud.lesson?.phase) {
            LessonPhase.FINISHED -> ({ game.leaveLesson(done = true) })
            LessonPhase.TOO_HIGH, LessonPhase.TOO_LOW -> game::continueLesson
            // Keeps the one in use.
            LessonPhase.CONTROLS -> ({ game.pickLessonControls(game.progress.settings.controls) })
            else -> game::pause
        }
        RunState.PAUSED -> game::unpause
        // The panels answer once their buttons are unlocked.
        RunState.DEAD, RunState.CLEARED -> ({})
    }
    val watching = game.matchPart { it.watching }
    val phase = game.matchPart { it.phase }
    val inMatch = game.hud.match != null && game.runState != RunState.TITLE
    val answer = when {
        !inMatch -> target
        watching -> game.together.center::stopWatching
        phase == MatchPhase.RESULTS -> game::exitMatch
        // Leaving a match by accident would lose it.
        else -> ({})
    }
    BackHandler(answer != null) { answer?.invoke() }
}

@Composable
private fun Menu(game: GameModel, safe: SafeArea, colors: Palette) = Box(
    // Screen readers stay in How to Play while it is open.
    Modifier.fillMaxSize().then(if (game.tutorial != null) Modifier.clearAndSetSemantics {} else Modifier),
) {
    val quiet = game.screen == Screen.HOME && game.tutorial == null && game.whatsNew == null && !game.showsGift
    when (game.screen) {
        Screen.HOME -> Home(safe, isCovered = !quiet || game.together.sheet != null)
        // Keeps the game's own look.
        Screen.MAP -> Box(Modifier.fillMaxSize().backdrop()) { MapScreen(safe) }
        else -> CompositionLocalProvider(LocalInk provides colors) {
            MenuPlace()
            when (game.screen) {
                Screen.ARCADE -> ArcadePage(safe)
                Screen.PRACTICE -> PracticePage(safe)
                Screen.MISSIONS -> MissionsPage(safe)
                Screen.INVENTORY -> InventoryPage(safe)
                Screen.SHOP -> ShopPage(safe)
                Screen.FORGE -> ForgePage(safe)
                Screen.LEADERBOARD -> LeaderboardPage(safe)
                Screen.SETTINGS -> SettingsPage(safe)
                Screen.MULTIPLAYER -> MultiplayerPage(safe)
                Screen.FRIENDS -> FriendsPage(safe)
                Screen.RANKS -> RanksPage(safe)
                Screen.NOTIFICATIONS -> NotificationsPage(safe)
                Screen.HOME, Screen.MAP -> Unit
            }
        }
    }
    val activity = LocalActivity.current
    LaunchedEffect(quiet) {
        if (!quiet || activity == null) return@LaunchedEffect
        delay(1_200)
        if (game.profile.shouldAskForReview(BuildConfig.VERSION_NAME)) {
            game.profile.markReviewAsked(BuildConfig.VERSION_NAME)
            game.store.askForReview(activity)
        }
    }
}

@Composable
private fun RunPanels(game: GameModel, safe: SafeArea) = CompositionLocalProvider(
    LocalInk provides if (game.runState == RunState.COUNTDOWN) Ink else MenuDay,
) {
    Box(Modifier.fillMaxSize().padding(top = safe.top.dp, bottom = safe.bottom.dp), contentAlignment = Alignment.Center) {
        val width = Modifier.padding(horizontal = 24.dp).widthIn(max = 420.dp)
        when (game.runState) {
            RunState.COUNTDOWN -> Countdown(game)
            RunState.PAUSED -> if (game.suggestsSliding) SlidingPanel(game, width) else PausePanel(game, width)
            RunState.DEAD -> when {
                game.hud.match != null -> MatchEnd(game, width)
                game.hud.isPractice -> PracticeDeath(game, width)
                game.hud.mapLevel != null -> RoomForText { LevelDeath(game, width) }
                else -> GameOver(game, width)
            }
            RunState.CLEARED -> RoomForText { LevelComplete(game, width) }
            RunState.PLAY -> game.hud.lesson?.let { if (!it.isMoving) LessonCard(game, it, width) }
            RunState.TITLE -> Unit
        }
    }
}

/** Behind a run's panels. */
@Composable
fun Scrim(shown: Boolean = true) = AnimatedVisibility(shown, enter = fadeIn(tween(220)), exit = fadeOut(tween(120))) {
    Box(Modifier.fillMaxSize().background(ink.canvas.copy(alpha = 0.72f)))
}

fun Offset.lerpTo(other: Offset, t: Float) = Offset(x + (other.x - x) * t, y + (other.y - y) * t)

private val LocalPhoneText = staticCompositionLocalOf { 1f }

/** Words here grow with the phone's text size up to a quarter: for screens laid out with room for it. */
@Composable
fun RoomForText(content: @Composable () -> Unit) {
    val density = LocalDensity.current
    val scale = maxOf(density.fontScale, LocalPhoneText.current.coerceIn(1f, 1.25f))
    CompositionLocalProvider(LocalDensity provides Density(density.density, scale), content = content)
}
