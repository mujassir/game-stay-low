package com.mujassir.staylow.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.EaseIn
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.GameModel
import com.mujassir.staylow.game.SpriteBrush
import kotlin.math.PI
import kotlin.math.sin
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import com.mujassir.staylow.R
import com.mujassir.staylow.engine.Ability
import com.mujassir.staylow.engine.BallWeight
import com.mujassir.staylow.engine.BarKind
import com.mujassir.staylow.engine.CareerTitle
import com.mujassir.staylow.engine.HapticCue
import com.mujassir.staylow.engine.LevelStep
import com.mujassir.staylow.engine.SkillPoints
import com.mujassir.staylow.progression.CareerColumn
import com.mujassir.staylow.progression.CareerFacts
import com.mujassir.staylow.progression.CareerLadder
import com.mujassir.staylow.progression.CareerPoints
import com.mujassir.staylow.progression.CareerRank
import com.mujassir.staylow.progression.CareerRequirement
import com.mujassir.staylow.progression.LadderReward
import com.mujassir.staylow.progression.Season
import com.mujassir.staylow.progression.SeasonMedal
import com.mujassir.staylow.progression.SeasonTier
import java.time.Month
import java.time.format.TextStyle as MonthStyle
import java.util.Locale

// Career, season and skills: the page behind Home's rank row, the rows on Game Over, the notes in a run and
// the two pop-ups. The iPhone's are in StayLow/UI/LadderViews.swift.

/** A badge's light top, main colour and side. */
class LadderTint(light: Long, main: Long, edge: Long) {
    val light = Color(light)
    val main = Color(main)
    val edge = Color(edge)
}

private val GreenTint = LadderTint(0xFF7DDC6E, 0xFF48BD57, 0xFF23853A)
private val BlueTint = LadderTint(0xFF5F9FF8, 0xFF2F7BEC, 0xFF1F58B8)
private val RedTint = LadderTint(0xFFFA8285, 0xFFF04B50, 0xFFBC2C36)
private val GoldTint = LadderTint(0xFFFFDA6A, 0xFFFFC52E, 0xFFD9950F)

val CareerTitle.tint: LadderTint
    get() = when (this) {
        CareerTitle.NOVICE -> LadderTint(0xFFB9C4DE, 0xFF8E9BBD, 0xFF5F6C8F)
        CareerTitle.ROOKIE -> GreenTint
        CareerTitle.STRIKER -> BlueTint
        CareerTitle.VETERAN -> RedTint
        CareerTitle.ELITE -> LadderTint(0xFFA97BFA, 0xFF7A3CF0, 0xFF45199C)
        CareerTitle.MASTER -> GoldTint
        CareerTitle.LEGEND -> LadderTint(0xFF4A3F8C, 0xFF1B1440, 0xFF0A0722)
    }

/** The nearest colour the page titles come in. */
private val CareerTitle.titleTint: TitleTint
    get() = when (this) {
        CareerTitle.NOVICE, CareerTitle.STRIKER -> TitleTint.BLUE
        CareerTitle.ROOKIE -> TitleTint.GREEN
        CareerTitle.VETERAN -> TitleTint.RED
        CareerTitle.ELITE -> TitleTint.PINK
        CareerTitle.MASTER, CareerTitle.LEGEND -> TitleTint.GOLD
    }

val SeasonTier.tint: LadderTint
    get() = when (this) {
        SeasonTier.BRONZE -> LadderTint(0xFFE3A772, 0xFFC9803E, 0xFF8A5220)
        SeasonTier.SILVER -> LadderTint(0xFFE2E8F4, 0xFFB8C2D6, 0xFF7C879F)
        SeasonTier.GOLD -> GoldTint
        SeasonTier.DIAMOND -> LadderTint(0xFF9BE2FF, 0xFF4FC8FF, 0xFF1C81B5)
        SeasonTier.PLATINUM -> LadderTint(0xFFC9F3EC, 0xFF8FDCCF, 0xFF3E9E90)
        // Navy and gold, as Legend.
        SeasonTier.ACE -> LadderTint(0xFF4A3F8C, 0xFF1B1440, 0xFF0A0722)
    }

private val SeasonTier.titleTint: TitleTint
    get() = when (this) {
        SeasonTier.BRONZE -> TitleTint.BROWN
        SeasonTier.SILVER, SeasonTier.DIAMOND -> TitleTint.SKY
        SeasonTier.GOLD, SeasonTier.ACE -> TitleTint.GOLD
        SeasonTier.PLATINUM -> TitleTint.GREEN
    }

/** The bar's colour in a run. */
val BarKind.color: Color
    get() = when (this) {
        BarKind.PLAIN, BarKind.NARROW -> Color(0xFF40B6ED)
        BarKind.HOT -> Color(0xFFF24F52)
        BarKind.SAW -> Color(0xFFD6242E)
        BarKind.MOVING -> Color(1f, 0.6f, 0.2f)
        BarKind.CRUMBLING -> Color(0.7f, 0.5f, 0.32f)
        BarKind.CONVEYOR -> Color(0.2f, 0.8f, 0.7f)
        BarKind.ICE -> Color(0.5f, 0.82f, 1f)
        BarKind.BOUNCY -> Color(1f, 0.42f, 0.74f)
        BarKind.BLINKING -> Color(0.72f, 0.52f, 1f)
    }

/** What the title gives besides a higher top level for abilities. */
private val CareerTitle.weight: BallWeight? get() = BallWeight.entries.firstOrNull { it.careerTitle == this && it != BallWeight.STANDARD }

/** "January", from "2027-01". */
fun monthName(month: String): String {
    val number = month.substringAfter('-', "").toIntOrNull()?.takeIf { it in 1..12 } ?: return month
    return Month.of(number).getDisplayName(MonthStyle.FULL_STANDALONE, Locale.getDefault()).replaceFirstChar { it.uppercase() }
}

// MARK: - Badges

// The career shield and the season trophy are in Badges.kt.

