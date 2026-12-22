package com.mujassir.staylow.ui

import android.app.Activity
import androidx.activity.compose.LocalActivity
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.BuildConfig
import com.mujassir.staylow.R
import com.mujassir.staylow.device.PlayGamesLink
import com.mujassir.staylow.device.PlayStore
import com.mujassir.staylow.engine.PracticeOptions
import com.mujassir.staylow.progression.Achievement
import com.mujassir.staylow.progression.ControlStyle
import com.mujassir.staylow.progression.Settings
import com.mujassir.staylow.progression.SlideArea
import com.mujassir.staylow.progression.TopRun
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

@Composable
fun ArcadePage(safe: SafeArea) {
    val game = LocalGame.current
    val best = number(game.progress.bestScore)
    Page("Arcade", safe) {
        BankPills()
        RaisedKey(
            game::startArcade, Modifier.fillMaxWidth().height(118.dp), Ink.accent, Ink.accentEdge, radius = 22, depth = 8, label = "Single Player, best $best",
        ) {
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Label("Single Player", Type.display(24), color = Ink.onAccent, shrinkTo = 0.6f, caps = true)
                Row(horizontalArrangement = Arrangement.spacedBy(5.dp), verticalAlignment = Alignment.CenterVertically) {
                    Glyph(R.drawable.ic_crown, 20, Ink.onAccent)
                    Label("Best $best", Type.label(15), color = Ink.onAccent)
                }
            }
        }
        GameCard(spacing = 12) {
            Fact(R.drawable.ic_all_inclusive, "Endless, and faster with every level.")
            Fact(R.drawable.ic_trophy, "Your ten best runs are on the Leaderboard.")
            Fact(R.drawable.ic_target, "Rings, gems and missions all count.")
        }
    }
}

@Composable
private fun Fact(icon: Int, text: String) = Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
    Glyph(icon, 22, Ink.accentInk)
    Label(text, Type.text(14, FontWeight.SemiBold), Modifier.weight(1f), Ink.softText, TextAlign.Start)
}

@Composable
fun PracticePage(safe: SafeArea) {
    val game = LocalGame.current
    val options = game.device.practice
    fun set(change: PracticeOptions.() -> PracticeOptions) = game.profile.setPractice(options.change())
    Page("Practice", safe, footer = { MenuButton("Start", { game.startPractice(options) }, primary = true) }) {
        Label("No score. Rings and gems aren’t banked, and you can always continue.", Type.text(14), color = Ink.softText)
        GameCard {
            Label("Speed", Type.label(14), caps = true)
            Chips(PracticeOptions.START_LEVELS, options.startLevel, { set { copy(startLevel = it) } }, spokenAs = { "Speed of level $it" }) { "$it" }
        }
        GameCard(padding = PaddingValues(horizontal = 14.dp, vertical = 6.dp), spacing = 0) {
            ToggleRow("Many rings", options.manyRings, { set { copy(manyRings = it) } })
            ToggleRow("Gems often", options.gemsOften, { set { copy(gemsOften = it) } })
            ToggleRow("Magnet often", options.magnetOften, { set { copy(magnetOften = it) } })
            ToggleRow("Slowdown often", options.slowdownOften, { set { copy(slowdownOften = it) } })
            ToggleRow("Burst always full", options.burstAlwaysFull, { set { copy(burstAlwaysFull = it) } })
            ToggleRow("Auto Burst", options.autoBurst, { set { copy(autoBurst = it) } })
        }
    }
}

// MARK: - Leaderboard

private val dayMonth = DateTimeFormatter.ofPattern("MMM d", Locale.ENGLISH)

@Composable
fun LeaderboardPage(safe: SafeArea) {
    val game = LocalGame.current
    var failed by remember { mutableStateOf(false) }
    val online = game.playGames.isAvailable
    Page(
        "Leaderboard", safe,
        footer = if (!online) null else ({
            if (failed) Note("Couldn’t open Google Play Games right now.", Modifier.padding(bottom = 8.dp))
            MenuButton("World Boards", {
                failed = false
                if (game.playGames.isSignedIn) game.playGames.showBoards { failed = true } else game.playGames.signIn { failed = true }
            })
        }),
    ) {
        val runs = game.progress.topRuns
        if (runs.isEmpty()) {
            Label("No scores yet.\nPlay a run to set a record.", Type.text(16), Modifier.padding(vertical = 60.dp), Ink.softText)
        } else {
            GameCard(spacing = 0) {
                Line("#", "Score", "Date", "Lv", Ink.mutedText, 12, Modifier.padding(bottom = 6.dp))
                runs.forEachIndexed { i, run -> ScoreLine(i + 1, run) }
            }
        }
    }
}

