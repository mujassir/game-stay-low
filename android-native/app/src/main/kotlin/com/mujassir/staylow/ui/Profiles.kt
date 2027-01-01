package com.mujassir.staylow.ui

import android.content.ActivityNotFoundException
import androidx.activity.compose.BackHandler
import androidx.activity.compose.LocalActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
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
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.OwnPhoto
import com.mujassir.staylow.OwnPhotos
import com.mujassir.staylow.PhonePlayers
import com.mujassir.staylow.ProfileDraft
import com.mujassir.staylow.R
import com.mujassir.staylow.Sheet
import com.mujassir.staylow.Together
import com.mujassir.staylow.device.GoogleAccount
import com.mujassir.staylow.device.PlayGamesAccount
import com.mujassir.staylow.device.PlayStore
import com.mujassir.staylow.net.AccountLinks
import com.mujassir.staylow.net.AccountProof
import com.mujassir.staylow.net.LinkConflict
import com.mujassir.staylow.net.LinkOutcome
import com.mujassir.staylow.net.LinkState
import com.mujassir.staylow.net.MyProfile
import com.mujassir.staylow.net.PlayerName
import com.mujassir.staylow.net.PlayerProfile
import com.mujassir.staylow.net.RelayFailure
import com.mujassir.staylow.progression.PhoneProfile
import kotlinx.coroutines.launch

/** Everyone who plays on this phone, a card each, and one more to add someone while there is room. */
@Composable
internal fun ProfilesPage(players: PhonePlayers, safe: SafeArea) {
    val together = players.game.together
    val list = remember { players.list }
    val pager = rememberPagerState(list.all.indexOf(list.current)) { list.all.size + if (list.hasRoom) 1 else 0 }
    val shown = list.all.getOrNull(pager.currentPage)
    val scope = rememberCoroutineScope()
    fun back() {
        together.sheet = null
    }
    Box(Modifier.fillMaxSize().blockTaps(), contentAlignment = Alignment.TopCenter) {
        MenuPlace()
        BackHandler(onBack = ::back)
        Column(
            Modifier.fillMaxSize().padding(top = (safe.top + 12).dp, bottom = (safe.bottom + 20).dp).widthIn(max = 460.dp),
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            PageHeader("Profiles", ::back, Modifier.padding(horizontal = 16.dp))
            HorizontalPager(pager, Modifier.weight(1f).fillMaxWidth(), contentPadding = PaddingValues(horizontal = 52.dp), pageSpacing = 14.dp, verticalAlignment = Alignment.CenterVertically) { page ->
                val player = list.all.getOrNull(page)
                if (player != null) PlayerCard(player, players) else AddCard { together.sheet = Sheet.NewProfile }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                repeat(pager.pageCount) { page ->
                    val isShown = page == pager.currentPage
                    val name = list.all.getOrNull(page)?.name ?: "Add a profile"
                    val source = remember { MutableInteractionSource() }
                    Box(
                        Modifier.size(if (isShown) 28.dp else 10.dp, 10.dp).background(if (isShown) ink.accent else ink.mutedText, CircleShape)
                            .press(source) { scope.launch { pager.animateScrollToPage(page) } }.semantics { contentDescription = "Show $name"; selected = isShown },
                    )
                }
            }
            // As high on every card, so nothing jumps.
            Box(Modifier.fillMaxWidth().heightIn(min = 64.dp).padding(horizontal = 24.dp), contentAlignment = Alignment.Center) {
                when {
                    shown == null -> Unit
                    shown.id == list.playing -> Label("Playing now", Type.label(16), color = ink.softText)
                    // Their game would go on without them.
                    else -> MenuButton("Play as ${shown.name}", { together.leavingFirst { players.switchTo(shown.id) } }, primary = true)
                }
            }
        }
    }
}

