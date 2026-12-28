package com.mujassir.staylow.ui

import androidx.activity.compose.BackHandler
import androidx.annotation.DrawableRes
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.inset
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.R
import com.mujassir.staylow.Screen
import com.mujassir.staylow.engine.HapticCue
import com.mujassir.staylow.progression.AutoBurstPack
import com.mujassir.staylow.progression.AutoBurstPass
import com.mujassir.staylow.progression.Doubler
import com.mujassir.staylow.progression.Economy
import com.mujassir.staylow.progression.HeadStart
import com.mujassir.staylow.progression.Look
import com.mujassir.staylow.progression.LookKind
import com.mujassir.staylow.progression.ShopState
import com.mujassir.staylow.progression.TimePass

private const val IN_INVENTORY = "Find it in Inventory."
private const val AUTO_BURST_TEXT =
    "When the ball would die and Burst is full, Burst fires by itself. Each time uses a save, or buy an hour: one save in every run, or unlimited."

/** Something about to be bought; [buy] pays and hands it over. */
private class Purchase(val name: String, val gems: Int, val where: String = IN_INVENTORY, val buy: () -> Boolean)

/** What stands on the stall. Tapping one opens its prices. */
private enum class Ware(val title: String, @param:DrawableRes val icon: Int, val prices: List<Int>, val doubler: Doubler? = null, val look: LookKind? = null) {
    AUTO_BURST("Auto Burst", R.drawable.ic_menu_burst, AutoBurstPack.all.map { it.gems } + AutoBurstPass.entries.map { it.gems }),
    HEAD_START("Head start", R.drawable.ic_menu_head, HeadStart.entries.map { it.gems }),
    DOUBLE_SPEED("2× Speed", R.drawable.ic_menu_speed, listOf(ShopState.DOUBLE_SPEED_GEMS)),
    RINGS(Doubler.RINGS.title, R.drawable.ic_home_ring, Doubler.RINGS.packs.map { it.gems }, Doubler.RINGS),
    GEMS(Doubler.GEMS.title, R.drawable.ic_home_gem, Doubler.GEMS.packs.map { it.gems }, Doubler.GEMS),
    BURST(LookKind.BURST.title, R.drawable.ic_menu_effects, LookKind.BURST.passes.map { it.gems }, look = LookKind.BURST),
    LANDING(LookKind.LANDING.title, R.drawable.ic_menu_landing, LookKind.LANDING.passes.map { it.gems }, look = LookKind.LANDING),
    BAR(LookKind.BAR.title, R.drawable.ic_menu_bars, LookKind.BAR.passes.map { it.gems }, look = LookKind.BAR);

    val price: String get() = if (prices.size > 1) "from ${prices.min()}" else "${prices[0]}"
}

private val cheapest = Ware.entries.filter { it != Ware.DOUBLE_SPEED }.minOf { it.prices.min() }

@Composable
fun ShopPage(safe: SafeArea) {
    val game = LocalGame.current
    var opened by remember { mutableStateOf<Ware?>(null) }
    var asking by remember { mutableStateOf<Purchase?>(null) }
    Page("Shop", safe, tint = TitleTint.PINK, corner = { BankPills() }) {
        if (game.progress.gems < cheapest) {
            RaisedKey({ game.open(Screen.FORGE) }, Modifier.fillMaxWidth().heightIn(min = 49.dp), KeyColor.friends.first, KeyColor.friends.second, radius = 15) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    MenuIcon(R.drawable.ic_menu_flame, 26)
                    Label("Get gems in the Forge", Type.label(15))
                }
            }
        }
        Stall { opened = it }
    }
    // Kept while the sheet slides away.
    val last = remember { arrayOfNulls<Ware>(1) }
    opened?.let { last[0] = it }
    PriceSheet(opened != null, safe, { opened = null }) { last[0]?.let { Prices(it) { asked -> asking = asked } } }
    asking?.let { purchase ->
        BackHandler { asking = null }
        val gems = game.progress.gems
        Question(
            "Buy ${purchase.name}?", "You have ${count(gems, "gem")}. ${number(gems - purchase.gems)} left after buying. ${purchase.where}",
            "Buy for ${count(purchase.gems, "gem")}",
            onConfirm = {
                if (purchase.buy()) game.haptics.play(HapticCue.BURST)
                asking = null
            },
            onCancel = { asking = null },
        )
    }
}

