package com.mujassir.staylow.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.background
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.GameModel
import com.mujassir.staylow.R
import com.mujassir.staylow.Screen
import com.mujassir.staylow.engine.LessonStep
import com.mujassir.staylow.progression.ControlStyle
import kotlinx.coroutines.delay

// How to Play: a guidebook of short chapters where every picture moves, Learn by playing on the real
// play screen (LessonOverlay), and the bars found so far. Design: Docs/how-to-play.md.

private val GameModel.slides get() = progress.settings.controls == ControlStyle.ONE_THUMB

/** Over everything in the menus. A lesson comes back to the page it started from: [GameModel.howToPage]. */
@Composable
fun HowToPlay(safe: SafeArea) {
    val game = LocalGame.current
    var demo by remember { mutableStateOf<PowerUp?>(null) }
    val go = { page: HowToPage -> game.howToPage = page }
    // Lessons that start with how to roll ask for the controls first.
    val learn = { steps: List<LessonStep> ->
        if (LessonStep.ROLL in steps) go(HowToPage.Controls(steps, back = game.howToPage)) else game.startLesson(steps)
    }
    BackHandler {
        when (val page = game.howToPage) {
            HowToPage.Welcome -> Unit
            HowToPage.Chapters -> game.closeTutorial()
            is HowToPage.Controls -> go(page.back)
            else -> go(HowToPage.Chapters)
        }
    }
    Box(Modifier.fillMaxSize().blockTaps()) { MenuPlace() }
    Crossfade(game.howToPage, if (demo != null) Modifier.clearAndSetSemantics {} else Modifier, tween(220), label = "page") { page ->
        when (page) {
            HowToPage.Welcome -> WelcomePage(safe) { learn(LessonStep.entries) }
            HowToPage.Chapters -> ChaptersPage(safe, { learn(LessonStep.entries) }, go)
            is HowToPage.Chapter -> key(page.chapter) { ChapterPage(page.chapter, safe, isCovered = demo != null, go, learn) { demo = it } }
            HowToPage.Bars -> BarsPage(safe) { go(HowToPage.Chapters) }
            is HowToPage.Controls -> ControlsPage(page, safe) { go(page.back) }
        }
    }
    AnimatedVisibility(demo != null, enter = fadeIn(tween(250)), exit = fadeOut(tween(250))) {
        val power = remember { demo }
        if (power != null) CompositionLocalProvider(LocalInk provides MenuDay) { PowerUpDemo(power, safe) { demo = null } }
    }
}

// MARK: - Pieces

private val pageWidth = Modifier.widthIn(max = 460.dp).fillMaxWidth()

@Composable
internal fun SkipKey(onClick: () -> Unit) =
    RaisedKey(onClick, Modifier.heightIn(min = 48.dp), radius = 15, depth = 4) { Label("Skip", Type.label(15), Modifier.padding(horizontal = 18.dp), lines = 1) }

/** An outlined card whose picture reaches its edges. */
@Composable
private fun Modifier.outlinedCard(radius: Int = 19) = this
    .menuBox(ink.card, ink.cardEdge, radius + 2, shine = 0f)
    .padding(start = 3.dp, top = 3.dp, end = 3.dp, bottom = 8.dp)
    .clip(RoundedCornerShape((radius - 1).dp))

@Composable
private fun Line() = Spacer(Modifier.fillMaxWidth().height(3.dp).background(HomeInk))

/** A picture over its words. */
@Composable
private fun PictureCard(modifier: Modifier = Modifier, padding: Int = 14, picture: @Composable () -> Unit, words: @Composable ColumnScope.() -> Unit) =
    Column(modifier.fillMaxWidth().outlinedCard()) {
        picture()
        Line()
        Column(Modifier.fillMaxWidth().padding(padding.dp), verticalArrangement = Arrangement.spacedBy(4.dp), content = words)
    }

@Composable
private fun CountPill(text: String, spoken: String, showsRing: Boolean = false) = Row(
    Modifier.background(ink.pill, CircleShape).heightIn(min = 36.dp).padding(horizontal = 12.dp).clearAndSetSemantics { contentDescription = spoken },
    horizontalArrangement = Arrangement.spacedBy(7.dp), verticalAlignment = Alignment.CenterVertically,
) {
    if (showsRing) MenuIcon(R.drawable.ic_home_ring, 20)
    Label(text, Type.label(16))
}