/** A short bar of the hurdle's colour, as it looks in a run. */
@Composable
fun BarSwatch(kind: BarKind, width: Int = 54) = Box(Modifier.width(width.dp).clearAndSetSemantics {}, contentAlignment = Alignment.Center) {
    if (kind == BarKind.SAW) {
        // As in a run, blades and all.
        val brush = remember { SpriteBrush() }
        Canvas(Modifier.size(width.dp, 24.dp)) {
            drawIntoCanvas {
                it.save()
                it.scale(density, density)
                brush.sawBar(it.nativeCanvas, 0f, 12f, width.toFloat(), 0.0, spins = false)
                it.restore()
            }
        }
        return@Box
    }
    Box(
        Modifier.width((if (kind == BarKind.NARROW) width * 0.55f else width.toFloat()).dp).height(14.dp)
            .background(kind.color, CircleShape).border(2.dp, MenuText, CircleShape),
    )
}

// MARK: - The player's own page

/** Career and season side by side, each with how far the next step is. A tap opens its page. */
@Composable
internal fun RankCards(onOpen: (RanksTab) -> Unit) {
    val game = LocalGame.current
    val ladders = game.progress.ladders
    val rank = ladders.rank
    val season = game.season
    val (target, share) = CareerLadder.progress(ladders.facts)
    LaunchedEffect(Unit) { game.profile.refreshLadders() }
    Row(Modifier.fillMaxWidth().height(IntrinsicSize.Max), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        RankCard(
            RanksTab.CAREER, rank.name, ladders.facts.points, target.takeIf { share < 1 || rank.title.next != null }, share.toFloat(),
            Modifier.weight(1f), onOpen,
        ) { RankShield(rank, 44) }
        RankCard(
            RanksTab.SEASON, season.tier.title, season.points, season.tier.next?.points, season.fraction.toFloat(),
            Modifier.weight(1f), onOpen,
        ) { SeasonTrophy(season.tier, 42) }
    }
}

/** [target]: points for the next step; null at the top. */
@Composable
private fun RankCard(tab: RanksTab, name: String, points: Int, target: Int?, share: Float, modifier: Modifier, onOpen: (RanksTab) -> Unit, badge: @Composable () -> Unit) {
    val line = if (target == null) "${number(points)} points" else "${number(minOf(points, target))} / ${number(target)}"
    val spoken = if (target == null) line else "${number(minOf(points, target))} of ${number(target)} points"
    GameCard(
        modifier.fillMaxHeight().press(remember { MutableInteractionSource() }) { onOpen(tab) }
            .semantics { contentDescription = "${tab.title}, $name, $spoken" },
        spacing = 6, align = Alignment.CenterHorizontally,
    ) {
        Row(Modifier.fillMaxWidth().clearAndSetSemantics {}, Arrangement.SpaceBetween, Alignment.CenterVertically) {
            CardTitle(tab.title)
            Glyph(R.drawable.ic_chevron_right, 16, ink.mutedText)
        }
        Box(Modifier.height(54.dp), contentAlignment = Alignment.Center) { badge() }
        Label(name, Type.display(18), Modifier.clearAndSetSemantics {}, lines = 1, shrinkTo = 0.7f)
        BallTrack(if (target == null) 1f else share, Modifier.fillMaxWidth())
        Label(line, Type.text(13, FontWeight.Bold), Modifier.clearAndSetSemantics {}, ink.mutedText, lines = 1)
    }
}

// MARK: - The page

enum class RanksTab(val title: String) { CAREER("Career"), SEASON("Season"), SKILLS("Abilities") }

@Composable
fun RanksPage(safe: SafeArea) {
    val game = LocalGame.current
    val ladders = game.progress.ladders
    val rank = ladders.rank
    val season = game.season
    val tab = game.ranksTab
    LaunchedEffect(Unit) { game.profile.refreshLadders() }
    // Ability points and gems on their way out of the balance, as they are spent.
    val stage = remember { SpendStage() }
    Box(Modifier.fillMaxSize()) {
    Page(
        tab.title, safe, onBack = game::leaveRanks,
        tint = when (tab) {
            RanksTab.CAREER -> rank.title.titleTint
            RanksTab.SEASON -> season.tier.titleTint
            RanksTab.SKILLS -> TitleTint.SKY
        },
        corner = if (tab == RanksTab.SKILLS) null else ({
            IconKey(R.drawable.ic_share, "Share", {
                val name = game.together.playerName.ifBlank { "Me" }
                game.together.share("$name: ${rank.name} in Stay Low. ${monthName(season.month)} season: ${season.tier.title}, ${count(season.wins, "win")}. https://staylow.io")
            })
        }),
        pinned = {
            Chips(RanksTab.entries, tab, { game.ranksTab = it }) { it.title }
            // Stays in sight while the list scrolls, so the player sees what a level takes.
            if (tab == RanksTab.SKILLS) WalletBar(ladders.skillPoints + stage.heldPoints, game.progress.gems + stage.heldGems, stage)
        },
    ) {
        when (tab) {
            RanksTab.CAREER -> CareerTab(rank, ladders.facts)
            RanksTab.SEASON -> SeasonTab(game, season)
            RanksTab.SKILLS -> SkillsTab(game, stage)
        }
    }
    Box(Modifier.fillMaxSize().onGloballyPositioned { stage.origin = it.positionInRoot() }.clearAndSetSemantics {}) {
        stage.flights.forEach { flight -> key(flight.id) { FlyingToken(flight, stage) } }
        stage.note?.let { note -> key(note.id) { CostDrop(note, stage) } }
    }
    }
}

@Composable
private fun CardTitle(text: String, modifier: Modifier = Modifier) =
    Label(text, Type.label(13), modifier.semantics { heading() }, ink.mutedText, TextAlign.Start, caps = true)

@Composable
private fun Divider() = Box(Modifier.fillMaxWidth().height(1.dp).background(ink.divider))

@Composable
private fun Small(text: String, modifier: Modifier = Modifier, color: Color = ink.mutedText, align: TextAlign = TextAlign.Start) =
    Label(text, Type.text(13), modifier, color, align)

