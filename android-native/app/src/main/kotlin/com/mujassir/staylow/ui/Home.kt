package com.mujassir.staylow.ui

import androidx.annotation.DrawableRes
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.EaseOut
import androidx.compose.animation.core.Easing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.isSystemInDarkTheme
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
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import com.mujassir.staylow.R
import com.mujassir.staylow.Screen
import com.mujassir.staylow.Sheet
import com.mujassir.staylow.engine.LevelMap
import com.mujassir.staylow.progression.PlayMode
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.min

// Home: the game plays itself behind the menu, with the buttons along the edges.
// Design: Docs/home-redesign.md. Sizes and places: HomeLayout. The game: HomeGame, drawn by HomeScene.

/** Outlines of keys. */
internal val HomeInk = Color(0xFF14102E)

/** A sunny day, or the same place at night. The game behind the menu is pale, without dark outlines, so the keys stand out. */
internal class HomeColors(
    val sky: Color, val skyMiddle: Color, val hillBack: Color, val hillFront: Color, val cloud: Float, val hasStars: Boolean,
    /** Names and the best score. */
    val text: Color, val pill: Color, val pillText: Color,
    val topLine: Color, val bar: Color, val barEdge: Color, val ring: Color, val ringEdge: Color,
    val ball: Color, val ballEdge: Color, val popup: Color, val saw: Color, val sawEdge: Color,
) {
    companion object {
        fun at(time: HomeTime) = if (time == HomeTime.DAY) day else night

        val day = HomeColors(
            sky = Color(0xFF8FE0FF), skyMiddle = Color(0xFFD9F6FF), hillBack = Color(0xFF7FD66B), hillFront = Color(0xFF55B848),
            cloud = 0.95f, hasStars = false, text = Ink.text, pill = Color.White, pillText = Ink.text,
            topLine = Color(0xFFF3AEB8), bar = Color(0xFF8CC6E4), barEdge = Color(0xFF74B3D6), ring = Color(0xFFFFEAA6), ringEdge = Color(0xFFE3C06A),
            ball = Color(0xFFFFB08E), ballEdge = Color(0xFFE58F6B), popup = Color(0xFF5C93B5), saw = Color(0xFF8FD58A), sawEdge = Color(0xFF74C46D),
        )
        val night = HomeColors(
            sky = Color(0xFF121A52), skyMiddle = Color(0xFF2C3F96), hillBack = Color(0xFF235A4B), hillFront = Color(0xFF173F38),
            cloud = 0.12f, hasStars = true, text = Color.White, pill = Ink.text, pillText = Color.White,
            topLine = Color(0xFF8A3F5C), bar = Color(0xFF4D5FB4), barEdge = Color(0xFF3C4C9C), ring = Color(0xFFE9D596), ringEdge = Color(0xFFA88C4C),
            ball = Color(0xFFD9785A), ballEdge = Color(0xFFB85C42), popup = Color(0xFFA9B4EA), saw = Color(0xFF2C5F52), sawEdge = Color(0xFF376F60),
        )
    }
}

private val LocalHomeColors = staticCompositionLocalOf { HomeColors.day }

/** Day or night by Theme in Settings; System changes along with the phone. */
@Composable
internal fun homeTime(): HomeTime = HomeTime.of(LocalGame.current.progress.settings.menuTheme, isSystemInDarkTheme())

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
    val colors = HomeColors.at(homeTime())
    CountFriends(isCovered)
    // Everything has its place here, so sizes don't follow the phone's text size.
    CompositionLocalProvider(LocalDensity provides Density(density.density * layout.scale, 1f), LocalHomeColors provides colors) {
        HomeScene(layout, colors, moves = !isCovered && !game.reduceMotion)
        Title(layout, best)
        Pills(layout)
        PlayerKey(layout, isCovered)
        HomeKey(
            null, R.drawable.ic_home_settings, Color(0xFFD8323C), Color(0xFF841019), { game.open(Screen.SETTINGS) },
            Modifier.offset((layout.right - HomeLayout.SETTINGS_KEY).dp, layout.barTop.dp), side = HomeLayout.SETTINGS_KEY, label = "Settings",
        )
        LeftKeys(layout)
        RightKeys(layout)
        FriendsKey(layout)
        BottomKeys(layout)
    }
}

