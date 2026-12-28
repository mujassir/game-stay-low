package com.mujassir.staylow.ui

import androidx.annotation.DrawableRes
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.R
import com.mujassir.staylow.engine.LevelMap
import com.mujassir.staylow.engine.MapLevel
import com.mujassir.staylow.engine.StarGoal
import com.mujassir.staylow.engine.StarRating
import com.mujassir.staylow.progression.Hearts
import com.mujassir.staylow.progression.MapProgress

// The level journey's shared pieces: picture goals, the ring meter and hearts. Rules: 15 is the least
// for anything to read; an icon goes with each number; gold is stars and rings, purple gems, green
// done, red hearts and bosses.

/** What one of a level's stars, or its boss reward, asks for or gives: a picture and a word. No [icons] is the saw. */
internal class LevelGoal(
    val id: String, val stars: Int, val icons: List<Int>, val word: String,
    /** One line, shown on a tap and read by TalkBack. */
    val meaning: String,
    /** Earned before. */
    val done: Boolean = false,
) {
    companion object {
        fun stars(level: MapLevel, earned: Int): List<LevelGoal> {
            val percent = StarRating.threeStarPercent(level.number)
            val more = level.starGoal?.let { ", and ${it.short}" } ?: ""
            return listOf(
                LevelGoal("1", 1, listOf(R.drawable.ic_menu_check), "Finish", "Reach the finish", earned >= 1),
                LevelGoal("2", 2, listOf(R.drawable.ic_home_ring), "50%", "Collect half of the rings", earned >= 2),
                LevelGoal(
                    "3", 3, listOf(R.drawable.ic_home_ring, R.drawable.ic_menu_no_resume), "$percent%",
                    "$percent% of the rings without a resume$more", earned >= 3,
                ),
            )
        }

        fun boss(level: MapLevel, map: MapProgress): List<LevelGoal> {
            val boss = level.boss ?: return emptyList()
            return buildList {
                add(LevelGoal("loot", 2, listOf(R.drawable.ic_home_ring, R.drawable.ic_home_gem), "Loot ×2", "Double the rings and gems you collect"))
                if (!map.passed(level.number) && level.number !in map.bonusPaid) {
                    val gems = LevelMap.bonusGems(boss)
                    add(LevelGoal("bonus", 3, listOf(R.drawable.ic_home_gem), "+$gems", "$gems gems on your first pass"))
                }
                add(LevelGoal("saw", 0, emptyList(), "Saw waves", "The saw rises and falls in waves"))
            }
        }
    }
}

@get:DrawableRes
internal val StarGoal.icon: Int
    get() = when (this) {
        is StarGoal.Combos, is StarGoal.LowCombo, is StarGoal.CombosOf -> R.drawable.ic_menu_combo
        is StarGoal.FullBars -> R.drawable.ic_home_ring
        is StarGoal.LandOn, StarGoal.StayLow -> R.drawable.ic_menu_landing
    }

@get:DrawableRes
internal val StarRating.Missing.icon: Int
    get() = when (this) {
        is StarRating.Missing.Rings -> R.drawable.ic_home_ring
        StarRating.Missing.NoResume -> R.drawable.ic_menu_no_resume
        is StarRating.Missing.Goal -> goal.icon
    }

private val DoneTile = Color(0xFFDDF5D8)
private val BossTile = Color(0xFFFFE6E4)
internal val InfoBlue = Color(0xFF2E8FD0)

@Composable
private fun EarnStars(count: Int, size: Int) = Row(horizontalArrangement = Arrangement.spacedBy(1.dp)) {
    repeat(count) { MenuIcon(R.drawable.ic_menu_star, size) }
}

/** A row of goals. A tap explains one. */
@Composable
internal fun GoalTiles(goals: List<LevelGoal>, explained: LevelGoal?, onExplain: (LevelGoal?) -> Unit, boss: Boolean = false) = Row(
    Modifier.fillMaxWidth().height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(8.dp),
) {
    val shape = RoundedCornerShape(16.dp)
    for (goal in goals) {
        val chosen = explained?.id == goal.id
        val spoken = (if (goal.stars == 0) "" else count(goal.stars, "star") + ": ") + goal.meaning + if (goal.done) ", done" else ""
        val toggle = { onExplain(if (chosen) null else goal) }
        Column(
            Modifier
                .weight(1f)
                .fillMaxHeight()
                .background(if (goal.done) DoneTile else if (boss) BossTile else ink.well, shape)
                .border(2.5.dp, if (chosen) ink.sky else Color.Transparent, shape)
                .press(remember { MutableInteractionSource() }, action = toggle)
                .clearAndSetSemantics { contentDescription = spoken; onClick { toggle(); true } }
                .padding(horizontal = 4.dp, vertical = 10.dp),
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(5.dp),
        ) {
            Box(Modifier.height(19.dp)) { EarnStars(goal.stars, 18) }
            Row(Modifier.height(38.dp), horizontalArrangement = Arrangement.spacedBy(3.dp), verticalAlignment = Alignment.CenterVertically) {
                if (goal.icons.isEmpty()) RisingSaw()
                for (icon in goal.icons) MenuIcon(icon, if (goal.icons.size > 1) 31 else 37)
            }
            Label(goal.word, Type.label(16), shrinkTo = 0.7f)
        }
    }
}

