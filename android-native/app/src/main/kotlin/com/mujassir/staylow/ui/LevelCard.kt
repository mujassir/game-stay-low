package com.mujassir.staylow.ui

import androidx.annotation.DrawableRes
import androidx.compose.foundation.background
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
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.InlineTextContent
import androidx.compose.foundation.text.appendInlineContent
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.Placeholder
import androidx.compose.ui.text.PlaceholderVerticalAlign
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import com.mujassir.staylow.R
import com.mujassir.staylow.engine.Hurdle
import com.mujassir.staylow.engine.LevelMap
import com.mujassir.staylow.engine.MapLevel
import com.mujassir.staylow.engine.StarRating
import com.mujassir.staylow.progression.Hearts
import com.mujassir.staylow.progression.MapProgress
import kotlin.math.roundToInt

/** Text whose ★ is drawn as the game's own star. */
@Composable
fun StarText(text: String, style: TextStyle, color: Color, modifier: Modifier = Modifier, align: TextAlign = TextAlign.Center) {
    val marked = remember(text) {
        buildAnnotatedString { for (c in text) if (c == '★') appendInlineContent("star", "★") else append(c) }
    }
    val star = InlineTextContent(Placeholder(1.15.em, 1.15.em, PlaceholderVerticalAlign.TextCenter)) {
        androidx.compose.foundation.Image(
            androidx.compose.ui.res.painterResource(R.drawable.ic_star), null, Modifier.fillMaxWidth(), colorFilter = androidx.compose.ui.graphics.ColorFilter.tint(color),
        )
    }
    val spoken = text.replace("★★★", "3 stars").replace("★★", "2 stars").replace("★", "stars")
    BasicText(
        marked, modifier.semantics { contentDescription = spoken }, style.copy(color = color, textAlign = align), inlineContent = mapOf("star" to star),
    )
}

@get:DrawableRes
val Hurdle.icon: Int
    get() = when (this) {
        Hurdle.SIDE -> R.drawable.ic_keyboard_tab_rtl
        Hurdle.ICY -> R.drawable.ic_ac_unit
        Hurdle.BOUNCY -> R.drawable.ic_swap_vert
        Hurdle.MOVING -> R.drawable.ic_swap_horiz
        Hurdle.CRUMBLING -> R.drawable.ic_broken_image
        Hurdle.STICKY -> R.drawable.ic_water_drop
        Hurdle.BLINKING -> R.drawable.ic_visibility_off
        Hurdle.CONVEYOR -> R.drawable.ic_keyboard_double_arrow_right
    }

@Composable
fun CloseButton(onClose: () -> Unit, modifier: Modifier = Modifier) {
    val source = remember { MutableInteractionSource() }
    Box(modifier.size(48.dp).press(source, action = onClose), contentAlignment = Alignment.Center) {
        Box(Modifier.size(36.dp).background(if (ink.isOutlined) ink.well else Ink.key, CircleShape), contentAlignment = Alignment.Center) {
            Glyph(R.drawable.ic_close, 20, ink.softText, label = "Close")
        }
    }
}

/** A level's goal and stars, with Start or what opens it. */
@Composable
fun LevelCard(level: MapLevel, map: MapProgress, onStart: () -> Unit, onClose: () -> Unit) {
    val n = level.number
    val stars = map.stars(n)
    Panel(
        Modifier.widthIn(max = 420.dp), stroke = if (level.isBoss) Ink.flame.copy(alpha = 0.7f) else Ink.keyEdge, padding = PaddingValues(18.dp), spacing = 14,
    ) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Top) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Label(
                    if (level.isBoss) "Boss · Level $n" else "Level $n", Type.display(22), Modifier.semantics { heading() },
                    if (level.isBoss) Ink.flame else Ink.text, TextAlign.Start, shrinkTo = 0.6f, caps = true,
                )
                Label("Zone ${level.zone} · ${LevelMap.zone(level.zone).name}", Type.label(13), color = Ink.softText)
            }
            CloseButton(onClose)
        }
        Column(
            Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            Row(
                Modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = "$stars of 3 stars, ${level.goalBars} bars" },
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Stars(stars, 30, Modifier.weight(1f))
                Glyph(R.drawable.ic_sports_score, 20, Ink.text)
                Label("${level.goalBars} bars", Type.label(15), Modifier.padding(start = 4.dp))
            }
            NewHere(level)
            Rules(level, map)
        }
        if (map.isUnlocked(n)) {
            MenuButton(if (map.passed(n)) "Play Again" else "Start", onStart, primary = true)
            if (Hearts.costs(n, map)) {
                Row(
                    Modifier.clearAndSetSemantics { contentDescription = "Costs 1 heart, given back when you pass" },
                    horizontalArrangement = Arrangement.spacedBy(5.dp), verticalAlignment = Alignment.CenterVertically,
                ) {
                    Glyph(R.drawable.ic_favorite, 15, HeartRed)
                    Label("Costs 1 heart · back when you pass", Type.label(12), color = Ink.softText)
                }
            }
        } else {
            Box(Modifier.fillMaxWidth().heightIn(min = 50.dp), contentAlignment = Alignment.Center) {
                StarText(lockedReason(level, map), Type.label(14), Ink.softText)
            }
        }
    }
}