/** How many friends are online: now, then each minute while Home shows. */
@Composable
private fun CountFriends(isCovered: Boolean) {
    val together = LocalGame.current.together
    val owner = LocalLifecycleOwner.current
    val hasProfile = together.player.me != null
    LaunchedEffect(isCovered, hasProfile, owner) {
        if (!isCovered && hasProfile) owner.repeatOnLifecycle(Lifecycle.State.STARTED) {
            while (true) {
                together.profile.refresh(withRecent = false)
                delay(60_000)
            }
        }
    }
}

/**
 * Shiny blue STAY over LOW, which steps down with the ball on its W. A picture, so it's the same on
 * every phone: made from Docs/home-redesign/title.html. It has 8 dp of room above the letters.
 */
@Composable
private fun Title(layout: HomeLayout, best: Int) {
    val scale = layout.titleScale
    val color = LocalHomeColors.current.text
    Image(
        painterResource(R.drawable.home_title), null,
        Modifier
            .offset(((layout.width - 270 * scale) / 2).dp, (layout.titleTop - 8 * scale).dp)
            .size((270 * scale).dp, (164 * scale).dp)
            .clearAndSetSemantics { contentDescription = "Stay Low"; heading() },
    )
    if (best > 0) Row(
        Modifier.offset(y = layout.bestTop.dp).width(layout.width.dp).height(HomeLayout.BEST_HEIGHT.dp),
        horizontalArrangement = Arrangement.spacedBy(5.dp, Alignment.CenterHorizontally), verticalAlignment = Alignment.CenterVertically,
    ) {
        Glyph(R.drawable.ic_crown, 16, color)
        Label("Best ${number(best)}", Type.label(14), color = color, lines = 1, caps = true)
    }
}

@Composable
private fun Pills(layout: HomeLayout) = Column(
    Modifier.offset(layout.left.dp, (layout.barTop - 1).dp).width(HomeLayout.PILL_WIDTH.dp),
    verticalArrangement = Arrangement.spacedBy(5.dp),
) {
    val progress = LocalGame.current.progress
    Pill(R.drawable.ic_home_ring, "Rings", progress.rings)
    Pill(R.drawable.ic_home_gem, "Gems", progress.gems)
}

@Composable
private fun Pill(@DrawableRes icon: Int, name: String, amount: Int) = Row(
    Modifier
        .height(HomeLayout.PILL_HEIGHT.dp)
        .background(LocalHomeColors.current.pill, CircleShape)
        .padding(start = 7.dp, end = 11.dp)
        .clearAndSetSemantics { contentDescription = "$name ${number(amount)}" },
    horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically,
) {
    Image(painterResource(icon), null, Modifier.size(22.dp))
    Label(number(amount), Type.label(15), color = LocalHomeColors.current.pillText, shrinkTo = 0.6f)
}

