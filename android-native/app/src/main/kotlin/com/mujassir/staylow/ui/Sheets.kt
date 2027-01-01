package com.mujassir.staylow.ui

import android.Manifest
import androidx.activity.compose.BackHandler
import androidx.activity.compose.LocalActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.R
import com.mujassir.staylow.Screen
import com.mujassir.staylow.Sheet
import com.mujassir.staylow.Together
import com.mujassir.staylow.net.InviteCode
import com.mujassir.staylow.net.PlayerName
import com.mujassir.staylow.net.PlayerProfile
import com.mujassir.staylow.net.RelayFailure
import com.mujassir.staylow.net.ReportReason
import kotlinx.coroutines.launch

/** Whatever Together is asking, over everything else. */
@Composable
fun Sheets(together: Together, safe: SafeArea) {
    val sheet = together.sheet ?: return
    fun close() {
        if (together.sheet === sheet) together.sheet = null
    }
    key(sheet) {
        when (sheet) {
            is Sheet.MakeProfile -> MakeProfile(together, sheet, safe)
            Sheet.EditPlayer -> EditPlayer(together, safe)
            Sheet.Profiles -> LocalGame.current.players?.let { ProfilesPage(it, safe) }
            Sheet.NewProfile -> LocalGame.current.players?.let { NewProfile(it, safe) }
            Sheet.Account -> AccountSheet(together) { together.sheet = Sheet.EditPlayer }
            Sheet.EnterCode -> EnterCode(together, ::close)
            Sheet.PickGame -> PickGame(together, ::close)
            is Sheet.Leave -> {
                val match = together.match
                Dialog(
                    "Leave this game?", ::close,
                    if (match.isHost && match.members.size > 1) "You’re the leader, so the game ends for everyone."
                    else if (match.inMatchLobby) "You’ll need a new invite to play with them again." else "You can join again with the code.",
                ) {
                    MenuButton("Leave", {
                        close()
                        together.center.leave()
                        sheet.next()
                    }, primary = true)
                    MenuButton("Stay", ::close)
                }
            }
            is Sheet.Mic -> MicReason(together, sheet)
            Sheet.MicOff -> Dialog("Microphone is off", ::close, "To talk, allow the microphone for Stay Low in your phone’s settings, under Permissions.") {
                MenuButton("Open Settings", together::openSettings, primary = true)
                MenuButton("Not Now", ::close)
            }
            is Sheet.Menu -> Dialog(sheet.title, ::close) {
                Column {
                    for (choice in sheet.choices) {
                        val source = remember { MutableInteractionSource() }
                        val color = if (choice.isDanger) ink.gameOver else ink.text
                        Row(
                            Modifier.fillMaxWidth().heightIn(min = 52.dp).alpha(if (choice.enabled) 1f else 0.5f).press(source, choice.enabled) {
                                // First, as the choice may open the next sheet.
                                close()
                                choice.action()
                            },
                            horizontalArrangement = Arrangement.spacedBy(14.dp), verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Glyph(choice.icon, 24, color)
                            Label(choice.text, Type.text(17, FontWeight.SemiBold), Modifier.weight(1f), color, TextAlign.Start)
                        }
                    }
                }
                MenuButton("Cancel", ::close)
            }
            is Sheet.Report -> Dialog("Report player", ::close, "What’s wrong with ${sheet.person.name}? They won’t know you reported them.") {
                for (reason in ReportReason.entries) SmallKey(reason.title, { together.report(sheet.person, reason) }, Modifier.fillMaxWidth())
                TextLink("Cancel", ::close)
            }
            is Sheet.ReportSent -> Dialog("Report sent", ::close, "Thanks, we’ll look into it. You can also block ${sheet.person.name}.${blockNote(together, sheet.person.id)}") {
                MenuButton("Done", ::close, primary = true)
                MenuButton("Block Too", { together.block(sheet.person) })
            }
            is Sheet.Block -> Dialog(
                "Block player?", ::close,
                "You and ${sheet.person.name} won’t be able to join each other’s online games, find each other or be friends.${blockNote(together, sheet.person.id)}",
            ) {
                MenuButton("Block", { together.block(sheet.person) }, primary = true)
                MenuButton("Cancel", ::close)
            }
            is Sheet.Nickname -> Nickname(together, sheet, ::close)
            is Sheet.RemoveFriend -> Dialog("Remove friend?", ::close, "You and ${sheet.friend.shownName} won’t be friends any more.") {
                MenuButton("Remove", {
                    close()
                    together.act(sheet.friend.id) { together.profile.remove(sheet.friend.id) }
                }, primary = true)
                MenuButton("Cancel", ::close)
            }
            is Sheet.Player -> PlayerSheet(together, sheet.person, ::close)
            is Sheet.Added -> Dialog("Add Friend", ::close, sheet.text) { MenuButton("OK", ::close, primary = true) }
            is Sheet.DidntWork -> Dialog("That didn’t work", ::close, sheet.text) { MenuButton("OK", ::close, primary = true) }
        }
    }
}