/** One condition with its number and a tick. */
@Composable
private fun ConditionRow(text: String, have: Int, need: Int) {
    val done = have >= need
    Row(
        Modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = "$text, ${minOf(have, need)} of $need. ${if (done) "Done" else "Not yet"}" },
        horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically,
    ) {
        if (done) Glyph(R.drawable.ic_check, 17, ink.accentInk)
        else Box(Modifier.size(17.dp).padding(1.5.dp).border(2.dp, ink.mutedText.copy(alpha = 0.6f), CircleShape))
        Label(text, Type.text(15, FontWeight.SemiBold), Modifier.weight(1f), align = TextAlign.Start)
        Label("${number(minOf(have, need))} / ${number(need)}", Type.text(14, FontWeight.Bold), color = if (done) ink.accentInk else ink.mutedText, lines = 1)
    }
}

@Composable
private fun Tag(text: String, fill: Color, color: Color) =
    Label(text, Type.label(11), Modifier.background(fill, CircleShape).padding(horizontal = 8.dp, vertical = 2.dp), color, lines = 1)

@Composable
private fun SmallKey(text: String, onClick: () -> Unit) = RaisedKey(onClick, Modifier.heightIn(min = 44.dp), radius = 13, depth = 4) {
    Label(text, Type.label(13), Modifier.padding(horizontal = 12.dp), MenuText, lines = 1)
}

// MARK: Career

@Composable
private fun CareerTab(rank: CareerRank, facts: CareerFacts) {
    val (target, share) = CareerLadder.progress(facts)
    val next = rank.title.next
    GameCard {
        Row(horizontalArrangement = Arrangement.spacedBy(14.dp), verticalAlignment = Alignment.CenterVertically) {
            RankShield(rank, 76)
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Label(rank.name, Type.display(26), align = TextAlign.Start)
                Label("${number(facts.points)} career points", Type.text(15, FontWeight.SemiBold), color = ink.mutedText, align = TextAlign.Start)
            }
        }
        if (share < 1 || next != null) {
            BallTrack(share.toFloat(), Modifier.fillMaxWidth())
            val left = maxOf(0, target - facts.points)
            Label(
                when {
                    rank.step < 3 -> "${number(left)} points to ${CareerRank(rank.title, rank.step + 1).name}"
                    next == null -> "The top of the ladder"
                    left > 0 -> "${number(left)} points to ${next.title}, and the parts below"
                    else -> "Points done. Finish the parts below for ${next.title}"
                },
                Type.text(14, FontWeight.SemiBold), color = ink.mutedText, align = TextAlign.Start,
            )
        }
        Small("Your career never goes down.")
    }

    if (next != null) {
        val need = CareerLadder.requirement(next)
        GameCard(outline = next.tint.main) {
            Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) {
                CardTitle("To become ${next.title}")
                Label(if (need.columnsNeeded == 3) "All 3 parts" else "Any ${need.columnsNeeded} of 3 parts", Type.label(12), lines = 1)
            }
            ConditionRow("Career points", facts.points, need.points)
            for (column in CareerColumn.entries) {
                Divider()
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                    Label(column.title, Type.label(14))
                    if (need.done(column, facts)) Tag("Done", ink.accentInk, Color.White)
                }
                for ((text, have, wanted) in rows(column, need, facts)) ConditionRow(text, have, wanted)
            }
        }
    }

    GameCard {
        CardTitle("Titles")
        for (title in CareerTitle.entries) {
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                // The widest shield, so the names line up.
                Box(Modifier.width(46.dp), contentAlignment = Alignment.Center) {
                    RankShield(CareerRank(title, if (title == rank.title) rank.step else 1), 32, Modifier.alpha(if (title <= rank.title) 1f else 0.45f))
                }
                Column(Modifier.weight(1f)) {
                    Label(title.title, Type.label(16), align = TextAlign.Start)
                    val gives = listOfNotNull("Abilities to level ${Ability.cap(title)}", title.weight?.let { "${it.title} ball" })
                    Small(gives.joinToString(" and "))
                }
                when {
                    title == rank.title -> Tag("You", ink.accent, ink.onAccent)
                    title > rank.title -> Label(number(CareerLadder.requirement(title).points), Type.text(13, FontWeight.Bold), color = ink.mutedText, lines = 1)
                }
            }
        }
    }
}

private fun rows(column: CareerColumn, need: CareerRequirement, f: CareerFacts): List<Triple<String, Int, Int>> = when (column) {
    CareerColumn.MAP -> listOf(
        Triple("Map levels passed", f.mapLevelsPassed, need.mapLevel),
        Triple("Map stars", f.mapStars, need.mapStars),
    )
    CareerColumn.ARCADE -> listOf(
        Triple("Arcade level reached", f.arcadeBestLevel, need.arcadeLevel),
        Triple("Seconds in one run", f.arcadeBestSeconds, need.arcadeSeconds),
        Triple("Level reached with no Resume", f.arcadeBestLevelNoResume, need.arcadeLevelNoResume),
    )
    CareerColumn.MULTIPLAYER -> listOf(
        Triple("Matches played", f.matches, need.matches),
        Triple("Online wins", f.wins, need.wins),
        Triple("Wins in a row", f.bestWinStreak, need.winStreak),
        Triple("Kinds of game won (Survive, Sprint, Team)", f.groupsWon.size, need.groupsWon),
        Triple("Different games won", f.modesWon.size, need.modesWon),
    )
}.filter { it.third > 0 }

// MARK: Season