internal fun lockedReason(level: MapLevel, map: MapProgress): String {
    val zone = LevelMap.zone(level.zone)
    if (level.number > zone.levels.first) {
        return if (map.isZoneOpen(zone.number)) "Pass level ${level.number - 1} first" else "Open Zone ${zone.number} first"
    }
    val before = LevelMap.zone(zone.number - 1)
    // The zone before can hold enough stars and still be shut itself.
    if (!map.zonePassed(before)) return "Pass every level of Zone ${before.number} to open this zone"
    return "Earn ${zone.starsToEnter - map.zoneStars(before)} more ★ in Zone ${before.number} to open this zone"
}

@Composable
private fun NewHere(level: MapLevel) {
    val original = level.rematchOf
    val new = level.newHurdle
    if (original != null) {
        fun percent(share: Double) = (share * 100).roundToInt()
        Notice(
            R.drawable.ic_replay, Ink.flame, "Boss $original again",
            "+${percent(level.extraSpeed)}% speed, +${percent(level.extraBars)}% bars",
        )
    } else if (new != null) {
        Notice(new.icon, Ink.gold, "New: ${new.title}", new.hint)
    } else if (level.hurdles.isNotEmpty()) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            Label("Bars", Type.label(12), color = Ink.softText, caps = true)
            for (hurdle in LevelMap.hurdleOrder) if (hurdle in level.hurdles) Glyph(hurdle.icon, 20, Ink.sky, label = hurdle.title)
        }
    }
}

@Composable
private fun Notice(@DrawableRes icon: Int, color: Color, title: String, text: String) = Row(
    Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically,
) {
    Box(Modifier.size(46.dp).background(color, RoundedCornerShape(12.dp)), contentAlignment = Alignment.Center) { Glyph(icon, 28, Color.White) }
    Column(Modifier.weight(1f)) {
        Label(title, Type.label(15), align = TextAlign.Start)
        Label(text, Type.text(13), color = Ink.softText, align = TextAlign.Start)
    }
}

@Composable
private fun Rules(level: MapLevel, map: MapProgress) = GameCard(radius = 14, padding = PaddingValues(12.dp), spacing = 6) {
    Rule("★", "Pass the level")
    Rule("★★", "Collect 50% of the rings")
    Rule("★★★", "${StarRating.threeStarPercent(level.number)}% of the rings, no resume" + (level.starGoal?.let { ", ${it.text}" } ?: ""))
    val boss = level.boss ?: return@GameCard
    Spacer(Modifier.padding(vertical = 2.dp).fillMaxWidth().height(1.dp).background(Ink.divider))
    Rule("Boss", "★★ or more doubles the rings and gems you collect")
    if (!map.passed(level.number) && level.number !in map.bonusPaid) Rule("Bonus", "★★★ first try: +${LevelMap.bonusGems(boss)} gems")
    Rule("Saw", "The saw rises in waves")
}

@Composable
private fun Rule(head: String, text: String) = Row(
    Modifier.semantics(mergeDescendants = true) {}, horizontalArrangement = Arrangement.spacedBy(8.dp),
) {
    StarText(head, Type.label(13), Ink.gold, Modifier.width(48.dp), TextAlign.Start)
    StarText(text, Type.text(13, FontWeight.SemiBold), Ink.text, Modifier.weight(1f), TextAlign.Start)
}