@Composable
private fun ScoreLine(place: Int, run: TopRun) {
    val date = dayMonth.format(Instant.ofEpochMilli(run.date).atZone(ZoneId.systemDefault()))
    Spacer(Modifier.fillMaxWidth().height(1.dp).background(Ink.divider))
    Line(
        "$place", number(run.score), date, "${run.level}", if (place == 1) Ink.gold else Ink.text, if (place == 1) 18 else 16,
        Modifier.clearAndSetSemantics { contentDescription = "Number $place, score ${number(run.score)}, $date, level ${run.level}" },
    )
}

@Composable
private fun Line(place: String, score: String, date: String, level: String, color: androidx.compose.ui.graphics.Color, size: Int, modifier: Modifier) = Row(
    modifier.fillMaxWidth().padding(vertical = 9.dp), verticalAlignment = Alignment.CenterVertically,
) {
    Label(place, Type.label(size), Modifier.width(34.dp), color, TextAlign.Start, caps = true)
    Label(score, Type.label(size), Modifier.weight(1f), color, TextAlign.Start, shrinkTo = 0.6f, caps = true)
    Label(date, Type.label(size.coerceAtMost(14)), Modifier.width(72.dp), if (color == Ink.text) Ink.softText else color, caps = true)
    Label(level, Type.label(size), Modifier.width(40.dp), color, TextAlign.End, caps = true)
}

// MARK: - Settings

@Composable
fun SettingsPage(safe: SafeArea) {
    val game = LocalGame.current
    val activity = LocalActivity.current
    var licences by remember { mutableStateOf(false) }
    val settings = game.progress.settings
    fun set(change: Settings.() -> Settings) = game.profile.changeSettings(change)
    if (licences) return LicencesPage(safe) { licences = false }
    Page("Settings", safe) {
        SettingsCard("Sound") {
            ToggleRow("Music", settings.music, { set { copy(music = it) } })
            Reveal(settings.music) {
                VolumeRow("Background music", settings.musicVolume, { set { copy(musicVolume = it) } })
                VolumeRow("Pickup music", settings.pickupVolume, { set { copy(pickupVolume = it) } }) {
                    game.sounds?.play(com.mujassir.staylow.engine.SoundCue.PICKUP)
                }
            }
            ToggleRow("Haptics", settings.haptics, { set { copy(haptics = it) } })
        }
        SettingsCard("Controls") {
            Chips(ControlStyle.entries, settings.controls, { set { copy(controls = it) } }) { it.title }
            Reveal(settings.controls == ControlStyle.ONE_THUMB) {
                Label("Slide area", Type.label(12), Modifier.padding(top = 12.dp, bottom = 8.dp), Ink.softText, caps = true)
                Chips(SlideArea.entries, settings.slideArea, { set { copy(slideArea = it) } }) { it.title }
            }
            Spacer(Modifier.height(12.dp))
            ControlsPreview(settings)
            Reveal(settings.usesThumbStrip) {
                ToggleRow("Buttons on the right", settings.buttonsOnRight, { set { copy(buttonsOnRightChoice = it) } })
            }
        }
        if (game.playGames.isAvailable) PlayGamesCard()
        SettingsCard("About") {
            Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                Label("Version", Type.label(14), Modifier.weight(1f), align = TextAlign.Start, caps = true)
                Label(BuildConfig.VERSION_NAME, Type.label(14), color = Ink.softText)
            }
            if (activity != null) {
                UpdateRow(activity)
                WhatsNew.current(BuildConfig.VERSION_NAME)?.let { LinkRow("What’s New") { game.whatsNew = it } }
                LinkRow("Send Feedback") { PlayStore.open(activity, "https://mujassir.com/staylow/support/") }
                LinkRow("Privacy Policy") { PlayStore.open(activity, "https://mujassir.com/staylow/privacy/") }
                LinkRow("Terms of Use") { PlayStore.open(activity, "https://mujassir.com/staylow/terms/") }
            }
            LinkRow("Licences") { licences = true }
        }
    }
}

