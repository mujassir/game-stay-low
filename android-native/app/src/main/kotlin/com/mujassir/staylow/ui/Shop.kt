package com.mujassir.staylow.ui

import androidx.activity.compose.BackHandler
import androidx.annotation.DrawableRes
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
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

private val cheapest = (
    AutoBurstPack.all.map { it.gems } + AutoBurstPass.entries.map { it.gems } + HeadStart.entries.map { it.gems } +
        LookKind.entries.flatMap { kind -> kind.passes.map { it.gems } }
    ).min()

@Composable
fun ShopPage(safe: SafeArea) {
    val game = LocalGame.current
    val profile = game.profile
    val shop = game.progress.shop
    val now by rememberNow(30_000)
    var asking by remember { mutableStateOf<Purchase?>(null) }
    Page(
        "Shop", safe,
        pinned = {
            BankPills()
            if (game.progress.gems < cheapest) TextLink("Get gems in the Forge", { game.open(Screen.FORGE) }, color = Ink.gem, icon = R.drawable.ic_arrow_forward)
        },
    ) {
        SectionTitle("Power")
        ItemCard("Auto Burst", R.drawable.ic_favorite, Ink.flame, "×${shop.autoBurstSaves}", AUTO_BURST_TEXT) {
            Keys(AutoBurstPack.all) { pack, modifier ->
                PriceKey(pack.title, pack.gems, null, modifier) { asking = Purchase("${pack.title}, Auto Burst", pack.gems) { profile.buy(pack) } }
            }
            Keys(AutoBurstPass.entries) { pass, modifier ->
                PriceKey(pass.label, pass.gems, null, modifier) { asking = Purchase("${pass.title}, 1 hour", pass.gems) { profile.buy(pass) } }
            }
            if (AutoBurstPass.entries.any { shop.remaining(it, now) > 0 }) CardText("A pass is running: buying it again adds an hour.")
        }
        ItemCard(
            "Head start", R.drawable.ic_flag, Ink.sky, null,
            "Start the next run at a higher level, with its speed. Score and time start at zero. One use per run.",
        ) {
            Keys(HeadStart.entries) { start, modifier ->
                val blocked = if (profile.canUse(start)) null else "Reach level ${start.requiredLevel}"
                PriceKey(start.title, start.gems, blocked, modifier) { asking = Purchase("Head start, ${start.title}", start.gems) { profile.buy(start) } }
            }
        }
        ItemCard(
            "2× Speed", R.drawable.ic_fast_forward, Ink.accentInk, null,
            "Adds a 2× button next to Burst during play. Tap it to double the game speed and your score while you are in the lower part of the screen; " +
                "it switches off when you climb above it. Double tap or hold to set it to Auto, so it turns back on by itself each time you drop low again. " +
                "One-time unlock, yours to keep.",
        ) {
            if (shop.ownsDoubleSpeed) {
                Label("Unlocked", Type.label(15), color = Ink.gold)
            } else {
                val open = profile.canUnlockDoubleSpeed
                val level = ShopState.DOUBLE_SPEED_LEVEL
                val best = game.progress.bestLevel
                CardText(
                    if (open) "Opens at level $level. You’ve reached level $best, so it’s yours to unlock."
                    else "Opens at level $level. Your best so far is level $best: reach level $level in a run to unlock it.",
                )
                PriceKey("Unlock", ShopState.DOUBLE_SPEED_GEMS, if (open) null else "Reach level $level", Modifier.fillMaxWidth()) {
                    asking = Purchase("2× Speed", ShopState.DOUBLE_SPEED_GEMS, "The 2× button shows next to Burst in your next run.", profile::buyDoubleSpeed)
                }
            }
        }
        for (doubler in Doubler.entries) {
            val left = shop.remaining(doubler, now)
            ItemCard(
                doubler.title, null, Ink.gold, if (left > 0) "${TimePass.remainingText(left)} left" else null, doubler.blurb,
                token = if (doubler == Doubler.RINGS) Token.RING else Token.GEM,
            ) {
                Keys(doubler.packs) { pack, modifier ->
                    PriceKey(pack.durationText, pack.gems, null, modifier) {
                        asking = Purchase("${doubler.title}, ${pack.durationText}", pack.gems) { profile.buy(doubler, pack) }
                    }
                }
                if (left > 0) CardText("Running now: buying adds the time on.")
            }
        }
        SectionTitle("Looks", Modifier.padding(top = 6.dp))
        for (kind in LookKind.entries) LookSection(kind, now) { look, pass ->
            asking = Purchase("${look.title} (${kind.title.lowercase()}), ${pass.durationText}", pass.gems) { profile.buy(look, pass) }
        }
    }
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

@Composable
private fun <T> Keys(items: List<T>, key: @Composable (T, Modifier) -> Unit) = Row(
    Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp),
) { for (item in items) key(item, Modifier.weight(1f)) }