/** The player's ball, which drops onto a bar with their name when Home opens. Edits the profile, or makes one. */
@Composable
private fun PlayerKey(layout: HomeLayout, isCovered: Boolean) {
    val game = LocalGame.current
    val player = game.together.player
    val hasProfile = !player.needsProfile
    val name = if (hasProfile) player.me?.name ?: "Player" else "Add your name"
    val source = remember { MutableInteractionSource() }
    val pressed by source.collectIsPressedAsState()
    val sunk by animateFloatAsState(if (pressed) HomeLayout.NAME_LIP - 1 else 0f, tween(80, easing = EaseOut), label = "name")

    // Once each time Home opens, when nothing covers it.
    val drop = remember { Animatable(1f) }
    val squash = remember { Animatable(0f) }
    var dropped by remember { mutableStateOf(game.reduceMotion) }
    LaunchedEffect(isCovered) {
        if (isCovered || dropped) return@LaunchedEffect
        dropped = true
        drop.snapTo(0f)
        delay(250)
        drop.animateTo(1f, tween(320, easing = Falling))
        launch {
            squash.animateTo(1f, tween(50))
            squash.animateTo(0f, tween(120))
        }
        // A small bounce: up 14 dp and down again.
        val up = 1 - 14 / (layout.playerTop + layout.ballSize + 10)
        drop.animateTo(up, tween(170, easing = Rising))
        drop.animateTo(1f, tween(170, easing = Falling))
        squash.animateTo(0.4f, tween(50))
        squash.animateTo(0f, tween(140))
    }

    Box(Modifier.offset(y = layout.playerTop.dp).width(layout.width.dp), contentAlignment = Alignment.TopCenter) {
        Column(
            Modifier.widthIn(max = layout.nameWidth.dp).press(source) {
                game.together.sheet = if (hasProfile) Sheet.EditPlayer else Sheet.MakeProfile()
            }.semantics { contentDescription = if (hasProfile) "Your profile, $name" else "Make a profile" },
            horizontalAlignment = Alignment.CenterHorizontally,
            // The bar's top edge covers the foot of the ball.
            verticalArrangement = Arrangement.spacedBy((-2).dp),
        ) {
            Box(
                Modifier.graphicsLayer {
                    // From above the screen.
                    translationY = ((drop.value - 1) * (layout.playerTop + layout.ballSize + 10) + sunk).dp.toPx()
                    transformOrigin = TransformOrigin(0.5f, 1f)
                    scaleX = 1 + squash.value * 0.12f
                    scaleY = 1 - squash.value * 0.14f
                },
            ) { PlayerFace(if (hasProfile) name else null, player.me?.avatar, layout.ballSize) }
            Row(
                Modifier
                    .widthIn(min = min(138f, layout.nameWidth).dp)
                    .height((HomeLayout.NAME_BAR + HomeLayout.NAME_LIP).dp)
                    .drawBehind {
                        val blue = hasProfile
                        drawKey(
                            size.width / 1.dp.toPx(), HomeLayout.NAME_BAR, sunk, Color(if (blue) 0xFF1466D8 else 0xFFFFD21F),
                            Color(if (blue) 0xFF0A3A86 else 0xFFB87700), HomeLayout.NAME_BAR / 2, HomeLayout.NAME_LIP, 2.5f, 0.35f,
                        )
                    }
                    .padding(start = 12.dp, end = 12.dp, bottom = HomeLayout.NAME_LIP.dp)
                    .graphicsLayer { translationY = sunk.dp.toPx() }
                    .clearAndSetSemantics {},
                horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally), verticalAlignment = Alignment.CenterVertically,
            ) {
                if (hasProfile) RankShield()
                Label(name, Type.label(14), color = if (hasProfile) Color.White else HomeInk, lines = 1)
            }
        }
    }
}

private val Falling = Easing { it * it }
private val Rising = Easing { 1 - (1 - it) * (1 - it) }

/** The same gold shield for everyone until there are ranks (#15). */
@Composable
private fun RankShield() = Canvas(Modifier.size(16.dp, 18.dp)) {
    val px = 1.dp.toPx()
    val shield = Path().apply {
        moveTo(8 * px, 1.5f * px)
        lineTo(14 * px, 3.5f * px)
        lineTo(14 * px, 8.5f * px)
        quadraticTo(14 * px, 13.5f * px, 8 * px, 16.5f * px)
        quadraticTo(2 * px, 13.5f * px, 2 * px, 8.5f * px)
        lineTo(2 * px, 3.5f * px)
        close()
    }
    drawPath(shield, Color(0xFFFFD21F))
    drawPath(shield, HomeInk, style = Stroke(2 * px, join = StrokeJoin.Round))
}

