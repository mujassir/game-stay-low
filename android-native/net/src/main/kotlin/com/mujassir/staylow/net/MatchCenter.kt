package com.mujassir.staylow.net

import com.mujassir.staylow.engine.CareerTitle
import com.mujassir.staylow.engine.Course
import com.mujassir.staylow.engine.GameEngine
import com.mujassir.staylow.engine.MatchAssist
import com.mujassir.staylow.engine.MatchAttack
import com.mujassir.staylow.engine.MatchBall
import com.mujassir.staylow.engine.MatchBars
import com.mujassir.staylow.engine.MatchMode
import com.mujassir.staylow.engine.MatchOutcome
import com.mujassir.staylow.engine.MatchPlayer
import com.mujassir.staylow.engine.MatchRules
import com.mujassir.staylow.engine.MatchRunResult
import com.mujassir.staylow.engine.PopupTone
import com.mujassir.staylow.net.NearbyPlayer.Status
import kotlin.math.max
import kotlin.math.min
import kotlin.random.Random
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

/** The app around the match. */
interface MatchStage {
    val engine: GameEngine

    /** The name other players see. */
    val playerName: String
    /** [bars]: the match's bar level, 0 to 5: which special bars it has. */
    fun startMatch(seed: ULong, mode: MatchMode, countdown: Double, bars: Int)

    /** Out of the match, back to the menus. */
    fun leaveMatch()
    fun earnGems(count: Int)

    /** The match is decided, for the career and the season. [opponents] are the other side's player IDs. */
    fun matchDecided(mode: MatchMode, seconds: Int, won: Boolean, online: Boolean, opponents: List<String>) {}

    /** This player's career title and season tier, for the match's bars; null sends none (plain bars). */
    val ladder: MatchBars.Player? get() = null
    fun buzz()

    /** The room for the code is open: hand the invite to WhatsApp and the like. */
    fun shareInvite(text: String)

    /** Something happened that belongs on a page: an invite link, a team that is over. Online that is Arcade, else Multiplayer. */
    fun showTeam(online: Boolean)

    /** This player's public ID, for the others to add them as a friend; null without a profile. */
    val profileId: String? get() = null
    val avatar: String? get() = null
}

/** Asking players into an online game, by player ID, through the relay. */
interface GameInvites {
    /** Throws [RelayFailure] when it didn't send. */
    suspend fun send(playerId: String, code: String)
    fun takeBack(playerId: String)
}

/** Codes this phone shared as captain, kept between launches. */
interface OwnCodes {
    fun load(): List<String>
    fun save(codes: List<String>)
}

/**
 * Games with others, over Wi‑Fi or the internet. One player is captain and picks the mode; the
 * others join them, and talk only to the captain's phone, which passes their news on. Each phone
 * runs its own ball on the same seeded course; only small messages go between them, so a slow
 * connection can make another ball jitter but never decides a result.
 *
 * Everything runs on the main thread.
 */
