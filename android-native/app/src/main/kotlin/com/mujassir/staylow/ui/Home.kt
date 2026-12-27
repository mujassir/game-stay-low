package com.mujassir.staylow.ui

import androidx.annotation.DrawableRes
import androidx.compose.animation.core.EaseOut
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Fill
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.R
import com.mujassir.staylow.Screen
import com.mujassir.staylow.engine.LevelMap
import com.mujassir.staylow.progression.PlayMode

// Home: the game plays itself behind the menu, with the buttons along the edges.
// Design: Docs/home-redesign.md. Sizes and places: HomeLayout. The game: HomeGame, drawn by HomeScene.

/** Outlines of keys, the title, the ball and the saw. */
internal val HomeInk = Color(0xFF14102E)

/** Text over a solid copy of itself, [drop] dp lower. */
@Composable
fun BlockText(text: String, size: Int, color: Color, shade: Color, drop: Int, modifier: Modifier = Modifier) {
    val offset = with(LocalDensity.current) { drop.dp.toPx() }
    Label(text, Type.display(size).copy(shadow = Shadow(shade, Offset(0f, offset), 0.1f)), modifier, color, lines = 1)
}

/** [isCovered]: something is over Home, so the game behind it can rest. */
@Composable
fun Home(safe: SafeArea, isCovered: Boolean) = BoxWithConstraints(Modifier.fillMaxSize()) {
    val game = LocalGame.current
    val best = game.progress.bestScore
    val layout = remember(maxWidth, maxHeight, safe, best > 0) { HomeLayout(maxWidth.value, maxHeight.value, safe, showsBest = best > 0) }
    val density = LocalDensity.current
    // Everything has its place here, so sizes don't follow the phone's text size.
    CompositionLocalProvider(LocalDensity provides Density(density.density * layout.scale, 1f)) {
        HomeScene(layout, moves = !isCovered && !game.reduceMotion)
        Title(layout, best)
        Pills(layout)
        HomeKey(
            null, R.drawable.ic_home_settings, Color(0xFFD8323C), Color(0xFF841019), { game.open(Screen.SETTINGS) },
            Modifier.offset((layout.right - HomeLayout.SETTINGS_KEY).dp, layout.barTop.dp), side = HomeLayout.SETTINGS_KEY, label = "Settings",
        )
        LeftKeys(layout)
        RightKeys(layout)
        BottomKeys(layout)
    }
}

@Composable
private fun Title(layout: HomeLayout, best: Int) {
    Column(
        Modifier
            .offset(y = layout.titleTop.dp)
            .width(layout.width.dp)
            .height((HomeLayout.TITLE_HEIGHT * layout.titleScale).dp)
            .clearAndSetSemantics { contentDescription = "Stay Low"; heading() },
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        val density = LocalDensity.current
        CompositionLocalProvider(LocalDensity provides Density(density.density * layout.titleScale, 1f)) {
            BlockText("STAY", 50, Ink.text, Color.White, 4, Modifier.height(45.dp).wrapContentHeight(unbounded = true))
            BandedLow()
        }
    }
    if (best > 0) Row(
        Modifier.offset(y = layout.bestTop.dp).width(layout.width.dp).height(HomeLayout.BEST_HEIGHT.dp),
        horizontalArrangement = Arrangement.spacedBy(5.dp, Alignment.CenterHorizontally), verticalAlignment = Alignment.CenterVertically,
    ) {
        Glyph(R.drawable.ic_crown, 16, Ink.text)
        Label("Best ${number(best)}", Type.label(14), lines = 1, caps = true)
    }
}

/** LOW in green, yellow and orange-red bands, outlined and with a solid drop. */
@Composable
private fun BandedLow() {
    val measurer = rememberTextMeasurer()
    val density = LocalDensity.current
    val word = remember(density) { measurer.measure("LOW", Type.display(76), softWrap = false, maxLines = 1, density = density) }
    Canvas(Modifier.width(with(density) { word.size.width.toDp() }).height(64.dp)) {
        val at = Offset(0f, (size.height - word.size.height) / 2)
        val outline = Stroke(7.dp.toPx(), join = StrokeJoin.Miter)
        val drop = Offset(0f, 6.dp.toPx())
        drawText(word, HomeInk, at + drop, drawStyle = outline)
        drawText(word, HomeInk, at + drop, drawStyle = Fill)
        drawText(word, HomeInk, at, drawStyle = outline)
        // The bands are shares of the capitals' height.
        val bottom = word.firstBaseline
        val top = bottom - 76.dp.toPx() * CAPITALS
        drawText(
            word,
            Brush.verticalGradient(
                0.39f to Color(0xFF7BE01E), 0.39f to Color(0xFFFFD21F), 0.63f to Color(0xFFFFD21F), 0.63f to Color(0xFFFF5A36),
                startY = top, endY = bottom,
            ),
            at, drawStyle = Fill,
        )
    }
}