/** The player's avatar in a gold frame, or a + with no profile yet, when [name] is null. */
@Composable
private fun PlayerFace(name: String?, avatar: String?, size: Float) = Box(
    Modifier.size(size.dp).drawBehind {
        val px = 1.dp.toPx()
        val radius = this.size.width / 2
        val frame = Path().apply { addOval(Rect(center, radius - 2.5f * px)) }
        drawCircle(HomeInk)
        // The shine is what shows of a light circle above a lower one.
        drawPath(frame, if (name == null) Color.White else Color(0xFFFFE68F))
        clipPath(frame) { drawCircle(if (name == null) Color.White else Color(0xFFFFC71F), radius - 2.5f * px, center.copy(y = center.y + 2.5f * px)) }
        drawCircle(HomeInk, radius - 6.5f * px)
        // Under the picture: some have clear corners.
        drawCircle(if (name == null) Color.White else if (Avatar.known(avatar) == null) Color(0xFFFF8C1F) else Color(0xFFD9F6FF), radius - 9 * px)
    },
    contentAlignment = Alignment.Center,
) {
    val side = size - 18
    when {
        name == null -> Glyph(R.drawable.ic_add, (side * 0.75f).toInt(), HomeInk)
        // The first letter, on the colour of the player's own ball.
        Avatar.known(avatar) == null -> Label(name.trim().let { it.substring(0, it.offsetByCodePoints(0, if (it.isEmpty()) 0 else 1)) }, Type.label((side * 0.55f).toInt()), color = HomeInk, caps = true)
        else -> AvatarView(avatar, name, side.toInt())
    }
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

/** The orange key above Play. Says who's there: the team, which waits on that page, else friends online. */
@Composable
private fun FriendsKey(layout: HomeLayout) {
    val game = LocalGame.current
    val team = game.matchPart { it.teamSize }
    val player = game.together.player
    val online = if (player.needsProfile) 0 else player.friends.count { it.online == true }
    val title = "Play with Friends"
    val company = if (team > 0) "$team in team" else if (online > 0) "$online online" else null
    val label = if (team > 0) "$title, $team in your team" else if (online > 0) "$title, $online online" else title
    Box(Modifier.offset(layout.left.dp, layout.friendsTop.dp)) {
        OutlinedKey(
            { game.open(Screen.ARCADE) }, label, layout.right - layout.left, HomeLayout.FRIENDS_HEIGHT, Color(0xFFFF9433), Color(0xFFA84E00),
            radius = 20f, depth = 6f, shine = 0.4f,
        ) {
            Row(Modifier.padding(horizontal = 10.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
                Image(painterResource(R.drawable.ic_home_friends), null, Modifier.size(42.dp))
                Label(title, Type.display(16), Modifier.weight(1f, fill = false), HomeInk, shrinkTo = 0.7f, caps = true)
                if (company != null) Box(Modifier.height(24.dp).background(Color.White, CircleShape).padding(horizontal = 9.dp), Alignment.Center) {
                    Label(company, Type.label(13), color = HomeInk, lines = 1)
                }
            }
        }
    }
}

@Composable
private fun BottomKeys(layout: HomeLayout) {
    val game = LocalGame.current
    Row(Modifier.offset(layout.left.dp, layout.bottomTop.dp).width((layout.right - layout.left).dp), Arrangement.SpaceBetween) {
        HomeKey(
            "Map", R.drawable.ic_home_map, Color(0xFF2FB84F), Color(0xFF176B2B), { game.open(Screen.MAP) }, side = HomeLayout.BOTTOM_KEY,
        )
        PlayKey(layout.playWidth)
        HomeKey(
            "Arcade", R.drawable.ic_home_arcade, Color(0xFF7A3CF0), Color(0xFF45199C), game::startArcade, side = HomeLayout.BOTTOM_KEY,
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

/** The outline, shine and lip of a key, in dp. */
private fun DrawScope.drawKey(
    width: Float, height: Float, sunk: Float, fill: Color, edge: Color, radius: Float, depth: Float, line: Float, shine: Float,
) {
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
                .drawBehind { drawKey(width, height, sunk, fill, edge, radius, depth, line, shine) }
                .padding(bottom = depth.dp)
                .graphicsLayer { translationY = sunk.dp.toPx() }
                .clearAndSetSemantics {},
            contentAlignment = Alignment.Center, content = content,
        )
        if (name != null) Label(
            name, Type.label(12),
            Modifier.padding(top = 6.dp).height(14.dp).requiredWidth(width.dp).wrapContentWidth(unbounded = true).wrapContentHeight(unbounded = true)
                .clearAndSetSemantics {},
            LocalHomeColors.current.text, lines = 1,
        )
    }
}
