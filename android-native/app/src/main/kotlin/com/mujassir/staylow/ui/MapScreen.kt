package com.mujassir.staylow.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.animateScrollBy
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.GenericShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.PathMeasure
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.zIndex
import com.mujassir.staylow.MapPass
import com.mujassir.staylow.R
import com.mujassir.staylow.Screen
import com.mujassir.staylow.engine.HapticCue
import com.mujassir.staylow.engine.LevelMap
import com.mujassir.staylow.engine.MapLevel
import com.mujassir.staylow.engine.MapZone
import com.mujassir.staylow.game.Sprites
import com.mujassir.staylow.progression.MapProgress
import com.mujassir.staylow.progression.MapTitle
import kotlin.math.PI
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** Where everything on the map is, in dp from its top. */
object MapLayout {
    const val ROW = 96f
    const val HEADER = 150f
    const val FINALE = 420f

    fun zoneHeight(zone: MapZone) = HEADER + zone.levelCount * ROW
    private val tops = LevelMap.zones.runningFold(0f) { y, zone -> y + zoneHeight(zone) }

    /** The top of item [index]: a zone, or the finale after them. */
    fun top(index: Int) = tops[index]

    fun point(level: Int, width: Float): Offset {
        val zone = LevelMap.zone(LevelMap.zoneNumber(level))
        val y = top(zone.number - 1) + HEADER + (level - zone.levels.first + 0.5f) * ROW
        return Offset(width * (0.5f + 0.3f * sin(level * 1.15).toFloat()), y)
    }

    /** The end of the road after [level]: the next level, or the trophy. */
    fun next(level: Int, width: Float) = if (level < LevelMap.LEVEL_COUNT) point(level + 1, width) else Offset(width / 2, tops.last() + 40)

    /** [t] of the way along the road from [level]. */
    fun along(level: Int, t: Float, width: Float): Offset {
        val a = point(level, width)
        val b = next(level, width)
        val middle = (a.y + b.y) / 2
        val u = 1 - t
        val near = u * u * (u + 3 * t)
        val far = t * t * (t + 3 * u)
        return Offset(near * a.x + far * b.x, u * u * u * a.y + 3 * u * t * middle + t * t * t * b.y)
    }
}

/** What the pass animation is showing. */
private class MapShow(pass: MapPass?) {
    val passed = pass?.result?.level

    /** Where the ball is; null follows the current level. */
    var marker by mutableStateOf(passed)
    val hop = Animatable(0f)
    val stamp = Animatable(if (pass != null) 0.2f else 1f)
    val shake = Animatable(0f)

    /** Stars shown so far on the passed level; null shows what it has. */
    var stars by mutableStateOf(if (pass != null) 0 else null)
    var openedZone by mutableStateOf<MapZone?>(null)
}