@Composable
private fun PlayerCard(player: PhoneProfile, players: PhonePlayers) = GameCard(
    Modifier.fillMaxWidth(), radius = 30, padding = PaddingValues(horizontal = 14.dp, vertical = 24.dp), spacing = 12, align = Alignment.CenterHorizontally,
) {
    Column(
        Modifier.fillMaxWidth().heightIn(max = 460.dp).verticalScroll(rememberScrollState()),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        val photo = if (player.id == players.list.playing) players.game.together.photos.photo else produceState<ImageBitmap?>(null, player.id) { value = players.photo(player.id) }.value
        AvatarView(player.avatar, player.name, 150, photo = photo)
        Label(player.name, Type.display(24), lines = 1, shrinkTo = 0.5f)
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
            if (player.linked) Glyph(R.drawable.ic_check, 16, ink.softText)
            Label(if (player.linked) "Account linked" else "Only on this phone", Type.text(14, FontWeight.SemiBold), color = ink.softText)
        }
        Row(Modifier.fillMaxWidth().padding(top = 8.dp)) {
            Fact("Level", number(player.level), null, Modifier.weight(0.8f))
            Fact("Rings", number(player.rings), Token.RING, Modifier.weight(1.2f))
            Fact("Gems", number(player.gems), Token.GEM, Modifier.weight(1f))
        }
        // Saved before the career was a number: shown again once they play.
        if (player.rank.startsWith("Career")) Label(
            "${player.season} · ${player.rank}", Type.text(14, FontWeight.Bold), Modifier.padding(top = 6.dp).background(ink.well, CircleShape).padding(horizontal = 14.dp, vertical = 7.dp), lines = 1,
        )
    }
}

@Composable
private fun Fact(name: String, value: String, token: Token?, modifier: Modifier) = Column(modifier, horizontalAlignment = Alignment.CenterHorizontally) {
    Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
        if (token != null) Picture(token, 18)
        Label(value, Type.label(17), Modifier.weight(1f, fill = false), lines = 1, shrinkTo = 0.6f)
    }
    Label(name, Type.text(13, FontWeight.SemiBold), color = ink.mutedText, lines = 1)
}

@Composable
private fun AddCard(onClick: () -> Unit) {
    val source = remember { MutableInteractionSource() }
    val line = ink.mutedText
    Column(
        Modifier.fillMaxWidth().height(400.dp).clip(RoundedCornerShape(30.dp)).background(ink.well)
            .drawBehind {
                val dash = 12.dp.toPx()
                drawRoundRect(line, cornerRadius = CornerRadius(30.dp.toPx()), style = Stroke(6.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(dash, dash))))
            }
            .press(source, action = onClick).semantics { contentDescription = "Add a profile" },
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(20.dp, Alignment.CenterVertically),
    ) {
        Box(Modifier.size(128.dp).background(ink.accentEdge, CircleShape).padding(bottom = 6.dp).background(ink.accent, CircleShape), contentAlignment = Alignment.Center) {
            Glyph(R.drawable.ic_add, 88, ink.onAccent)
        }
        Label("Add a profile", Type.label(18))
    }
}

// MARK: - A new one

