package com.mujassir.staylow

import android.Manifest
import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.Settings
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.core.content.FileProvider
import com.mujassir.staylow.device.PhoneParts
import com.mujassir.staylow.engine.HapticCue
import com.mujassir.staylow.engine.MatchAssist
import com.mujassir.staylow.engine.MatchBars
import com.mujassir.staylow.engine.MatchMode
import com.mujassir.staylow.engine.MatchRunResult
import com.mujassir.staylow.engine.RunState
import com.mujassir.staylow.net.AccountLinks
import com.mujassir.staylow.net.Friend
import com.mujassir.staylow.net.GameInvite
import com.mujassir.staylow.net.GameInvites
import com.mujassir.staylow.net.InviteLine
import com.mujassir.staylow.net.InvitePlace
import com.mujassir.staylow.net.JoinAsk
import com.mujassir.staylow.net.MatchCenter
import com.mujassir.staylow.net.MatchPhase
import com.mujassir.staylow.net.MatchStage
import com.mujassir.staylow.net.OwnCodes
import com.mujassir.staylow.net.OwnStatus
import com.mujassir.staylow.net.Person
import com.mujassir.staylow.net.PlayerIdentity
import com.mujassir.staylow.net.PlayerName
import com.mujassir.staylow.net.PlayerProfile
import com.mujassir.staylow.net.ProfileStore
import com.mujassir.staylow.net.Relation
import com.mujassir.staylow.net.RelayRooms
import com.mujassir.staylow.net.ReportReason
import com.mujassir.staylow.net.VoiceChat
import com.mujassir.staylow.net.VoiceEngine
import com.mujassir.staylow.net.inviteWait
import com.mujassir.staylow.net.invitee
import com.mujassir.staylow.progression.LadderMatch
import com.mujassir.staylow.progression.MatchRun
import com.mujassir.staylow.progression.Notice
import com.mujassir.staylow.progression.NoticePlayer
import com.mujassir.staylow.progression.TogetherState
import com.mujassir.staylow.ui.ShareCard
import java.io.File
import java.util.UUID
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** Who a report or a block is about, by public player ID. */
data class SafetyPerson(val id: String, val name: String)

/** A page or question over everything else, one at a time. */
sealed interface Sheet {
    /** [next]: what the player wanted to do that needs a profile. */
    class MakeProfile(val next: (() -> Unit)? = null) : Sheet
    data object EditPlayer : Sheet

    /** Everyone who plays on this phone. */
    data object Profiles : Sheet
    data object NewProfile : Sheet

    /** What is linked to the player's profile. */
    data object Account : Sheet
    data object EnterCode : Sheet

    /** The captain's list of games. */
    data object PickGame : Sheet

    /** A game is waiting: [next] leaves it. */
    class Leave(val next: () -> Unit) : Sheet

    /** Why the game wants the microphone, before Android asks. */
    class Mic(val answer: CompletableDeferred<Boolean>) : Sheet

    /** Android said no and won't ask again: only its settings can allow the microphone. */
    data object MicOff : Sheet
    class Menu(val title: String, val choices: List<Choice>) : Sheet
    data class Report(val person: SafetyPerson) : Sheet
    data class ReportSent(val person: SafetyPerson) : Sheet
    data class Block(val person: SafetyPerson) : Sheet
    data class Nickname(val friend: Friend) : Sheet
    data class RemoveFriend(val friend: Friend) : Sheet

    /** Another player's profile. */
    data class Player(val person: Person) : Sheet

    /** What came of Add Friend. */
    data class Added(val text: String) : Sheet
    data class DidntWork(val text: String) : Sheet
}

/** What the Friends page shows. */
enum class FriendsPart(val title: String) { FRIENDS("Friends"), FIND("Find Players"), REQUESTS("Requests"), BLOCKED("Blocked") }

class Choice(val text: String, val icon: Int, val isDanger: Boolean = false, val enabled: Boolean = true, val action: () -> Unit)