@Composable
fun MapScreen(safe: SafeArea) {
    val game = LocalGame.current
    val map = game.progress.map
    val current = remember(map) { map.currentLevel }
    val pass = remember { game.mapPass }
    val show = remember { MapShow(pass) }
    var card by remember { mutableStateOf<Int?>(null) }
    var title by remember { mutableStateOf<MapTitle?>(null) }
    val scope = rememberCoroutineScope()

    Column(Modifier.fillMaxSize().padding(top = safe.top.dp)) {
        TopBar(map)
        BoxWithConstraints(Modifier.weight(1f).fillMaxWidth()) {
            val width = maxWidth.value
            val density = LocalDensity.current.density
            val viewport = maxHeight.value
            fun target(level: Int): Pair<Int, Int> {
                val zone = LevelMap.zoneNumber(level) - 1
                return zone to ((MapLayout.point(level, width).y - MapLayout.top(zone) - viewport / 2) * density).toInt()
            }
            val start = remember { target(show.passed ?: current) }
            val list = rememberLazyListState(start.first, max(0, start.second))
            suspend fun scroll(y: Float, millis: Int) = list.scrollTo((y - viewport / 2) * density, density, millis)

            LaunchedEffect(Unit) {
                // The list can't start above an item's top, so a zone's first levels need one more push.
                if (start.second < 0) list.scrollToItem(start.first, start.second)
                if (pass == null) return@LaunchedEffect
                game.mapPass = null
                playPass(
                    pass, current, show, game.reduceMotion, game.haptics::play,
                    follow = { millis -> scroll(MapLayout.point(current, width).y, millis) },
                    toFinale = { millis -> scroll(MapLayout.top(LevelMap.zones.size) + MapLayout.FINALE / 2, millis) },
                    openCard = { card = it },
                    crown = { title = it },
                )
            }

            val markerLevel = show.marker ?: current
            LazyColumn(state = list) {
                items(LevelMap.zones.size, key = { it }, contentType = { "zone" }) { i ->
                    val zone = LevelMap.zones[i]
                    ZoneView(
                        zone, map, current, markerLevel, show, width,
                        // The ball can hop over the edge into the next zone.
                        Modifier.zIndex(if (LevelMap.zoneNumber(markerLevel) == zone.number) 1f else 0f),
                    ) { card = it }
                }
                item(key = "finale") { Finale(map, Modifier.fillMaxWidth().height(MapLayout.FINALE.dp)) }
            }

            Box(Modifier.align(Alignment.TopCenter).padding(top = 16.dp)) {
                androidx.compose.animation.AnimatedVisibility(
                    show.openedZone != null,
                    enter = slideInVertically(swing(0.4f, 0.75f)) { -it * 2 } + fadeIn(),
                    exit = slideOutVertically(tween(300)) { -it * 2 } + fadeOut(tween(300)),
                ) {
                    val zone = remember { show.openedZone }
                    if (zone != null) ZoneOpened(zone)
                }
            }
            IconKey(
                R.drawable.ic_my_location, "Go to current level",
                { scope.launch { scroll(MapLayout.point(current, width).y, 400) } },
                Modifier.align(Alignment.BottomEnd).padding(end = 16.dp, bottom = (16 + safe.bottom).dp),
            )
            // Hearts only matter from Zone 2.
            if (map.isZoneOpen(2)) HeartsBadge(Modifier.align(Alignment.BottomStart).padding(start = 16.dp, bottom = (16 + safe.bottom).dp))
        }
    }

    AnimatedVisibility(card != null, enter = fadeIn(tween(200)), exit = fadeOut(tween(200))) {
        val shown = remember { card } ?: return@AnimatedVisibility
        BackHandler { card = null }
        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.BottomCenter) {
            Dim(0.45f, { card = null })
            Box(
                Modifier
                    .animateEnterExit(slideInVertically(swing(0.3f, 0.85f)) { it }, slideOutVertically(tween(200)) { it })
                    .padding(start = 14.dp, end = 14.dp, top = (safe.top + 12).dp, bottom = (12 + safe.bottom).dp),
            ) {
                LevelCard(LevelMap.level(shown), map, onStart = { card = null; game.startLevel(shown) }, onClose = { card = null })
            }
        }
    }
    AnimatedVisibility(title != null, enter = fadeIn(tween(250)), exit = fadeOut(tween(250))) {
        val shown = remember { title } ?: return@AnimatedVisibility
        BackHandler { title = null }
        TitleCard(shown) { title = null }
    }
    if (game.outOfHearts) {
        OutOfHearts(onClose = { game.outOfHearts = false }, onArcade = game::startArcade)
    }
}

/** Scrolls so that [px] from the top of the map is the top of the screen. */
private suspend fun LazyListState.scrollTo(px: Float, density: Float, millis: Int) {
    val now = MapLayout.top(firstVisibleItemIndex) * density + firstVisibleItemScrollOffset
    animateScrollBy(px - now, tween(millis, easing = EaseInOut))
}