/** Name and picture, filled in already. Then, if someone else here has no account, one of the two gets one. */
@Composable
internal fun NewProfile(players: PhonePlayers, safe: SafeArea) {
    val together = players.game.together
    var name by remember { mutableStateOf(PlayerName.random()) }
    var avatar by remember { mutableStateOf<String?>(Avatar.groups.first().avatars.random().id) }
    var photo by remember { mutableStateOf<OwnPhoto?>(null) }
    var busy by remember { mutableStateOf(false) }
    var problem by remember { mutableStateOf<String?>(null) }

    /** The pictures are open. */
    var picking by remember { mutableStateOf(false) }

    /** Who has no account, once Create found someone. */
    var unlinked by remember { mutableStateOf<PhoneProfile?>(null) }

    /** Linking the new one instead: they exist at the relay from here on. */
    var draft by remember { mutableStateOf<ProfileDraft?>(null) }
    val activity = LocalActivity.current

    fun work(what: suspend () -> Unit) {
        if (busy) return
        busy = true
        problem = null
        together.scope.launch {
            try {
                what()
            } catch (e: RelayFailure) {
                problem = e.message
            } finally {
                busy = false
            }
        }
    }
    suspend fun make(): ProfileDraft = draft ?: players.draft(name.trim(), avatar)
    suspend fun start(linked: Boolean) {
        val made = make()
        // Else it may have one from the Google account just linked.
        photo?.let(made.photos::pick)
        if (!players.add(made, linked)) {
            players.drop(made)
            problem = PhonePlayers.NO_ROOM
        }
    }
    fun back() {
        if (busy) return
        val made = draft
        when {
            made != null -> work {
                players.drop(made)
                draft = null
            }
            unlinked != null -> unlinked = null
            else -> together.sheet = Sheet.Profiles
        }
    }

    val other = unlinked
    val made = draft
    if (other == null && picking) {
        AvatarPage(avatar, photo?.image, name, safe, { picking = false }, { photo = it }) { avatar = it }
        return
    }
    if (other == null) {
        FormPage("New Profile", safe, ::back, problem, buttons = {
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                MenuButton("Cancel", ::back, Modifier.weight(1f), enabled = !busy)
                MenuButton(if (busy) "Creating…" else "Create", {
                    work {
                        val waits = players.findUnlinked()
                        if (waits == null) start(linked = false) else unlinked = waits
                    }
                }, Modifier.weight(1f), primary = true, enabled = !busy && name.isNotBlank())
            }
        }) {
            AvatarKey(avatar, photo?.image, name, enabled = !busy, Modifier.align(Alignment.CenterHorizontally)) { picking = true }
            GameCard(padding = PaddingValues(horizontal = 16.dp, vertical = 10.dp), spacing = 0) {
                NameField(name) { name = it }
                Label("Starts from level 1. Nothing is shared with the other profiles on this phone.", Type.text(13), color = ink.mutedText, align = TextAlign.Start)
            }
            // Play Games is the first player's.
            GetBackCard(together, playGames = null, enabled = !busy) { proof -> work { players.addBack(proof) } }
            if (activity != null) TermsNote(activity)
        }
        return
    }

    FormPage("Link One", safe, ::back, problem, buttons = { MenuButton("Back", ::back, Modifier.fillMaxWidth(), enabled = !busy) }) {
        // Only the one playing can be linked from here, and only with a player profile.
        val isMine = other.id == players.list.playing && other.playerId != null
        if (made == null && isMine) {
            LinkCardFor(other.name, other.avatar, together.photos.photo, "Only one profile on a phone can go without an account. Link ${other.name}, and ${name.trim()} can start right away.") {
                LinkMine(together.links, together, enabled = !busy) { linked ->
                    players.setLinked(linked)
                    if (linked) work { start(linked = false) }
                }
            }
            SmallKey(if (busy) "One moment…" else "Link ${name.trim()} instead", { work { draft = make() } }, Modifier.fillMaxWidth(), enabled = !busy)
        } else if (made == null) {
            LinkCardFor(name.trim(), avatar, photo?.image, "Only one profile on a phone can go without an account, and that is ${other.name}. Link ${name.trim()} to start.") {
                MenuButton(if (busy) "One moment…" else "Link ${name.trim()}", { work { draft = make() } }, primary = true, enabled = !busy)
            }
        } else {
            LinkCardFor(name.trim(), avatar, photo?.image, "${other.name} has no account, so ${name.trim()} needs one.") {
                DraftLink(players, made, enabled = !busy) { work { start(linked = true) } }
            }
        }
    }
}

@Composable
private fun LinkCardFor(name: String, avatar: String?, photo: ImageBitmap?, text: String, content: @Composable ColumnScope.() -> Unit) =
    GameCard(Modifier.fillMaxWidth(), padding = PaddingValues(18.dp), spacing = 14, align = Alignment.CenterHorizontally) {
        AvatarView(avatar, name, 88, photo = photo)
        Label(text, Type.text(15))
        content()
    }