// MARK: - The stall

private const val AWNING = 62
private const val STRIPES = 9

@Composable
private fun Stall(onOpen: (Ware) -> Unit) = Box(Modifier.fillMaxWidth()) {
    val wall = if (ink === MenuNight) ink.card else Color(0xFFFFF1D8)
    val foot = if (ink === MenuNight) ink.cardEdge else Color(0xFF9C6532)
    val rim = ink.rim
    Column(
        Modifier.padding(start = 8.dp, end = 8.dp, top = 20.dp).fillMaxWidth().menuBox(wall, foot, 18, 5, 0f, rim = rim).padding(start = 3.dp, end = 3.dp, top = 40.dp, bottom = 8.dp),
    ) {
        ShelfTitle("Power")
        Shelf(Ware.AUTO_BURST, Ware.HEAD_START, Ware.DOUBLE_SPEED, onOpen = onOpen)
        Shelf(Ware.RINGS, Ware.GEMS, onOpen = onOpen)
        ShelfTitle("Looks")
        Shelf(Ware.BURST, Ware.LANDING, Ware.BAR, isLast = true, onOpen = onOpen)
    }
    // Pink and white stripes with round ends, hanging from a rail.
    Spacer(
        Modifier.fillMaxWidth().height(AWNING.dp).drawBehind {
            val px = 1.dp.toPx()
            val side = 5 * px
            val rail = 7 * px
            val width = (size.width - 4 * px) / STRIPES
            fun stripe(i: Int, y: Float) = Path().apply {
                val round = CornerRadius(width / 2)
                addRoundRect(RoundRect(Rect(Offset(2 * px + i * width, rail + y), Size(width, size.height - rail - side)), bottomLeft = round, bottomRight = round))
            }
            for (i in 0 until STRIPES) {
                val pink = i % 2 == 0
                drawPath(stripe(i, side), Color(if (pink) 0xFFB5307C else 0xFFBFC8DD))
                val face = if (pink) listOf(Color(0xFFF27BBB), Color(0xFFE64A9F)) else listOf(Color(0xFFE9EDF7), Color.White)
                drawPath(stripe(i, 0f), Brush.verticalGradient(face, rail, size.height * 0.6f))
            }
            menuBox(Color(0xFFEE62AE), Color(0xFFA82A70), 7f, 3f, 0.4f, size = Size(size.width, 16 * px), isKey = true)
        },
    )
}

@Composable
private fun ShelfTitle(text: String) = Label(
    text, Type.display(16), Modifier.fillMaxWidth().padding(start = 14.dp, end = 14.dp, top = 12.dp).semantics { heading() }, align = TextAlign.Start,
)