/** The tick and stars land, then the ball walks on to the next level with the map following it. */
private suspend fun playPass(
    pass: MapPass, next: Int, show: MapShow, still: Boolean, haptic: (HapticCue) -> Unit,
    follow: suspend (Int) -> Unit, toFinale: suspend (Int) -> Unit, openCard: (Int) -> Unit, crown: (MapTitle) -> Unit,
) = kotlinx.coroutines.coroutineScope {
    val result = pass.result
    // A replay leaves the ball where it is.
    val travels = result.firstPass && next == result.level + 1
    if (still) {
        show.marker = null
        show.stars = null
        show.stamp.snapTo(1f)
        if (pass.title != null) {
            toFinale(1)
            crown(pass.title)
        } else {
            follow(1)
            if (pass.opensNext) openCard(next)
        }
        return@coroutineScope
    }
    if (!travels) show.marker = null
    launch { show.stamp.animateTo(1f, swing(0.3f, 0.5f)) }
    haptic(HapticCue.LAND)
    for (star in 1..result.stars) {
        delay(240)
        show.stars = star
        haptic(HapticCue.RING)
    }
    delay(300)
    show.stars = null
    if (travels) {
        launch { follow(800) }
        show.hop.animateTo(1f, tween(800, easing = EaseInOut))
        show.marker = null
        show.hop.snapTo(0f)
        haptic(HapticCue.LAND)
        if (LevelMap.isBoss(next)) launch { show.shake.animateTo(1f, tween(400, easing = LinearEasing)) }
    }
    result.unlockedZone?.let {
        show.openedZone = LevelMap.zone(it)
        haptic(HapticCue.CELEBRATE)
        delay(1_400)
        show.openedZone = null
    }
    if (pass.title != null) {
        delay(300)
        toFinale(1_200)
        delay(100)
        haptic(HapticCue.CELEBRATE)
        crown(pass.title)
    } else if (pass.opensNext) {
        openCard(next)
    }
}

@Composable
private fun TopBar(map: MapProgress) {
    val game = LocalGame.current
    Box(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp), contentAlignment = Alignment.Center) {
        IconKey(R.drawable.ic_chevron_left, "Back", { game.open(Screen.HOME) }, Modifier.align(Alignment.CenterStart))
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Label("Map", Type.display(20), Modifier.semantics { heading() }, caps = true)
            Label("${map.levelsPassed} / ${LevelMap.LEVEL_COUNT} passed", Type.label(12), color = Ink.softText)
        }
        Row(
            Modifier
                .align(Alignment.CenterEnd)
                .background(Ink.key, CircleShape)
                .heightIn(min = 36.dp)
                .padding(horizontal = 10.dp)
                .clearAndSetSemantics { contentDescription = "${map.totalStars} of ${LevelMap.MAX_STARS} stars" },
            horizontalArrangement = Arrangement.spacedBy(3.dp), verticalAlignment = Alignment.CenterVertically,
        ) {
            Glyph(R.drawable.ic_star, 18, Ink.gold)
            Label("${map.totalStars} / ${LevelMap.MAX_STARS}", Type.label(14), color = Ink.gold)
        }
    }
}

@Composable
private fun ZoneOpened(zone: MapZone) = Column(
    Modifier.background(Ink.accent, CircleShape).padding(horizontal = 26.dp, vertical = 12.dp), horizontalAlignment = Alignment.CenterHorizontally,
) {
    Label("Zone ${zone.number} unlocked!", Type.display(18), color = Ink.onAccent, caps = true)
    Label(zone.name, Type.label(14), color = Ink.onAccent.copy(alpha = 0.8f))
}

// MARK: - A zone

private val RoadGold = Color(1f, .78f, .20f)