/** What blocking a teammate does to the team. */
private fun blockNote(together: Together, id: String): String {
    val match = together.match
    if (!match.isMember(id)) return ""
    return if (match.isHost) " They’ll be taken off your team." else " You’ll leave this team."
}

@Composable
internal fun Dialog(title: String, onClose: (() -> Unit)?, text: String? = null, content: @Composable ColumnScope.() -> Unit) = Box(
    Modifier.fillMaxSize(), contentAlignment = Alignment.Center,
) {
    BackHandler { onClose?.invoke() }
    Dim(0.5f, onClose)
    Panel(
        Modifier.imePadding().padding(horizontal = 24.dp, vertical = 12.dp).widthIn(max = 380.dp).blockTaps(),
        padding = PaddingValues(22.dp), spacing = 14, scrolls = true,
    ) {
        GameTitle(title, size = 22)
        if (text != null) Label(text, Type.text(15), color = ink.softText)
        content()
    }
}

/** A page of its own, scrolling, with its buttons always in reach. */
@Composable
internal fun FormPage(title: String, safe: SafeArea, onClose: (() -> Unit)?, problem: String?, buttons: @Composable () -> Unit, corner: (@Composable () -> Unit)? = null, top: (@Composable () -> Unit)? = null, content: @Composable ColumnScope.() -> Unit) =
    Box(Modifier.fillMaxSize().blockTaps(), contentAlignment = Alignment.TopCenter) {
        MenuPlace()
        BackHandler { onClose?.invoke() }
        Column(
            Modifier.fillMaxSize().imePadding().padding(top = safe.top.dp, bottom = safe.bottom.dp).widthIn(max = 460.dp).padding(20.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                GameTitle(title, if (corner == null) Modifier else Modifier.padding(horizontal = 54.dp), size = if (corner == null) 30 else 26, tint = TitleTint.ORANGE)
                if (corner != null) Box(Modifier.align(Alignment.CenterEnd)) { corner() }
            }
            // Stays in sight while the rest scrolls.
            top?.invoke()
            Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(14.dp), content = content)
            if (problem != null) Label(problem, Type.text(14, FontWeight.SemiBold), color = ink.gameOver)
            buttons()
        }
    }

@Composable
private fun MakeProfile(together: Together, sheet: Sheet.MakeProfile, safe: SafeArea) {
    var name by remember { mutableStateOf(PlayerName.starting(together.typedName)) }
    var findable by remember { mutableStateOf(true) }
    var saving by remember { mutableStateOf(false) }
    var problem by remember { mutableStateOf<String?>(null) }
    val activity = LocalActivity.current
    fun close() {
        if (!saving) together.sheet = null
    }
    val game = LocalGame.current
    val players = game.players
    fun finish(work: suspend () -> Unit) {
        if (saving) return
        saving = true
        problem = null
        together.scope.launch {
            try {
                work()
                together.sheet = null
                sheet.next?.invoke()
            } catch (e: RelayFailure) {
                problem = e.message
            } finally {
                saving = false
            }
        }
    }
    fun make() = finish { together.profile.make(name.trim(), findable) }
    FormPage("Make a Profile", safe, ::close, problem, buttons = {
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            MenuButton("Not Now", ::close, Modifier.weight(1f), enabled = !saving)
            MenuButton(if (saving) "Saving…" else "Make It", ::make, Modifier.weight(1f), primary = true, enabled = !saving && name.isNotBlank())
        }
    }) {
        Label("Online games and friends need a player profile. No email or password.", Type.text(15), Modifier.fillMaxWidth(), ink.softText)
        GameCard(padding = PaddingValues(horizontal = 16.dp, vertical = 10.dp), spacing = 0) {
            NameField(name) { name = it }
            FindMeByName(findable) { findable = it }
        }
        if (players != null) GetBackCard(together, together.playGames, enabled = !saving) { proof -> finish { players.getBack(proof) } }
        // From Home: ranks don't need a profile, and this is the way to them.
        if (sheet.next == null && game.screen == Screen.HOME) RankCard { if (!saving) game.openRanks(fromProfile = true) }
        GameCard(spacing = 12) {
            Fact(R.drawable.ic_visibility, "Players in your online games see your name, avatar and player ID.")
            Fact(R.drawable.ic_dns, "Our server keeps your profile, friends, blocks and who you played with in the last 30 days.")
            Fact(R.drawable.ic_mic, "Voice chat is live and never recorded.")
            Fact(R.drawable.ic_delete, "Delete your profile any time: tap your picture on Home.")
        }
        if (activity != null) TermsNote(activity)
    }
}