@Composable
private fun DraftLink(players: PhonePlayers, draft: ProfileDraft, enabled: Boolean, onLinked: () -> Unit) =
    LinkForm(draft.links, players.game.together.google, playGames = null, enabled, draft.photos, isHere = { players.list.playerNamed(it, otherThan = "")?.name }, move = { draft.profile.moved(it) }) { if (it) onLinked() }

// MARK: - Getting a profile back

/** Played before, with an account linked: signing in there brings the profile to this phone. [onProof] takes it from there. */
@Composable
internal fun GetBackCard(together: Together, playGames: PlayGamesAccount?, enabled: Boolean, onProof: (AccountProof) -> Unit) {
    val activity = LocalActivity.current ?: return
    val google = together.google
    if (google == null && playGames == null) return
    var asking by remember { mutableStateOf(false) }
    var problem by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    fun ask(sheet: suspend () -> AccountProof?) {
        if (asking || !enabled) return
        asking = true
        problem = null
        scope.launch {
            try {
                sheet()?.let(onProof)
            } catch (e: RelayFailure) {
                problem = e.message
            } finally {
                asking = false
            }
        }
    }
    GameCard(Modifier.fillMaxWidth(), spacing = 12) {
        Label("Played before?", Type.label(16), Modifier.fillMaxWidth(), align = TextAlign.Start)
        Label("Sign in with the account you linked to get your player ID, name and friends back.", Type.text(14), Modifier.fillMaxWidth(), ink.softText, TextAlign.Start)
        if (playGames != null) SmallKey("Sign in with Play Games", { ask { playGames.code(activity)?.let(AccountProof::playGames) } }, Modifier.fillMaxWidth(), enabled = enabled && !asking)
        if (google != null) SmallKey("Sign in with Google", { ask { together.links.proveGoogle { google.token(activity, it) } } }, Modifier.fillMaxWidth(), enabled = enabled && !asking)
        problem?.let { Label(it, Type.text(14, FontWeight.SemiBold), color = ink.gameOver) }
    }
}

// MARK: - Linked accounts

/** For the one playing. [onChange] says whether an account is linked now. */
@Composable
private fun LinkMine(links: AccountLinks, together: Together, enabled: Boolean = true, known: LinkState? = null, onChange: (Boolean) -> Unit) {
    val players = LocalGame.current.players
    LinkForm(
        links, together.google, together.playGames, enabled, together.photos, isHere = { id -> players?.list?.let { it.playerNamed(id, otherThan = it.playing) }?.name },
        move = { together.profile.moved(it) }, known, onChange,
    )
}