@Composable
private fun ZoneView(
    zone: MapZone, map: MapProgress, current: Int, marker: Int, show: MapShow, width: Float, modifier: Modifier, onTap: (Int) -> Unit,
) {
    val height = MapLayout.zoneHeight(zone)
    val top = MapLayout.top(zone.number - 1)
    val open = remember(map) { map.isZoneOpen(zone.number) }
    val scenery = rememberScenery(zone.number)
    val finished = map.title != null
    Box(modifier.fillMaxWidth().height(height.dp)) {
        Box(
            Modifier.fillMaxSize().drawWithCache {
                val look = zoneLook(zone.number)
                val sky = Brush.verticalGradient(listOf(look.top, look.bottom))
                val back = hills(size, 70.dp.toPx(), 3, zone.number.toDouble())
                val front = hills(size, 50.dp.toPx(), 2, zone.number * 2.1)
                fun Path.road(from: Int, to: Int) {
                    val a = MapLayout.point(from, width)
                    moveTo(a.x.dp.toPx(), (a.y - top).dp.toPx())
                    for (level in from until to) {
                        val p = MapLayout.point(level, width)
                        val q = MapLayout.next(level, width)
                        val middle = ((p.y + q.y) / 2 - top).dp.toPx()
                        cubicTo(p.x.dp.toPx(), middle, q.x.dp.toPx(), middle, q.x.dp.toPx(), (q.y - top).dp.toPx())
                    }
                }
                // From the level before this zone to the one after it, so neighbouring zones carry on where this stops.
                val first = max(1, zone.levels.first - 1)
                val last = zone.levels.last + 1
                val road = Path().apply { road(first, last) }
                val walkedTo = if (finished) last else min(last, marker)
                val walked = Path().apply { if (walkedTo > first) road(first, walkedTo) }
                val ahead = PathMeasure().apply {
                    if (marker in first until last) setPath(Path().apply { road(marker, marker + 1) }, false)
                }
                val stretch = Path()
                fun line(width: Int, on: Int = 0, off: Int = 0) = Stroke(
                    width.dp.toPx(), cap = StrokeCap.Round,
                    pathEffect = if (on > 0) PathEffect.dashPathEffect(floatArrayOf(on.dp.toPx(), off.dp.toPx())) else null,
                )
                val edge = line(30)
                val surface = line(22)
                val trail = line(5, 3, 12)
                val gold = line(14)
                val shine = line(4, 10, 14)
                onDrawBehind {
                    drawRect(sky)
                    scenery.draw(
                        this, zone.levelCount + 2, MapLayout.HEADER.dp.toPx(), size.height - 50.dp.toPx(), 0.04f, 0.86f, 0.1f, 26.dp.toPx(), 22.dp.toPx(), 0.85f,
                    )
                    drawPath(back, look.ground.copy(alpha = 0.55f))
                    drawPath(front, look.ground)
                    clipRect {
                        drawPath(road, Color.Black.copy(alpha = 0.16f), style = edge)
                        drawPath(road, Color(1f, .96f, .86f), style = surface)
                        drawPath(road, Color(.80f, .72f, .56f), style = trail)
                        drawPath(walked, RoadGold, style = gold)
                        drawPath(walked, Color.White.copy(alpha = 0.45f), style = shine)
                        val hop = show.hop.value
                        if (hop > 0) {
                            stretch.rewind()
                            ahead.getSegment(0f, ahead.length * hop, stretch, true)
                            drawPath(stretch, RoadGold, style = gold)
                        }
                    }
                }
            },
        )
        Banner(zone, map, open, Modifier.align(Alignment.TopCenter).padding(top = 26.dp, start = 20.dp, end = 20.dp))
        for (n in zone.levels) {
            val p = MapLayout.point(n, width)
            val unlocked = open && (n == zone.levels.first || map.passed(n - 1))
            LevelNode(
                LevelMap.level(n), map.passed(n), map.stars(n), unlocked, isCurrent = n == current && unlocked && !map.passed(n),
                show.takeIf { it.passed == n }, show.shake::value, { onTap(n) },
                Modifier.offset((p.x - NODE_BOX / 2).dp, (p.y - top - NODE_BOX / 2).dp),
            )
        }
        if (!open) Fog(Modifier.padding(top = MapLayout.HEADER.dp).fillMaxSize())
        if (LevelMap.zoneNumber(marker) == zone.number) Marker(marker, show.hop::value, width, top)
    }
}

private const val NODE_BOX = 80f

@Composable
private fun Fog(modifier: Modifier) {
    val cloud = painterResource(R.drawable.ic_cloud)
    Box(
        modifier.drawBehind {
            drawRect(Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.7f), Color.White.copy(alpha = 0.45f))))
            val white = ColorFilter.tint(Color.White)
            clipRect {
                for (i in 0 until (size.height / 90.dp.toPx()).toInt()) {
                    icon(cloud, size.width * (i * 37 % 10) / 10, (i * 90 + 40).dp.toPx(), (72 + i * 23 % 50).dp.toPx(), white, 0.85f)
                }
            }
        },
    )
}