/** Games with others: the match, the player's profile and friends, and voice chat, joined to the rest of the game. */
@Stable
class Together(
    private val game: GameModel,
    private val context: Context,
    parts: PhoneParts,
    /** Only for this player's own eyes: what goes to others is [avatar]. */
    val photos: OwnPhotos,
) : MatchStage, MatchRun, ProfileStore, OwnCodes, GameInvites {
    /** Work here ends with the app. One failure doesn't stop the rest. */
    val scope = MainScope()
    val clock = parts.clock

    private val identity = PlayerIdentity(parts.api, parts.signIn, parts.vault, scope)
    val profile = PlayerProfile(identity, InviteLine(parts.api, identity), parts.secrets, this, { saved.name.trim() }, { name -> change { copy(name = name) } })
    val links = AccountLinks(identity)

    /** Null: not on this phone. */
    val google = parts.google
    val playGames = parts.playGames
    val notifications = Notifications(game, context, scope, profile, parts.push)
    private val phoneVoice = lazy { parts.voice { voice.engineEvent(it) } }
    val voice: VoiceChat = VoiceChat(LateVoice { phoneVoice.value }, identity, scope, ::askForMic, clock)
    val center = MatchCenter(
        scope, parts.nearby, parts.rooms ?: RelayRooms(parts.api, identity, scope), voice, this, this,
        BuildConfig.VERSION_NAME, clock, UUID.randomUUID().toString().take(8).uppercase(),
    ).also { it.stage = this }

    var match by mutableStateOf(center.state.value)
        private set
    var player by mutableStateOf(profile.state.value)
        private set
    var talk by mutableStateOf(voice.state.value)
        private set
    var sheet by mutableStateOf<Sheet?>(null)

    /** Friends being added, answered or removed: their buttons wait. */
    var busy by mutableStateOf(emptySet<String>())
        private set

    private val saved get() = game.profile.device.together
    private fun change(edit: TogetherState.() -> TogetherState) =
        game.profile.changeTogether(edit)

    init {
        scope.launch {
            center.state.collect { match = it }
        }
        scope.launch { profile.state.collect { player = it } }
        // The yes to our own ask: we join without a question.
        scope.launch { snapshotFlow { acceptedInvite }.collect { it?.let(game::join) } }
        // In another game now.
        scope.launch { snapshotFlow { canBeInvited }.collect { if (!it) profile.stopAsking() } }
        profile.onLeft = photos::forget
        profile.onSent = center::heard
        profile.onAdded = notifications::offer
        // The notification list's Earlier part.
        profile.onFriends = { friends, me -> game.profile.changeNotices { heard(friends.map { NoticePlayer(it.id, it.shownName, it.avatar) }, me, game.profile.nowMs) } }
        profile.onAccepted = { game.profile.changeNotices { accepted(NoticePlayer(it.id, it.shownName, it.avatar), game.profile.nowMs) } }
        profile.onMissed = { game.profile.note(Notice.missedInvite(it.id, it.name, it.avatar, game.profile.nowMs)) }
        profile.onForget = { id -> game.profile.changeNotices { if (id == null) withoutPlayers() else forgetting(id) } }
        scope.launch {
            voice.state.collect {
                talk = it
                game.sounds?.duck(it.someoneTalking)
            }
        }
    }

    // MARK: - Kept on the phone

    override var savedProfile: String?
        get() = saved.profile
        set(value) = change { copy(profile = value) }
    override var deleted: Boolean
        get() = saved.profileDeleted
        set(value) = change { copy(profileDeleted = value) }

    override fun load(): List<String> = saved.ownCodes
    override fun save(codes: List<String>) = change { copy(ownCodes = codes) }

    /** As typed on the Multiplayer page. */
    val typedName: String get() = saved.name
    fun typeName(name: String) = change { copy(name = PlayerName.cut(name)) }

    /** The player stopped typing. */
    fun nameTyped() {
        center.nameChanged()
        scope.launch { profile.nameChanged() }
    }

    // MARK: - MatchStage

    override val engine get() = game.engine
    override val playerName: String
        get() {
            val mine = saved.name.trim()
            val me = profile.state.value.me
            // Our own word list, then the relay's word on it.
            return PlayerName.shown(if (mine.isNotEmpty() && me?.nameRefused != true) mine else me?.name.orEmpty())
        }

    override val ladder: MatchBars.Player
        get() = MatchBars.Player(game.profile.rank.title.ordinal, game.profile.season.tier.ordinal)

    override fun startMatch(seed: ULong, mode: MatchMode, countdown: Double, bars: Int) {
        // No question may cover a run. Voice then starts by listening only.
        (sheet as? Sheet.Mic)?.answer?.complete(false)
        sheet = null
        game.startMatch(seed, mode, countdown, bars)
    }

    override fun leaveMatch() = game.leaveMatch()

    override fun matchDecided(mode: MatchMode, seconds: Int, won: Boolean, online: Boolean, opponents: List<String>) {
        game.profile.recordLadderMatch(
            LadderMatch(
                mode = mode.wireName, group = mode.group.name.lowercase(), seconds = seconds, won = won,
                online = online, versus = mode != MatchMode.TAG_DUO, opponents = opponents,
            ),
            // Safe landings on the match's special bars count like Arcade's.
            landings = engine.landings,
        )
    }
    override fun buzz() = game.haptics.play(HapticCue.UI)
    override fun shareInvite(text: String) = share(text)
    override fun showTeam(online: Boolean) = game.showTeam(online)

    fun share(text: String) {
        val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text)
        context.startActivity(Intent.createChooser(send, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }

    /** A score or a win: its moving or still picture with its text. Just the text if the picture can't be made. */
    internal fun share(result: ShareCard.Result) {
        if (sharing) return
        sharing = true
        val card = ShareCard.of(playerName, avatar, result)
        scope.launch {
            try {
                val picture = withContext(Dispatchers.Default) { runCatching { save(card) }.getOrNull() } ?: return@launch share(card.text)
                // Play Again was quicker: no share sheet over the new run.
                if (game.runState in listOf(RunState.COUNTDOWN, RunState.PLAY, RunState.PAUSED)) return@launch
                val send = Intent(Intent.ACTION_SEND).setType(card.type).putExtra(Intent.EXTRA_STREAM, picture).putExtra(Intent.EXTRA_TEXT, card.text)
                    .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                // Lets the share sheet itself show the picture.
                send.clipData = ClipData.newRawUri(null, picture)
                context.startActivity(Intent.createChooser(send, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION))
            } finally {
                sharing = false
            }
        }
    }

    /** A shared picture is being made. */
    internal var sharing by mutableStateOf(false)
        private set

    /** A new name each time, as apps remember pictures by it. Yesterday's are cleared. */
    private fun save(card: ShareCard): Uri {
        val folder = File(context.cacheDir, "share").apply { mkdirs() }
        val now = System.currentTimeMillis()
        folder.listFiles()?.forEach { if (now - it.lastModified() > 86_400_000) it.delete() }
        val file = File(folder, "stay-low-$now.${card.type.substringAfter('/')}")
        file.outputStream().buffered().use { card.write(context, it) }
        return FileProvider.getUriForFile(context, "${context.packageName}.share", file)
    }

    // MARK: - MatchRun

    override fun onStep() = center.localStep()
    override fun onDown(result: MatchRunResult): Boolean = center.localDown()
    override fun onEnded(result: MatchRunResult) = center.localRunEnded(result)
    override fun onBurst() = center.localBurst()
    override fun onAssist(assist: MatchAssist, seconds: Double) = center.localAssist(assist, seconds)

    // MARK: - The Multiplayer page

    fun openPage() {
        if (!saved.used) change { copy(used = true) }
        showPresence(onMenus = true)
        center.openPage()
    }

    /** On the menus, phones nearby can ask this one to play, once the player has seen Multiplayer. */
    fun showPresence(onMenus: Boolean) {
        center.setPresence(onMenus && saved.used)
        lookForWaiting()
    }

    private val invitePlace: InvitePlace
        get() = when (game.runState) {
            RunState.COUNTDOWN, RunState.PLAY, RunState.PAUSED -> InvitePlace.RUN
            // Also between matches, with the team still together.
            else -> if (match.phase != MatchPhase.IDLE || game.runState == RunState.TITLE && game.screen in PLAYER_SCREENS) InvitePlace.MULTIPLAYER else InvitePlace.MENUS
        }

    /** What to tell those whose invites wait here (#98), with the invites; null when there are none. */
    private val ownReport: Pair<OwnStatus, List<String>>?
        get() = player.gameInvites.map { "${it.id} ${it.code}" }.ifEmpty { null }?.let { invites ->
            val status = when {
                invitePlace == InvitePlace.RUN || match.phase == MatchPhase.PLAYING -> OwnStatus.PLAYING
                canBeInvited -> OwnStatus.FREE
                else -> OwnStatus.TEAM
            }
            status to invites
        }

    private var inForeground = true
    private var looking: Job? = null

    /** Friends' games and friend requests, in a run too: told on the live line, and looked for. Looking also shows us online to friends. */
    private fun lookForWaiting() {
        if (!inForeground) {
            looking?.cancel()
            looking = null
        } else if (looking == null) {
            looking = scope.launch {
                launch { profile.keepInviteLine() }
                launch { snapshotFlow { ownReport }.collectLatest { report -> report?.let { profile.report(it.first) } } }
                // Friends see that we're in a team; again when it changes or the profile is another.
                launch {
                    snapshotFlow { player.me?.id?.takeUnless { player.needsProfile }?.let { it to match.teamState } }
                        .collectLatest { report -> report?.let { profile.report(it.second) } }
                }
                // The line came or went: look at once, for what was missed. With it the place doesn't matter.
                combine(snapshotFlow { invitePlace }, profile.invitesLive) { place, live -> place.takeUnless { live } }
                    .distinctUntilChanged().collectLatest { place ->
                        while (true) {
                            val answered = profile.checkWaiting()
                            delay(inviteWait(place ?: InvitePlace.MENUS, answered, profile.invitesSlow, live = place == null) * 1000L)
                        }
                    }
            }
        }
    }

    /** Online play needs a profile, so everyone in a room can be reported and blocked. */
    fun online(action: () -> Unit) {
        if (profile.state.value.needsProfile) sheet = Sheet.MakeProfile(action) else action()
    }

    fun shareCode() = online(center::shareCode)
    fun createGame() = online { center.createGame() }

    /** Asks this player into our online game, making one first if there is none. */
    fun invite(person: Person) = online { center.invite(person.invitee()) }

    /** From Friends: to the team, with this friend asked. */
    fun playWith(friend: Friend) {
        game.open(Screen.ARCADE)
        invite(friend)
    }

    fun joinLinkedGame() = online {
        game.showTeam(online = true)
        center.joinLinkedGame()
    }

    /** Anything that goes elsewhere, with a game waiting, asks first. */
    fun leavingFirst(action: () -> Unit) {
        if (center.state.value.let { it.inTeam || it.inMatchLobby }) {
            sheet = Sheet.Leave(action)
        } else {
            center.dismissProblem()
            action()
        }
    }

    /**
     * Other screens and a run alone leave the team together: it's on Arcade on coming back, and the
     * game starts wherever everyone is.
     */
    fun keepingTeam(action: () -> Unit) = if (center.state.value.isInOnlineTeam) action() else leavingFirst(action)

    // MARK: - Asking players into a game

    override suspend fun send(playerId: String, code: String) {
        profile.invite(playerId, code)
        notifications.offer()
    }
    override fun takeBack(playerId: String) {
        scope.launch { profile.takeBackInvite(playerId) }
    }

    override val profileId: String? get() = profile.state.value.let { if (it.needsProfile) null else it.me?.id }
    override val avatar: String? get() = profile.state.value.let { if (it.needsProfile) null else it.me?.avatar }

    /** On a menu and in no game or team: a friend's invite can show. */
    val canBeInvited: Boolean get() = match.phase == MatchPhase.IDLE || match.phase == MatchPhase.DISCOVERING

    /** The yes to our own ask, once we're on a menu. */
    val acceptedInvite: GameInvite?
        get() {
            val asking = player.asking ?: return null
            if (!canBeInvited || game.runState != RunState.TITLE || game.tutorial != null) return null
            return player.gameInvites.firstOrNull { it.id == asking.id }
        }

    fun askToJoin(person: Person) {
        scope.launch { profile.askToJoin(person.id, person.shownName) }
    }

    fun stopAsking() {
        scope.launch { profile.stopAsking() }
    }

    /** Someone who wants to join our team, while there is a place. After a match, not during it. */
    val joinAsk: JoinAsk? get() = player.joinAsks.firstOrNull { match.hasPlace(it.id) }

    /** For the notification list: game invites that can be joined now, and asks there is a place for. */
    val waitingInvites: List<GameInvite> get() = if (canBeInvited && !player.needsProfile) player.gameInvites else emptyList()
    val waitingAsks: List<JoinAsk> get() = if (player.needsProfile) emptyList() else player.joinAsks.filter { match.hasPlace(it.id) }

    /** Everything that waits for an answer: the bell's count, with what's new. */
    val waiting: Int get() = waitingInvites.size + waitingAsks.size + if (player.needsProfile) 0 else player.received.size

    /** Yes: a place is kept for them, and their phone takes our invite by itself. */
    fun letIn(ask: JoinAsk) {
        scope.launch {
            if (!profile.answer(ask, yes = true)) return@launch
            // Else started or filled meanwhile.
            if (center.state.value.hasPlace(ask.id)) center.invite(ask.invitee()) else profile.answer(ask, yes = false)
        }
    }

    fun enterCode() = online { sheet = Sheet.EnterCode }

    fun join(code: String) {
        sheet = null
        center.joinCode(code)
    }

    /** False when it isn't one of ours. */
    fun openLink(link: String): Boolean = center.openLink(link)

    // MARK: - Friends

    fun act(id: String, work: suspend () -> Unit) {
        if (id in busy) return
        busy = busy + id
        scope.launch {
            try {
                work()
            } finally {
                busy = busy - id
            }
        }
    }

    fun addFriend(person: SafetyPerson) = act(person.id) {
        sheet = when (profile.add(person.id)) {
            Relation.FRIENDS -> Sheet.Added("You and ${person.name} are friends now.")
            Relation.SENT -> Sheet.Added("Request sent. You’ll be friends once ${person.name} accepts.")
            else -> didntWork()
        }
    }

    fun report(person: SafetyPerson, reason: ReportReason) {
        sheet = null
        scope.launch { sheet = if (profile.report(person.id, reason)) Sheet.ReportSent(person) else didntWork() }
    }

    fun block(person: SafetyPerson) {
        sheet = null
        scope.launch {
            when {
                !profile.block(person.id) -> sheet = didntWork()
                // A guest leaves the team, so there's no match to go back to.
                !match.isHost && match.isInMatch && !match.lobbyOpen && match.isMember(person.id) -> game.exitMatch()
                else -> center.partWays(person.id)
            }
        }
    }

    private fun didntWork() = Sheet.DidntWork(profile.state.value.problem ?: "Try again in a moment.")

    // MARK: - Voice

    /** Said "Not Now": don't ask again until the game is next opened. */
    private var micNotNow = false

    private val micAllowed get() = context.checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED

    /** The microphone button while it isn't allowed. */
    fun turnOnMic() {
        val asked = saved.micAsked
        micNotNow = false
        scope.launch { if (askForMic()) voice.micAllowed() else if (asked) sheet = Sheet.MicOff }
    }

    fun openSettings() {
        sheet = null
        context.startActivity(
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", context.packageName, null)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
    }

    private suspend fun askForMic(): Boolean {
        if (micAllowed) return true
        // Once. After a no, the player can only allow it in Android's settings.
        if (saved.micAsked || micNotNow) return false
        // Voice connecting again in a run: no question may cover it.
        if (game.runState != RunState.TITLE && !match.lobbyOpen) return false
        val answer = CompletableDeferred<Boolean>()
        val asking = Sheet.Mic(answer)
        sheet = asking
        try {
            return answer.await()
        } finally {
            if (sheet === asking) sheet = null
        }
    }

    fun micNotNow(asking: Sheet.Mic) {
        micNotNow = true
        asking.answer.complete(false)
    }

    /** Android's own answer. */
    fun micAnswered(asking: Sheet.Mic, allowed: Boolean) {
        change { copy(micAsked = true) }
        asking.answer.complete(allowed)
    }

    fun enterForeground() {
        inForeground = true
        lookForWaiting()
        notifications.enterForeground()
        center.enterForeground()
        if (phoneVoice.isInitialized()) phoneVoice.value.setInBackground(false)
        voice.enterForeground()
        // Back from Android's settings.
        if (micAllowed) voice.micAllowed()
    }

    fun enterBackground() {
        inForeground = false
        lookForWaiting()
        notifications.enterBackground()
        center.enterBackground()
        if (phoneVoice.isInitialized()) phoneVoice.value.setInBackground(true)
        voice.enterBackground()
    }

    /** Another player takes over this phone. */
    fun close() {
        sheet = null
        center.exitToHome()
        center.setPresence(false)
        notifications.close()
        scope.cancel()
    }

    private companion object {
        val PLAYER_SCREENS = setOf(Screen.ARCADE, Screen.MULTIPLAYER, Screen.FRIENDS)
    }
}

/** WebRTC takes a while to load: not before someone uses voice. */
private class LateVoice(private val phone: () -> VoiceEngine) : VoiceEngine {
    override suspend fun start(sendMic: Boolean) = phone().start(sendMic)
    override suspend fun accept(answer: String) = phone().accept(answer)
    override suspend fun answer(offer: String) = phone().answer(offer)
    override fun setMicOn(on: Boolean) = phone().setMicOn(on)
    override fun setVolume(mid: String, volume: Double) = phone().setVolume(mid, volume)
    override suspend fun levels() = phone().levels()
    override fun stop() = phone().stop()
}