/** Play Games, Google, or an address and the code sent there; then maybe a choice when the account already belongs to another profile. */
@Composable
private fun LinkForm(
    links: AccountLinks,
    google: GoogleAccount?,
    playGames: PlayGamesAccount?,
    enabled: Boolean,
    /** For the photo of the Google account they sign in with. */
    photos: OwnPhotos,
    /** The name of the profile on this phone that already is this player. */
    isHere: (playerId: String) -> String?,
    /** They are this player from now on. */
    move: suspend (MyProfile) -> Unit,
    /** Null: asked when it opens. */
    known: LinkState? = null,
    onChange: (Boolean) -> Unit,
) {
    var state by remember { mutableStateOf(known) }
    var email by remember { mutableStateOf("") }
    var code by remember { mutableStateOf("") }
    var sent by remember { mutableStateOf(false) }
    var taken by remember { mutableStateOf<LinkConflict?>(null) }
    var joining by remember { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var problem by remember { mutableStateOf<String?>(null) }

    /** What they signed in with last, until it's known whose profile its photo goes to. */
    var proof by remember { mutableStateOf<AccountProof?>(null) }
    val scope = rememberCoroutineScope()
    val activity = LocalActivity.current
    fun work(what: suspend () -> Unit) {
        if (busy) return
        busy = true
        problem = null
        scope.launch {
            try {
                what()
            } catch (e: RelayFailure) {
                problem = e.message
            } finally {
                busy = false
            }
        }
    }
    LaunchedEffect(links) { if (known == null) work { state = links.load() } }

    fun send() = work {
        proof = null
        links.sendCode(email)
        code = ""
        sent = true
    }
    suspend fun linked() {
        proof?.let { photos.takeGoogle(it, google) }
        onChange(true)
    }
    suspend fun take(outcome: LinkOutcome) = when (outcome) {
        is LinkOutcome.Linked -> linked()
        is LinkOutcome.Taken -> {
            val name = isHere(outcome.conflict.found.id)
            if (name == null) taken = outcome.conflict else {
                sent = false
                problem = "$name on this phone already uses this ${outcome.conflict.account}. Use another one."
            }
        }
    }
    fun settle(choice: suspend () -> MyProfile) = work {
        move(choice())
        linked()
    }

    /** Null: they closed the sheet. */
    suspend fun link(with: AccountProof?) {
        if (with == null) return
        proof = with
        take(links.link(with))
    }

    val free = enabled && !busy
    val conflict = taken
    val withGoogle = google.takeIf { state?.offers(LinkState.GOOGLE) == true }
    val withGames = playGames.takeIf { state?.offers(LinkState.PLAY_GAMES) == true }
    val withEmail = state?.offers(LinkState.EMAIL) == true
    Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        when {
            conflict != null && joining -> {
                Label("Which name and ID stay? Friends of both are kept. The other player ID is gone for good.", Type.text(15))
                for (card in listOf(conflict.found, conflict.mine)) {
                    val id = PlayerProfile.formatted(card.id)
                    SmallKey("${card.name} · $id", { settle { links.join(conflict, keepsFound = card === conflict.found) } }, Modifier.fillMaxWidth(), enabled = free, label = "Keep ${card.name}, $id")
                }
                TextLink("Back", { if (free) joining = false })
            }
            conflict != null -> {
                AvatarView(conflict.found.avatar, conflict.found.name, 64)
                Label(
                    "This ${conflict.account} already has a profile: ${conflict.found.name}, with ${count(conflict.found.friends, "friend")}." +
                        if (conflict.mine.goes) " Using it here deletes the player ID and friends of ${conflict.mine.name}. Levels, rings and gems on this phone stay." else "",
                    Type.text(15),
                )
                MenuButton("Use ${conflict.found.name}", { settle { links.useFound(conflict) } }, primary = true, enabled = free)
                MenuButton("Join Both Into One", { joining = true }, enabled = free)
                TextLink("Use another account", {
                    if (free) {
                        taken = null
                        sent = false
                    }
                })
            }
            state != null && withGames == null && withGoogle == null && !withEmail -> if (state?.isLinked == false) Label("Linking accounts isn’t available yet.", Type.text(15, FontWeight.SemiBold), color = ink.softText)
            !sent -> {
                if (withGames != null && activity != null) {
                    MenuButton("Link Play Games", { work { link(withGames.code(activity)?.let(AccountProof::playGames)) } }, enabled = free)
                }
                if (withGoogle != null && activity != null) {
                    MenuButton("Link Google", { work { link(links.proveGoogle { withGoogle.token(activity, it) }) } }, enabled = free)
                }
                if (withEmail && activity != null && (withGames != null || withGoogle != null)) Label("or", Type.text(14, FontWeight.SemiBold), color = ink.softText)
                if (!withEmail && state != null) return@Column
                BoxedField(email, { email = it.take(254) }, "Email address", "Email address", KeyboardCapitalization.None)
                MenuButton(if (busy) "One moment…" else "Send Code", ::send, primary = true, enabled = free && state != null && AccountLinks.looksLikeEmail(email))
            }
            else -> {
                Label("We sent a 6-digit code to ${email.trim()}.", Type.text(15), color = ink.softText)
                BoxedField(code, { text -> code = text.filter(Char::isDigit).take(6) }, "Code", "6-digit code", KeyboardCapitalization.None)
                MenuButton(if (busy) "One moment…" else "Link", { work { take(links.linkEmail(code)) } }, primary = true, enabled = free && code.length == 6)
                TextLink("Use another email", { if (free) sent = false })
            }
        }
        problem?.let { Label(it, Type.text(14, FontWeight.SemiBold), color = ink.gameOver) }
        if (state == null && !busy) TextLink("Try Again", { work { state = links.load() } })
    }
}