/** Archivo's capitals, as a share of its size. */
private const val CAPITALS = 0.686f

@Composable
private fun Pills(layout: HomeLayout) = Row(
    Modifier.offset(layout.left.dp, (layout.barTop + 4).dp).width((layout.right - layout.left - HomeLayout.SETTINGS_KEY - 12).dp),
    horizontalArrangement = Arrangement.spacedBy(8.dp),
) {
    val progress = LocalGame.current.progress
    Pill(R.drawable.ic_home_ring, "Rings", progress.rings)
    Pill(R.drawable.ic_home_gem, "Gems", progress.gems)
}

@Composable
private fun Pill(@DrawableRes icon: Int, name: String, amount: Int) = Row(
    Modifier
        .height(36.dp)
        .background(Color.White, CircleShape)
        .padding(start = 8.dp, end = 13.dp)
        .clearAndSetSemantics { contentDescription = "$name ${number(amount)}" },
    horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically,
) {
    Image(painterResource(icon), null, Modifier.size(22.dp))
    Label(number(amount), Type.label(16), lines = 1)
}

@Composable
private fun LeftKeys(layout: HomeLayout) {
    val game = LocalGame.current
    val progress = game.progress
    val claimable = remember(progress.missions) { game.profile.claimableMissions() }
    val hot = remember(progress) { game.profile.forgeIsHot }
    SideKeys(layout, layout.left) {
        HomeKey(
            "Missions", R.drawable.ic_home_missions, Color(0xFF1466D8), Color(0xFF0A3A86), { game.open(Screen.MISSIONS) },
            label = if (claimable > 0) "Missions, $claimable to claim" else "Missions",
            mark = if (claimable > 0) ({ Badge(claimable) }) else null,
        )
        HomeKey(
            "Inventory", R.drawable.ic_home_inventory, Color(0xFF7C4A25), Color(0xFF472610), { game.open(Screen.INVENTORY) },
            label = if (hot) "Inventory, Hot forge ready" else "Inventory",
            mark = if (hot) ({ HotMark() }) else null,
        )
        HomeKey("Shop", R.drawable.ic_home_shop, Color(0xFFE0389A), Color(0xFF8A1459), { game.open(Screen.SHOP) })
    }
}

@Composable
private fun RightKeys(layout: HomeLayout) {
    val game = LocalGame.current
    SideKeys(layout, layout.right - HomeLayout.SIDE_KEY) {
        HomeKey(
            "Ranks", R.drawable.ic_home_ranks, Color(0xFF3D4A86), Color(0xFF1F2856), { game.open(Screen.LEADERBOARD) }, label = "Leaderboard",
        )
        HomeKey("Practice", R.drawable.ic_home_practice, Color(0xFF17A2E6), Color(0xFF0A5F8F), { game.open(Screen.PRACTICE) })
        HomeKey("How to", R.drawable.ic_home_help, Color(0xFFF2B400), Color(0xFF9C6A00), game::replayTutorial, label = "How to Play")
    }
}

@Composable
private fun SideKeys(layout: HomeLayout, x: Float, keys: @Composable () -> Unit) =
    Column(Modifier.offset(x.dp, layout.sideTop.dp), verticalArrangement = Arrangement.spacedBy(layout.sideGap.dp)) { keys() }

@Composable
private fun BottomKeys(layout: HomeLayout) {
    val game = LocalGame.current
    // Still in a team, which waits on Arcade.
    val team = game.matchPart { if (it.isInOnlineTeam) it.members.size else 0 }
    Row(Modifier.offset(layout.left.dp, layout.bottomTop.dp).width((layout.right - layout.left).dp), Arrangement.SpaceBetween) {
        HomeKey(
            "Map", R.drawable.ic_home_map, Color(0xFF2FB84F), Color(0xFF176B2B), { game.open(Screen.MAP) }, side = HomeLayout.BOTTOM_KEY,
        )
        PlayKey(layout.playWidth)
        HomeKey(
            "Arcade", R.drawable.ic_home_arcade, Color(0xFF7A3CF0), Color(0xFF45199C), { game.open(Screen.ARCADE) }, side = HomeLayout.BOTTOM_KEY,
            label = if (team > 0) "Arcade, $team in your team" else "Arcade",
            mark = if (team > 0) ({ Badge(team) }) else null,
        )
    }
}

