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
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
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
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.zIndex
import com.mujassir.staylow.BuildConfig
import com.mujassir.staylow.R
import com.mujassir.staylow.device.PlayGamesLink
import com.mujassir.staylow.device.PlayStore
import com.mujassir.staylow.engine.PracticeOptions
import com.mujassir.staylow.progression.Achievement
import com.mujassir.staylow.progression.ControlStyle
import com.mujassir.staylow.progression.Graphics
import com.mujassir.staylow.progression.MenuTheme
import com.mujassir.staylow.progression.Settings
import com.mujassir.staylow.progression.SlideArea
import com.mujassir.staylow.progression.TopRun
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

@Composable
fun PracticePage(safe: SafeArea) {
    val game = LocalGame.current
    val options = game.device.practice
    fun set(change: PracticeOptions.() -> PracticeOptions) = game.profile.setPractice(options.change())
    Page("Practice", safe, tint = TitleTint.SKY, corner = { BankPills() }, footer = { MenuButton("Start", { game.startPractice(options) }, primary = true) }) {
        Label("No score. Rings and gems aren’t banked, and you can always continue.", Type.text(14), color = ink.softText)
        GameCard {
            Label("Speed", Type.display(15))
            Chips(PracticeOptions.START_LEVELS, options.startLevel, { set { copy(startLevel = it) } }, spokenAs = { "Speed of level $it" }) { "$it" }
        }
        val tiles = listOf(
            PracticeTile("Many rings", R.drawable.ic_home_ring, options.manyRings) { set { copy(manyRings = it) } },
            PracticeTile("Gems often", R.drawable.ic_home_gem, options.gemsOften) { set { copy(gemsOften = it) } },
            PracticeTile("Magnet often", R.drawable.ic_menu_magnet, options.magnetOften) { set { copy(magnetOften = it) } },
            PracticeTile("Slowdown often", R.drawable.ic_menu_slow, options.slowdownOften) { set { copy(slowdownOften = it) } },
            PracticeTile("Shield often", R.drawable.ic_menu_shield, options.shieldOften) { set { copy(shieldOften = it) } },
            PracticeTile("Burst always full", R.drawable.ic_menu_burst, options.burstAlwaysFull) { set { copy(burstAlwaysFull = it) } },
            PracticeTile("Auto Burst", R.drawable.ic_menu_burst, options.autoBurst, "AUTO") { set { copy(autoBurst = it) } },
        )
        for (pair in tiles.chunked(2)) Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) { for (tile in pair) TileSwitch(tile, Modifier.weight(1f)) }
    }
}

private class PracticeTile(val title: String, val icon: Int, val on: Boolean, val tag: String? = null, val onChange: (Boolean) -> Unit)

/** The whole tile switches. */
@Composable
private fun TileSwitch(tile: PracticeTile, modifier: Modifier) {
    val source = remember { MutableInteractionSource() }
    Column(
        modifier.press(source, role = Role.Switch) { tile.onChange(!tile.on) }.semantics { stateDescription = if (tile.on) "On" else "Off" }
            .menuBox(ink.card, ink.cardEdge, 20, 5, 0f, rim = ink.rim).padding(start = 13.dp, end = 13.dp, top = 11.dp, bottom = 15.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) {
            Box {
                MenuIcon(tile.icon, 36)
                if (tile.tag != null) {
                    Box(Modifier.align(Alignment.BottomEnd).offset(18.dp, 4.dp).menuBox(Color.White, MenuDay.keyEdge, 8, 1, 0f).padding(horizontal = 6.dp, vertical = 3.dp)) {
                        Label(tile.tag, Type.label(9), color = MenuText, lines = 1)
                    }
                }
            }
            Switch(tile.on)
        }
        Label(tile.title, Type.label(15), align = TextAlign.Start, shrinkTo = 0.75f)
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
        "Leaderboard", safe, tint = TitleTint.GOLD, corner = { BankPills() },
        footer = if (!online) null else ({
            if (failed) Note("Couldn’t open Google Play Games right now.", Modifier.padding(bottom = 8.dp))
            RaisedKey({
                failed = false
                if (game.playGames.isSignedIn) game.playGames.showBoards { failed = true } else game.playGames.signIn { failed = true }
            }, Modifier.fillMaxWidth().heightIn(min = 63.dp), KeyColor.ranks.first, KeyColor.ranks.second, depth = 7) {
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                    MenuIcon(R.drawable.ic_home_ranks, 34)
                    Label("World Boards", Type.display(16), color = Color.White, shrinkTo = 0.7f)
                }
            }
        }),
    ) {
        val runs = game.progress.topRuns
        if (runs.isEmpty()) {
            GameCard(padding = PaddingValues(28.dp), align = Alignment.CenterHorizontally) {
                MenuIcon(R.drawable.ic_home_ranks, 64)
                Label("No scores yet.\nPlay a run to set a record.", Type.text(16, FontWeight.SemiBold), color = ink.softText)
            }
        } else {
            Column {
                Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp), Arrangement.spacedBy(4.dp), Alignment.Bottom) {
                    Podium(2, runs, 132, listOf(Color(0xFFEDF1FB), Color(0xFFCBD4E8), Color(0xFFA3AECB)))
                    Podium(1, runs, 164, listOf(Color(0xFFFFDE72), Color(0xFFFFC52E), Color(0xFFDF9C0E)))
                    Podium(3, runs, 114, listOf(Color(0xFFF7BC8A), Color(0xFFE3934F), Color(0xFFBA6A2A)))
                }
                if (runs.size > 3) {
                    GameCard(Modifier.offset(y = (-3).dp), spacing = 0) {
                        Line("#", "Score", "Date", "Level", ink.mutedText, 13, Modifier.padding(bottom = 2.dp))
                        runs.drop(3).forEachIndexed { i, run -> ScoreLine(i + 4, run) }
                    }
                } else {
                    // The ground under the podium.
                    Spacer(Modifier.offset(y = (-3).dp).fillMaxWidth().height(26.dp).menuBox(ink.card, ink.cardEdge, 12, 5, 0f, rim = ink.rim))
                }
            }
        }
    }
}