/** A ring once it's done. */
@Composable
private fun SeenDot(isOn: Boolean) =
    Spacer(Modifier.size(13.dp).background(HomeInk, CircleShape).padding(2.2.dp).background(if (isOn) Color(0xFFFFC71F) else Color.White, CircleShape))

// MARK: - First launch

@Composable
private fun WelcomePage(safe: SafeArea, learn: () -> Unit) {
    val game = LocalGame.current
    Box(Modifier.fillMaxSize().padding(top = (safe.top + 8).dp, bottom = (safe.bottom + 16).dp), Alignment.TopCenter) {
        Column(pageWidth.padding(horizontal = 16.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Row(Modifier.fillMaxWidth(), Arrangement.End) { SkipKey(game::closeTutorial) }
            Column(
                Modifier.weight(1f).verticalScroll(rememberScrollState()), Arrangement.spacedBy(20.dp, Alignment.CenterVertically), Alignment.CenterHorizontally,
            ) {
                RaisedTitle("Stay Low", 40, TitleTint.GREEN)
                PictureCard(picture = { LessonClipView(remember { listOf(LessonClips.drop, LessonClips.tooHigh, LessonClips.tooLow) }) }) {
                    Label("Bars carry you up. Drop back down.", Type.display(19), Modifier.fillMaxWidth().semantics { heading() })
                    Label("Don’t touch the red line at the top or the saw at the bottom.", Type.text(16), Modifier.fillMaxWidth(), ink.softText)
                }
            }
            MenuButton("Learn by Playing", learn, Modifier.padding(top = 12.dp), primary = true)
        }
    }
}

// MARK: - Two thumbs or One thumb

/** Both ways to steer, each acting itself out. A tap picks one and starts the lesson with it. */
@Composable
private fun ControlsPage(page: HowToPage.Controls, safe: SafeArea, onBack: () -> Unit) {
    val game = LocalGame.current
    val isFirst = page.back == HowToPage.Welcome
    Page("Controls", safe, onBack, tint = TitleTint.SKY, corner = { if (isFirst) SkipKey(game::closeTutorial) }) {
        Label("How do you want to play?", Type.display(18), Modifier.fillMaxWidth())
        for (style in ControlStyle.entries) {
            // A new player hasn't picked yet.
            ControlsCard(style, isPicked = !isFirst && game.progress.settings.controls == style) {
                game.profile.changeSettings { copy(controls = style) }
                game.startLesson(page.steps)
            }
        }
        Label("You can change it any time in Settings.", Type.text(14, FontWeight.SemiBold), Modifier.fillMaxWidth(), ink.softText)
    }
}

@Composable
private fun ControlsCard(style: ControlStyle, isPicked: Boolean, onClick: () -> Unit) {
    val source = remember { MutableInteractionSource() }
    val text = if (style == ControlStyle.ONE_THUMB) "Slide it. The ball follows." else "Hold the left or right side of the screen."
    Box(
        Modifier.press(source, action = onClick).semantics {
            contentDescription = "${style.title}. $text"
            selected = isPicked
            onClick("Start the lesson", null)
        },
    ) {
        PictureCard(Modifier.clearAndSetSemantics {}, picture = { LessonClipView(remember { listOf(LessonClips.roll) }, controls = style) }) {
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Label(style.title, Type.display(18), align = TextAlign.Start)
                    Label(text, Type.text(15), color = ink.softText, align = TextAlign.Start)
                }
                Box(Modifier.size(30.dp).background(ink.accentInk, CircleShape), Alignment.Center) { Glyph(R.drawable.ic_play_arrow, 22, ink.card) }
            }
        }
        if (isPicked) MenuIcon(R.drawable.ic_menu_check, 30, Modifier.align(Alignment.TopEnd).offset(5.dp, (-6).dp))
    }
}

/** The same choice as in Settings. */
@Composable
private fun ControlsPicker(modifier: Modifier = Modifier) {
    val game = LocalGame.current
    Chips(ControlStyle.entries, game.progress.settings.controls, { game.profile.changeSettings { copy(controls = it) } }, modifier) { it.title }
}

// MARK: - The chapters