@Composable
private fun Shelf(vararg wares: Ware, isLast: Boolean = false, onOpen: (Ware) -> Unit) = Column {
    Row(Modifier.fillMaxWidth().padding(12.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        for (ware in wares) WareKey(ware, Modifier.weight(1f)) { onOpen(ware) }
    }
    // The plank, a little wider than the stall.
    if (!isLast) Spacer(
        Modifier.fillMaxWidth().height(17.dp).drawBehind {
            val out = 9.dp.toPx()
            menuBox(
                Color(0xFFC98A4E), Color(0xFF7C4718), 5f, 4f, 0.35f,
                topLeft = Offset(-out, 1.dp.toPx()), size = Size(size.width + 2 * out, 15.dp.toPx()), rim = Color(0xFFF3D3A8),
            )
        },
    )
}

@Composable
private fun WareKey(ware: Ware, modifier: Modifier, onOpen: () -> Unit) {
    val game = LocalGame.current
    val owned = ware == Ware.DOUBLE_SPEED && game.progress.shop.ownsDoubleSpeed
    val locked = ware == Ware.DOUBLE_SPEED && !owned && !game.profile.canUnlockDoubleSpeed
    val source = remember { MutableInteractionSource() }
    val pressed by source.collectIsPressedAsState()
    val scale by animateFloatAsState(if (pressed) 0.95f else 1f, tween(100), label = "ware")
    val level = "evel ${ShopState.DOUBLE_SPEED_LEVEL}"
    Column(
        modifier.graphicsLayer { scaleX = scale; scaleY = scale }.press(source, action = onOpen).clearAndSetSemantics {
            contentDescription = "${ware.title}, ${if (owned) "unlocked" else if (locked) "opens at l$level" else "${ware.price} gems"}"
            role = Role.Button
            onClick("Open its prices") { onOpen(); true }
        },
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(7.dp),
    ) {
        val isNight = ink === MenuNight
        Row(
            Modifier.widthIn(min = 76.dp).height(52.dp).drawBehind {
                inset(0f, size.height - 14.dp.toPx(), 0f, 0f) {
                    if (isNight) plate(Color(0xFF3D4A9E), Color(0xFF141B52)) else plate(Color(0xFFFFFAF0), Color(0xFFC9A06A))
                }
            }.padding(bottom = 6.dp),
            Arrangement.spacedBy(3.dp, Alignment.CenterHorizontally), Alignment.CenterVertically,
        ) {
            MenuIcon(ware.icon, 44)
            if (ware.doubler != null) Label("×2", Type.display(19))
        }
        Label(ware.title, Type.label(14), shrinkTo = 0.7f)
        val face = if (owned || locked) KeyColor.off else ink.accent to ink.accentEdge
        Row(
            Modifier.fillMaxWidth().height(43.dp).menuBox(face.first, face.second, 13, isKey = true).padding(start = 6.dp, end = 6.dp, bottom = 5.dp),
            Arrangement.spacedBy(5.dp, Alignment.CenterHorizontally), Alignment.CenterVertically,
        ) {
            MenuIcon(if (owned) R.drawable.ic_menu_check else if (locked) R.drawable.ic_menu_lock else R.drawable.ic_home_gem, 19)
            Label(if (owned) "Yours" else if (locked) "L$level" else ware.price, Type.label(15), Modifier.weight(1f, fill = false), MenuText, shrinkTo = 0.7f)
        }
    }
}

// MARK: - Prices

/** Slides up from the bottom, over the stall. */
@Composable
private fun PriceSheet(shown: Boolean, safe: SafeArea, onClose: () -> Unit, content: @Composable () -> Unit) {
    BackHandler(shown, onClose)
    AnimatedVisibility(shown, enter = fadeIn(tween(180)), exit = fadeOut(tween(180))) { Dim(0.45f, onClose) }
    AnimatedVisibility(shown, enter = slideInVertically(tween(240, easing = EaseOut)) { it }, exit = slideOutVertically(tween(180)) { it }) {
        val card = ink.card
        Box(Modifier.fillMaxSize().padding(top = (safe.top + 24).dp), contentAlignment = Alignment.BottomCenter) {
            Column(
                Modifier.widthIn(max = 520.dp).fillMaxWidth().blockTaps().drawBehind {
                    // Runs off the bottom of the screen.
                    menuBox(card, card, 28f, 0f, 0f, size = Size(size.width, size.height + 40.dp.toPx()))
                }.padding(top = 6.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp), Arrangement.End) { CloseButton(onClose) }
                Box(Modifier.verticalScroll(rememberScrollState()).padding(start = 20.dp, end = 20.dp, bottom = (24 + safe.bottom).dp)) { content() }
            }
        }
    }
}