private val LinkConflict.account get() = when (provider) {
    LinkState.GOOGLE -> "Google account"
    LinkState.PLAY_GAMES -> "Play Games account"
    else -> "email address"
}

/** What gets the player ID, name and friends back on a new phone. */
@Composable
internal fun AccountSheet(together: Together, close: () -> Unit) {
    val players = LocalGame.current.players
    var state by remember { mutableStateOf<LinkState?>(null) }
    var problem by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    fun work(what: suspend () -> LinkState) {
        if (busy) return
        busy = true
        problem = null
        scope.launch {
            try {
                state = what().also { players?.setLinked(it.isLinked) }
            } catch (e: RelayFailure) {
                problem = e.message
            } finally {
                busy = false
            }
        }
    }
    LaunchedEffect(Unit) { work { together.links.load() } }
    Dialog("Linked Account", close, "Link an account to get your player ID, name and friends back on a new phone. Levels, rings and gems aren’t part of it.") {
        val links = state?.links.orEmpty()
        for (link in links) Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
            together.photos.google?.takeIf { link.provider == LinkState.GOOGLE }?.let { AvatarView(null, "", 34, photo = it) }
            Column(Modifier.weight(1f)) {
                Label(link.title, Type.label(16), align = TextAlign.Start)
                link.label?.takeIf { it.isNotBlank() }?.let { Label(it, Type.text(14), color = ink.softText, align = TextAlign.Start, lines = 1, shrinkTo = 0.7f) }
            }
            SmallKey("Remove", {
                // Only one profile on a phone goes without.
                if (links.size == 1 && players != null && !players.list.mayUnlink(players.list.playing)) {
                    problem = "${players.list.all.first { !it.linked }.name} on this phone has no account. Only one profile can go without."
                } else work { together.links.remove(link.provider).also { if (link.provider == LinkState.GOOGLE) together.photos.takeGoogle(null) } }
            }, enabled = !busy, label = "Remove ${link.title}")
        }
        // What else there is to link.
        state?.let { known -> key(known) { LinkMine(together.links, together, known = known) { work { together.links.load() } } } }
        problem?.let { Label(it, Type.text(14, FontWeight.SemiBold), color = ink.gameOver) }
        MenuButton("Done", close)
    }
}
// MARK: - Shared with Make a Profile and Edit Player

/** The player's picture with a pencil on it: a tap opens [AvatarPage]. */
@Composable
internal fun AvatarKey(avatar: String?, photo: ImageBitmap?, name: String, enabled: Boolean, modifier: Modifier = Modifier, onClick: () -> Unit) = Box(
    modifier.press(remember { MutableInteractionSource() }, enabled, action = onClick).semantics { contentDescription = "Change avatar" },
) {
    AvatarView(avatar, name, 88, photo = photo)
    Box(
        Modifier.align(Alignment.BottomEnd).offset(x = 4.dp, y = 2.dp).size(32.dp).background(ink.accentEdge, CircleShape).border(2.5.dp, Color.White, CircleShape).padding(2.5.dp).background(ink.accent, CircleShape),
        contentAlignment = Alignment.Center,
    ) { Glyph(R.drawable.ic_edit, 17, ink.onAccent) }
}

/** Every picture to choose from, with the chosen one on top. The page it came from saves the choice. */
@Composable
internal fun AvatarPage(
    avatar: String?, photo: ImageBitmap?, name: String, safe: SafeArea, onDone: () -> Unit, onPhoto: (OwnPhoto?) -> Unit, onAvatar: (String?) -> Unit,
) {
    /** A photo is on its way. */
    var fetching by remember { mutableStateOf(false) }
    val done = { if (!fetching) onDone() }
    FormPage("Choose Avatar", safe, done, null, buttons = { MenuButton("Done", done, primary = true, enabled = !fetching) }, top = {
        if (photo == null) AvatarView(avatar, name, 88) else Row(horizontalArrangement = Arrangement.spacedBy(28.dp)) {
            Face("You see", avatar, name, photo)
            Face("Others see", avatar, name, null)
        }
    }) {
        PhotoCard(photo != null, fetching, { fetching = it }, onPhoto)
        AvatarCard(avatar, onAvatar)
    }
}