@Composable
private fun ChaptersPage(safe: SafeArea, learn: () -> Unit, go: (HowToPage) -> Unit) {
    val game = LocalGame.current
    val seen = game.device.howToSeen
    val total = HowToLesson.entries.size
    val count = HowToLesson.entries.count { it.name in seen }
    val next = HowToChapter.next(seen)
    Page(
        "How to Play", safe, game::closeTutorial, tint = TitleTint.GOLD,
        corner = { CountPill("$count of $total", "$count of $total cards seen", showsRing = true) },
        footer = {
            if (next != null) MenuButton("Next: ${next.title}", { go(HowToPage.Chapter(next)) }, primary = true)
            else MenuButton("Play the Lesson", learn, primary = true)
        },
    ) {
        WideCard("Learn by playing", "The real game, one step at a time.", LessonClips.learnCard, learn)
        for (pair in HowToChapter.entries.chunked(2)) {
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                for (chapter in pair) ChapterCard(chapter, seen, Modifier.weight(1f)) { go(HowToPage.Chapter(chapter)) }
            }
        }
        val level = game.progress.map.currentLevel
        WideCard("Bars", "${HowToBar.all.count { it.isFound(level) }} of ${HowToBar.all.size} found on the map.", LessonClips.barsCard) { go(HowToPage.Bars) }
    }
}

@Composable
private fun ChapterCard(chapter: HowToChapter, seen: Set<String>, modifier: Modifier, onClick: () -> Unit) {
    val source = remember { MutableInteractionSource() }
    val lessons = chapter.lessons
    Box(
        modifier.press(source, action = onClick).semantics {
            contentDescription = "${chapter.title}. ${chapter.summary}"
            stateDescription = "${lessons.count { it.name in seen }} of ${lessons.size} seen"
        },
    ) {
        PictureCard(Modifier.clearAndSetSemantics {}, padding = 10, picture = {
            if (chapter == HowToChapter.RINGS) ForgePicture(Modifier.aspectRatio(1.7f), isSmall = true) else LessonClipView(chapter.card)
        }) {
            Label(chapter.title, Type.display(16), align = TextAlign.Start, shrinkTo = 0.75f)
            Label(chapter.summary, Type.text(12, FontWeight.SemiBold), color = ink.softText, align = TextAlign.Start, shrinkTo = 0.75f)
            Row(Modifier.padding(top = 3.dp), horizontalArrangement = Arrangement.spacedBy(5.dp)) { for (lesson in lessons) SeenDot(lesson.name in seen) }
        }
        if (chapter.isDone(seen)) MenuIcon(R.drawable.ic_menu_check, 30, Modifier.align(Alignment.TopEnd).offset(5.dp, (-6).dp))
    }
}