@Composable
private fun Prices(ware: Ware, onAsk: (Purchase) -> Unit) = Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
    val game = LocalGame.current
    val profile = game.profile
    val shop = game.progress.shop
    val now by rememberNow(30_000)
    when (ware) {
        Ware.AUTO_BURST -> {
            ItemHead(ware.icon, ware.title, AUTO_BURST_TEXT, "×${shop.autoBurstSaves}")
            Keys(AutoBurstPack.all) { pack, modifier ->
                PriceKey(pack.title, pack.gems, null, modifier) { onAsk(Purchase("${pack.title}, Auto Burst", pack.gems) { profile.buy(pack) }) }
            }
            Keys(AutoBurstPass.entries) { pass, modifier ->
                PriceKey(pass.label, pass.gems, null, modifier) { onAsk(Purchase("${pass.title}, 1 hour", pass.gems) { profile.buy(pass) }) }
            }
            if (AutoBurstPass.entries.any { shop.remaining(it, now) > 0 }) CardText("A pass is running: buying it again adds an hour.")
        }
        Ware.HEAD_START -> {
            ItemHead(ware.icon, ware.title, "Start the next run at a higher level, with its speed. Score and time start at zero. One use per run.")
            Keys(HeadStart.entries) { start, modifier ->
                val blocked = if (profile.canUse(start)) null else "Reach level ${start.requiredLevel}"
                PriceKey(start.title, start.gems, blocked, modifier) { onAsk(Purchase("Head start, ${start.title}", start.gems) { profile.buy(start) }) }
            }
        }
        Ware.DOUBLE_SPEED -> {
            ItemHead(
                ware.icon, ware.title,
                "Adds a 2× button next to Burst during play. Tap it to double the game speed and your score while you are in the lower part of the screen; " +
                    "it switches off when you climb above it. Double tap or hold to set it to Auto, so it turns back on by itself each time you drop low again. " +
                    "One-time unlock, yours to keep.",
            )
            if (shop.ownsDoubleSpeed) {
                Label("Unlocked", Type.label(15), color = ink.gold)
            } else {
                val open = profile.canUnlockDoubleSpeed
                val level = ShopState.DOUBLE_SPEED_LEVEL
                val best = game.progress.bestLevel
                CardText(
                    if (open) "Opens at level $level. You’ve reached level $best, so it’s yours to unlock."
                    else "Opens at level $level. Your best so far is level $best: reach level $level in a run to unlock it.",
                )
                PriceKey("Unlock", ShopState.DOUBLE_SPEED_GEMS, if (open) null else "Reach level $level", Modifier.fillMaxWidth()) {
                    onAsk(Purchase("2× Speed", ShopState.DOUBLE_SPEED_GEMS, "The 2× button shows next to Burst in your next run.", profile::buyDoubleSpeed))
                }
            }
        }
        Ware.RINGS, Ware.GEMS -> {
            val doubler = ware.doubler!!
            val left = shop.remaining(doubler, now)
            ItemHead(ware.icon, ware.title, doubler.blurb, if (left > 0) "${TimePass.remainingText(left)} left" else null)
            Keys(doubler.packs) { pack, modifier ->
                PriceKey(pack.durationText, pack.gems, null, modifier) { onAsk(Purchase("${doubler.title}, ${pack.durationText}", pack.gems) { profile.buy(doubler, pack) }) }
            }
            if (left > 0) CardText("Running now: buying adds the time on.")
        }
        Ware.BURST, Ware.LANDING, Ware.BAR -> {
            val kind = ware.look!!
            ItemHead(ware.icon, ware.title, null)
            for (look in kind.looks) {
                if (look.isClassic) continue
                val left = shop.remaining(look, now)
                Rule()
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
                    LookPicture(look)
                    Column(Modifier.weight(1f)) {
                        Label(look.title, Type.label(16), align = TextAlign.Start)
                        CardText(look.blurb)
                    }
                    if (left > 0) Label("${TimePass.remainingText(left)} left", Type.label(12), color = ink.gold)
                }
                Keys(kind.passes) { pass, modifier ->
                    PriceKey(pass.durationText, pass.gems, null, modifier) {
                        onAsk(Purchase("${look.title} (${kind.title.lowercase()}), ${pass.durationText}", pass.gems) { profile.buy(look, pass) })
                    }
                }
            }
        }
    }
}