class MatchCenter(
    private val scope: CoroutineScope,
    private val nearby: NearbyNetwork,
    private val rooms: Rooms,
    private val voice: MatchVoice,
    private val gameInvites: GameInvites,
    private val ownCodes: OwnCodes,
    private val appVersion: String,
    /** Seconds that only go forward. */
    private val clock: () -> Double,
    myId: String,
) {
    /** One connection: to the captain, or as captain to one guest. */
    private inner class Link(
        val wire: Wire?,
        val room: Room? = null,
        /** Captain online: the guest's id in the room. */
        val roomPeer: String? = null,
        /** We opened it, to join or to ask, rather than took it in. */
        val outgoing: Boolean = false,
        /** Captain: opened to ask this player to join. */
        var invitedId: String? = null,
        /** Captain: the relay gives this guest the other guests' balls. */
        val copies: Boolean = false,
    ) {
        var lastHeard = clock()
        var lastPingSent = Double.NEGATIVE_INFINITY
        var bestRtt: Double? = null

        /** The player on the other end, once we know. */
        var peerId: String? = null

        fun send(message: NetMsg) {
            val line = message.encoded()
            wire?.send(line) ?: room?.send(line, roomPeer)
        }
    }

    lateinit var stage: MatchStage
    private val engine get() = stage.engine

    private val _state = MutableStateFlow(MatchState(myId))
    val state: StateFlow<MatchState> = _state.asStateFlow()
    private val now get() = _state.value
    private val myId get() = now.myId

    private val links = ArrayList<Link>()
    private var room: Room? = null

    /** The room code is new, not our own link reopened, so it can be swapped if someone else holds it. */
    private var codeIsFresh = false
    private var shareWhenOpen = false

    /** Captain: friends to ask once the room is open. */
    private var askWhenOpen = emptyList<WaitingFriend>()

    /** Guest: who we invited, and whether the captain's list has had them on it. */
    private val sentInvites = HashMap<String, Boolean>()

    /** Guest: how those we invited stand, as we told the captain. */
    private val toldStatus = HashMap<String, InviteStatus>()

    /** The relay's last word on our invites: it can come before the captain's list has them. */
    private var lastHeard = emptyList<SentInvite>()

    /** Captain: who in the team asked them. When that player goes, so does the invite. */
    private val invitedBy = HashMap<String, String>()

    /** The connection an Ask to Join came in on; Join answers on it. */
    private var inviteLink: Link? = null
    private var heartbeat: Job? = null
    private var awayTimer: Job? = null

    /** The Multiplayer page is open, or was when the game began. */
    private var pageOpen = false
    private var presenceWanted = false
    private var inBackground = false
    private var isListening = false
    private var isBrowsing = false

    private var lastBallSent = 0.0
    private var myBars = 0
    private var rescuesUsed = 0
    private var rescuesMade = 0

    /** Changes the state, then what follows from it. */
    private fun set(change: (MatchState) -> MatchState) {
        val before = now
        _state.update(change)
        val after = now
        if (after.phase != before.phase || after.members != before.members || after.mode != before.mode || after.hostId != before.hostId) {
            if (isListening) nearby.update(service())
        }
        if (after.takesPlayers && after.waiting.map { it.id to it.status } != before.waiting.map { it.id to it.status }) broadcastLobby()
        if (after.members != before.members) {
            set { it.copy(hasNearbyMembers = links.any { l -> l.wire != null && l.peerId != null && it.members.any { m -> m.id == l.peerId } }) }
            startVoiceIfTeamed()
        }
    }

    private fun change(id: String, change: (Opponent) -> Opponent) =
        set { s -> s.copy(opponents = s.opponents.map { if (it.id == id) change(it) else it }) }

    private val restPhase get() = if (pageOpen) MatchPhase.DISCOVERING else MatchPhase.IDLE

    // MARK: - Finding players

    /** Multiplayer opened: show this phone to the others and list everyone nearby. */
    fun openPage() {
        pageOpen = true
        if (now.phase == MatchPhase.IDLE) set { it.copy(phase = MatchPhase.DISCOVERING) }
        updateNearby()
    }

    /** Out of Multiplayer, and any game that hasn't started. */
    fun closePage() {
        if (now.isInMatch) {
            // Back to the match underneath.
            set { it.copy(lobbyOpen = false, watching = it.phase == MatchPhase.PLAYING) }
            return
        }
        pageOpen = false
        declineInvite()
        broadcast(NetMsg.Left(myId))
        closeLinks()
        resetGame()
        set { it.copy(phase = MatchPhase.IDLE, problem = null) }
        updateNearby()
    }

    /** On the menus, not in a run: visible, so a captain nearby can ask this player. */
    fun setPresence(wanted: Boolean) {
        if (presenceWanted == wanted) return
        presenceWanted = wanted
        updateNearby()
    }

    private fun updateNearby() {
        val inGame = now.phase != MatchPhase.IDLE && now.phase != MatchPhase.DISCOVERING
        val listen = inGame || !inBackground && (pageOpen || presenceWanted)
        if (listen && !isListening) nearby.listen(service(), ::accept)
        if (!listen && isListening) {
            declineInvite()
            nearby.stopListening()
        }
        isListening = listen
        val browse = pageOpen && !inBackground
        if (browse && !isBrowsing) nearby.browse(::found)
        if (!browse && isBrowsing) {
            nearby.stopBrowsing()
            set { it.copy(nearby = emptyList()) }
        }
        isBrowsing = browse
        set { it.copy(isLooking = browse) }
    }

    /** The name changed: nearby phones see the new one. */
    fun nameChanged() {
        if (isListening) nearby.update(service())
        if (now.phase == MatchPhase.HOST_LOBBY) {
            set { s -> s.copy(members = s.members.map { if (it.id == myId) it.copy(name = stage.playerName) else it }) }
            broadcastLobby()
        }
    }

    private fun service(): NearbyService {
        val txt = when (now.phase) {
            MatchPhase.IDLE -> mapOf("s" to "home")
            MatchPhase.DISCOVERING -> emptyMap()
            MatchPhase.SETUP -> mapOf("s" to "setup")
            MatchPhase.HOST_LOBBY -> mapOf("s" to "open", "m" to now.mode.wire, "n" to now.members.size.toString())
            MatchPhase.JOINING, MatchPhase.GUEST_LOBBY -> mapOf("s" to "in", "h" to now.hostId)
            MatchPhase.PLAYING, MatchPhase.RESULTS -> mapOf("s" to "play")
        }
        return NearbyService(stage.playerName, txt + ("id" to myId))
    }

    private fun found(services: List<NearbyService>) {
        val players = services.mapNotNull { service ->
            val id = service.txt["id"]?.takeIf { it != myId } ?: return@mapNotNull null
            val status = when (service.txt["s"]) {
                "setup" -> Status.SettingUp
                "open" -> Status.Hosting(MatchMode.of(service.txt["m"]) ?: MatchMode.SURVIVE, service.txt["n"]?.toIntOrNull() ?: 1)
                "in" -> Status.InGame(service.txt["h"].orEmpty())
                "play" -> Status.Playing
                "home" -> Status.Away
                else -> Status.Free
            }
            NearbyPlayer(id, PlayerName.shown(service.name), status, service)
        }
        set { s -> s.copy(nearby = players.distinctBy { it.id }.sortedBy { it.name.lowercase() }) }
    }

    fun dismissProblem() = set { it.copy(problem = null) }

    // MARK: - Making and joining a game

    /** Leaves a match that is over or can go on without us. False when it can't. */
    private fun freeForNewGame(): Boolean {
        if (now.isInMatch) {
            if (!now.canStartNewGame) return false
            leave()
        }
        return true
    }

    /** Host a Game: pick the mode, then open it. */
    fun beginSetup() {
        if (!freeForNewGame() || now.phase != MatchPhase.DISCOVERING) return
        declineInvite()
        set { it.copy(problem = null, mode = MatchMode.SURVIVE, phase = MatchPhase.SETUP) }
        updateNearby()
    }

    fun cancelSetup() {
        if (now.phase == MatchPhase.SETUP) set { it.copy(phase = restPhase) }
    }

    /** The captain picks the game; the others see it change. */
    fun setMode(mode: MatchMode) {
        if (now.phase != MatchPhase.SETUP && !now.canPickGame) return
        set { it.copy(mode = mode) }
        if (now.canPickGame) broadcastLobby()
    }

    /** The game shows up nearby for others to join. */
    fun openGame() {
        if (now.phase == MatchPhase.SETUP) becomeCaptain(now.mode)
    }

    private fun becomeCaptain(mode: MatchMode, code: String? = null) {
        declineInvite()
        set {
            it.copy(
                problem = null, mode = mode, isHost = true, hostId = myId, readyIds = emptySet(), invites = emptyMap(),
                members = listOf(myPlayer), hostCode = code, phase = MatchPhase.HOST_LOBBY,
            )
        }
        updateNearby()
        startHeartbeat()
    }

    private fun broadcastLobby() = broadcast(lobby())
    private fun lobby() = NetMsg.Lobby(
        now.mode, now.nextTeam, now.nextTeam.filter { if (now.isInMatch) now.wantsNext(it) else it.id in now.readyIds }.map { it.id },
        now.waiting.takeIf { now.isOnlineGame }?.map { WaitingPlayer(it.id, it.publicName, it.avatar, it.status.wire) },
    )

    /** Guest: Ready, or not. */
    fun toggleReady() {
        if (now.isHost || now.phase != MatchPhase.GUEST_LOBBY) return
        val ready = !now.isReady
        set { it.copy(readyIds = if (ready) it.readyIds + myId else it.readyIds - myId, nudge = null) }
        broadcast(NetMsg.Ready(myId, ready))
        // A captain on an older version, still at the results, only knows this one.
        if (ready && afterMatch) broadcast(NetMsg.Rematch(myId))
        stage.buzz()
    }

    /** Captain: shows a player who isn't Ready that we're waiting, whatever screen they're on. */
    fun remindToReady(id: String) {
        val s = now
        if (!s.isHost || s.phase != MatchPhase.HOST_LOBBY || id in s.readyIds || id in s.nudged) return
        (links.firstOrNull { it.peerId == id } ?: return).send(NetMsg.Nudge(myId))
        set { it.copy(nudged = it.nudged + id) }
        scope.launch {
            delay(NUDGE_MS)
            set { it.copy(nudged = it.nudged - id) }
        }
    }

    /** The answer to the captain's reminder: Ready, or not now. */
    fun answerNudge(ready: Boolean) {
        set { it.copy(nudge = null) }
        if (!ready) return
        if (now.phase == MatchPhase.GUEST_LOBBY && !now.isReady) toggleReady() else requestRematch()
    }

    /** The + on a player nearby: the first to add someone becomes captain. A guest asks the captain to. */
    fun add(player: NearbyPlayer) {
        if (now.phase == MatchPhase.GUEST_LOBBY) return askCaptainToAdd(player)
        if (!freeForNewGame()) return
        if (now.phase == MatchPhase.DISCOVERING) becomeCaptain(MatchMode.SURVIVE)
        invite(player)
    }

    private fun invite(player: NearbyPlayer) {
        if (!now.isHost || now.phase != MatchPhase.HOST_LOBBY || now.members.size >= MatchRules.MAX_PLAYERS ||
            now.invites[player.id] == InviteAnswer.ASKED || now.members.any { it.id == player.id }
        ) return
        val link = Link(nearby.connect(player.service), outgoing = true, invitedId = player.id)
        links += link
        set { it.copy(invites = it.invites + (player.id to InviteAnswer.ASKED)) }
        open(link)
        scope.launch {
            delay(INVITE_TIMEOUT_MS)
            if (link.peerId == null && link in links) {
                drop(link)
                set { it.copy(invites = it.invites + (player.id to InviteAnswer.NO_ANSWER)) }
            }
        }
    }

    private fun askCaptainToAdd(player: NearbyPlayer) {
        if (now.members.size >= MatchRules.MAX_PLAYERS || now.members.any { it.id == player.id } || player.id in now.askedCaptain) return
        broadcast(NetMsg.AddPlayer(myId, player.id))
        set { it.copy(askedCaptain = it.askedCaptain + player.id) }
        scope.launch {
            delay(INVITE_TIMEOUT_MS)
            set { it.copy(askedCaptain = it.askedCaptain - player.id) }
        }
    }

    fun join(game: NearbyGame) {
        if (game.isFull || !freeForNewGame() || now.phase != MatchPhase.DISCOVERING) return
        declineInvite()
        beginJoining(game.host.id, game.host.name)
        val link = Link(nearby.connect(game.host.service), outgoing = true)
        links += link
        open(link)
    }

    private fun beginJoining(hostId: String, name: String) {
        set {
            it.copy(
                problem = null, isHost = false, hostId = hostId, members = emptyList(), readyIds = emptySet(),
                joiningName = name, phase = MatchPhase.JOINING,
            )
        }
        updateNearby()
        startHeartbeat()
    }

    /** Join, on an Ask to Join. */
    fun acceptInvite() {
        val invite = now.pendingInvite ?: return
        val link = inviteLink ?: return
        if (now.phase != MatchPhase.DISCOVERING && now.phase != MatchPhase.IDLE) return
        inviteLink = null
        set { it.copy(pendingInvite = null) }
        beginJoining(invite.hostId, invite.hostName)
        link.peerId = invite.hostId
        sayHello(link)
        stage.showTeam(online = false)
    }

    /** No to an Ask to Join, or doing something else instead. */
    fun declineInvite() {
        set { it.copy(pendingInvite = null) }
        val link = inviteLink ?: return
        inviteLink = null
        link.send(NetMsg.Decline)
        closeSoon(link)
    }

    /** Captain: start with whoever has joined. */
    fun startGame() {
        if (!now.canStart) return
        takeBackInvites()
        beginMatch(now.members)
    }

    // MARK: - Leaving

    /** Leave the game or match, back to the games nearby. */
    fun leave() {
        val wasInMatch = now.isInMatch
        declineInvite()
        broadcast(NetMsg.Left(myId))
        closeLinks()
        resetGame()
        set { it.copy(phase = restPhase, watching = false, lobbyOpen = false) }
        updateNearby()
        if (wasInMatch) stage.leaveMatch()
    }

    /** Exit from a match: out of it and off Multiplayer, back to Home. */
    fun exitToHome() {
        pageOpen = false
        leave()
    }

    // MARK: - After the run

    /** Hide the panel and watch the others. */
    fun watch() {
        if (now.isInMatch) set { it.copy(watching = it.phase == MatchPhase.PLAYING, lobbyOpen = false) }
    }

    fun stopWatching() = set { it.copy(watching = false) }

    /** Multiplayer, with the match still going. When the team is over, the list instead. */
    fun openLobby() {
        if (!now.isInMatch) return
        // Online there's nobody to look for nearby.
        if (!now.isOnlineGame) pageOpen = true
        if (now.captainLeft) {
            val online = now.isOnlineGame
            leave()
            stage.showTeam(online)
            return
        }
        set { it.copy(lobbyOpen = true, watching = false) }
        updateNearby()
        regroup()
    }

    /**
     * Online, on the team's page with the match over: the team as before a first game, so friends
     * can be added and join. The others come when they're done with the results.
     */
    private fun regroup() {
        val s = now
        if (s.phase != MatchPhase.RESULTS || !s.lobbyOpen || !s.isOnlineGame || s.captainLeft) return
        val lobby = nextLobby.takeIf { !s.isHost }
        val team = lobby?.players ?: s.nextTeam
        val ready = lobby?.ready?.toSet() ?: team.filter(s::wantsNext).map { it.id }.toSet()
        nextLobby = null
        afterMatch = true
        set {
            it.copy(
                phase = if (it.isHost) MatchPhase.HOST_LOBBY else MatchPhase.GUEST_LOBBY, members = team,
                readyIds = if (!it.isHost && it.meWantsRematch) ready + myId else ready,
                opponents = emptyList(), meWantsRematch = false, lobbyOpen = false,
            )
        }
        updateNearby()
        stage.leaveMatch()
        stage.showTeam(online = true)
        if (!now.isHost) return
        broadcastLobby()
        // The room closed during the match: open it again so the code works.
        now.hostCode?.let { if (room == null) openRoom(it, fresh = false) }
    }

    /** Guest, still at the results: the team as the captain has it now. */
    private var nextLobby: NetMsg.Lobby? = null

    /** This team has played a match already. */
    private var afterMatch = false

    fun requestRematch() {
        val s = now
        val out = s.phase == MatchPhase.RESULTS || s.phase == MatchPhase.PLAYING && s.myResult != null && s.myRescue == null
        if (!out || !s.canRematch || s.meWantsRematch) return
        set { it.copy(meWantsRematch = true, nudge = null) }
        broadcast(NetMsg.Rematch(myId))
        startRematchIfReady()
    }

    private fun startRematchIfReady() {
        val s = now
        if (!s.isHost || s.phase != MatchPhase.RESULTS || !s.meWantsRematch || !s.canRematch || !s.everyoneWantsRematch) return
        takeBackInvites()
        beginMatch(s.nextTeam)
    }

    // MARK: - The match

    private fun beginMatch(players: List<MatchPlayer>) {
        val seed = Course.newSeed()
        val bars = MatchBars.level(players.map { it.bars })
        broadcast(NetMsg.Start(seed, now.mode, (START_DELAY * 1000).toInt(), players, bars))
        startMatch(seed, players, START_DELAY, bars)
    }

    private fun startMatch(seed: ULong, players: List<MatchPlayer>, countdown: Double, bars: Int) {
        rescuesUsed = 0
        rescuesMade = 0
        myBars = 0
        lastBallSent = 0.0
        nextLobby = null
        afterMatch = false
        set { s ->
            s.copy(
                members = players,
                opponents = players.mapIndexedNotNull { index, player ->
                    if (player.id == myId) null else Opponent(player.id, player.name, index, MatchRules.team(index, s.mode))
                },
                phase = MatchPhase.PLAYING, readyIds = emptySet(), myResult = null, myRescue = null, askedCaptain = emptySet(),
                teamRescues = 0, teamGemsWon = 0, rescueGemsWon = 0, myProgress = 0, outcome = null, place = 1, gemsWon = 0,
                winGemsMissed = false, meWantsRematch = false, cancelled = false, watching = false, lobbyOpen = false, problem = null,
                nudge = null, nudged = emptySet(),
            )
        }
        updateNearby()
        stage.startMatch(seed, now.mode, countdown, bars)
        engine.prepareGhosts(now.opponents.map { it.id to it.colorIndex })
        refreshTeamBonus()
        if (inBackground) startAwayTimer()
    }

    private fun refreshTeamBonus() {
        engine.teamBonus = now.phase == MatchPhase.PLAYING && now.partnerInRun
    }

    private val inRun get() = now.phase == MatchPhase.PLAYING && now.myResult == null

    /** After each step of the run: the ball, about 15 times a second. */
    fun localStep() {
        if (!inRun) return
        val progress = engine.matchProgress
        if (progress != now.myProgress) set { it.copy(myProgress = progress) }
        val time = clock()
        // Half a frame early is on time: waiting for the next one would make every other gap longer.
        if (time - lastBallSent < BALL_INTERVAL - 1.0 / 120) return
        lastBallSent = time
        val ball = engine.matchBall()
        val message = NetMsg.Ball(myId, engine.elapsed, ball.x, ball.y, ball.bar, engine.score, engine.level, progress, ball.screenX, ball.screenY)
        val room = room
        if (now.isHost && room != null && links.size > 1 && links.all { it.room === room }) {
            // One for the relay to give to everyone.
            room.send(message.encoded(), null)
        } else {
            broadcast(message)
        }
    }

    /** A full Burst: an attack on the leading rival still in. */
    fun localBurst() {
        if (!inRun) return
        val target = now.opponents.filter { it.alive && !it.gone && (!now.mode.isTeam || it.team != now.myTeam) }.maxByOrNull { it.score } ?: return
        val attack = MatchAttack.entries[Random.nextInt(MatchAttack.entries.size)]
        sendTo(target.id, NetMsg.Attack(myId, target.id, attack))
        val to = if (now.opponents.size > 1) " → ${target.name}!" else " sent!"
        engine.noteInMatch(attack.title + to, PopupTone.GREEN)
    }

    fun localAssist(assist: MatchAssist, seconds: Double) {
        val partner = now.partner ?: return
        if (inRun && now.myRescue == null && partner.inRun) {
            sendTo(partner.id, NetMsg.Assist(myId, partner.id, assist, seconds * MatchAssist.SHARE))
        }
    }

    /** Tag Team: this player died. With a partner still playing they are down and can be rescued. */
    fun localDown(): Boolean {
        val partner = now.partner ?: return false
        if (!inRun || now.myRescue != null || !partner.inRun) return false
        val need = MatchRules.rescueCost(rescuesUsed)
        set { it.copy(myRescue = Rescue(need, partner.progress)) }
        // No deadline: down until the heart is full, or the partner is down too.
        broadcast(NetMsg.Down(myId, need, 0.0))
        return true
    }

    /** The downed phone decides: enough rings from the partner since going down. */
    private fun checkRescue() {
        val rescue = now.myRescue ?: return
        val partner = now.partner ?: return
        val got = (partner.progress - rescue.startRings).coerceIn(0, rescue.need)
        if (got != rescue.got) {
            set { it.copy(myRescue = rescue.copy(got = got)) }
            broadcast(NetMsg.RescueProgress(myId, got))
        }
        if (got >= rescue.need) {
            rescuesUsed++
            set { it.copy(myRescue = null, teamRescues = it.teamRescues + 1) }
            broadcast(NetMsg.Revived(myId))
            engine.reviveInMatch()
        } else if (!partner.inRun) {
            // Nobody is left to collect rings; down at the same time counts too.
            set { it.copy(myRescue = null) }
            engine.endDownedRun()
        }
    }

    /** This phone's run is over: died, time up, or forfeit. */
    fun localRunEnded(result: MatchRunResult, bars: Int) {
        if (!inRun) return
        myBars = bars
        set { it.copy(myRescue = null, myResult = result) }
        broadcast(NetMsg.Died(myId, result))
        decideIfDone()
    }

    private fun decideIfDone() {
        endIfLastStanding()
        val s = now
        val me = s.myResult ?: return
        if (s.phase != MatchPhase.PLAYING || s.outcome != null || s.cancelled) return
        val others = s.opponents.map { it.result ?: return }
        val outcome: MatchOutcome
        val place: Int
        var teamGems = 0
        if (s.mode.isTeam) {
            val mine = s.opponents.filter { it.team == s.myTeam }.mapNotNull { it.result } + me
            val theirs = s.opponents.filter { it.team != s.myTeam }.mapNotNull { it.result }
            // Two players together: no other team to beat, just how long you lasted.
            outcome = if (s.mode == MatchMode.TAG_DUO) MatchOutcome.DRAW else MatchRules.teamOutcome(mine, theirs)
            place = if (outcome == MatchOutcome.LOSE) 2 else 1
            teamGems = MatchRules.teamGems(mine.sumOf { it.score })
        } else {
            outcome = MatchRules.outcome(s.mode, me, others)
            place = if (outcome == MatchOutcome.LOSE) max(2, MatchRules.place(s.mode, me, others)) else 1
        }
        // Only the other side counts as opponents.
        val rivals = s.opponents.filter { !s.mode.isTeam || it.team != s.myTeam }.mapNotNull { s.profileId(it.id) }
        stage.matchDecided(s.mode, me.elapsed.toInt(), outcome == MatchOutcome.WIN, s.isOnlineGame, rivals)
        val winGems = if (outcome == MatchOutcome.WIN) MatchRules.winnerGems(myBars) else 0
        val earned = winGems + teamGems
        if (earned > 0) stage.earnGems(earned)
        set {
            it.copy(
                phase = MatchPhase.RESULTS, outcome = outcome, place = place, teamGemsWon = teamGems,
                // Rescue gems were given as they came.
                gemsWon = earned + it.rescueGemsWon,
                winGemsMissed = outcome == MatchOutcome.WIN && winGems == 0,
                watching = false,
            )
        }
        engine.stopSpectating()
        stage.buzz()
        regroup()
    }

    /** Everyone else is out (in 2 v 2, the other team): the one still playing wins now. */
    private fun endIfLastStanding() {
        val s = now
        if (!inRun || s.myRescue != null || s.cancelled || s.mode == MatchMode.TAG_DUO) return
        val rivals = if (s.mode.isTeam) s.opponents.filter { it.team != s.myTeam } else s.opponents
        if (rivals.isEmpty() || rivals.any { it.result == null }) return
        // A race someone already won ends on its own.
        if (rivals.any { it.result?.finished == true }) return
        engine.endLastStanding()
    }

    // MARK: - Messages

    private fun receive(message: NetMsg, link: Link) {
        if (now.isHost) {
            // Players speak only for themselves.
            val sender = message.sender
            if (sender != null && sender != link.peerId) return
            when (message) {
                // The relay already gave it to those that take copies.
                is NetMsg.Ball -> links.toList().forEach { if (it !== link && it.peerId != null && !it.copies) it.send(message) }
                is NetMsg.Died, is NetMsg.Rematch, is NetMsg.Down, is NetMsg.RescueProgress, is NetMsg.Revived ->
                    links.toList().forEach { if (it !== link && it.peerId != null) it.send(message) }
                is NetMsg.Attack -> if (message.to != myId) return sendTo(message.to, message)
                is NetMsg.Assist -> if (message.to != myId) return sendTo(message.to, message)
                else -> Unit
            }
        }
        handle(message, link)
    }

    private fun handle(message: NetMsg, link: Link) {
        val playing = now.phase == MatchPhase.PLAYING
        when (message) {
            is NetMsg.Hello -> welcome(message, link)
            is NetMsg.AddPlayer ->
                if (now.isHost) now.nearby.firstOrNull { it.id == message.playerID }?.let(::invite)
            is NetMsg.Invited -> invitedByGuest(message, link)
            is NetMsg.Ready -> {
                if (now.isHost && now.members.any { it.id == message.from }) setReady(message.from, message.isReady)
            }
            is NetMsg.Invite -> {
                // Online the captain only introduces itself; we already said hello.
                if (link.room != null) return
                if (now.isHost || now.pendingInvite != null || now.phase != MatchPhase.DISCOVERING && now.phase != MatchPhase.IDLE) {
                    return drop(link)
                }
                inviteLink = link
                set { it.copy(pendingInvite = MatchInvite(message.hostID, PlayerName.shown(message.hostName), message.mode)) }
                stage.buzz()
            }
            is NetMsg.Decline -> {
                val id = link.invitedId ?: return
                set { it.copy(invites = it.invites + (id to InviteAnswer.DECLINED)) }
                drop(link)
            }
            is NetMsg.Refused -> {
                // In the team already: the captain took us off it.
                if (now.isHost || now.phase != MatchPhase.JOINING && now.phase != MatchPhase.GUEST_LOBBY && now.phase != MatchPhase.RESULTS) return
                val isVersion = "version" in message.reason
                val wasInMatch = now.isInMatch
                val online = now.isOnlineGame
                failJoining(if (isVersion) MatchProblem.VersionMismatch else MatchProblem.Refused(message.reason))
                if (wasInMatch) {
                    set { it.copy(watching = false, lobbyOpen = false) }
                    stage.leaveMatch()
                    stage.showTeam(online)
                }
            }
            is NetMsg.Lobby -> {
                if (now.isHost || link !in links) return
                val players = checked(message.players)
                if (now.hostId == ROOM_CAPTAIN) {
                    // Online: now we know the captain's id.
                    val host = players.firstOrNull() ?: return
                    link.peerId = host.id
                    set { it.copy(hostId = host.id) }
                }
                if (now.isInMatch && now.isOnlineGame) {
                    // Still at the results: they keep the team that played.
                    nextLobby = message.copy(players = players)
                    set { s ->
                        s.copy(
                            mode = message.mode,
                            opponents = s.opponents.map {
                                if (it.id == s.hostId || players.none { p -> p.id == it.id }) it else it.copy(wantsRematch = it.id in message.ready)
                            },
                        )
                    }
                } else set {
                    it.copy(
                        mode = message.mode, members = players, readyIds = message.ready.toSet(),
                        askedCaptain = it.askedCaptain - players.map { p -> p.id }.toSet(),
                        phase = if (it.phase == MatchPhase.JOINING) MatchPhase.GUEST_LOBBY else it.phase,
                    )
                }
                message.waiting?.let(::updateWaiting)
            }
            is NetMsg.Start -> {
                val players = checked(message.players)
                if (now.isHost || now.phase == MatchPhase.JOINING || players.none { it.id == myId }) return
                set { it.copy(mode = message.mode) }
                // The captain counts from when it sent this; it got here about half a round trip later.
                val countdown = (message.startInMs / 1000.0 - (link.bestRtt ?: 0.0) / 2).coerceIn(MIN_COUNTDOWN, MAX_COUNTDOWN)
                startMatch(message.seed, players, countdown, (message.bars ?: 0).coerceIn(0, MatchBars.MAX_LEVEL))
            }
            is NetMsg.Ball -> {
                if (!playing) return
                change(message.from) { it.copy(score = message.score, level = message.level, progress = message.progress) }
                if (now.opponents.firstOrNull { it.id == message.from }?.inRun == true) {
                    engine.receiveGhost(message.from, message.t, MatchBall(message.x, message.y, message.bar, message.sx, message.sy), clock())
                }
                if (message.from == now.partner?.id) checkRescue()
            }
            is NetMsg.Died -> {
                if (!playing) return
                val result = message.result
                change(message.from) {
                    if (it.result != null) it
                    else it.copy(result = result, score = result.score, progress = result.progress, alive = false, rescue = null)
                }
                engine.hideGhost(message.from)
                if (message.from == now.partner?.id) {
                    checkRescue()
                    refreshTeamBonus()
                }
                // Someone reached the target first: this run is over too.
                if (result.finished && now.myResult == null) engine.endRace()
                decideIfDone()
            }
            is NetMsg.Down -> {
                if (!playing) return
                change(message.from) { it.copy(rescue = Rescue(message.need, now.myProgress)) }
                engine.hideGhost(message.from)
                if (message.from != now.partner?.id) return
                refreshTeamBonus()
                // Both down at once: the team is out.
                if (now.myRescue != null) checkRescue()
                else if (now.myResult == null) engine.noteInMatch("Partner down! Get rings!", PopupTone.DANGER)
            }
            is NetMsg.RescueProgress -> if (playing) change(message.from) { it.copy(rescue = it.rescue?.copy(got = message.got)) }
            is NetMsg.Revived -> {
                if (!playing) return
                change(message.from) { it.copy(rescue = null) }
                if (message.from == now.partner?.id) partnerRevived()
            }
            is NetMsg.Assist -> {
                if (message.to != myId || !inRun || now.myRescue != null) return
                val name = now.opponents.firstOrNull { it.id == message.from }?.name
                engine.receiveAssist(message.assist, message.seconds.coerceIn(0.0, MAX_ASSIST), name)
            }
            is NetMsg.Attack -> if (message.to == myId && inRun) engine.receiveAttack(message.attack)
            is NetMsg.Rematch -> {
                when {
                    now.isHost -> setReady(message.from, true)
                    now.phase == MatchPhase.GUEST_LOBBY -> set { it.copy(readyIds = it.readyIds + message.from) }
                    else -> wantsRematch(message.from, true)
                }
            }
            is NetMsg.Nudge -> {
                // Out of the run, and not ready yet.
                val s = now
                if (s.isHost || !(s.phase == MatchPhase.GUEST_LOBBY && !s.isReady || s.phase == MatchPhase.RESULTS && !s.meWantsRematch)) return
                set { it.copy(nudge = ++nudges) }
                stage.buzz()
            }
            is NetMsg.Left -> if (!now.isHost || message.id == link.peerId) playerGone(message.id)
            is NetMsg.Ping -> link.send(NetMsg.Pong(message.time))
            is NetMsg.Pong -> {
                val rtt = max(0.0, clock() - message.time)
                link.bestRtt = min(link.bestRtt ?: rtt, rtt)
            }
        }
    }

    private var nudges = 0

    /** Only from someone who's out: sent just before a match began, it was for that match. */
    private fun wantsRematch(id: String, wants: Boolean) =
        change(id) { if (now.phase != MatchPhase.PLAYING || it.result != null) it.copy(wantsRematch = wants) else it }

    /** Captain: someone is ready for the next game, wherever we are ourselves. */
    private fun setReady(id: String, isReady: Boolean) {
        wantsRematch(id, isReady)
        if (now.phase == MatchPhase.HOST_LOBBY || now.takesPlayers && now.opponents.none { it.id == id }) {
            set { it.copy(readyIds = if (isReady) it.readyIds + id else it.readyIds - id) }
        }
        if (now.takesPlayers) broadcastLobby()
        startRematchIfReady()
    }

    /** Captain: someone wants in. */
    private fun welcome(hello: NetMsg.Hello, link: Link) {
        if (!now.isHost || link.peerId != null) return
        // Back after losing the connection, before we noticed.
        if (now.takesPlayers && hello.id != myId && now.nextTeam.any { it.id == hello.id }) playerGone(hello.id)
        when {
            hello.protocolVersion != NetMsg.PROTOCOL_VERSION -> refuse(link, "That phone has a different version of Stay Low.")
            !now.takesPlayers -> refuse(link, "That game has already started.")
            now.nextTeam.size >= MatchRules.MAX_PLAYERS || hello.id == myId -> refuse(link, "That game is full.")
            else -> {
                // Joined from our Ask to Join nearby: ready straight away. Online, everyone taps Ready.
                val ready = link.room == null && link.invitedId == hello.id
                link.peerId = hello.id
                link.invitedId = null
                set {
                    it.copy(
                        invites = it.invites - hello.id,
                        // Back after leaving the last match.
                        opponents = it.opponents.filter { o -> o.id != hello.id },
                        members = it.members.filter { m -> m.id != hello.id } + checked(listOf(MatchPlayer(hello.id, hello.name, hello.profile, hello.avatar, hello.career, hello.season))),
                        readyIds = if (ready) it.readyIds + hello.id else it.readyIds,
                    )
                }
                broadcastLobby()
            }
        }
    }

    /** Our partner is back, with the rings we collected. */
    private fun partnerRevived() {
        rescuesMade++
        val gems = MatchRules.rescueGems(rescuesMade)
        stage.earnGems(gems)
        set { it.copy(teamRescues = it.teamRescues + 1, rescueGemsWon = it.rescueGemsWon + gems) }
        refreshTeamBonus()
        if (now.myResult == null && now.myRescue == null) {
            engine.noteInMatch("Partner rescued! +$gems ${if (gems == 1) "gem" else "gems"}", PopupTone.GREEN)
        }
    }

    private fun checked(players: List<MatchPlayer>) =
        players.distinctBy { it.id }.take(MatchRules.MAX_PLAYERS).map {
            it.copy(
                name = PlayerName.shown(it.name), profile = it.profile?.let(PlayerProfile::cleanId),
                career = it.career?.coerceIn(0, CareerTitle.entries.lastIndex), season = it.season?.coerceIn(0, MatchBars.MAX_LEVEL),
            )
        }

    private val myPlayer: MatchPlayer
        get() = MatchPlayer(myId, stage.playerName, stage.profileId, stage.avatar, stage.ladder?.career, stage.ladder?.season)

    /** Says why, then hangs up a moment later so the reason gets there. */
    private fun refuse(link: Link, reason: String) {
        link.send(NetMsg.Refused(reason))
        closeSoon(link)
    }

    private fun failJoining(problem: MatchProblem?) {
        closeLinks()
        resetGame()
        set { it.copy(problem = problem, phase = restPhase) }
        updateNearby()
    }

    // MARK: - Leaving and lost connections

    private fun playerGone(id: String) {
        if (id == myId) return
        if (!now.isHost && id == now.hostId) return hostGone()
        if (now.isHost) {
            links.firstOrNull { it.peerId == id }?.let(::drop)
            broadcast(NetMsg.Left(id))
        }
        when (now.phase) {
            MatchPhase.HOST_LOBBY, MatchPhase.GUEST_LOBBY -> {
                set { it.copy(members = it.members.filter { m -> m.id != id }, readyIds = it.readyIds - id) }
                if (now.isHost) {
                    broadcastLobby()
                    dropInvites(id)
                }
            }
            MatchPhase.PLAYING -> {
                markGone(id)
                decideIfDone()
            }
            MatchPhase.RESULTS -> {
                change(id) { it.copy(gone = true) }
                nextLobby = nextLobby?.let { l -> l.copy(players = l.players.filter { it.id != id }) }
                if (now.takesPlayers) {
                    // Joined since the match.
                    if (now.opponents.none { it.id == id }) set { it.copy(members = it.members.filter { m -> m.id != id }, readyIds = it.readyIds - id) }
                    broadcastLobby()
                    dropInvites(id)
                }
                startRematchIfReady()
            }
            else -> Unit
        }
    }

    /** Away for too long or left mid-match: they lose. */
    private fun markGone(id: String) {
        change(id) {
            it.copy(
                gone = true, alive = false, rescue = null,
                result = it.result ?: MatchRunResult(it.score, elapsed = 0.0, atBottom = false, forfeit = true),
            )
        }
        engine.hideGhost(id)
        if (id == now.partner?.id) {
            checkRescue()
            refreshTeamBonus()
        }
    }

    /** Guest: the captain left or the connection is gone. */
    private fun hostGone() {
        val hostId = now.hostId
        closeLinks()
        when (now.phase) {
            MatchPhase.PLAYING ->
                if (now.opponents.size == 1) {
                    markGone(hostId)
                    decideIfDone()
                } else {
                    // The others can't be heard without the captain: the match can't count.
                    set { s -> s.copy(cancelled = true, opponents = s.opponents.map { it.copy(gone = true, alive = false) }) }
                    now.opponents.forEach { engine.hideGhost(it.id) }
                    if (now.myRescue != null) {
                        set { it.copy(myRescue = null) }
                        engine.endDownedRun()
                    }
                    refreshTeamBonus()
                }
            MatchPhase.RESULTS -> set { s -> s.copy(opponents = s.opponents.map { it.copy(gone = true) }) }
            else -> failJoining(MatchProblem.HostLeft)
        }
    }

    // MARK: - Away from the app

    fun enterBackground() {
        inBackground = true
        updateNearby()
        startAwayTimer()
    }

    fun enterForeground() {
        inBackground = false
        awayTimer?.cancel()
        // Our own time away isn't the others going quiet.
        val time = clock()
        links.forEach { it.lastHeard = time }
        updateNearby()
    }

    /** The match goes on without us; after a few seconds away this player loses. */
    private fun startAwayTimer() {
        awayTimer?.cancel()
        if (!inRun) return
        awayTimer = scope.launch {
            delay((MatchRules.FORFEIT_AFTER * 1000).toLong())
            if (inRun) {
                set { it.copy(myRescue = null) }
                if (engine.isSpectating) engine.endDownedRun() else engine.forfeitMatch()
            }
        }
    }

    // MARK: - Online

    /** Share a code or enter one: from the list, or as captain before anyone joined over Wi‑Fi. */
    val canInviteOnline: Boolean
        get() = when {
            now.isInMatch -> now.canStartNewGame
            now.phase == MatchPhase.HOST_LOBBY -> !now.hasNearbyMembers
            else -> now.phase == MatchPhase.DISCOVERING || now.phase == MatchPhase.IDLE
        }

    /** Captain: a code and its room on the relay, then the share sheet once the room is open. A guest shares the captain's code. */
    fun shareCode() {
        now.joinCode?.let {
            if (now.phase == MatchPhase.GUEST_LOBBY) stage.shareInvite(InviteCode.shareText(it, stage.playerName))
            return
        }
        val code = now.hostCode
        if (code != null) {
            if (now.roomOpen) stage.shareInvite(InviteCode.shareText(code, stage.playerName)) else shareWhenOpen = true
            return
        }
        if (host(InviteCode.make())) {
            shareWhenOpen = true
            openRoom(now.hostCode!!, fresh = true)
        }
    }

    /** Captain of a new online game. Its code is on the team card. */
    fun createGame() {
        if (now.hostCode == null && host(InviteCode.make())) openRoom(now.hostCode!!, fresh = true)
    }

    // MARK: - Invites to an online game

    /** Asks this player into our online game, or a new one. Anyone on the team can; the captain keeps the list. */
    fun invite(person: WaitingFriend) {
        set { it.copy(friendsNote = null) }
        val code = now.joinCode
        if (code != null) {
            if (now.phase != MatchPhase.GUEST_LOBBY) return
            waitFor(person)
            ask(listOf(person), code)
            return
        }
        createGame()
        val own = now.hostCode ?: return
        if (now.phase != MatchPhase.HOST_LOBBY) return
        waitFor(person)
        if (now.roomOpen) ask(listOf(person), own) else askWhenOpen = askWhenOpen + person
    }

    private fun isWaiting(id: String) = now.waiting.any { it.id == id }

    private fun ask(people: List<WaitingFriend>, code: String) {
        // Not one taken off again while the room opened.
        val still = people.filter { isWaiting(it.id) }
        if (still.isEmpty()) return
        scope.launch {
            val asked = ArrayList<String>()
            var problem: RelayFailure? = null
            for (person in still) {
                try {
                    // Asked again: what we heard before is old.
                    lastHeard = lastHeard.filter { it.id != person.id }
                    toldStatus -= person.id
                    gameInvites.send(person.id, code)
                    asked += person.name
                    if (now.joinCode == code) tellCaptainInvited(person)
                    else if ((now.hostCode != code || !isWaiting(person.id)) && !now.isMember(person.id)) gameInvites.takeBack(person.id)
                } catch (e: RelayFailure) {
                    problem = e
                    if (now.hostCode == code || now.joinCode == code) set { s -> s.copy(waiting = s.waiting.filter { it.id != person.id }) }
                }
            }
            // Gone from the game meanwhile, or nothing to say: the card lists everyone asked.
            if (now.hostCode != code && now.joinCode != code || problem == null) return@launch
            if (problem.isUnknownRoute) stage.shareInvite(InviteCode.shareText(code, stage.playerName))
            else set { it.copy(friendsNote = invitesNote(asked, problem.message)) }
        }
    }

    /** They go on the list; the captain's phone also takes them off when time is up. */
    private fun waitFor(person: WaitingFriend) {
        if (now.isMember(person.id)) return
        val friend = person.copy(asked = clock())
        set { s ->
            s.copy(waiting = if (isWaiting(friend.id)) s.waiting.map { if (it.id == friend.id) friend else it } else s.waiting + friend)
        }
        timeInvite(friend)
    }

    /** Captain. Longer while they can't answer (BUSY_INVITE_MINUTES on the relay). */
    private fun timeInvite(friend: WaitingFriend) {
        if (!now.isHost) return
        scope.launch {
            // Not one asked again since.
            fun current() = now.waiting.firstOrNull { it.id == friend.id && it.asked == friend.asked }
            delay(FRIEND_INVITE_MS)
            var minutes = BUSY_INVITE_MINUTES
            while (current()?.status?.isBusy == true && minutes-- > 0) delay(60_000)
            if (current() != null) stopWaiting(friend.id)
        }
    }

    /** How those we asked stand, from the relay. A guest passes it to the captain, who keeps the list. */
    fun heard(sent: List<SentInvite>) {
        lastHeard = sent
        val code = (if (now.isHost) now.hostCode else now.joinCode) ?: return
        for (invite in sent) {
            if (invite.code != code) continue
            val status = InviteStatus.of(invite.status) ?: continue
            val friend = now.waiting.firstOrNull { it.id == invite.id } ?: continue
            if (now.isHost) {
                setStatus(friend.id, status)
            } else if (now.phase == MatchPhase.GUEST_LOBBY && friend.id in sentInvites && (toldStatus[friend.id] ?: InviteStatus.INVITED) != status) {
                toldStatus[friend.id] = status
                broadcast(NetMsg.Invited(myId, WaitingPlayer(friend.id, friend.publicName, friend.avatar, status.wire)))
            }
        }
    }

    /** Captain. */
    private fun setStatus(id: String, status: InviteStatus) {
        val before = now.waiting.firstOrNull { it.id == id } ?: return
        if (before.status == status) return
        // Back from a game: the whole time to answer.
        val isBack = before.status.isBusy && !status.isBusy
        val friend = before.copy(status = status, asked = if (isBack) clock() else before.asked)
        set { s -> s.copy(waiting = s.waiting.map { if (it.id == id) friend else it }) }
        if (status == InviteStatus.DECLINED) {
            scope.launch {
                delay(DECLINED_MS)
                if (friend in now.waiting) stopWaiting(id)
            }
        } else if (isBack) timeInvite(friend)
    }

    /** Guest: our invite went out; the captain lists it for everyone. */
    private fun tellCaptainInvited(person: WaitingFriend) {
        if (now.isHost || now.phase != MatchPhase.GUEST_LOBBY) return gameInvites.takeBack(person.id)
        sentInvites[person.id] = false
        broadcast(NetMsg.Invited(myId, WaitingPlayer(person.id, person.publicName, person.avatar)))
    }

    /** Captain: a guest invited someone. */
    private fun invitedByGuest(message: NetMsg.Invited, link: Link) {
        if (!now.takesPlayers || !now.isOnlineGame) return
        val sender = link.peerId ?: return
        val id = PlayerProfile.cleanId(message.player.id) ?: return
        if (message.player.status != null) {
            // Not an invite: how one stands. Only from who sent it.
            if (invitedBy[id] == sender) InviteStatus.of(message.player.status)?.let { setStatus(id, it) }
            return
        }
        // Too late: the list as it is tells them.
        if (now.openSeats == 0) return link.send(lobby())
        if (!isWaiting(id)) invitedBy[id] = sender
        waitFor(WaitingFriend(id, PlayerName.shown(message.player.name), avatar = message.player.avatar))
    }

    /** Guest: the captain's list came. One of ours gone from it has joined, was taken off, or is too late: the invite goes too. */
    private fun updateWaiting(players: List<WaitingPlayer>) {
        val listed = players.take(MatchRules.MAX_PLAYERS).mapNotNull { player ->
            PlayerProfile.cleanId(player.id)?.let {
                // An older captain doesn't say how they stand: we know of our own.
                val status = InviteStatus.of(player.status) ?: toldStatus[it] ?: InviteStatus.INVITED
                WaitingFriend(it, PlayerName.shown(player.name), avatar = player.avatar, status = status)
            }
        }.distinctBy { it.id }
        set { it.copy(waiting = listed) }
        for ((id, wasListed) in sentInvites.toMap()) {
            if (isWaiting(id)) {
                sentInvites[id] = true
            } else if (wasListed || now.openSeats == 0) {
                // Full without them: someone else was asked first.
                sentInvites -= id
                gameInvites.takeBack(id)
            }
        }
        heard(lastHeard)
    }

    /** The game starts or ends without them, or we leave it: our invites go. */
    private fun takeBackInvites() {
        if (now.isHost) now.waiting.forEach { gameInvites.takeBack(it.id) } else sentInvites.keys.forEach(gameInvites::takeBack)
        sentInvites.clear()
        invitedBy.clear()
        if (now.waiting.isNotEmpty()) set { it.copy(waiting = emptyList()) }
    }

    /** Captain: takes the invite back. */
    fun stopWaiting(id: String) {
        if (!now.isHost) return
        invitedBy -= id
        set { s -> s.copy(waiting = s.waiting.filter { it.id != id }) }
        gameInvites.takeBack(id)
    }

    /** Captain: whoever this player invited is off the list with them. */
    private fun dropInvites(member: String) {
        val theirs = invitedBy.filterValues { it == member }.keys.toSet()
        invitedBy -= theirs
        if (theirs.isNotEmpty()) set { s -> s.copy(waiting = s.waiting.filter { it.id !in theirs }) }
    }

    /** Captain, between games: takes a player off the team, and tells them. */
    fun remove(id: String) {
        if (!now.canRemovePlayers || id == myId || now.members.none { it.id == id }) return
        links.firstOrNull { it.peerId == id }?.let { link ->
            refuse(link, "${stage.playerName} removed you from the team.")
            link.roomPeer?.let { room?.kick(it) }
        }
        playerGone(id)
    }

    /** Captain of a game friends join with [code]. */
    private fun host(code: String): Boolean {
        if (!canInviteOnline || !freeForNewGame()) return false
        if (now.isHost && now.phase == MatchPhase.HOST_LOBBY) {
            if (now.hostCode != null) return false
            set { it.copy(hostCode = code, problem = null) }
        } else {
            becomeCaptain(MatchMode.SURVIVE, code)
        }
        rememberOwnCode(code)
        return true
    }

    private fun rememberOwnCode(code: String) {
        val codes = ownCodes.load()
        if (code !in codes) ownCodes.save((codes + code).takeLast(OWN_CODES))
    }

    /** Join with a typed code. */
    fun joinCode(text: String, hostName: String? = null) {
        val code = InviteCode.clean(text)
        if (!InviteCode.isValid(code)) return
        // Our own code: there is no other captain to find, so be the captain again.
        if (code == now.hostCode || code in ownCodes.load()) return hostAgain(code)
        if (now.isInMatch) {
            if (!freeForNewGame()) return
        } else if (now.phase != MatchPhase.IDLE && now.phase != MatchPhase.DISCOVERING) {
            leave()
        }
        declineInvite()
        shareWhenOpen = false
        askWhenOpen = emptyList()
        beginJoining(ROOM_CAPTAIN, hostName ?: "game ${InviteCode.formatted(code)}")
        set { it.copy(joinCode = code) }
        val room = openRoom(code, RoomRole.GUEST)
        links += Link(wire = null, room = room, outgoing = true)
    }

    /** Our own link or code opened: captain again with it, so friends with the link still find us. */
    private fun hostAgain(code: String) {
        if (now.hostCode == code) return
        if (now.isHost && now.phase == MatchPhase.HOST_LOBBY && now.hostCode != null && now.members.size == 1) leave()
        if (!host(code)) {
            set { it.copy(problem = MatchProblem.Refused("You're in another game. Leave it, then open your invite link again.")) }
            return
        }
        shareWhenOpen = false
        askWhenOpen = emptyList()
        openRoom(code, fresh = false)
    }

    /** An invite link was opened: Multiplayer shows a Join card for it. */
    fun openLink(link: String): Boolean {
        val invite = InviteCode.parse(link) ?: return false
        if (invite.code == now.hostCode || invite.code in ownCodes.load()) {
            stage.showTeam(online = true)
            hostAgain(invite.code)
        } else {
            set { it.copy(linkInvite = invite.copy(from = invite.from?.let(PlayerName::shown))) }
            stage.showTeam(online = true)
        }
        return true
    }

    fun joinLinkedGame() {
        val invite = now.linkInvite ?: return
        dismissLinkInvite()
        joinCode(invite.code, invite.from)
    }

    fun dismissLinkInvite() = set { it.copy(linkInvite = null) }

    private fun openRoom(code: String, fresh: Boolean) {
        codeIsFresh = fresh
        openRoom(code, RoomRole.HOST)
    }

    private fun openRoom(code: String, role: RoomRole): Room {
        room?.close()
        voice.roomClosed()
        set { it.copy(roomOpen = false, online = false, playerIds = emptyMap()) }
        startHeartbeat()
        lateinit var opened: Room
        opened = rooms.open(code, role, myId) { event -> if (room === opened) roomEvent(event, opened) }
        room = opened
        return opened
    }

    private fun roomEvent(event: RoomEvent, room: Room) {
        when (event) {
            RoomEvent.Hosting -> {
                set { it.copy(roomOpen = true, online = true) }
                startVoiceIfTeamed()
                val people = askWhenOpen
                askWhenOpen = emptyList()
                ask(people, room.code)
                if (shareWhenOpen) {
                    shareWhenOpen = false
                    stage.shareInvite(InviteCode.shareText(room.code, stage.playerName))
                }
            }
            is RoomEvent.Join -> if (now.isHost) links += Link(wire = null, room = room, roomPeer = event.peer, copies = event.copies)
            is RoomEvent.Left -> links.firstOrNull { it.roomPeer == event.peer }?.let(::linkLost)
            RoomEvent.Welcome -> {
                if (now.isHost) return
                val link = links.firstOrNull { it.room === room } ?: return
                set { it.copy(online = true) }
                link.peerId = now.hostId
                sayHello(link)
            }
            is RoomEvent.Line -> {
                val link = links.firstOrNull { it.room === room && it.roomPeer == event.peer } ?: return
                heard(link, event.text)
            }
            RoomEvent.HostLeft -> links.firstOrNull { it.room === room }?.let(::linkLost)
            is RoomEvent.Voice -> voice.peersChanged(event.peers)
            // Whoever left stays in it: they can still be reported.
            is RoomEvent.Players -> set { s ->
                s.copy(playerIds = s.playerIds + event.ids, waiting = s.waiting.filter { it.id !in event.ids.values })
            }
            is RoomEvent.Refused -> refusedByRoom(event.error, room.code)
            is RoomEvent.Closed -> roomClosed(room, event.reason)
        }
    }

    private fun refusedByRoom(error: String, code: String) {
        if (now.isHost) {
            closeRoom()
            if (error == "taken" && codeIsFresh) {
                // Someone else's game has this code: take another.
                val next = InviteCode.make()
                set { it.copy(hostCode = next) }
                rememberOwnCode(next)
                openRoom(next, fresh = true)
                return
            }
            shareWhenOpen = false
            askWhenOpen = emptyList()
            val reason = notAllowed(error) ?: "That code is in use by another game. Share a new invite link."
            set { it.copy(problem = MatchProblem.Refused(reason), hostCode = null) }
            return
        }
        val shown = InviteCode.formatted(code)
        val reason = when (error) {
            "notFound" -> "No game with code $shown is waiting. Check the code, and that your friend still has their game open."
            "full" -> "Game $shown is full."
            else -> notAllowed(error) ?: "Couldn't join game $shown."
        }
        if (now.phase == MatchPhase.JOINING) failJoining(MatchProblem.Refused(reason))
    }

    private fun notAllowed(error: String): String? = when (error) {
        "noProfile" -> "You need a player profile to play online. Make one in Settings."
        "suspended" ->
            "You can't play online: this player is suspended for breaking the rules. Contact support if you think that's a mistake."
        else -> null
    }

    private fun closeRoom() {
        room?.close()
        room = null
        voice.roomClosed()
        set { it.copy(roomOpen = false, online = false) }
    }

    private fun roomClosed(closed: Room, reason: String?) {
        closeRoom()
        if (!now.isHost && reason != null && now.phase == MatchPhase.JOINING) return failJoining(MatchProblem.Refused(reason))
        links.filter { it.room === closed }.forEach(::linkLost)
        if (!now.isHost || now.phase != MatchPhase.HOST_LOBBY || now.hostCode != closed.code) return
        if (reason != null) {
            // Never got the room: offline, or the server said no.
            shareWhenOpen = false
            askWhenOpen = emptyList()
            set { it.copy(problem = MatchProblem.Refused(reason), hostCode = null) }
            return
        }
        // Dropped while waiting: open the room again so the code keeps working.
        scope.launch {
            delay(REOPEN_MS)
            if (room == null && now.isHost && now.phase == MatchPhase.HOST_LOBBY && now.hostCode == closed.code) {
                openRoom(closed.code, fresh = false)
            }
        }
    }

    /** Voice is on by default online: once someone else is in the room, everyone hears everyone. Fine to call again. */
    private fun startVoiceIfTeamed() {
        val code = room?.code ?: return
        if (!now.online || now.members.size < 2 ) return
        voice.start(code, myId)
    }

    /** We blocked someone here: the captain takes them off the team; anyone else leaves it. */
    fun partWays(playerId: String) {
        val member = now.playerIds.entries.firstOrNull { it.value == playerId }?.key ?: return
        if (now.members.none { it.id == member }) return
        voice.setSilenced(member, true)
        if (!now.isHost) return leave()
        links.firstOrNull { it.peerId == member }?.roomPeer?.let { room?.kick(it) }
        playerGone(member)
    }

    // MARK: - Connections

    private fun accept(wire: Wire) {
        val openGame = now.isHost && now.phase == MatchPhase.HOST_LOBBY
        val askable = !now.isHost && now.pendingInvite == null && (now.phase == MatchPhase.DISCOVERING || now.phase == MatchPhase.IDLE)
        // Strangers on the network can't pile up connections.
        if (!openGame && !askable || links.count { it.peerId == null } >= MAX_WAITING) return wire.close()
        val link = Link(wire)
        links += link
        open(link)
    }

    private fun open(link: Link) = link.wire!!.open(object : WireListener {
        override fun onReady() {
            if (link !in links) return
            link.lastHeard = clock()
            if (now.isHost && link.invitedId != null) {
                link.send(NetMsg.Invite(myId, stage.playerName, now.mode))
            } else if (!now.isHost && link.outgoing && now.phase == MatchPhase.JOINING) {
                link.peerId = now.hostId
                sayHello(link)
            }
        }

        override fun onLine(line: String) = heard(link, line)
        override fun onClosed() = linkLost(link)
    })

    private fun heard(link: Link, line: String) {
        if (link !in links) return
        val message = NetMsg.decode(line)
        // Another guest's ball can come without the captain: no sign that they're still there.
        if (now.isHost || message !is NetMsg.Ball || message.from == now.members.firstOrNull()?.id) link.lastHeard = clock()
        message?.let { receive(it, link) }
    }

    private fun sayHello(link: Link) {
        link.lastHeard = clock()
        link.send(NetMsg.Hello(myId, stage.playerName, appVersion, NetMsg.PROTOCOL_VERSION, stage.profileId.takeIf { link.room == null }, stage.avatar, stage.ladder?.career, stage.ladder?.season))
        // A first round trip before the start, for the countdown.
        link.send(NetMsg.Ping(clock()))
    }

    private fun linkLost(link: Link) {
        if (link !in links) return
        val invited = link.invitedId
        val peer = link.peerId
        when {
            link === inviteLink -> {
                // The captain gave up before we answered.
                inviteLink = null
                set { it.copy(pendingInvite = null) }
                drop(link)
            }
            now.isHost && peer == null && invited != null -> {
                if (now.invites[invited] == InviteAnswer.ASKED) set { it.copy(invites = it.invites + (invited to InviteAnswer.NO_ANSWER)) }
                drop(link)
            }
            peer != null -> playerGone(peer)
            now.phase == MatchPhase.JOINING && link.outgoing -> failJoining(MatchProblem.ConnectionLost)
            else -> drop(link)
        }
    }

    private fun sendTo(id: String, message: NetMsg) {
        // A guest's captain passes it on.
        if (now.isHost) links.firstOrNull { it.peerId == id }?.send(message) else broadcast(message)
    }

    /** To every player we are connected to: just the captain, for a guest. */
    private fun broadcast(message: NetMsg) {
        for (link in links) if (link !== inviteLink && (!now.isHost && link.outgoing || link.peerId != null)) link.send(message)
    }

    private fun drop(link: Link) {
        links -= link
        link.wire?.close()
    }

    private fun closeSoon(link: Link) {
        links -= link
        scope.launch {
            delay(CLOSE_MS)
            link.wire?.close()
        }
    }

    private fun startHeartbeat() {
        if (heartbeat?.isActive == true) return
        heartbeat = scope.launch {
            var last = clock()
            while (isActive) {
                delay(BEAT_MS)
                val time = clock()
                // Android had this app frozen: the silence was ours.
                if (time - last > MatchRules.RECONNECTING_AFTER) links.forEach { it.lastHeard = time }
                last = time
                beat(time)
            }
        }
    }

    private fun beat(time: Double) {
        var late = false
        for (link in links.toList()) {
            if (link.peerId == null) continue
            if (time - link.lastPingSent >= PING_EVERY) {
                link.lastPingSent = time
                link.send(NetMsg.Ping(time))
            }
            val silence = time - link.lastHeard
            late = late || silence > MatchRules.RECONNECTING_AFTER
            if (silence > MatchRules.FORFEIT_AFTER) linkLost(link)
        }
        if (now.reconnecting != late) set { it.copy(reconnecting = late) }
    }

    private fun closeLinks() {
        heartbeat?.cancel()
        heartbeat = null
        for (link in links.toList()) {
            // A last message may still be on its way out.
            closeSoon(link)
        }
        links.clear()
        inviteLink = null
        shareWhenOpen = false
        askWhenOpen = emptyList()
        closeRoom()
        set { it.copy(pendingInvite = null, reconnecting = false) }
    }

    /** Out of any game. The last results stay until the next match. */
    private fun resetGame() {
        takeBackInvites()
        nextLobby = null
        afterMatch = false
        set {
            it.copy(
                isHost = false, hostId = "", members = emptyList(), readyIds = emptySet(), playerIds = emptyMap(), invites = emptyMap(),
                meWantsRematch = false, hostCode = null, joinCode = null, friendsNote = null,
                nudge = null, nudged = emptySet(),
            )
        }
    }

    private companion object {
        const val START_DELAY = 3.0
        const val MIN_COUNTDOWN = 0.5
        const val MAX_COUNTDOWN = 10.0
        const val BALL_INTERVAL = 1.0 / 15
        const val MAX_ASSIST = 10.0
        const val INVITE_TIMEOUT_MS = 30_000L
        const val FRIEND_INVITE_MS = 5 * 60_000L
        /** After that, while they can't answer. */
        const val BUSY_INVITE_MINUTES = 25
        /** How long "Declined" shows. */
        const val DECLINED_MS = 5_000L
        const val BEAT_MS = 250L
        const val PING_EVERY = 1.0
        const val CLOSE_MS = 1_000L
        const val REOPEN_MS = 1_000L
        const val NUDGE_MS = 10_000L
        const val MAX_WAITING = 8
        const val OWN_CODES = 20

        /** Online: the captain's id until their lobby names them. */
        const val ROOM_CAPTAIN = "relay:captain"
    }
}

/** What to say when some invites didn't send. */
internal fun invitesNote(asked: List<String>, problem: String?): String {
    if (asked.isEmpty()) return "Couldn't send the invite. ${problem ?: "Try again in a moment."}"
    return "Invited ${andList(asked)}. They'll see it when Stay Low is open. Some invites didn't send."
}

/** "Ana, Bo, and Cy". */
fun andList(names: List<String>): String =
    if (names.size < 3) names.joinToString(" and ") else names.dropLast(1).joinToString(", ") + ", and " + names.last()