@Composable
private fun SeasonTab(game: GameModel, season: Season) {
    val tier = season.tier
    val daysLeft = game.profile.seasonDaysLeft
    GameCard {
        Row(horizontalArrangement = Arrangement.spacedBy(14.dp), verticalAlignment = Alignment.CenterVertically) {
            SeasonTrophy(tier, 72)
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Label(tier.title, Type.display(26), align = TextAlign.Start)
                Label("${number(season.points)} season points", Type.text(15, FontWeight.SemiBold), color = ink.mutedText, align = TextAlign.Start)
                Small("${monthName(season.month)} · ${count(daysLeft, "day")} left")
            }
        }
        val next = tier.next
        if (next != null) {
            BallTrack(season.fraction.toFloat(), Modifier.fillMaxWidth())
            ConditionRow("Points for ${next.title}", season.points, next.points)
            if (next.winsNeeded > 0) ConditionRow("Online wins this month", season.wins, next.winsNeeded)
            if (next.levelNeeded > 0) ConditionRow("Arcade level this month", season.bestLevel, next.levelNeeded)
        } else {
            Small("The top tier. Hold it to the end of the month.")
        }
    }

    Rewards(game, season)

    GameCard {
        CardTitle("Today")
        val today = season.day == game.profile.ladderDay.toString()
        ConditionRow("Points from Arcade alone", if (today) season.singleToday else 0, Season.SINGLE_DAILY_LIMIT)
        ConditionRow("Points from matches", if (today) season.matchToday else 0, Season.MATCH_DAILY_LIMIT)
        Small("Matches give the most. After a limit, points count for a quarter.")
    }

    GameCard {
        CardTitle("Tiers")
        Row(Modifier.fillMaxWidth()) {
            for (item in SeasonTier.entries) {
                Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    // The tallest trophy, so the cups stand on one line.
                    Box(Modifier.height(44.dp), contentAlignment = Alignment.BottomCenter) {
                        SeasonTrophy(item, 30, Modifier.alpha(if (item <= tier) 1f else 0.4f))
                    }
                    Label(item.title, Type.label(11), shrinkTo = 0.7f)
                }
            }
        }
        Small("A new season starts each month, two tiers below where you ended.")
    }

    val medals = game.progress.ladders.medals
    if (medals.isNotEmpty()) GameCard {
        CardTitle("Medals")
        for (medal in medals.reversed()) {
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.width(38.dp), contentAlignment = Alignment.Center) { SeasonTrophy(medal.tier, 30) }
                Label("${monthName(medal.month)} ${medal.month.take(4)}", Type.label(15), Modifier.weight(1f), align = TextAlign.Start)
                Label("${medal.tier.title} · ${count(medal.wins, "win")}", Type.text(13, FontWeight.SemiBold), color = ink.mutedText, lines = 1)
            }
        }
    }
}

@Composable
private fun Rewards(game: GameModel, season: Season) {
    val reached = season.stepsReached
    val waiting = game.profile.seasonStepsToClaim
    val total = Season.STEPS_PER_TIER * SeasonTier.entries.size
    GameCard(outline = if (waiting.isEmpty()) Color.Transparent else ink.gold) {
        Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) {
            CardTitle("Rewards")
            Label("$reached / $total", Type.text(13, FontWeight.Bold), color = ink.mutedText, lines = 1)
        }
        // Five steps a tier: the tier being worked on.
        val from = minOf(reached / Season.STEPS_PER_TIER * Season.STEPS_PER_TIER, total - Season.STEPS_PER_TIER)
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            for (step in from + 1..from + Season.STEPS_PER_TIER) {
                val (rings, gems) = Season.stepReward(step)
                val isReached = step <= reached
                val claimed = step in season.stepsClaimed
                Column(
                    Modifier.weight(1f).background(ink.well.copy(alpha = if (isReached) 1f else 0.5f), RoundedCornerShape(12.dp)).padding(vertical = 8.dp)
                        .clearAndSetSemantics {
                            contentDescription = "Step $step: ${if (gems > 0) count(gems, "gem") else count(rings, "ring")}. " +
                                if (claimed) "Claimed" else if (isReached) "Ready" else "Locked"
                        },
                    horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(3.dp),
                ) {
                    MenuIcon(if (gems > 0) R.drawable.ic_home_gem else R.drawable.ic_home_ring, 22, Modifier.alpha(if (isReached) 1f else 0.5f))
                    Label(if (gems > 0) "$gems" else "$rings", Type.label(13), lines = 1)
                    when {
                        claimed -> Glyph(R.drawable.ic_check, 14, ink.accentInk)
                        isReached -> MenuIcon(R.drawable.ic_menu_gift, 14)
                        else -> Glyph(R.drawable.ic_lock, 14, ink.mutedText)
                    }
                }
            }
        }
        if (waiting.isNotEmpty()) MenuButton(if (waiting.size == 1) "Claim reward" else "Claim ${waiting.size} rewards", {
            game.haptics.play(HapticCue.CELEBRATE)
            for (step in waiting) game.profile.claimSeasonStep(step)
        }, primary = true)
    }
}

// MARK: Skills