private fun day(run: TopRun) = dayMonth.format(Instant.ofEpochMilli(run.date).atZone(ZoneId.systemDefault()))

/** One of the best three, with the ball on top. An empty place stays low. */
@Composable
private fun RowScope.Podium(place: Int, runs: List<TopRun>, height: Int, tones: List<Color>) {
    val run = runs.getOrNull(place - 1)
    Column(
        Modifier.weight(1f).zIndex(1f).clearAndSetSemantics { if (run != null) contentDescription = "Number $place, score ${number(run.score)}, ${day(run)}, level ${run.level}" },
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        if (run != null) {
            if (place == 1) MenuIcon(R.drawable.ic_menu_crown, 34, Modifier.offset(y = 17.dp).zIndex(2f))
            MenuIcon(R.drawable.ic_menu_ball, 40, Modifier.offset(y = 14.dp).zIndex(1f))
        }
        Column(
            Modifier.fillMaxWidth().height((if (run == null) 58 else height).dp).drawBehind {
                val px = 1.dp.toPx()
                val tall = 24 * px
                // A round block: its side, then its top.
                val side = Path().apply {
                    moveTo(0f, tall / 2)
                    lineTo(0f, size.height - tall / 2)
                    arcTo(Rect(0f, size.height - tall, size.width, size.height), 180f, -180f, false)
                    lineTo(size.width, tall / 2)
                    close()
                }
                drawPath(side, Brush.horizontalGradient(0f to tones[0], 0.45f to tones[1], 1f to tones[2]))
                drawOval(Color.White, size = Size(size.width, tall))
                drawOval(Brush.verticalGradient(listOf(tones[1], tones[0]), 0f, tall), Offset(1.5f * px, 1.5f * px), Size(size.width - 3 * px, tall - 3 * px))
                if (run != null) drawOval(MenuShadow.copy(alpha = 0.22f), Offset(center.x - 15 * px, 9 * px), Size(30 * px, 8 * px))
            }.padding(start = 8.dp, top = 22.dp, end = 8.dp, bottom = 6.dp),
            Arrangement.spacedBy(1.dp, Alignment.CenterVertically), Alignment.CenterHorizontally,
        ) {
            Label("$place", Type.display(if (run == null) 20 else 30), color = MenuText, lines = 1)
            if (run != null) {
                Label(number(run.score), Type.text(17, FontWeight.Black), color = MenuText, shrinkTo = 0.6f)
                Label("Level ${run.level}", Type.text(13, FontWeight.Bold), color = MenuText, lines = 1)
                if (height > 120) Label(day(run), Type.text(12, FontWeight.SemiBold), color = MenuText.copy(alpha = 0.85f), lines = 1)
            }
        }
    }
}

@Composable
private fun ScoreLine(place: Int, run: TopRun) {
    Spacer(Modifier.fillMaxWidth().height(2.dp).background(ink.divider))
    Line(
        "$place", number(run.score), day(run), "${run.level}", ink.text, 16,
        Modifier.clearAndSetSemantics { contentDescription = "Number $place, score ${number(run.score)}, ${day(run)}, level ${run.level}" },
    )
}