/** The last row of a name card, under a line. */
@Composable
private fun FindMeByName(isOn: Boolean, onChange: (Boolean) -> Unit) {
    Box(Modifier.padding(top = 8.dp)) { Rule() }
    ToggleRow("Find me by name", isOn, onChange)
}

@Composable
private fun Fact(icon: Int, text: String) = Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
    Glyph(icon, 22, ink.accentInk)
    Label(text, Type.text(14), Modifier.weight(1f), ink.softText, TextAlign.Start)
}

@Composable
private fun EditPlayer(together: Together, safe: SafeArea) {
    val me = remember { together.player.me } ?: return
    var name by remember { mutableStateOf(me.name) }
    var avatar by remember { mutableStateOf(me.avatar) }
    var findable by remember { mutableStateOf(me.findable) }

    /** The pictures are open. */
    var picking by remember { mutableStateOf(false) }
    var deleting by remember { mutableStateOf(false) }
    var saving by remember { mutableStateOf(false) }
    var problem by remember { mutableStateOf<String?>(null) }
    fun close() {
        if (!saving) together.sheet = null
    }
    val game = LocalGame.current
    val players = game.players
    val others = players?.list?.all.orEmpty().size - 1

    /** Where the player wants to go, with changes not saved yet. */
    var leavingTo by remember { mutableStateOf<(() -> Unit)?>(null) }
    fun asking(next: () -> Unit) {
        if (saving) return
        if (name.trim() == me.name && avatar == me.avatar && findable == me.findable) next() else leavingTo = next
    }
    fun save(next: (() -> Unit)? = null) {
        saving = true
        problem = null
        together.scope.launch {
            try {
                together.profile.saveCard(name.trim(), avatar, findable)
                together.sheet = null
                next?.invoke()
                together.center.nameChanged()
            } catch (e: RelayFailure) {
                problem = e.message
            } finally {
                saving = false
            }
        }
    }
    fun delete() {
        deleting = false
        saving = true
        problem = null
        together.scope.launch {
            together.profile.delete()
            saving = false
            val now = together.profile.state.value
            when {
                !now.isDeleted -> problem = now.problem
                others > 0 -> players?.removeCurrent()
                else -> {
                    players?.setLinked(false)
                    together.sheet = null
                }
            }
        }
    }
    if (picking) {
        // The photo is kept at once: only this phone has it.
        AvatarPage(avatar, together.photos.photo, name, safe, { picking = false }, together.photos::pick) { avatar = it }
        return
    }
    FormPage("Edit Player", safe, ::close, problem, corner = if (players == null) null else ({
        RaisedKey({ asking { together.sheet = Sheet.Profiles } }, Modifier.size(48.dp), ink.accent, ink.accentEdge, radius = 15, depth = 4, label = "Profiles") { Glyph(R.drawable.ic_group, 26, ink.onAccent) }
    }), buttons = {
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            MenuButton("Cancel", ::close, Modifier.weight(1f), enabled = !saving)
            MenuButton(if (saving) "Saving…" else "Save", { save() }, Modifier.weight(1f), primary = true, enabled = !saving && name.isNotBlank())
        }
    }) {
        AvatarKey(avatar, together.photos.photo, name, enabled = !saving, Modifier.align(Alignment.CenterHorizontally)) { picking = true }
        SelectionContainer(Modifier.align(Alignment.CenterHorizontally)) {
            Label("ID ${PlayerProfile.formatted(me.id)}", Type.text(16, FontWeight.Bold), Modifier.semantics { contentDescription = "Player ID " + me.id.toList().joinToString(" ") }, ink.softText)
        }
        RankCard { asking { game.openRanks(fromProfile = true) } }
        GameCard(padding = PaddingValues(horizontal = 16.dp, vertical = 10.dp), spacing = 0) {
            NameField(name) { name = it }
            Label("Other players see this name.", Type.text(13), color = ink.mutedText)
            FindMeByName(findable) { findable = it }
        }
        SmallKey("Linked Account", { asking { together.sheet = Sheet.Account } }, Modifier.fillMaxWidth(), R.drawable.ic_mail, enabled = !saving)
        TextLink("Delete Profile", { if (!saving) deleting = true }, Modifier.align(Alignment.CenterHorizontally), blockedRed)
    }
    leavingTo?.let { next ->
        Dialog("Save your changes?", { leavingTo = null }) {
            MenuButton("Save", {
                leavingTo = null
                save(next)
            }, primary = true, enabled = name.isNotBlank())
            MenuButton("Don’t Save", next)
        }
    }
    if (deleting) Dialog(
        "Delete your profile?", { deleting = false },
        if (others > 0) "This removes ${me.name} from this phone for good: player ID, friends, levels, rings and gems. The other profiles stay."
        else "This removes your player ID and all your friends for good. Your scores, levels and gems stay on this phone.",
    ) {
        MenuButton("Delete", ::delete, primary = true)
        MenuButton("Cancel", { deleting = false })
    }
}