@Composable
private fun SkillsTab(game: GameModel, stage: SpendStage) {
    val ladders = game.progress.ladders
    val title = ladders.rank.title
    val book = ladders.book
    val worn = game.profile.weight.also { game.device }
    val gems = game.progress.gems
    val points = ladders.skillPoints
    // The ability whose gem level waits for a yes, and whether a reset does.
    var gemAsk by remember { mutableStateOf<Ability?>(null) }
    var resetAsk by remember { mutableStateOf(false) }
    // A level paid for whose icons are still flying: its step stays empty until they land.
    var pending by remember { mutableStateOf<LevelBought?>(null) }
    // The level that just landed: its step pops.
    var bought by remember { mutableStateOf<LevelBought?>(null) }
    // Where each ability's level bar is on the screen, for the icons to fly to.
    val bars = remember { HashMap<Ability, Rect>() }
    val serial = remember { intArrayOf(0) }
    val scope = rememberCoroutineScope()
    val moves = !game.reduceMotion
    // Buys and, when it worked, plays the spend: icons leave the balance one by one as it counts
    // down, fly to the level bar, and the new step fills and pops when they land.
    fun spend(ability: Ability, cost: Int, gem: Boolean, buy: () -> Boolean) {
        if (!buy()) return
        val level = game.progress.ladders.book.level(ability)
        if (!moves) {
            game.haptics.play(HapticCue.CELEBRATE)
            return
        }
        val next = LevelBought(++serial[0], ability, level, cost, gem)
        pending = next
        val target = bars[ability]?.let { Offset(it.left + it.width * (level - 0.5f) / Ability.MAX_LEVEL, it.center.y) }
            ?: if (gem) stage.gemsCenter else stage.pointsCenter
        scope.launch {
            try {
                stage.spend(cost, gem, target)
            } finally {
                if (pending?.id == next.id) pending = null
            }
            game.haptics.play(HapticCue.CELEBRATE)
            bought = next
        }
    }

    GameCard {
        CardTitle("How to earn Ability points")
        Small(
            "Each rank step +${SkillPoints.PER_CAREER_STEP}, a new season tier +${SkillPoints.PER_SEASON_TIER}, " +
                "${SkillPoints.LANDINGS_PER_POINT} landings on a special bar +1, all daily missions +${SkillPoints.DAILY_MISSIONS}",
        )
        Label("${title.title}: abilities go up to level ${ladders.levelCap}", Type.text(13, FontWeight.Bold), align = TextAlign.Start)
    }

    game.profile.tasteToday?.let { taste ->
        GameCard(outline = ink.gold) {
            CardTitle("Free today")
            Label("${taste.title} plays ${Ability.TASTE_LEVELS} levels higher on your next Arcade run.", Type.text(15, FontWeight.SemiBold), align = TextAlign.Start)
        }
    }

    GameCard {
        CardTitle("Ball")
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            for (weight in BallWeight.entries) {
                val has = ladders.book.owns(weight, title)
                val on = worn == weight
                Column(
                    Modifier.weight(1f).alpha(if (has) 1f else 0.6f)
                        .background(if (on) ink.accent else ink.well, RoundedCornerShape(14.dp))
                        .press(remember { MutableInteractionSource() }, enabled = has) { game.profile.setWeight(weight) }
                        .semantics { contentDescription = "${weight.title} ball. ${weight.summary}. ${if (!has) "Needs ${weight.careerTitle.title}" else if (on) "On" else "Use"}" }
                        .padding(horizontal = 8.dp, vertical = 10.dp),
                    horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(5.dp),
                ) {
                    val color = if (on) ink.onAccent else ink.text
                    Label(weight.title, Type.label(15), Modifier.clearAndSetSemantics {}, color, lines = 1)
                    Meter("Speed", weight.speedFactor / 1.1, on)
                    Meter("Grip", weight.holdFactor / 1.7, on)
                    Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
                        if (!has) Glyph(R.drawable.ic_lock, 12, color)
                        Label(if (!has) weight.careerTitle.title else if (on) "On" else "Use", Type.label(12), Modifier.clearAndSetSemantics {}, color, lines = 1)
                    }
                }
            }
        }
        Small(worn.summary)
    }

    GameCard {
        CardTitle("Abilities")
        Ability.entries.forEachIndexed { index, ability ->
            if (index > 0) Divider()
            val level = book.level(ability)
            val pointPrice = book.pointPrice(ability, title)
            val gemPrice = book.gemPrice(ability, title)
            val gemsLeft = book.gemLevelsLeft(ability)
            // While the icons for a new level are in the air, the bar and the label still show the old level.
            val waiting = pending?.takeIf { it.ability == ability }?.level
            val shown = if (waiting == null) level else level - 1
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Label(ability.title, Type.label(16), Modifier.weight(1f, fill = false), align = TextAlign.Start, lines = 1)
                    val bump = popScale(bought?.takeIf { it.ability == ability && moves }?.id, 1.35f)
                    Box(Modifier.graphicsLayer { scaleX = bump; scaleY = bump }) {
                        if (shown == 0) Tag("Locked", ink.well, ink.mutedText) else Tag("Level $shown", ink.accent, ink.onAccent)
                    }
                }
                SmallKey(if (level == 0) "Try it" else "Practice") { game.startSkillPractice(ability.masteryBar, ability.takeIf { level == 0 }) }
            }
            Label(ability.summary, Type.text(14, FontWeight.Medium), color = ink.softText, align = TextAlign.Start)
            val mine = bought?.takeIf { it.ability == ability && moves }
            val steps = book.steps(ability, title).let { all ->
                if (waiting == null) all else all.mapIndexed { index, step -> if (index == waiting - 1) LevelStep.OPEN else step }
            }
            Box(Modifier.fillMaxWidth().onGloballyPositioned { bars[ability] = it.boundsInRoot() }) {
                LevelBar(steps, mine?.level, mine?.id)
            }
            Small(
                when {
                    shown >= Ability.MAX_LEVEL -> ability.effect(shown)
                    shown == 0 -> "First level: ${ability.effect(1)}"
                    else -> "Now: ${ability.effect(shown)}. Next: ${ability.effect(shown + 1)}"
                },
            )
            when {
                level >= Ability.MAX_LEVEL -> Label("Top level", Type.label(13), color = ink.accentInk, align = TextAlign.Start)
                gemAsk == ability && gemPrice != null -> {
                    Small("Gems can buy ${Ability.GEM_LEVEL_LIMIT} levels of each ability. ${ability.title} has $gemsLeft left.")
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                        BuyKey(R.drawable.ic_home_gem, "Use $gemPrice gems", gem = true, enabled = true, label = "Use $gemPrice gems for ${ability.title} level ${level + 1}") {
                            spend(ability, gemPrice, gem = true) { game.profile.upgradeAbilityWithGems(ability) }
                            gemAsk = null
                        }
                        SmallKey("Cancel") { gemAsk = null }
                    }
                }
                pointPrice != null -> {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                        val verb = if (level == 0) "Unlock" else "Level up"
                        BuyKey(R.drawable.ic_bolt, "$verb  $pointPrice", gem = false, enabled = points >= pointPrice, label = "$verb ${ability.title} for $pointPrice Ability points") {
                            spend(ability, pointPrice, gem = false) { game.profile.upgradeAbility(ability) }
                        }
                        if (gemPrice != null) {
                            BuyKey(R.drawable.ic_home_gem, "$gemPrice", gem = true, enabled = gems >= gemPrice, label = "Level up ${ability.title} for $gemPrice gems. $gemsLeft gem levels left") {
                                gemAsk = ability
                            }
                        }
                    }
                    if (level > 0) Small(if (gemsLeft > 0) "Gem levels left: $gemsLeft of ${Ability.GEM_LEVEL_LIMIT}" else "Both gem levels used")
                }
                else -> title.next?.let { next ->
                    Label(
                        "Level ${ladders.levelCap} is the top for ${title.title}. Reach ${next.title} for level ${Ability.cap(next)}",
                        Type.text(13, FontWeight.Bold), color = ink.mutedText, align = TextAlign.Start,
                    )
                }
            }
        }
        if (book.spent > 0) {
            Divider()
            if (resetAsk) {
                Small("You get every Ability point back. Levels bought with gems stay. The first reset is free, then ${Ability.RESET_GEMS} gems.")
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    val price = book.resetPrice
                    BuyKey(R.drawable.ic_bolt, if (price == 0) "Reset" else "Reset for $price gems", gem = price > 0, enabled = gems >= price, label = null) {
                        game.profile.resetAbilities()
                        resetAsk = false
                    }
                    SmallKey("Cancel") { resetAsk = false }
                }
            } else {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Label("Change your mind?", Type.text(13, FontWeight.Medium), Modifier.weight(1f), ink.mutedText, TextAlign.Start)
                    SmallKey("Reset") { resetAsk = true }
                }
            }
        }
    }

    GameCard {
        CardTitle("Bars")
        BarKind.hurdles.forEachIndexed { index, bar ->
            if (index > 0) Divider()
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                BarSwatch(bar)
                Column(Modifier.weight(1f)) {
                    Label(bar.title, Type.label(15), align = TextAlign.Start)
                    Small("${bar.hint}. From level ${bar.fromLevel}")
                }
                SmallKey("Practice") { game.startSkillPractice(bar, null) }
            }
        }
    }
}