@Composable
private fun WideCard(title: String, text: String, clip: LessonClip, onClick: () -> Unit) {
    val source = remember { MutableInteractionSource() }
    Box(Modifier.press(source, action = onClick).semantics { contentDescription = "$title. $text" }) {
        Row(Modifier.fillMaxWidth().outlinedCard().clearAndSetSemantics {}, verticalAlignment = Alignment.CenterVertically) {
            LessonClipView(clip, Modifier.width(140.dp))
            // As tall as the picture.
            Spacer(Modifier.size(3.dp, (140 * clip.height / clip.width).dp).background(HomeInk))
            Column(Modifier.weight(1f).padding(horizontal = 12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Label(title, Type.display(16), align = TextAlign.Start, shrinkTo = 0.7f)
                Label(text, Type.text(13, FontWeight.SemiBold), color = ink.softText, align = TextAlign.Start, lines = 2)
            }
            Glyph(R.drawable.ic_chevron_right, 24, ink.softText, Modifier.padding(end = 8.dp))
        }
    }
}

// MARK: - One chapter

@Composable
private fun ChapterPage(chapter: HowToChapter, safe: SafeArea, isCovered: Boolean, go: (HowToPage) -> Unit, learn: (List<LessonStep>) -> Unit, onWatch: (PowerUp) -> Unit) {
    val game = LocalGame.current
    Box(Modifier.fillMaxSize().padding(top = safe.top.dp), Alignment.TopCenter) {
        Column(Modifier.widthIn(max = 460.dp).fillMaxSize().padding(top = 12.dp)) {
            PageHeader(chapter.title, { go(HowToPage.Chapters) }, Modifier.padding(horizontal = 16.dp), tint = chapter.tint)
            Tabs(chapter, go)
            // Lazy, so only the pictures on screen play, and a card counts as seen once it's there.
            LazyColumn(Modifier.weight(1f), contentPadding = PaddingValues(16.dp, 12.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                val cards = if (chapter == HowToChapter.FRIENDS) listOf(HowToLesson.TOGETHER) else chapter.lessons
                items(cards, key = { it.name }) { lesson ->
                    val demo = lesson.demo
                    val action: (() -> Unit)? = if (demo != null) ({ onWatch(demo) }) else if (lesson == HowToLesson.BARS) ({ go(HowToPage.Bars) }) else null
                    LessonCard(lesson, isCovered, action)
                }
                if (chapter == HowToChapter.FRIENDS) item { ModesCard() }
            }
            Box(Modifier.padding(horizontal = 16.dp).padding(top = 8.dp, bottom = (16 + safe.bottom).dp)) {
                when (chapter) {
                    HowToChapter.BASICS, HowToChapter.SCORE -> MenuButton("Try It", { learn(chapter.steps) }, primary = true)
                    HowToChapter.POWER_UPS -> MenuButton("Try Burst", { learn(chapter.steps) }, primary = true)
                    HowToChapter.LEVELS -> MenuButton("Open the Map", { game.leaveHowTo(Screen.MAP) }, primary = true)
                    HowToChapter.FRIENDS -> MenuButton("Play with Friends", { game.leaveHowTo(Screen.ARCADE) }, primary = true)
                    HowToChapter.RINGS -> MenuButton("Open the Forge", { game.leaveHowTo(Screen.FORGE) }, primary = true)
                }
            }
        }
    }
}

@Composable
private fun Tabs(chapter: HowToChapter, go: (HowToPage) -> Unit) {
    val state = rememberLazyListState((chapter.ordinal - 1).coerceAtLeast(0))
    LazyRow(Modifier.padding(top = 10.dp), state, PaddingValues(horizontal = 16.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        items(HowToChapter.entries) { other ->
            GameChip(other.title, other == chapter, { go(HowToPage.Chapter(other)) }, Modifier.widthIn(min = 72.dp))
        }
    }
}

/** Counts cards as seen after a moment on screen. */
@Composable
private fun MarksSeen(lessons: List<HowToLesson>) {
    val game = LocalGame.current
    LaunchedEffect(lessons) {
        delay(1_200)
        game.profile.markHowToSeen(lessons.map { it.name })
    }
}

@Composable
private fun LessonCard(lesson: HowToLesson, isCovered: Boolean, action: (() -> Unit)?) {
    val game = LocalGame.current
    MarksSeen(remember(lesson) { listOf(lesson) })
    val source = remember { MutableInteractionSource() }
    val hint = if (lesson.demo != null) "Play a longer demo" else "Open the bars"
    PictureCard(
        if (action == null) Modifier.semantics(mergeDescendants = true) {} else Modifier.press(source, action = action).semantics { onClick(hint, null) },
        picture = {
            when (lesson) {
                HowToLesson.STARS -> StarsPicture()
                HowToLesson.HEARTS -> HeartsPicture()
                HowToLesson.FORGE -> ForgePicture(Modifier.aspectRatio(2f))
                else -> LessonClipView(lesson.clips, isPaused = isCovered)
            }
        },
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Label(lesson.title, Type.display(18), Modifier.semantics { heading() }, align = TextAlign.Start)
                Label(lesson.text(game.slides), Type.text(15), color = ink.softText, align = TextAlign.Start)
            }
            if (lesson.demo != null) {
                Box(Modifier.size(30.dp).background(ink.accentInk, CircleShape), Alignment.Center) { Glyph(R.drawable.ic_play_arrow, 22, ink.card) }
            } else if (action != null) Glyph(R.drawable.ic_chevron_right, 26, ink.accentInk)
        }
        // The picture and the words above follow it.
        if (lesson == HowToLesson.ROLL) ControlsPicker(Modifier.padding(top = 8.dp))
    }
}

/** Survive, Sprint and Tag Team, each with an icon that acts it out. */
@Composable
private fun ModesCard() {
    val modes = remember { listOf(HowToLesson.SURVIVE, HowToLesson.SPRINT, HowToLesson.TAG_TEAM) }
    MarksSeen(modes)
    GameCard(radius = 19, padding = PaddingValues(horizontal = 14.dp, vertical = 7.dp), spacing = 0) {
        for (mode in modes) {
            if (mode != modes[0]) Spacer(Modifier.fillMaxWidth().height(1.5.dp).background(ink.divider))
            Row(
                Modifier.fillMaxWidth().padding(vertical = 12.dp).semantics(mergeDescendants = true) {},
                horizontalArrangement = Arrangement.spacedBy(14.dp), verticalAlignment = Alignment.CenterVertically,
            ) {
                ModeIcon(mode)
                Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
                    Label(mode.title, Type.display(16), align = TextAlign.Start)
                    Label(mode.text(), Type.text(14), color = ink.softText, align = TextAlign.Start)
                }
            }
        }
    }
}