@Composable
private fun ItemHead(@DrawableRes icon: Int, title: String, text: String?, side: String? = null) = Row(
    Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = if (text == null) Alignment.CenterVertically else Alignment.Top,
) {
    MenuIcon(icon, 44)
    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Label(title, Type.display(17), Modifier.weight(1f).semantics { heading() }, align = TextAlign.Start)
            if (side != null) Label(side, Type.label(14), color = ink.gold)
        }
        if (text != null) CardText(text)
    }
}

@Composable
private fun <T> Keys(items: List<T>, key: @Composable (T, Modifier) -> Unit) = Row(
    Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp),
) { for (item in items) key(item, Modifier.weight(1f)) }

/** A label, its price and, when it can't be bought, why. */
@Composable
private fun PriceKey(text: String?, gems: Int, blocked: String?, modifier: Modifier = Modifier, onClick: () -> Unit) {
    val bank = LocalGame.current.progress.gems
    val note = blocked ?: if (bank < gems) "Need ${number(gems - bank)} more" else null
    RaisedKey(
        onClick, modifier.heightIn(min = 68.dp), radius = 14, enabled = note == null, dimmed = 0.55f,
        label = "${text ?: "Buy"} for ${count(gems, "gem")}" + (note?.let { ". $it" } ?: ""), fill = ink.accent, edge = ink.accentEdge,
    ) {
        Column(Modifier.padding(horizontal = 4.dp, vertical = 6.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            if (text != null) Label(text, Type.label(13), shrinkTo = 0.7f)
            Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
                MenuIcon(R.drawable.ic_home_gem, 19)
                Label("$gems", Type.label(16))
            }
            if (note != null) Label(note, Type.label(11), shrinkTo = 0.75f)
        }
    }
}

// MARK: - Inventory

/** The things in the backpack lie on cream paper, day and night. */
private object MenuPaper : Palette(
    softText = Color(0xFF5A4330), mutedText = Color(0xFF5A4330), accent = MenuDay.accent, accentEdge = MenuDay.accentEdge, onAccent = MenuDay.onAccent,
    accentInk = MenuDay.accentInk, keyEdge = Color(0xFFD9C3AD), keyOff = MenuDay.keyOff, card = Color(0xFFFFF6EA), cardEdge = Color(0xFFFFF6EA),
    gold = MenuDay.gold, divider = Color(0xFFEBD9C4), track = MenuDay.track, road = MenuDay.road, roadEdge = MenuDay.roadEdge, roadLine = MenuDay.roadLine, isOutlined = true,
)

@Composable
fun InventoryPage(safe: SafeArea) {
    val game = LocalGame.current
    val profile = game.profile
    val shop = game.progress.shop
    val now by rememberNow(30_000)
    Page("Inventory", safe, tint = TitleTint.BROWN, corner = { BankPills() }) {
        ForgeCard()
        Backpack {
            PackTitle("Items")
            val passes = AutoBurstPass.entries.filter { shop.remaining(it, now) > 0 }
            val starts = HeadStart.entries.any { shop.uses(it) > 0 }
            val doublers = Doubler.entries.filter { shop.remaining(it, now) > 0 }
            if (shop.autoBurstSaves > 0 || passes.isNotEmpty()) Paper {
                ItemHead(R.drawable.ic_menu_burst, "Auto Burst", AUTO_BURST_TEXT, "×${shop.autoBurstSaves}")
                for (pass in passes) {
                    val name = if (pass == AutoBurstPass.UNLIMITED) "Unlimited" else "1 per run"
                    Label("$name: ${TimePass.remainingText(shop.remaining(pass, now))} left", Type.label(13), color = ink.gold)
                }
                ToggleRow(if (shop.choices.autoBurst) "On" else "Off: Burst waits for you", shop.choices.autoBurst, profile::setAutoBurst)
            }
            for (doubler in doublers) Paper {
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                    MenuIcon(if (doubler == Doubler.RINGS) R.drawable.ic_home_ring else R.drawable.ic_home_gem, 36)
                    Column(Modifier.weight(1f)) {
                        Label(doubler.title, Type.label(16), align = TextAlign.Start)
                        CardText("${TimePass.remainingText(shop.remaining(doubler, now))} left")
                    }
                    Label("×2", Type.display(20))
                }
            }
            if (starts) HeadStarts()
            if (shop.autoBurstSaves == 0 && passes.isEmpty() && !starts && doublers.isEmpty()) Paper {
                Note("Nothing here yet. Items you buy in the Shop show up here.", Modifier.fillMaxWidth())
                MenuButton("Go to Shop", { game.open(Screen.SHOP) })
            }
            for (kind in LookKind.entries.reversed()) Wardrobe(kind, now)
        }
    }
}