@Composable
private fun ItemCard(
    title: String, @DrawableRes icon: Int?, tint: Color, side: String?, text: String, token: Token? = null, content: @Composable ColumnScope.() -> Unit,
) = GameCard {
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
        if (token != null) Picture(token, 22) else if (icon != null) Glyph(icon, 24, tint)
        Label(title, Type.label(17), Modifier.weight(1f), align = TextAlign.Start)
        if (side != null) Label(side, Type.label(14), color = Ink.gold)
    }
    CardText(text)
    content()
}

/** A label, its price and, when it can't be bought, why. */
@Composable
private fun PriceKey(text: String?, gems: Int, blocked: String?, modifier: Modifier = Modifier, onClick: () -> Unit) {
    val bank = LocalGame.current.progress.gems
    val note = blocked ?: if (bank < gems) "Need ${number(gems - bank)} more" else null
    RaisedKey(
        onClick, modifier.heightIn(min = 68.dp), radius = 12, depth = 4, enabled = note == null, dimmed = 0.55f,
        label = "${text ?: "Buy"} for ${count(gems, "gem")}" + (note?.let { ". $it" } ?: ""), fill = Color(.975f, .97f, 1f),
    ) {
        Column(Modifier.padding(horizontal = 4.dp, vertical = 6.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            if (text != null) Label(text, Type.label(13), shrinkTo = 0.7f)
            Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
                Picture(Token.GEM, 18)
                Label("$gems", Type.label(16), color = Ink.gem)
            }
            if (note != null) Label(note, Type.label(11), shrinkTo = 0.75f)
        }
    }
}

@Composable
private fun LookSection(kind: LookKind, now: Long, onBuy: (Look, TimePass) -> Unit) {
    val shop = LocalGame.current.progress.shop
    Label(kind.title, Type.label(15), color = Ink.softText)
    for (look in kind.looks) {
        if (look.isClassic) continue
        val left = shop.remaining(look, now)
        GameCard {
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
                LookPicture(look)
                Column(Modifier.weight(1f)) {
                    Label(look.title, Type.label(16), align = TextAlign.Start)
                    CardText(look.blurb)
                }
                if (left > 0) Label("${TimePass.remainingText(left)} left", Type.label(12), color = Ink.gold)
            }
            Keys(kind.passes) { pass, modifier -> PriceKey(pass.durationText, pass.gems, null, modifier) { onBuy(look, pass) } }
        }
    }
}

// MARK: - Inventory