@Composable
private fun SettingsCard(title: String, content: @Composable androidx.compose.foundation.layout.ColumnScope.() -> Unit) = GameCard(spacing = 0) {
    Label(title, Type.display(15), Modifier.padding(start = 4.dp, bottom = 8.dp), caps = true)
    content()
}

@Composable
private fun Reveal(shown: Boolean, content: @Composable () -> Unit) = AnimatedVisibility(
    shown, enter = expandVertically(tween(220)) + fadeIn(tween(220)), exit = shrinkVertically(tween(220)) + fadeOut(tween(220)),
) { Column { content() } }

@Composable
private fun LinkRow(text: String, enabled: Boolean = true, onClick: () -> Unit) {
    val source = remember { MutableInteractionSource() }
    Row(
        Modifier.fillMaxWidth().heightIn(min = 48.dp).press(source, enabled, action = onClick).padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically,
    ) {
        Label(text, Type.label(14), Modifier.weight(1f), align = TextAlign.Start, caps = true)
        if (enabled) Glyph(R.drawable.ic_chevron_right, 22, Ink.softText)
    }
}

@Composable
private fun UpdateRow(activity: Activity) {
    val store = LocalGame.current.store
    var update by remember { mutableStateOf<PlayStore.Update?>(null) }
    fun check() {
        update = PlayStore.Update.Checking
        store.check { update = it }
    }
    when (val now = update) {
        null -> LinkRow("Check for Update", onClick = ::check)
        PlayStore.Update.Checking -> LinkRow("Checking…", enabled = false) {}
        PlayStore.Update.UpToDate -> LinkRow("You’re up to date", enabled = false) {}
        is PlayStore.Update.Available -> LinkRow("Update now") { store.install(activity, now) }
        PlayStore.Update.Failed -> {
            LinkRow("Couldn’t check. Try again", onClick = ::check)
            LinkRow("Open Google Play") { store.openPage(activity) }
        }
    }
}

@Composable
private fun PlayGamesCard() {
    val game = LocalGame.current
    var failed by remember { mutableStateOf(false) }
    val link = game.playGames
    val status = link.status
    GameCard {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Label("Play Games", Type.display(15), Modifier.weight(1f), align = TextAlign.Start, caps = true)
            Box(Modifier.size(9.dp).background(if (link.isSignedIn) Ink.controlTint else Ink.keyEdge, CircleShape))
            Label(if (link.isSignedIn) "Connected" else "Offline", Type.label(12), Modifier.padding(start = 5.dp), Ink.softText)
        }
        if (status is PlayGamesLink.Status.SignedIn) {
            Label(status.name ?: "Signed in", Type.label(17))
            val earned = Achievement.earned(game.progress.boardBests)
            Label("${earned.size} of ${Achievement.entries.size} achievements", Type.text(13), color = Ink.softText)
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                MenuButton("Boards", { failed = false; link.showBoards { failed = true } }, Modifier.weight(1f))
                MenuButton("Awards", { failed = false; link.showAchievements { failed = true } }, Modifier.weight(1f), label = "Achievements")
            }
        } else {
            CardText("Sign in to Google Play Games to join the world leaderboards and keep your progress on every device.")
            MenuButton("Sign In", { failed = false; link.signIn { failed = true } })
        }
        if (failed) Note("Couldn’t open Google Play Games right now.", Modifier.fillMaxWidth())
    }
}

/** The licences of the font, icons and sounds in the game. */
@Composable
private fun LicencesPage(safe: SafeArea, onBack: () -> Unit) {
    val context = LocalContext.current
    val texts = remember {
        val names = context.assets.list("licenses").orEmpty().sorted()
        names.map { it.removeSuffix(".txt").replace('-', ' ') to context.assets.open("licenses/$it").bufferedReader().readText().trim() }
    }
    androidx.activity.compose.BackHandler(onBack = onBack)
    Page("Licences", safe, onBack) {
        CardText("The game uses Google’s Jetpack, Play services and Kotlin libraries under the Apache License 2.0 and their own terms, and these:")
        for ((name, text) in texts) GameCard {
            Label(name, Type.label(15))
            CardText(text)
        }
    }
}