private val leather = listOf(Color(0xFFD09A68), Color(0xFFE3B485), Color(0xFFDDAB7A), Color(0xFFC68F5C))

@Composable
private fun Backpack(content: @Composable ColumnScope.() -> Unit) = Column(
    Modifier.padding(top = 16.dp).fillMaxWidth().drawBehind {
        val px = 1.dp.toPx()
        // The handle, behind the pack.
        val handle = Path().apply {
            val round = CornerRadius(22 * px)
            addRoundRect(RoundRect(Rect(center.x - 42 * px, -12 * px, center.x + 42 * px, 40 * px), round, round))
        }
        translate(0f, 3 * px) { drawPath(handle, Color(0xFF6E4220), style = Stroke(13 * px)) }
        drawPath(handle, Color(0xFFA9713F), style = Stroke(12 * px))
        translate(0f, -3 * px) { drawPath(handle, Color.White.copy(alpha = 0.28f), style = Stroke(2 * px)) }
        fun pack(inset: Float) = Path().apply {
            val up = CornerRadius(42 * px - inset)
            val down = CornerRadius(26 * px - inset)
            addRoundRect(RoundRect(Rect(inset, inset, size.width - inset, size.height - inset), up, up, down, down))
        }
        translate(0f, 5 * px) { drawPath(pack(0f), Color(0xFF9C6532)) }
        drawPath(pack(0f), Color(0xFFFBE3C8))
        drawPath(pack(2 * px), Brush.horizontalGradient(leather))
        drawPath(pack(7 * px), Color.White.copy(alpha = 0.6f), style = Stroke(1.5f * px, pathEffect = PathEffect.dashPathEffect(floatArrayOf(5 * px, 4 * px))))
    }.padding(start = 14.dp, end = 14.dp, top = 20.dp, bottom = 26.dp),
    verticalArrangement = Arrangement.spacedBy(10.dp),
) { CompositionLocalProvider(LocalInk provides MenuPaper) { content() } }

@Composable
private fun PackTitle(text: String) = Label(text, Type.display(16), Modifier.fillMaxWidth().padding(horizontal = 4.dp).semantics { heading() }, MenuText, TextAlign.Start)

@Composable
private fun Paper(content: @Composable ColumnScope.() -> Unit) = Column(
    Modifier.fillMaxWidth().menuBox(ink.card, Color(0xFFB98654), 18, 4, 0f).padding(start = 13.dp, top = 13.dp, end = 13.dp, bottom = 17.dp), verticalArrangement = Arrangement.spacedBy(10.dp), content = content,
)