/** A bit of the saw that rises and falls, as in a boss level. */
@Composable
private fun RisingSaw() {
    val still = LocalGame.current.reduceMotion
    val art = LocalGame.current.artist
    val up = if (still) null else rememberInfiniteTransition(label = "saw")
        .animateFloat(0f, 1f, infiniteRepeatable(tween(1_100, easing = EaseInOut), RepeatMode.Reverse), label = "saw")
    Spacer(
        Modifier.size(60.dp, 38.dp).clip(RoundedCornerShape(8.dp)).drawBehind {
            scale(density, Offset.Zero) { translate(top = 11 * (1 - (up?.value ?: 1f))) { art.saw(this, 60f, 44f, 0.0, false) } }
        },
    )
}

/** The extra goal of some levels' third star, with its picture. */
@Composable
internal fun ExtraGoalRow(goal: StarGoal, done: Boolean) = Row(
    Modifier
        .fillMaxWidth()
        .background(if (done) DoneTile else ink.well, RoundedCornerShape(16.dp))
        .clearAndSetSemantics { contentDescription = "3 stars also need ${goal.text}" }
        .padding(horizontal = 12.dp, vertical = 9.dp),
    horizontalArrangement = Arrangement.spacedBy(9.dp), verticalAlignment = Alignment.CenterVertically,
) {
    EarnStars(3, 17)
    MenuIcon(goal.icon, 27)
    Label(goal.short.replaceFirstChar(Char::uppercase), Type.label(15), Modifier.weight(1f), align = TextAlign.Start)
}

private const val METER = 28

/** How much of the rings came in, with a star at each share that earns one. [filled] goes from 0 to 1 as it fills. */
@Composable
internal fun RingMeter(level: Int, share: Double, modifier: Modifier = Modifier, filled: () -> Float = { 1f }) {
    // Rounded down, so it never claims a star's share that wasn't reached.
    val percent = (share * 100 + 1e-6).toInt()
    val well = ink.well
    BoxWithConstraints(
        modifier.fillMaxWidth().height((METER + 22).dp).clearAndSetSemantics { contentDescription = "Rings $percent percent" }.drawBehind {
            val tall = METER.dp.toPx()
            val top = size.height - tall
            val round = CornerRadius(tall)
            drawRoundRect(well, Offset(0f, top), Size(size.width, tall), round)
            val wide = (size.width * share.coerceIn(0.0, 1.0).toFloat() * filled()).coerceAtLeast(tall)
            drawRoundRect(
                Brush.verticalGradient(listOf(Color(0xFFFFE06A), Color(0xFFFFC51D)), top, size.height), Offset(0f, top), Size(wide, tall), round,
            )
        },
    ) {
        for (at in listOf(StarRating.TWO_STAR_SHARE, StarRating.threeStarShare(level))) {
            Column(Modifier.offset(x = maxWidth * at.toFloat() - 10.dp).width(20.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                MenuIcon(if (share >= at - 1e-9) R.drawable.ic_menu_star else R.drawable.ic_menu_star_off, 20)
                Box(Modifier.padding(top = 2.dp).size(2.dp, METER.dp).background(MenuText.copy(alpha = 0.35f)))
            }
        }
        Row(
            Modifier.align(Alignment.BottomStart).height(METER.dp).padding(start = 4.dp),
            horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(Modifier.background(Color.White, CircleShape).padding(1.dp)) { MenuIcon(R.drawable.ic_home_ring, 20) }
            Label("$percent%", Type.label(16), lines = 1)
        }
    }
}

/** Five hearts, and the time to the next. The one just lost floats away. */
@Composable
internal fun HeartsRow() {
    val (count, next) = rememberHearts()
    val still = LocalGame.current.reduceMotion
    val lost = remember { Animatable(0f) }
    LaunchedEffect(Unit) { if (!still) lost.animateTo(1f, tween(500, 400, EaseOut)) }
    Column(
        Modifier.clearAndSetSemantics { contentDescription = "$count of ${Hearts.MAX} hearts left" + (next?.let { ", next in $it" } ?: "") },
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            for (i in 0 until Hearts.MAX) Box {
                MenuIcon(if (i < count) R.drawable.ic_menu_heart else R.drawable.ic_menu_heart_off, 30)
                if (i == count && !still) MenuIcon(
                    R.drawable.ic_menu_heart, 30,
                    Modifier.graphicsLayer { alpha = 1 - lost.value; scaleX = 1 + 0.7f * lost.value; scaleY = scaleX },
                )
            }
        }
        if (next != null) Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
            Glyph(R.drawable.ic_schedule, 18, ink.softText)
            Label(next, Type.label(15), color = ink.softText)
        }
    }
}