/** One tap picks. Closes when it's no longer ours to pick, or the game begins. */
@Composable
private fun PickGame(together: Together, close: () -> Unit) {
    val match = together.match
    LaunchedEffect(match.canPickGame) { if (!match.canPickGame) close() }
    Dialog("Pick a Game", close) {
        GamePicker(match) {
            together.center.setMode(it)
            close()
        }
    }
}

@Composable
private fun EnterCode(together: Together, close: () -> Unit) = Dialog("Join with Code", close, "Enter the code your friend shared, like UYU-234.") {
    var code by remember { mutableStateOf("") }
    val ready = InviteCode.isValid(InviteCode.clean(code))
    // A whole invite link pasted here works too.
    fun type(text: String) {
        code = InviteCode.parse(text.trim())?.let { InviteCode.formatted(it.code) } ?: InviteCode.typing(text, before = code)
    }
    CodeField(code, ::type) { if (ready) together.join(code) }
    MenuButton("Join", { together.join(code) }, primary = true, enabled = ready)
    MenuButton("Cancel", close)
}

@Composable
private fun Nickname(together: Together, sheet: Sheet.Nickname, close: () -> Unit) {
    val friend = sheet.friend
    Dialog("Nickname", close, "Only you see it. Leave it empty to show ${friend.name}.") {
        var name by remember { mutableStateOf(friend.nickname.orEmpty()) }
        fun save() {
            close()
            together.act(friend.id) { together.profile.edit(friend.id, nickname = name.trim()) }
        }
        BoxedField(name, { name = PlayerName.cut(it) }, "Nickname", friend.name, onAction = ::save)
        MenuButton("Save", ::save, primary = true)
        MenuButton("Cancel", close)
    }
}

/** Android's own question has no room for a reason, so this comes first. */
@Composable
private fun MicReason(together: Together, asking: Sheet.Mic) {
    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { together.micAnswered(asking, it) }
    val notNow = { together.micNotNow(asking) }
    Dialog("Voice chat", notNow, "Voice chat in online games: your team hears you only while you have voice chat on.") {
        Glyph(R.drawable.ic_mic, 44, ink.accentInk)
        MenuButton("Continue", { launcher.launch(Manifest.permission.RECORD_AUDIO) }, primary = true)
        MenuButton("Not Now", notNow)
        Label("Without it you can still hear the others.", Type.text(13), color = ink.mutedText)
    }
}
