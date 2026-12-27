package com.mujassir.staylow.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.R
import com.mujassir.staylow.Screen
import com.mujassir.staylow.engine.LevelMap
import com.mujassir.staylow.progression.PlayMode

/** Text over a solid copy of itself, [drop] dp lower. */
@Composable
fun BlockText(text: String, size: Int, color: Color, shade: Color, drop: Int, modifier: Modifier = Modifier) {
    val offset = with(LocalDensity.current) { drop.dp.toPx() }
    Label(text, Type.display(size).copy(shadow = Shadow(shade, Offset(0f, offset), 0.1f)), modifier, color, lines = 1)
}

@Composable
fun Home(safe: SafeArea) {
    val game = LocalGame.current
    Box(Modifier.fillMaxSize().padding(top = safe.top.dp, bottom = safe.bottom.dp), contentAlignment = Alignment.TopCenter) {
        Column(
            Modifier.align(Alignment.Center).verticalScroll(rememberScrollState()).padding(horizontal = 28.dp, vertical = 58.dp).widthIn(max = 420.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            Column(
                Modifier.clearAndSetSemantics { contentDescription = "Stay Low"; heading() },
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy((-14).dp),
            ) {
                BlockText("STAY", 58, Ink.text, Ink.glow, 4)
                BlockText("LOW", 82, Ink.accent, Ink.accentEdge, 5)
            }
            Label("Stay down. Don’t hit the top.", Type.text(15), color = Ink.softText)
            if (game.progress.bestScore > 0) {
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                    Glyph(R.drawable.ic_crown, 18, Ink.gold)
                    Label("Best ${number(game.progress.bestScore)}", Type.label(15), color = Ink.gold, caps = true)
                }
            }
            PlayKey()
            Tiles()
        }
        BankPills(Modifier.padding(top = 12.dp))
    }
}

@Composable
private fun PlayKey() {
    val game = LocalGame.current
    val subtitle = remember(game.progress) {
        if (game.profile.playMode == PlayMode.ARCADE) "Arcade" else {
            val level = game.progress.map.currentLevel
            "Map · ${if (LevelMap.isBoss(level)) "Boss" else "Level"} $level"
        }
    }
    RaisedKey(
        game::play, Modifier.fillMaxWidth().height(92.dp), Ink.accent, Ink.accentEdge, radius = 22, depth = 8, label = "Play, $subtitle",
    ) {
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                Glyph(R.drawable.ic_play_arrow, 38, Ink.onAccent)
                Label("Play", Type.display(34), color = Ink.onAccent, caps = true)
            }
            Label(subtitle, Type.label(13), color = Ink.onAccent.copy(alpha = 0.75f), caps = true)
        }
    }
}

@Composable
private fun Tiles() {
    val game = LocalGame.current
    val progress = game.progress
    val claimable = remember(progress.missions) { game.profile.claimableMissions() }
    val hot = remember(progress) { game.profile.forgeIsHot }
    val tile = Modifier
    // Still in a team, which waits on Arcade.
    val team = game.matchPart { if (it.isInOnlineTeam) it.members.size else 0 }
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            GameTile("Map", R.drawable.ic_map, Ink.accentInk, { game.open(Screen.MAP) }, tile.weight(1f))
            GameTile(
                "Arcade", R.drawable.ic_all_inclusive, Ink.gold, { game.open(Screen.ARCADE) }, tile.weight(1f), badge = team,
                label = if (team > 0) "Arcade, $team in your team" else null,
            )
            GameTile("Practice", R.drawable.ic_directions_run, Ink.sky, { game.open(Screen.PRACTICE) }, tile.weight(1f))
        }
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            GameTile("Missions", R.drawable.ic_target, Ink.sky, { game.open(Screen.MISSIONS) }, tile.weight(1f), badge = claimable)
            GameTile(
                "Inventory", R.drawable.ic_backpack, Ink.flame, { game.open(Screen.INVENTORY) }, tile.weight(1f),
                mark = if (hot) ({ HotMark() }) else null,
                label = if (hot) "Inventory, Hot forge ready" else null,
            )
            GameTile("Shop", R.drawable.ic_shopping_bag, Ink.gem, { game.open(Screen.SHOP) }, tile.weight(1f))
        }
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            GameTile("Leaderboard", R.drawable.ic_trophy, Ink.gold, { game.open(Screen.LEADERBOARD) }, tile.weight(1f), height = 78)
            GameTile("How to Play", R.drawable.ic_help, Ink.accentInk, game::replayTutorial, tile.weight(1f), height = 78)
            GameTile("Settings", R.drawable.ic_settings, Ink.gem, { game.open(Screen.SETTINGS) }, tile.weight(1f), height = 78)
        }
    }
}

@Composable
private fun HotMark() = Box(Modifier.size(22.dp).background(Ink.flame, CircleShape), contentAlignment = Alignment.Center) {
    Glyph(R.drawable.ic_local_fire_department, 16, Color.White)
}