/** A level bought on the Abilities page, for its animation. */
private data class LevelBought(val id: Int, val ability: Ability, val level: Int, val cost: Int, val gem: Boolean)

/** 1, except right after [trigger] changes to a new purchase: then it starts at [from] and springs back. */
@Composable
private fun popScale(trigger: Int?, from: Float): Float {
    val scale = remember { Animatable(1f) }
    LaunchedEffect(trigger) {
        if (trigger != null) {
            scale.snapTo(from)
            scale.animateTo(1f, spring(dampingRatio = 0.4f, stiffness = 320f))
        }
    }
    return scale.value
}

/**
 * Ten steps: point levels in the accent colour, gem levels in the gem colour, levels the title doesn't
 * allow yet faint. The step at [popLevel] pops when [trigger] changes.
 */
@Composable
private fun LevelBar(steps: List<LevelStep>, popLevel: Int? = null, trigger: Int? = null) {
    val pop = popScale(trigger, 2.6f)
    Row(Modifier.fillMaxWidth().clearAndSetSemantics {}, horizontalArrangement = Arrangement.spacedBy(3.dp)) {
        steps.forEachIndexed { index, step ->
            val shape = RoundedCornerShape(3.dp)
            val target = when (step) {
                LevelStep.POINTS -> ink.accent
                LevelStep.GEMS -> ink.gem
                LevelStep.WAITING_GEMS, LevelStep.OPEN -> Color.Black.copy(alpha = 0.14f)
                LevelStep.LOCKED -> Color.Black.copy(alpha = 0.05f)
            }
            val faded by animateColorAsState(target, tween(300), label = "step")
            val popping = popLevel == index + 1
            // The step that pops shows its new colour at once; the others fade.
            val fill = if (popping) target else faded
            Box(
                Modifier.weight(1f).height(10.dp)
                    .graphicsLayer {
                        if (popping) {
                            scaleY = pop
                            scaleX = 1f + (pop - 1f) * 0.1f
                        }
                    }
                    .background(fill, shape)
                    .then(if (step == LevelStep.WAITING_GEMS) Modifier.border(1.5.dp, ink.gem, shape) else Modifier),
            )
        }
    }
}

/** One Ability point or gem in the air, from the balance to a level bar. Places are on the screen. */
private class SpendFlight(val id: Int, val gem: Boolean, val from: Offset, val to: Offset)

/** What a level just cost, shown under the balance. */
private data class SpendNote(val id: Int, val cost: Int, val gem: Boolean)

/**
 * Ability points and gems as they are spent: icons leave the balance one at a time while it counts
 * down, and fly to the level they pay for.
 */
private class SpendStage {
    val flights = mutableStateListOf<SpendFlight>()
    /** Spent already, but still shown in the balance until its icon leaves. */
    var heldPoints by mutableIntStateOf(0)
    var heldGems by mutableIntStateOf(0)
    /** Change to bump a pill as an icon leaves it. */
    var pointsBump by mutableIntStateOf(0)
    var gemsBump by mutableIntStateOf(0)
    var note by mutableStateOf<SpendNote?>(null)
    /** Where the layer the icons fly in starts, and where the pills' icons are, on the screen. */
    var origin = Offset.Zero
    var pointsCenter = Offset.Zero
    var gemsCenter = Offset.Zero
    private var ids = 0

    /** Sends [cost] to [target] as a few icons, and returns when the last one lands. */
    suspend fun spend(cost: Int, gem: Boolean, target: Offset) {
        val count = cost.coerceIn(1, if (gem) 6 else 5)
        var left = cost
        val mine = mutableListOf<SpendFlight>()
        fun hold(amount: Int) {
            if (gem) heldGems += amount else heldPoints += amount
        }
        hold(cost)
        note = SpendNote(++ids, cost, gem)
        try {
            repeat(count) { index ->
                // The last icon carries what the even shares leave over.
                val share = if (index == count - 1) left else cost / count
                left -= share
                hold(-share)
                if (gem) gemsBump++ else pointsBump++
                val flight = SpendFlight(++ids, gem, if (gem) gemsCenter else pointsCenter, target)
                mine += flight
                flights += flight
                delay(if (index == count - 1) FLIGHT_MS.toLong() else GAP_MS)
            }
        } finally {
            // Leaving the page mid-flight gives the balance its true number back.
            hold(-left)
            flights.removeAll(mine)
        }
    }

    companion object {
        const val FLIGHT_MS = 500
        const val GAP_MS = 90L
    }
}

/** The balance on the Abilities page: Ability points and gems, always in sight. */
@Composable
private fun WalletBar(points: Int, gems: Int, stage: SpendStage) = Row(
    Modifier.fillMaxWidth().padding(horizontal = 2.dp),
    horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically,
) {
    WalletPill(false, points, stage)
    WalletPill(true, gems, stage)
}