@Composable
private fun Face(title: String, avatar: String?, name: String, photo: ImageBitmap?) = Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
    AvatarView(avatar, name, 88, photo = photo)
    Label(title, Type.label(13), color = ink.mutedText)
}

/** The player's own photo, from their Google account or from this phone. */
@Composable
private fun PhotoCard(hasPhoto: Boolean, fetching: Boolean, onFetching: (Boolean) -> Unit, onPhoto: (OwnPhoto?) -> Unit) {
    val google = LocalGame.current.together.google
    val activity = LocalActivity.current
    val files = LocalContext.current.contentResolver
    var problem by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()

    /** Null from [get]: the player closed Google's sheet. */
    fun fetch(get: suspend () -> OwnPhoto?) {
        if (fetching) return
        onFetching(true)
        problem = null
        scope.launch {
            try {
                get()?.let(onPhoto)
            } catch (e: RelayFailure) {
                problem = e.message
            } finally {
                onFetching(false)
            }
        }
    }
    // The system's own page: the game only gets the one picture, so it asks for no permission.
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { at -> if (at != null) fetch { OwnPhoto.chosen(files, at) } }
    GameCard(spacing = 12) {
        Tag("Your photo")
        if (google != null && activity != null) {
            SmallKey(if (fetching) "One moment…" else "Use my Google photo", { fetch { google.ownPhoto(activity) } }, Modifier.fillMaxWidth(), R.drawable.ic_account_circle, enabled = !fetching)
        }
        SmallKey("Upload a photo", {
            problem = null
            try {
                picker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
            } catch (_: ActivityNotFoundException) {
                problem = "This phone has no app to pick a photo with."
            }
        }, Modifier.fillMaxWidth(), R.drawable.ic_image, enabled = !fetching)
        if (hasPhoto) SmallKey("Remove photo", {
            problem = null
            onPhoto(null)
        }, Modifier.fillMaxWidth(), R.drawable.ic_close, enabled = !fetching)
        Label("Only you see it, on this phone.", Type.text(13), color = ink.mutedText)
        problem?.let { Label(it, Type.text(14, FontWeight.SemiBold), color = ink.gameOver) }
    }
}

@Composable
internal fun AvatarCard(avatar: String?, onChange: (String?) -> Unit) = GameCard(spacing = 12) {
    Tag("Avatar other players see")
    for (group in Avatar.groups) {
        Label(group.title, Type.label(16), Modifier.padding(top = 4.dp).semantics { heading() })
        for (row in group.avatars.chunked(4)) Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceAround) {
            for (choice in row) {
                val source = remember { MutableInteractionSource() }
                val chosen = choice.id == avatar
                Box(
                    // Again clears it, back to the name's first letter.
                    Modifier.size(64.dp).press(source) { onChange(if (chosen) null else choice.id) }
                        .semantics { contentDescription = choice.name; selected = chosen }
                        .then(if (chosen) Modifier.border(3.dp, ink.accentEdge, CircleShape) else Modifier),
                    contentAlignment = Alignment.Center,
                ) { AvatarView(choice.id, "", 52) }
            }
        }
    }
}

@Composable
internal fun ColumnScope.TermsNote(activity: android.app.Activity) {
    Label("By making a profile you agree to the Terms of Use: no offensive names, abuse or cheating. See also the Privacy Policy.", Type.text(13), Modifier.fillMaxWidth(), ink.softText)
    Row(Modifier.align(Alignment.CenterHorizontally)) {
        TextLink("Terms of Use", { PlayStore.open(activity, "https://staylow.io/terms/") }, color = ink.sky)
        TextLink("Privacy Policy", { PlayStore.open(activity, "https://staylow.io/privacy/") }, color = ink.sky)
    }
}