private val RibbonShape = GenericShape { size, _ ->
    val notch = size.height * 0.27f
    lineTo(size.width, 0f)
    lineTo(size.width - notch, size.height / 2)
    lineTo(size.width, size.height)
    lineTo(0f, size.height)
    lineTo(notch, size.height / 2)
    close()
}

@Composable
private fun Banner(zone: MapZone, map: MapProgress, open: Boolean, modifier: Modifier) = Column(
    modifier.semantics(mergeDescendants = true) { heading() }, horizontalAlignment = Alignment.CenterHorizontally,
) {
    val color = if (open) zoneLook(zone.number).ribbon else Color(.45f, .45f, .45f)
    Box(Modifier.zIndex(1f)) {
        Box(Modifier.matchParentSize().offset(y = 4.dp).background(Color.Black.copy(alpha = 0.25f), RibbonShape))
        Row(
            Modifier.background(color, RibbonShape).padding(horizontal = 24.dp, vertical = 9.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically,
        ) {
            Glyph(if (open) R.drawable.ic_flag else R.drawable.ic_lock, 18, Color.White)
            Label("Zone ${zone.number} · ${zone.name}", Type.display(17), Modifier.weight(1f, fill = false), Color.White, shrinkTo = 0.7f, caps = true)
        }
    }
    Column(
        Modifier.offset(y = (-4).dp).widthIn(max = 280.dp).background(Ink.key, RoundedCornerShape(14.dp)).padding(start = 16.dp, end = 16.dp, top = 11.dp, bottom = 8.dp),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(3.dp),
    ) {
        StarText(zoneNote(zone, map, open), Type.label(12), Ink.text)
        Row(
            Modifier.clearAndSetSemantics { contentDescription = "${map.zoneStars(zone)} of ${zone.maxStars} stars" },
            horizontalArrangement = Arrangement.spacedBy(3.dp), verticalAlignment = Alignment.CenterVertically,
        ) {
            Glyph(R.drawable.ic_star, 16, Ink.gold)
            Label("${map.zoneStars(zone)} / ${zone.maxStars}", Type.label(13), color = Ink.gold)
        }
    }
}

internal fun zoneNote(zone: MapZone, map: MapProgress, open: Boolean): String {
    if (!open) {
        val before = LevelMap.zone(zone.number - 1)
        val have = map.zoneStars(before)
        val need = zone.starsToEnter
        return if (map.zonePassed(before)) "Needs ★ $need from Zone ${before.number}: ${max(0, need - have)} more to go"
        else "Pass every level of Zone ${before.number}, and earn ★ $need there ($have so far)"
    }
    val hurdle = zone.hurdle
    return when {
        hurdle != null -> "New at level ${zone.levels.first + 4}: ${hurdle.title}"
        zone.number == 10 -> "Every boss again: faster, with more bars"
        else -> "Learn the ropes. No bosses here."
    }
}

@Composable
private fun LevelNode(
    level: MapLevel, passed: Boolean, earned: Int, unlocked: Boolean, isCurrent: Boolean, show: MapShow?, shake: () -> Float,
    onTap: () -> Unit, modifier: Modifier,
) {
    val boss = level.isBoss
    val (face, side) = when {
        boss && passed -> Color(.95f, .35f, .30f) to Color(.62f, .16f, .14f)
        boss && unlocked -> Color(.98f, .30f, .25f) to Color(.60f, .12f, .10f)
        boss -> Color(.62f, .52f, .56f) to Color(.40f, .32f, .36f)
        passed -> Color(.32f, .80f, .32f) to Color(.16f, .50f, .16f)
        isCurrent -> Color(1f, .78f, .16f) to Color(.78f, .50f, 0f)
        else -> Color(.86f, .86f, .90f) to Color(.60f, .60f, .68f)
    }
    val stars = show?.stars ?: earned
    val spoken = (if (boss) "Boss, level ${level.number}" else "Level ${level.number}") + when {
        passed -> ", passed, $stars of 3 stars"
        isCurrent -> ", next to play"
        !unlocked -> ", locked"
        else -> ""
    }
    val source = remember { MutableInteractionSource() }
    val pressed by source.collectIsPressedAsState()
    val down by animateFloatAsState(if (pressed) 1f else 0f, swing(0.2f, 0.6f), label = "node")
    val pulse = if (isCurrent && !LocalGame.current.reduceMotion) {
        rememberInfiniteTransition(label = "node").animateFloat(0f, 1f, infiniteRepeatable(tween(900, easing = EaseInOut), RepeatMode.Reverse), label = "node")
    } else {
        null
    }
    Box(
        modifier
            .size(NODE_BOX.dp)
            .graphicsLayer {
                scaleX = 1 - 0.08f * down
                scaleY = scaleX
                translationY = 3.dp.toPx() * down
                if (isCurrent && boss) translationX = 6.dp.toPx() * sin(shake() * PI * 6).toFloat()
            }
            .press(source, action = onTap)
            .clearAndSetSemantics { contentDescription = spoken }
            .drawWithCache {
                val wide = (if (boss) 70 else 52).dp.toPx()
                val tall = if (boss) wide * 0.9f else wide
                val box = Rect(Offset((size.width - wide) / 2, (size.height - tall) / 2), Size(wide, tall))
                fun shape(dy: Float, grow: Float = 0f) = Path().apply {
                    val r = box.translate(0f, dy).inflate(grow)
                    if (!boss) addOval(r) else {
                        val round = CornerRadius(wide / 2 + grow)
                        val foot = CornerRadius(12.dp.toPx() + grow)
                        addRoundRect(RoundRect(r, round, round, foot, foot))
                    }
                }
                val lip = shape(6.dp.toPx())
                val shadow = shape(10.dp.toPx(), 2.dp.toPx())
                val top = shape(0f)
                // Over white first, as the face lets a little light through at its top.
                val fill = Brush.verticalGradient(listOf(androidx.compose.ui.graphics.lerp(face, Color.White, 0.15f), face), box.top, box.bottom)
                onDrawBehind {
                    if (isCurrent) {
                        val p = pulse?.value ?: 0f
                        drawCircle(
                            Color.White.copy(alpha = 0.9f - 0.8f * p), (wide + 18.dp.toPx()) / 2 * (0.95f + 0.2f * p), style = Stroke(4.dp.toPx()),
                        )
                    }
                    drawPath(shadow, Color.Black.copy(alpha = 0.13f))
                    drawPath(lip, side)
                    drawPath(top, fill)
                    drawPath(top, Color.White.copy(alpha = 0.7f), style = Stroke(3.dp.toPx()))
                    drawOval(
                        Color.White.copy(alpha = 0.35f), Offset(size.width / 2 - wide * 0.275f, box.top + wide * 0.1f), Size(wide * 0.55f, wide * 0.18f),
                    )
                }
            },
        contentAlignment = Alignment.Center,
    ) {
        when {
            passed -> Glyph(
                R.drawable.ic_check, if (boss) 38 else 32, Color.White,
                Modifier.graphicsLayer { val s = show?.stamp?.value ?: 1f; scaleX = s; scaleY = s },
            )
            !unlocked -> Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Glyph(R.drawable.ic_lock, 14, Color.White.copy(alpha = 0.9f))
                Label("${level.number}", Type.display(if (boss) 16 else 14), color = Color.White.copy(alpha = 0.9f), lines = 1)
            }
            else -> Column(horizontalAlignment = Alignment.CenterHorizontally) {
                BlockText("${level.number}", if (boss) 22 else 20, Color.White, Color.Black.copy(alpha = 0.3f), 2)
                if (boss) Label("BOSS", Type.label(10), color = Color.White, lines = 1)
            }
        }
        if (boss && !passed) Glyph(R.drawable.ic_crown, 26, Color(1f, .82f, .2f), Modifier.align(Alignment.TopCenter).offset(y = (-9).dp))
        if (passed) {
            Row(
                Modifier.align(Alignment.TopCenter).offset(y = if (boss) (-13).dp else (-7).dp), verticalAlignment = Alignment.Bottom,
            ) { for (i in 0..2) ArcStar(i, i < stars, grown = show?.stars == i + 1) }
        }
    }
}

