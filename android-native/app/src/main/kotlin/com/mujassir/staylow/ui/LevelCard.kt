package com.mujassir.staylow.ui

import androidx.annotation.DrawableRes
import androidx.compose.foundation.background
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.InlineTextContent
import androidx.compose.foundation.text.appendInlineContent
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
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
import com.mujassir.staylow.engine.BarKind
import com.mujassir.staylow.engine.Hurdle
import com.mujassir.staylow.engine.LevelMap
import com.mujassir.staylow.engine.MapLevel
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

/** What a level's stars ask for, what it brings, and Start. In the menus' look, by day like the map. */
@Composable
fun LevelCard(level: MapLevel, map: MapProgress, onStart: () -> Unit, onClose: () -> Unit) = CompositionLocalProvider(LocalInk provides MenuDay) {
    val n = level.number
    val stars = map.stars(n)
    val costsHeart = Hearts.costs(n, map)
    var explained by remember { mutableStateOf<LevelGoal?>(null) }
    Panel(Modifier.widthIn(max = 420.dp), padding = PaddingValues(18.dp), spacing = 13) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.weight(1f), contentAlignment = Alignment.CenterStart) {
                GameTitle(if (level.isBoss) "Boss $n" else "Level $n", size = 27, tint = if (level.isBoss) TitleTint.RED else TitleTint.BLUE)
            }
            Row(
                Modifier.background(ink.well, CircleShape).clearAndSetSemantics { contentDescription = "${level.goalBars} bars" }.padding(horizontal = 12.dp, vertical = 7.dp),
                horizontalArrangement = Arrangement.spacedBy(7.dp), verticalAlignment = Alignment.CenterVertically,
            ) {
                MenuIcon(R.drawable.ic_menu_ball, 21)
                // The smallest phones keep the room for the title.
                Label(if (LocalConfiguration.current.screenWidthDp < 350) "${level.goalBars}" else "${level.goalBars} bars", Type.label(16), lines = 1)
            }
            CloseButton(onClose)
        }
        Column(
            Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()),
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(13.dp),
        ) {
            NewHere(level)
            GoalTiles(LevelGoal.stars(level, stars), explained, { explained = it })
            level.starGoal?.let { ExtraGoalRow(it, stars == 3) }
            if (level.isBoss) GoalTiles(LevelGoal.boss(level, map), explained, { explained = it }, boss = true)
        }
        val line = explained?.meaning ?: if (costsHeart && map.isUnlocked(n)) "Pass and your heart comes back" else null
        if (line != null) Label(line, Type.text(15, FontWeight.SemiBold), color = ink.softText, shrinkTo = if (explained == null) 0.8f else 1f)
        if (map.isUnlocked(n)) PlayButton(if (map.passed(n)) "Play Again" else "Start", costsHeart, onStart) else {
            Row(
                Modifier.fillMaxWidth().heightIn(min = 50.dp), horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                MenuIcon(R.drawable.ic_menu_lock, 28)
                StarText(lockedReason(level, map), Type.label(16), ink.text, Modifier.weight(1f, fill = false))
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
    if (!map.zonePassed(before)) return "Finish Zone ${before.number} first"
    return "${zone.starsToEnter - map.zoneStars(before)} more ★ from Zone ${before.number}"
}

/** What's new here: a kind of bar, or a boss that comes back. */
@Composable
private fun NewHere(level: MapLevel) {
    val original = level.rematchOf
    val new = level.newHurdle
    val hurdles = LevelMap.hurdleOrder.filter { it in level.hurdles }
    if (original != null) {
        fun percent(share: Double) = (share * 100).roundToInt()
        Notice(
            R.drawable.ic_replay, Color(0xFFEE4B52), "Boss $original again",
            "+${percent(level.extraSpeed)}% speed, +${percent(level.extraBars)}% bars",
        )
        if (level.sawShare > 0) Notice(R.drawable.ic_saw, BarKind.SAW.color, "Saw bars", "Never land on them. Drop past the open side.")
    } else if (new != null) {
        Notice(new.icon, InfoBlue, "New: ${new.title}", new.hint)
    } else if (hurdles.isNotEmpty()) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            for (hurdle in hurdles) Row(
                Modifier.clearAndSetSemantics { contentDescription = hurdle.title }, horizontalArrangement = Arrangement.spacedBy(7.dp), verticalAlignment = Alignment.CenterVertically,
            ) {
                Box(Modifier.size(32.dp).background(InfoBlue, CircleShape), contentAlignment = Alignment.Center) { Glyph(hurdle.icon, 20, Color.White) }
                // Names while there is room for them.
                if (hurdles.size <= 2) Label(hurdle.title, Type.label(15), lines = 1)
            }
        }
    }
}

@Composable
private fun Notice(@DrawableRes icon: Int, color: Color, title: String, text: String) = Row(
    Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically,
) {
    Box(Modifier.size(50.dp).background(color, RoundedCornerShape(14.dp)), contentAlignment = Alignment.Center) { Glyph(icon, 30, Color.White) }
    Column(Modifier.weight(1f)) {
        Label(title, Type.label(17), align = TextAlign.Start)
        Label(text, Type.text(15, FontWeight.SemiBold), color = ink.softText, align = TextAlign.Start)
    }
}