@Composable
fun InventoryPage(safe: SafeArea) {
    val game = LocalGame.current
    val profile = game.profile
    val shop = game.progress.shop
    val now by rememberNow(30_000)
    Page("Inventory", safe, pinned = { BankPills() }) {
        ForgeCard()
        SectionTitle("Items")
        val passes = AutoBurstPass.entries.filter { shop.remaining(it, now) > 0 }
        val starts = HeadStart.entries.any { shop.uses(it) > 0 }
        val doublers = Doubler.entries.filter { shop.remaining(it, now) > 0 }
        if (shop.autoBurstSaves > 0 || passes.isNotEmpty()) {
            ItemCard("Auto Burst", R.drawable.ic_favorite, Ink.flame, "×${shop.autoBurstSaves}", AUTO_BURST_TEXT) {
                for (pass in passes) {
                    val name = if (pass == AutoBurstPass.UNLIMITED) "Unlimited" else "1 per run"
                    Label("$name: ${TimePass.remainingText(shop.remaining(pass, now))} left", Type.label(13), color = Ink.gold)
                }
                ToggleRow(if (shop.choices.autoBurst) "On" else "Off: Burst waits for you", shop.choices.autoBurst, profile::setAutoBurst)
            }
        }
        if (starts) HeadStarts()
        for (doubler in doublers) GameCard {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                Picture(if (doubler == Doubler.RINGS) Token.RING else Token.GEM, 22)
                Label(doubler.title, Type.label(16), Modifier.weight(1f), align = TextAlign.Start)
                Label("${TimePass.remainingText(shop.remaining(doubler, now))} left", Type.label(13), color = Ink.gold)
            }
        }
        if (shop.autoBurstSaves == 0 && passes.isEmpty() && !starts && doublers.isEmpty()) {
            GameCard(align = Alignment.CenterHorizontally) {
                Note("Nothing here yet. Items you buy in the Shop show up here.")
                MenuButton("Go to Shop", { game.open(Screen.SHOP) })
            }
        }
        SectionTitle("Looks", Modifier.padding(top = 6.dp))
        for (kind in LookKind.entries) Wardrobe(kind, now)
    }
}

@Composable
private fun ForgeCard() {
    val game = LocalGame.current
    val hot = game.profile.forgeIsHot
    val note = if (hot) "Hot: ${Economy.HOT_FORGE_GEMS} gems for today’s first forge" else "Hot again tomorrow"
    RaisedKey(
        { game.open(Screen.FORGE) }, Modifier.fillMaxWidth(), outline = if (hot) Ink.flame else null,
        label = "Forge, ${number(Economy.FORGE_RINGS)} rings for ${Economy.FORGE_GEMS} gems. $note",
    ) {
        Row(Modifier.padding(16.dp), horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
            Glyph(R.drawable.ic_local_fire_department, 34, Ink.flame)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Label("Forge", Type.display(17), caps = true)
                Row(horizontalArrangement = Arrangement.spacedBy(5.dp), verticalAlignment = Alignment.CenterVertically) {
                    Picture(Token.RING, 16)
                    Label(number(Economy.FORGE_RINGS), Type.label(14))
                    Glyph(R.drawable.ic_arrow_forward, 16, Ink.mutedText)
                    Picture(Token.GEM, 17)
                    Label("${Economy.FORGE_GEMS}", Type.label(14))
                }
                Label(note, Type.label(12), color = if (hot) Ink.flame else Ink.mutedText, align = TextAlign.Start)
            }
            Glyph(R.drawable.ic_chevron_right, 24, Ink.softText)
        }
    }
}

@Composable
private fun HeadStarts() {
    val game = LocalGame.current
    val shop = game.progress.shop
    GameCard {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            Glyph(R.drawable.ic_flag, 24, Ink.sky)
            Label("Head start", Type.label(17), Modifier.weight(1f), align = TextAlign.Start)
            Label(HeadStart.entries.joinToString("  ") { "L${it.level} ×${shop.uses(it)}" }, Type.label(13), color = Ink.gold)
        }
        Label("Next run", Type.label(12), color = Ink.softText, caps = true)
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
    GameCard {
        Label(kind.title, Type.label(15))
        for (row in owned.chunked(3)) Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            for (look in row) {
                val left = shop.remaining(look, now)
                val status = if (look.isClassic) "Free" else if (left > 0) "${TimePass.remainingText(left)} left" else "Ran out"
                GameChip(
                    look.title, look == worn, { game.profile.wear(look) }, Modifier.weight(1f), height = 56, enabled = look.isClassic || left > 0,
                    label = "${look.title}, $status", note = status,
                )
            }
            repeat(3 - row.size) { Box(Modifier.weight(1f)) }
        }
        if (picked != worn) CardText("${picked.title} ran out, so Classic is back. Buy more time in the Shop.")
        else if (owned.size == 1) CardText("More in the Shop.")
    }
}