@Composable
private fun WalletPill(gem: Boolean, amount: Int, stage: SpendStage) {
    // A quick squeeze each time an icon leaves.
    val bump = popScale((if (gem) stage.gemsBump else stage.pointsBump).takeIf { it > 0 }, 0.86f)
    Row(
        Modifier
            .graphicsLayer { scaleX = bump; scaleY = bump }
            .background(Color.White, CircleShape)
            .border(2.dp, if (gem) ink.gem.copy(alpha = 0.5f) else ink.accent, CircleShape)
            .heightIn(min = 38.dp).padding(horizontal = 12.dp)
            .clearAndSetSemantics { contentDescription = if (gem) count(amount, "gem") else "$amount Ability points to spend" },
        horizontalArrangement = Arrangement.spacedBy(7.dp), verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            Modifier.size(22.dp).onGloballyPositioned {
                val center = it.boundsInRoot().center
                if (gem) stage.gemsCenter = center else stage.pointsCenter = center
            },
            contentAlignment = Alignment.Center,
        ) {
            if (gem) MenuIcon(R.drawable.ic_home_gem, 22) else Glyph(R.drawable.ic_bolt, 20, ink.accentInk)
        }
        Label(number(amount), Type.label(17), color = MenuText, lines = 1)
        if (!gem) Label("points", Type.text(13, FontWeight.SemiBold), color = ink.mutedText, lines = 1)
    }
}

/** One icon on its way along a soft curve, shrinking a little. */
@Composable
private fun FlyingToken(flight: SpendFlight, stage: SpendStage) {
    val progress = remember { Animatable(0f) }
    LaunchedEffect(Unit) { progress.animateTo(1f, tween(SpendStage.FLIGHT_MS, easing = EaseIn)) }
    Box(
        Modifier.size(26.dp).graphicsLayer {
            val at = progress.value
            val bulge = sin(PI * at).toFloat() * 34.dp.toPx()
            translationX = flight.from.x - stage.origin.x + (flight.to.x - flight.from.x) * at + bulge - size.width / 2
            translationY = flight.from.y - stage.origin.y + (flight.to.y - flight.from.y) * at - size.height / 2
            scaleX = 1.2f - 0.4f * at
            scaleY = scaleX
            alpha = if (at >= 1f) 0f else 1f
        },
        contentAlignment = Alignment.Center,
    ) {
        if (flight.gem) MenuIcon(R.drawable.ic_home_gem, 26) else Glyph(R.drawable.ic_bolt, 24, ink.accent)
    }
}

/** What a level just cost: a chip that drops from under the balance and fades out. */
@Composable
private fun CostDrop(note: SpendNote, stage: SpendStage) {
    val drop = remember { Animatable(0f) }
    LaunchedEffect(Unit) { drop.animateTo(1f, tween(950, easing = EaseOut)) }
    Label(
        "−${note.cost}", Type.label(15),
        Modifier
            .graphicsLayer {
                val from = if (note.gem) stage.gemsCenter else stage.pointsCenter
                translationX = from.x - stage.origin.x + 6.dp.toPx()
                translationY = from.y - stage.origin.y + (23 + 16 * drop.value).dp.toPx()
                // Stays solid for the first half, so the number can be read.
                alpha = 1f - ((drop.value - 0.65f) / 0.35f).coerceIn(0f, 1f)
            }
            .background(if (note.gem) ink.gem else Color(0xFFE5484D), CircleShape)
            .padding(horizontal = 9.dp, vertical = 2.dp),
        color = Color.White, lines = 1,
    )
}

/** A buy button: Ability points in the accent colour, gems in the gem colour. */
@Composable
private fun BuyKey(icon: Int, text: String, gem: Boolean, enabled: Boolean, label: String?, onClick: () -> Unit) = RaisedKey(
    onClick, Modifier.heightIn(min = 44.dp),
    fill = if (gem) ink.key else ink.accent, edge = if (gem) ink.keyEdge else ink.accentEdge,
    radius = 13, depth = 4, enabled = enabled, dimmed = 0.45f, label = label,
) {
    val color = if (gem) MenuText else ink.onAccent
    Row(Modifier.padding(horizontal = 14.dp), horizontalArrangement = Arrangement.spacedBy(5.dp), verticalAlignment = Alignment.CenterVertically) {
        // Gems show as the game's own gem, on a light key so it stands out.
        if (gem) MenuIcon(R.drawable.ic_home_gem, 20) else Glyph(icon, 14, color)
        Label(text, Type.label(14), color = color, lines = 1)
    }
}

@Composable
private fun ColumnScope.Meter(name: String, value: Double, worn: Boolean) {
    Label(name, Type.label(10), Modifier.clearAndSetSemantics {}, if (worn) ink.onAccent else ink.mutedText, caps = true)
    Box(Modifier.fillMaxWidth().height(6.dp).background(Color.Black.copy(alpha = 0.12f), CircleShape)) {
        Box(Modifier.fillMaxHeight().fillMaxWidth(value.toFloat().coerceIn(0.05f, 1f)).background(if (worn) ink.onAccent else ink.sky, CircleShape))
    }
}

// MARK: - Game Over

/** Both ladders after a run: what it gave, and how far along each bar is now. */
@Composable
fun LadderRewardRows(reward: LadderReward, shown: Boolean) = Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
    RewardRow({ RankShield(reward.rankAfter, 30) }, reward.rankAfter.name, reward.careerPoints, reward.careerFraction, reward.rankedUp, shown)
    RewardRow({ SeasonTrophy(reward.tierAfter, 28) }, "${reward.tierAfter.title} season", reward.seasonPoints, reward.seasonFraction, reward.newTier, shown)
    if (reward.skillPoints > 0) {
        val name = if (reward.skillPoints == 1) "Ability point" else "Ability points"
        Row(
            Modifier.fillMaxWidth().background(ink.well, RoundedCornerShape(14.dp)).padding(horizontal = 12.dp, vertical = 8.dp)
                .clearAndSetSemantics { contentDescription = "Plus ${reward.skillPoints} $name" },
            horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically,
        ) {
            Glyph(R.drawable.ic_bolt, 16, ink.accentInk)
            Label(name, Type.label(15), Modifier.weight(1f), align = TextAlign.Start, lines = 1)
            Label("+${reward.skillPoints}", Type.label(15), color = ink.accentInk, lines = 1)
        }
    }
}