@Composable
private fun ArcStar(i: Int, lit: Boolean, grown: Boolean) {
    val scale by animateFloatAsState(if (grown) 1.6f else 1f, swing(0.25f, 0.55f), label = "star")
    val size = if (i == 1) 23 else 18
    Box(
        Modifier.offset(y = if (i == 1) (-5).dp else 0.dp).graphicsLayer { rotationZ = (i - 1) * 18f; scaleX = scale; scaleY = scale },
        contentAlignment = Alignment.Center,
    ) {
        if (lit) Glyph(R.drawable.ic_star, size + 3, Color(.75f, .45f, 0f))
        Glyph(R.drawable.ic_star, size - if (lit) 2 else 0, if (lit) Color(1f, .82f, .15f) else Color.Black.copy(alpha = 0.25f))
    }
}

/** The player's ball, bouncing over its level. */
@Composable
private fun Marker(level: Int, hop: () -> Float, width: Float, top: Float) {
    val up = if (LocalGame.current.reduceMotion) null else {
        rememberInfiniteTransition(label = "ball").animateFloat(0f, 1f, infiniteRepeatable(tween(450, easing = EaseInOut), RepeatMode.Reverse), label = "ball")
    }
    val ball = remember { Sprites.ball.asImageBitmap() }
    Box(
        Modifier.fillMaxSize().drawBehind {
            val t = hop()
            val p = MapLayout.along(level, t, width)
            fun lift(n: Int) = if (LevelMap.isBoss(n)) 58f else 48f
            val lift = lift(level) + (lift(level + 1) - lift(level)) * t + 26 * sin(t * PI).toFloat()
            val rise = up?.value ?: 0f
            translate(p.x.dp.toPx(), (p.y - top - lift).dp.toPx()) {
                val shadow = Size((22 - 8 * rise).dp.toPx(), 6.dp.toPx())
                drawOval(Color.Black.copy(alpha = 0.22f), Offset(-shadow.width / 2, 15.dp.toPx()), shadow)
                val side = 30.dp.roundToPx()
                translate(top = -10.dp.toPx() * rise) {
                    drawImage(
                        ball, dstOffset = androidx.compose.ui.unit.IntOffset(-side / 2, -side / 2), dstSize = androidx.compose.ui.unit.IntSize(side, side),
                        filterQuality = androidx.compose.ui.graphics.FilterQuality.Medium,
                    )
                }
            }
        },
    )
}