@Composable
private fun Line(place: String, score: String, date: String, level: String, color: Color, size: Int, modifier: Modifier) = Row(
    modifier.fillMaxWidth().padding(vertical = 9.dp), verticalAlignment = Alignment.CenterVertically,
) {
    Label(place, Type.label(size), Modifier.width(30.dp), color, TextAlign.Start)
    Label(score, Type.label(size), Modifier.weight(1f), color, TextAlign.Start, shrinkTo = 0.6f)
    Label(date, Type.text(size.coerceAtMost(14), FontWeight.SemiBold), Modifier.width(72.dp), ink.mutedText, TextAlign.End)
    Label(level, Type.label(size), Modifier.width(52.dp), color, TextAlign.End, lines = 1)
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
    Page("Settings", safe, tint = TitleTint.RED) {
        SettingsCard("Sound") {
            ToggleRow("Music", settings.music, { set { copy(music = it) } })
            Reveal(settings.music) {
                VolumeRow("Background music", settings.musicVolume, { set { copy(musicVolume = it) } })
                VolumeRow("Pickup music", settings.pickupVolume, { set { copy(pickupVolume = it) } }) {
                    game.sounds?.play(com.mujassir.staylow.engine.SoundCue.PICKUP)
                }
            }
            VolumeRow("Voice chat", settings.voiceVolume, { set { copy(voiceVolume = it) } }, max = 2f)
            ToggleRow("Haptics", settings.haptics, { set { copy(haptics = it) } })
        }
        SettingsCard("Theme") {
            Chips(MenuTheme.entries, settings.menuTheme, { set { copy(menuTheme = it) } }) { it.title }
        }
        SettingsCard("Graphics") {
            val chosen = game.device.graphics
            Chips(Graphics.entries, chosen, { game.profile.setGraphics(it) }) { it.title }
            Label(
                if (game.graphics != chosen) "Your phone is saving battery, so Battery saver is used for now." else chosen.note,
                Type.text(13), Modifier.padding(start = 4.dp, end = 4.dp, top = 10.dp), ink.mutedText, TextAlign.Start,
            )
        }
        SettingsCard("Controls") {
            Chips(ControlStyle.entries, settings.controls, { set { copy(controls = it) } }) { it.title }
            Reveal(settings.controls == ControlStyle.ONE_THUMB) {
                Label("Slide area", Type.label(12), Modifier.padding(top = 12.dp, bottom = 8.dp), ink.softText)
                Chips(SlideArea.entries, settings.slideArea, { set { copy(slideArea = it) } }) { it.title }
            }
            Spacer(Modifier.height(12.dp))
            ControlsPreview(settings)
            Reveal(settings.usesThumbStrip) {
                ToggleRow("Buttons on the right", settings.buttonsOnRight, { set { copy(buttonsOnRightChoice = it) } })
            }
        }
        SettingsCard("Notifications") {
            val notifications = game.together.notifications
            // Off until allowed, whatever the player chose: the first switch asks, or opens Android's settings.
            for (kind in notifications.kinds) ToggleRow(kind.title, notifications.isOn(kind), { notifications.set(kind, it) })
            if (notifications.isRefused) {
                Label(
                    "Notifications are off for Stay Low in your phone’s settings. Turn one on here to go there.", Type.text(13),
                    Modifier.padding(horizontal = 4.dp, vertical = 6.dp), ink.mutedText, TextAlign.Start,
                )
            }
        }
        if (game.playGames.isAvailable) PlayGamesCard()
        SettingsCard("About") {
            Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                Label("Version", Type.label(14), Modifier.weight(1f), align = TextAlign.Start)
                Label(BuildConfig.VERSION_NAME, Type.label(14), color = ink.softText)
            }
            if (activity != null) {
                UpdateRow(activity)
                // The store's page, not Google's prompt: that may not show when asked for by a tap.
                if (game.profile.showsRateRow) LinkRow("Rate Stay Low") { game.store.openPage(activity) }
                WhatsNew.current(BuildConfig.VERSION_NAME)?.let { LinkRow("What’s New") { game.whatsNew = it } }
                LinkRow("Send Feedback") { PlayStore.open(activity, "https://staylow.io/support/") }
                LinkRow("Privacy Policy") { PlayStore.open(activity, "https://staylow.io/privacy/") }
                LinkRow("Terms of Use") { PlayStore.open(activity, "https://staylow.io/terms/") }
            }
            LinkRow("Licences") { licences = true }
        }
    }
}

@Composable
private fun SettingsCard(title: String, content: @Composable androidx.compose.foundation.layout.ColumnScope.() -> Unit) = GameCard(spacing = 0) {
    Label(title, Type.display(15), Modifier.padding(start = 4.dp, bottom = 8.dp))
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
        Label(text, Type.label(14), Modifier.weight(1f), align = TextAlign.Start)
        if (enabled) Glyph(R.drawable.ic_chevron_right, 22, ink.softText)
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
            Label("Play Games", Type.display(15), Modifier.weight(1f), align = TextAlign.Start)
            Box(Modifier.size(9.dp).background(if (link.isSignedIn) ink.controlTint else ink.keyEdge, CircleShape))
            Label(if (link.isSignedIn) "Connected" else "Offline", Type.label(12), Modifier.padding(start = 5.dp), ink.softText)
        }
        if (status is PlayGamesLink.Status.SignedIn) {
            Label(status.name ?: "Signed in", Type.label(17))
            val earned = Achievement.earned(game.progress.boardBests)
            Label("${earned.size} of ${Achievement.entries.size} achievements", Type.text(13), color = ink.softText)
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
    Page("Licences", safe, onBack, tint = TitleTint.RED) {
        CardText("The game uses Google’s Jetpack, Play services and Kotlin libraries under the Apache License 2.0 and their own terms, and these:")
        for ((name, text) in texts) GameCard {
            Label(name, Type.label(15))
            CardText(text)
        }
    }
}