@Composable
private fun ForgeCard() {
    val game = LocalGame.current
    val hot = game.profile.forgeIsHot
    val note = if (hot) "Hot: ${Economy.HOT_FORGE_GEMS} gems for today’s first forge" else "Hot again tomorrow"
    val gems = Economy.forgeGems(1, hot)
    RaisedKey(
        { game.open(Screen.FORGE) }, Modifier.fillMaxWidth().heightIn(min = 75.dp), KeyColor.friends.first, KeyColor.friends.second, radius = 20, depth = 7,
        label = "Forge, ${number(Economy.FORGE_RINGS)} rings for $gems gems. $note",
    ) {
        Row(Modifier.padding(horizontal = 14.dp, vertical = 10.dp), horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
            MenuIcon(R.drawable.ic_menu_flame, 44)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Label("Forge", Type.display(20), align = TextAlign.Start)
                Label(note, Type.text(13, FontWeight.Bold), align = TextAlign.Start)
            }
            Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
                MenuIcon(R.drawable.ic_home_ring, 20)
                Label(number(Economy.FORGE_RINGS), Type.label(14), lines = 1)
                Glyph(R.drawable.ic_arrow_forward, 15, MenuText)
                MenuIcon(R.drawable.ic_home_gem, 20)
                Label("$gems", Type.label(14), lines = 1)
            }
        }
    }
}

@Composable
private fun HeadStarts() {
    val game = LocalGame.current
    val shop = game.progress.shop
    Paper {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            MenuIcon(R.drawable.ic_menu_head, 28)
            Label("Head start, next run", Type.label(16), Modifier.weight(1f), align = TextAlign.Start, shrinkTo = 0.75f)
            Label(HeadStart.entries.joinToString("  ") { "L${it.level} ×${shop.uses(it)}" }, Type.label(13), color = ink.gold, lines = 1)
        }
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            for (choice in listOf(null) + HeadStart.entries) {
                GameChip(
                    choice?.title ?: "Off", shop.choices.nextHeadStart == choice, { game.profile.setNextHeadStart(choice) }, Modifier.weight(1f),
                    enabled = choice == null || (shop.uses(choice) > 0 && game.profile.canUse(choice)),
                )
            }
        }
    }
}

/** The looks of one kind that the player has or had. */
@Composable
private fun Wardrobe(kind: LookKind, now: Long) {
    val game = LocalGame.current
    val shop = game.progress.shop
    val owned = kind.looks.filter { it.isClassic || shop.everBought(it) }
    val picked = shop.picked(kind)
    val worn = shop.worn(kind, now)
    PackTitle("Looks · ${kind.title}")
    for (row in owned.chunked(3)) Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        for (look in row) LookKey(look, look == worn, shop.remaining(look, now), Modifier.weight(1f)) { game.profile.wear(look) }
        repeat(3 - row.size) { Box(Modifier.weight(1f)) }
    }
    val note = if (picked != worn) "${picked.title} ran out, so Classic is back. Buy more time in the Shop." else if (owned.size == 1) "More in the Shop." else return
    Label(note, Type.text(13, FontWeight.SemiBold), Modifier.fillMaxWidth().padding(horizontal = 4.dp), MenuText, TextAlign.Start)
}

@Composable
private fun LookKey(look: Look, worn: Boolean, left: Long, modifier: Modifier, onWear: () -> Unit) {
    val runs = look.isClassic || left > 0
    val status = if (look.isClassic) "Free" else if (runs) "${TimePass.remainingText(left)} left" else "Ran out"
    RaisedKey(
        { if (!worn) onWear() }, modifier.heightIn(min = 100.dp).semantics { selected = worn },
        if (worn) ink.accent else if (runs) ink.key else ink.keyOff, if (worn) ink.accentEdge else ink.keyEdge, radius = 14, enabled = runs, dimmed = 1f,
        label = "${look.title}, $status",
    ) {
        Column(Modifier.padding(horizontal = 4.dp, vertical = 8.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Box(Modifier.alpha(if (runs) 1f else 0.4f)) { LookPicture(look) }
            Label(look.title, Type.label(14), color = if (runs) MenuText else Color(0xFF4F566B), shrinkTo = 0.7f)
            Label(status, Type.text(12, FontWeight.SemiBold), color = if (runs) MenuText else Color(0xFF4F566B), lines = 1)
        }
    }
}