// MARK: - The end of the road

private val TrophyGold = Color(1f, .8f, .2f)

@Composable
private fun Trophy(size: Int, title: MapTitle?) = Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy((-10).dp)) {
    if (title == MapTitle.LEGEND) Glyph(R.drawable.ic_crown, size * 2 / 5, TrophyGold)
    Box(contentAlignment = Alignment.Center) {
        Glyph(R.drawable.ic_trophy, size, Color.Black.copy(alpha = 0.35f), Modifier.offset(y = 4.dp))
        Glyph(R.drawable.ic_trophy, size, if (title == null) Color(.6f, .6f, .6f) else TrophyGold)
        if (title == null) Glyph(R.drawable.ic_lock, size / 4, Color.White.copy(alpha = 0.9f), Modifier.offset(y = (-size / 8).dp))
    }
}

private fun headline(title: MapTitle?) = when (title) {
    MapTitle.LEGEND -> "You are a Legend!"
    MapTitle.CHAMPION -> "You are the Champion!"
    null -> "The Champion’s Trophy"
}

@Composable
private fun Finale(map: MapProgress, modifier: Modifier) {
    val title = map.title
    val star = painterResource(R.drawable.ic_star)
    val glow = if (title == null || LocalGame.current.reduceMotion) null else {
        rememberInfiniteTransition(label = "glow").animateFloat(0.92f, 1.12f, infiniteRepeatable(tween(1_400, easing = EaseInOut), RepeatMode.Reverse), label = "glow")
    }
    Column(
        modifier
            .drawBehind {
                drawRect(
                    Brush.verticalGradient(
                        if (title == MapTitle.LEGEND) listOf(Color(.16f, .08f, .3f), Color(.42f, .2f, .5f)) else listOf(Color(.12f, .1f, .24f), Color(.26f, .2f, .42f)),
                    ),
                )
                val tint = ColorFilter.tint(Color(1f, .92f, .6f))
                for (i in 0 until 14) {
                    val x = size.width * ((sin(i * 53 + 7.0) + 1) / 2 * 0.9 + 0.05).toFloat()
                    icon(star, x, (20 + i * 97 % 360).dp.toPx(), (10 + i * 5 % 10).dp.toPx(), tint, if (title == null) 0.35f else 0.8f)
                }
                if (title != null) {
                    val center = Offset(size.width / 2, 103.dp.toPx())
                    val radius = 95.dp.toPx() * (glow?.value ?: 1f)
                    drawCircle(Brush.radialGradient(listOf(TrophyGold.copy(alpha = 0.55f), Color.Transparent), center, radius), radius, center)
                }
            }
            .padding(top = 18.dp)
            .semantics(mergeDescendants = true) {},
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Box(Modifier.height(170.dp), contentAlignment = Alignment.Center) { Trophy(110, title) }
        Column(
            Modifier.padding(top = 40.dp).widthIn(max = 300.dp).background(Ink.key, RoundedCornerShape(16.dp)).padding(horizontal = 18.dp, vertical = 14.dp),
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            Label(headline(title), Type.display(20), color = if (title == null) Ink.text else Ink.gold, caps = true)
            val detail = when (title) {
                MapTitle.LEGEND -> "Every level, every star. Nobody plays it better."
                MapTitle.CHAMPION -> "Every level passed. Earn all ${LevelMap.MAX_STARS} ★ to become a Legend."
                null -> "Pass all ${LevelMap.LEVEL_COUNT} levels to become the Champion."
            }
            StarText(detail, Type.label(13), Ink.softText)
            Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                for ((icon, text) in listOf(
                    R.drawable.ic_sports_score to "${map.levelsPassed} / ${LevelMap.LEVEL_COUNT}", R.drawable.ic_star to "${map.totalStars} / ${LevelMap.MAX_STARS}",
                )) Row(horizontalArrangement = Arrangement.spacedBy(3.dp), verticalAlignment = Alignment.CenterVertically) {
                    Glyph(icon, 17, Ink.gold)
                    Label(text, Type.label(13), color = Ink.gold)
                }
            }
        }
    }
}