// MARK: - The bars

@Composable
private fun BarsPage(safe: SafeArea, onBack: () -> Unit) {
    val level = LocalGame.current.progress.map.currentLevel
    val found = HowToBar.all.filter { it.isFound(level) }
    // The newest one first.
    var chosen by remember { mutableStateOf(found.last()) }
    Page(
        "Bars", safe, onBack, tint = TitleTint.SKY,
        corner = { CountPill("${found.size} of ${HowToBar.all.size}", "${found.size} of ${HowToBar.all.size} bars found") },
    ) {
        for (row in HowToBar.all.chunked(3)) {
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                for (bar in row) if (bar in found) FoundBar(bar, bar == chosen, Modifier.weight(1f)) { chosen = bar } else HiddenBar(bar, Modifier.weight(1f))
            }
        }
        PictureCard(Modifier.semantics(mergeDescendants = true) {}, picture = { key(chosen) { LessonClipView(LessonClips.bar(chosen.hurdle)) } }) {
            Label(chosen.title, Type.display(18), align = TextAlign.Start)
            Label(chosen.text, Type.text(15), color = ink.softText, align = TextAlign.Start)
        }
    }
}

@Composable
private fun FoundBar(bar: HowToBar, isChosen: Boolean, modifier: Modifier, onClick: () -> Unit) {
    val source = remember { MutableInteractionSource() }
    Box(
        modifier.press(source, action = onClick).semantics {
            contentDescription = "${bar.title}, Zone ${bar.zone}"
            selected = isChosen
        },
    ) {
        Column(
            Modifier.fillMaxWidth().menuBox(if (isChosen) Color(0xFFFFC71F) else ink.card, if (isChosen) Color(0xFFB87700) else ink.cardEdge, 18, 5, 0f)
                .padding(start = 9.dp, top = 9.dp, end = 9.dp, bottom = 13.dp).clearAndSetSemantics {},
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            LessonClipView(LessonClips.smallBar(bar.hurdle), Modifier.clip(RoundedCornerShape(11.dp)))
            Label(bar.name, Type.display(13), color = if (isChosen) MenuText else ink.text, shrinkTo = 0.6f)
            Label("Zone ${bar.zone}", Type.text(12, FontWeight.SemiBold), color = if (isChosen) MenuText else ink.softText)
        }
    }
}

@Composable
private fun HiddenBar(bar: HowToBar, modifier: Modifier) = Column(
    modifier.menuBox(ink.keyOff, ink.keyEdge, 18, 5, 0f).padding(start = 9.dp, top = 9.dp, end = 9.dp, bottom = 13.dp)
        .clearAndSetSemantics { contentDescription = "Not found yet. Zone ${bar.zone}" },
    horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(2.dp),
) {
    Box(Modifier.fillMaxWidth().aspectRatio(110f / 72f), Alignment.Center) {
        Spacer(Modifier.size(58.dp, 14.dp).background(HomeInk, CircleShape).padding(2.2.dp).background(Color(0xFFA9B4CC), CircleShape))
    }
    Label("???", Type.display(13), color = MenuDay.softText)
    Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
        MenuIcon(R.drawable.ic_menu_lock, 12)
        Label("Zone ${bar.zone}", Type.text(12, FontWeight.SemiBold), color = MenuDay.softText)
    }
}