@Composable
private fun RewardRow(badge: @Composable () -> Unit, name: String, points: Int, fraction: Double, up: Boolean, shown: Boolean) {
    val share by animateFloatAsState(if (shown) fraction.toFloat() else 0f, tween(700, easing = EaseOut), label = "ladder")
    Row(
        Modifier.fillMaxWidth().background(ink.well, RoundedCornerShape(14.dp)).padding(horizontal = 10.dp, vertical = 7.dp)
            .clearAndSetSemantics { contentDescription = "$name, plus ${number(points)} points${if (up) ", up" else ""}" },
        horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.width(30.dp), contentAlignment = Alignment.Center) { badge() }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                    Label(name, Type.label(15), Modifier.weight(1f, fill = false), align = TextAlign.Start, lines = 1)
                    if (up) Tag("UP", ink.accent, ink.onAccent)
                }
                Label("+${number(points)}", Type.label(15), Modifier.padding(start = 6.dp), ink.accentInk, lines = 1)
            }
            BallTrack(share, Modifier.fillMaxWidth(), ball = 14, height = 8)
        }
    }
}

/** The hurdle that ended the run, what helps against it, and practice on it. */
@Composable
fun HurdleDeathCard(game: GameModel, bar: BarKind) {
    val ability = Ability.helping(bar)
    val ladders = game.progress.ladders
    val level = ability?.let { ladders.book.level(it) } ?: 0
    val owned = ability == null || level > 0
    Row(
        Modifier.fillMaxWidth().background(bar.color.copy(alpha = 0.22f), RoundedCornerShape(14.dp)).padding(horizontal = 10.dp, vertical = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically,
    ) {
        BarSwatch(bar, 44)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Label(bar.deathLine, Type.label(14), align = TextAlign.Start)
            Small(
                when {
                    ability != null && !owned -> "${ability.title} helps. Unlock it in Abilities"
                    ability != null && level < ladders.levelCap -> "${ability.title} is level $level. Level it up in Abilities"
                    else -> bar.hint
                },
                color = ink.softText,
            )
        }
        SmallKey(if (owned) "Practice" else "Try ${ability?.title.orEmpty()}") { game.startSkillPractice(bar, ability.takeIf { !owned }) }
    }
}

// MARK: - In a run

/** A new kind of bar, or the day's free ability: a note at the top for a moment. */
@Composable
fun RunSkillNote(bar: BarKind?, taste: Ability?, modifier: Modifier = Modifier) {
    val title = if (bar != null) "New: ${bar.title} bar" else "Free this run: ${taste?.title} +${Ability.TASTE_LEVELS}"
    val text = bar?.hint ?: taste?.summary.orEmpty()
    Row(
        modifier.background(MenuText.copy(alpha = 0.88f), CircleShape).border(1.5.dp, Color.White.copy(alpha = 0.7f), CircleShape)
            .padding(horizontal = 16.dp, vertical = 8.dp).clearAndSetSemantics { contentDescription = "$title. $text" },
        horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically,
    ) {
        if (bar != null) BarSwatch(bar, 46) else Glyph(R.drawable.ic_bolt, 20, Color(0xFFFFD21F))
        Column {
            Label(title, Type.label(15), color = Color.White, align = TextAlign.Start, lines = 1)
            Label(text, Type.text(13, FontWeight.SemiBold), color = Color.White.copy(alpha = 0.85f), align = TextAlign.Start)
        }
    }
}

// MARK: - Pop-ups

@Composable
private fun Popup(onClose: () -> Unit, content: @Composable ColumnScope.() -> Unit) = Box(Modifier.fillMaxSize().blockTaps(), contentAlignment = Alignment.Center) {
    BackHandler(onBack = onClose)
    Dim(0.6f, onTap = null)
    Panel(Modifier.padding(24.dp).widthIn(max = 380.dp), spacing = 14, content = content)
}

@Composable
private fun Gift(title: String, text: String) = Column(
    Modifier.fillMaxWidth().background(ink.well, RoundedCornerShape(14.dp)).padding(horizontal = 12.dp, vertical = 9.dp),
    horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(2.dp),
) {
    Label(title, Type.label(15))
    Label(text, Type.text(13, FontWeight.Medium), color = ink.softText)
}

/** A new career title: the shield, and what it gives. */
@Composable
fun NewTitlePopup(game: GameModel, rank: CareerRank) = Popup(game.profile::closeTitlePopup) {
    val pop = remember { Animatable(if (game.reduceMotion) 1f else 0f) }
    LaunchedEffect(Unit) {
        game.haptics.play(HapticCue.CELEBRATE)
        pop.animateTo(1f, swing(0.5f, 0.55f))
    }
    Label("New title", Type.label(15), color = ink.mutedText, caps = true)
    RankShield(
        rank, 120,
        Modifier.graphicsLayer {
            scaleX = 0.4f + 0.6f * pop.value
            scaleY = scaleX
            rotationZ = -18f * (1 - pop.value)
        },
    )
    GameTitle(rank.title.title, size = 38, tint = rank.title.titleTint)
    Gift("Abilities up to level ${Ability.cap(rank.title)}", "+${SkillPoints.PER_CAREER_STEP} Ability points to spend in Abilities")
    rank.title.weight?.let { Gift("New ball: ${it.title}", it.summary) }
    MenuButton("Continue", game.profile::closeTitlePopup, primary = true)
}

/** The month that just ended: its medal, and where the new season starts. */
@Composable
fun SeasonRecapPopup(game: GameModel, medal: SeasonMedal) = Popup(game.profile::closeSeasonRecap) {
    LaunchedEffect(Unit) { game.haptics.play(HapticCue.CELEBRATE) }
    Label("${monthName(medal.month)} season", Type.label(15), color = ink.mutedText, caps = true)
    SeasonTrophy(medal.tier, 110)
    GameTitle(medal.tier.title, size = 38, tint = medal.tier.titleTint)
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        StatTile("Points", number(medal.points), Modifier.weight(1f))
        StatTile("Wins", number(medal.wins), Modifier.weight(1f))
        StatTile("Days", number(medal.daysPlayed), Modifier.weight(1f))
    }
    Label("+${number(CareerPoints.seasonEnd(medal.tier))} career points. Your medal is kept.", Type.text(15, FontWeight.SemiBold))
    Label("The new season starts in ${game.season.tier.title}.", Type.text(14), color = ink.mutedText)
    MenuButton("Start the season", game.profile::closeSeasonRecap, primary = true)
}