@Composable
private fun TitleCard(title: MapTitle, onClose: () -> Unit) = Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
    val entry = remember { Animatable(0.6f) }
    LaunchedEffect(Unit) { entry.animateTo(1f, swing(0.45f, 0.7f)) }
    Dim(0.55f, onTap = null)
    Panel(
        Modifier.padding(horizontal = 24.dp).widthIn(max = 380.dp).graphicsLayer { scaleX = entry.value; scaleY = entry.value },
        stroke = TrophyGold, padding = PaddingValues(22.dp), spacing = 14,
    ) {
        Box(
            Modifier.size(160.dp).drawBehind { drawCircle(Brush.radialGradient(listOf(TrophyGold.copy(alpha = 0.5f), Color.Transparent))) },
            contentAlignment = Alignment.Center,
        ) { Trophy(96, title) }
        Label(headline(title), Type.display(24), Modifier.semantics { heading() }, Ink.gold, caps = true)
        StarText(
            if (title == MapTitle.LEGEND) "All ${LevelMap.LEVEL_COUNT} levels with all ${LevelMap.MAX_STARS} ★. Nobody plays it better."
            else "You passed all ${LevelMap.LEVEL_COUNT} levels. Earn all ${LevelMap.MAX_STARS} ★ to become a Legend.",
            Type.text(15, androidx.compose.ui.text.font.FontWeight.SemiBold), Ink.softText,
        )
        MenuButton("Continue", onClose, primary = true)
    }
}