@Composable
private fun PlayKey(width: Float) {
    val game = LocalGame.current
    val subtitle = remember(game.progress) {
        if (game.profile.playMode == PlayMode.ARCADE) "Arcade" else {
            val level = game.progress.map.currentLevel
            "Map · ${if (LevelMap.isBoss(level)) "Boss" else "Level"} $level"
        }
    }
    OutlinedKey(
        game::play, "Play, $subtitle", width, HomeLayout.PLAY_HEIGHT, Color(0xFFFFD21F), Color(0xFFB87700),
        radius = 24f, depth = 8f, line = 3f, shine = 0.45f,
    ) {
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Label("Play", Type.display(30), caps = true)
            Label(subtitle, Type.label(13), Modifier.padding(horizontal = 10.dp), shrinkTo = 0.7f, caps = true)
        }
    }
}

/** A square key with its [name] below. [label] is read aloud. */
@Composable
private fun HomeKey(
    name: String?, @DrawableRes icon: Int, fill: Color, edge: Color, onClick: () -> Unit, modifier: Modifier = Modifier,
    side: Float = HomeLayout.SIDE_KEY, label: String = name.orEmpty(), mark: (@Composable () -> Unit)? = null,
) = Box(modifier) {
    OutlinedKey(onClick, label, side, side, fill, edge, name = name) { Image(painterResource(icon), null, Modifier.size((side * 0.675f).dp)) }
    if (mark != null) Box(
        Modifier.align(Alignment.TopEnd).offset(7.dp, (-7).dp).background(Color.White, CircleShape).padding(2.dp).clearAndSetSemantics {},
    ) { mark() }
}

@Composable
private fun HotMark() = Box(Modifier.size(22.dp).background(Ink.flame, CircleShape), contentAlignment = Alignment.Center) {
    Glyph(R.drawable.ic_local_fire_department, 16, Color.White)
}

/** An outlined arcade key with a shine along its top. The face sinks into its lip while pressed. */
@Composable
private fun OutlinedKey(
    onClick: () -> Unit, label: String, width: Float, height: Float, fill: Color, edge: Color,
    radius: Float = 17f, depth: Float = 5f, line: Float = 2.5f, shine: Float = 0.35f, name: String? = null,
    content: @Composable BoxScope.() -> Unit,
) {
    val source = remember { MutableInteractionSource() }
    val pressed by source.collectIsPressedAsState()
    val sunk by animateFloatAsState(if (pressed) depth - 1 else 0f, tween(80, easing = EaseOut), label = "key")
    Column(Modifier.width(width.dp).press(source, action = onClick).semantics { contentDescription = label }) {
        Box(
            Modifier
                .size(width.dp, (height + depth).dp)
                .drawBehind {
                    val px = 1.dp.toPx()
                    fun box(inset: Float, down: Float, corner: Float) = RoundRect(
                        Rect(Offset(inset * px, (inset + down) * px), Size((width - 2 * inset) * px, (height - 2 * inset) * px)), CornerRadius(corner * px),
                    )
                    fun put(box: RoundRect, color: Color) = drawRoundRect(color, Offset(box.left, box.top), Size(box.width, box.height), box.topLeftCornerRadius)
                    put(box(-line, depth, radius + line), HomeInk)
                    put(box(0f, depth, radius), edge)
                    put(box(0f, sunk, radius), HomeInk)
                    val face = box(line, sunk, radius - line)
                    put(face, fill)
                    put(face, Color.White.copy(alpha = shine))
                    // The shine is what shows of a light face above a lower one.
                    clipPath(Path().apply { addRoundRect(face) }) { put(box(line, sunk + line + 1, radius - line), fill) }
                }
                .padding(bottom = depth.dp)
                .graphicsLayer { translationY = sunk.dp.toPx() }
                .clearAndSetSemantics {},
            contentAlignment = Alignment.Center, content = content,
        )
        if (name != null) Label(
            name, Type.label(12),
            Modifier.padding(top = 6.dp).height(14.dp).requiredWidth(width.dp).wrapContentWidth(unbounded = true).wrapContentHeight(unbounded = true)
                .clearAndSetSemantics {},
            lines = 1,
        )
    }
}
