package com.mujassir.staylow.net

import com.mujassir.staylow.engine.MatchBars
import com.mujassir.staylow.engine.MatchMode
import com.mujassir.staylow.engine.MatchOutcome
import com.mujassir.staylow.engine.MatchPlayer
import com.mujassir.staylow.engine.MatchRules
import com.mujassir.staylow.engine.MatchRunResult
import com.mujassir.staylow.engine.MatchVerdict

enum class MatchPhase {
    IDLE,

    /** On the Multiplayer page: the games and players nearby. */
    DISCOVERING,

    /** Hosting a game: picking the mode before opening it. */
    SETUP,

    /** Captain of an open game, waiting for players. */
    HOST_LOBBY,
    JOINING,

    /** Joined someone's game, waiting for it to start. */
    GUEST_LOBBY,

    /** In a run, or out and waiting for the others to finish. */
    PLAYING,
    RESULTS,
}

/** Something to tell the player on the Multiplayer page. */
sealed interface MatchProblem {
    data object VersionMismatch : MatchProblem
    data object ConnectionLost : MatchProblem
    data object HostLeft : MatchProblem
    data class Refused(val reason: String) : MatchProblem
}

/** Another phone nearby with Stay Low open, and what it is doing. */
data class NearbyPlayer(val id: String, val name: String, val status: Status, val service: NearbyService) {
    sealed interface Status {
        data object Free : Status

        /** Stay Low open on another screen: can be asked. */
        data object Away : Status
        data object SettingUp : Status
        data class Hosting(val mode: MatchMode, val count: Int) : Status
        data class InGame(val hostId: String) : Status
        data object Playing : Status
    }

    val canBeAsked: Boolean get() = status == Status.Free || status == Status.Away
}

/** An open game nearby. */
data class NearbyGame(val host: NearbyPlayer, val mode: MatchMode, val playerNames: List<String>, val isFull: Boolean)

/** Another player in the match. */
data class Opponent(
    val id: String,
    val name: String,
    /** Place in the game, captain first: picks the ball's colour. */
    val colorIndex: Int,
    val team: Int,
    val score: Int = 0,
    val level: Int = 1,
    val progress: Int = 0,
    val alive: Boolean = true,
    val result: MatchRunResult? = null,
    /** Left, or lost the connection. */
    val gone: Boolean = false,
    val wantsRematch: Boolean = false,
    /** Tag Team: down, waiting for their partner. */
    val rescue: Rescue? = null,
) {
    val inRun: Boolean get() = alive && rescue == null && !gone
}

/** Tag Team: a player who is down and the rings that bring them back. */
data class Rescue(
    val need: Int,
    /** The rescuer's ring count when it started. */
    val startRings: Int,
    val got: Int = 0,
) {
    val fraction: Float get() = if (need > 0) (got.toFloat() / need).coerceIn(0f, 1f) else 0f
}

/** Someone asked this phone to join their game. */
data class MatchInvite(val hostId: String, val hostName: String, val mode: MatchMode)

/** How a player asked into an online game stands (#98), as the relay says it. [title] is short: it goes under their picture. */
enum class InviteStatus(val wire: String, val title: String, val spoken: String = title) {
    INVITED("invited", "Invited"),
    PLAYING("playing", "In a game"),
    TEAM("team", "Busy", "In another team"),
    DECLINED("declined", "Declined"),
    OFFLINE("offline", "Offline");

    /** Can't answer now: the invite waits longer. */
    val isBusy: Boolean get() = this == PLAYING || this == TEAM

    companion object {
        /** Null for one from a later version. */
        fun of(wire: String?): InviteStatus? = entries.firstOrNull { it.wire == wire }
    }
}

/** Someone invited to the online team, who hasn't joined yet. */
data class WaitingFriend(
    /** Player ID. */
    val id: String,
    /** May be our nickname for them, which stays on this phone. */
    val name: String,
    /** What the rest of the team sees. */
    val publicName: String = name,
    val avatar: String? = null,
    val asked: Double = 0.0,
    val status: InviteStatus = InviteStatus.INVITED,
)

/** Captain: where an Ask to Join stands. */
enum class InviteAnswer { ASKED, DECLINED, NO_ANSWER }

/** Everything the screens show about the game with others. */
data class MatchState(
    val myId: String,
    val phase: MatchPhase = MatchPhase.IDLE,
    val problem: MatchProblem? = null,
    val nearby: List<NearbyPlayer> = emptyList(),
    val isLooking: Boolean = false,
    /** Whose game we are getting into. */
    val joiningName: String = "",
    val isHost: Boolean = false,
    val hostId: String = "",
    val mode: MatchMode = MatchMode.SURVIVE,
    /** Who is in the game, captain first, this phone included. */
    val members: List<MatchPlayer> = emptyList(),
    val readyIds: Set<String> = emptySet(),
    /** Members who joined over Wi‑Fi: such a team can't also take players over the internet. */
    val hasNearbyMembers: Boolean = false,
    /** No word from a phone for a moment. */
    val reconnecting: Boolean = false,

    val opponents: List<Opponent> = emptyList(),
    val myResult: MatchRunResult? = null,
    val myRescue: Rescue? = null,
    /** Tag Team: rescues on this player's team this match. */
    val teamRescues: Int = 0,
    val teamGemsWon: Int = 0,
    val rescueGemsWon: Int = 0,
    val myProgress: Int = 0,
    val outcome: MatchOutcome? = null,
    val place: Int = 1,
    /** Everything this match gave. */
    val gemsWon: Int = 0,
    /** Won, but cleared too few bars for the win gems. */
    val winGemsMissed: Boolean = false,
    val meWantsRematch: Boolean = false,
    /** The captain left a game of three or more: it can't be finished. */
    val cancelled: Boolean = false,

    val pendingInvite: MatchInvite? = null,
    val invites: Map<String, InviteAnswer> = emptyMap(),
    /** Guest: nearby players we asked the captain to invite. */
    val askedCaptain: Set<String> = emptySet(),
    /** Out of the run, watching the others with the panel tucked away. */
    val watching: Boolean = false,
    /** Out of the run, on Multiplayer while the match goes on underneath. */
    val lobbyOpen: Boolean = false,

    /** Captain: the code friends enter to join. */
    val hostCode: String? = null,
    /** Joined, or joining, with this code. */
    val joinCode: String? = null,
    /** Invited by anyone on the team and still to answer. The captain keeps the list. */
    val waiting: List<WaitingFriend> = emptyList(),
    /** An invite that didn't send. */
    val friendsNote: String? = null,
    /** The captain's room is open: friends with the code can join. */
    val roomOpen: Boolean = false,
    /** In a relay room, as captain or guest. */
    val online: Boolean = false,
    val linkInvite: LinkInvite? = null,
    /** Captain: who was just told to get ready. */
    val nudged: Set<String> = emptySet(),
    /** Guest: the captain is waiting for us. Counts up, so each one shows in a run too. */
    val nudge: Int? = null,
    /** Online: public player IDs by id in the game, everyone met in this room. */
    val playerIds: Map<String, String> = emptyMap(),
) {
    /** The game goes over the internet, not between phones nearby. */
    val isOnlineGame: Boolean get() = hostCode != null || joinCode != null

    /** In a team that hasn't started, or getting into one. */
    val inTeam: Boolean get() = phase == MatchPhase.HOST_LOBBY || phase == MatchPhase.GUEST_LOBBY || phase == MatchPhase.JOINING

    /**
     * In an online team that hasn't started: it stays together on every screen, and a run alone
     * ends when the game starts.
     */
    val isInOnlineTeam: Boolean get() = isOnlineGame && (phase == MatchPhase.HOST_LOBBY || phase == MatchPhase.GUEST_LOBBY)

    /** How many are in the online team, for Home. 0 while the captain is alone: that isn't a team yet. */
    val teamSize: Int get() = if (isInOnlineTeam && members.size > 1) members.size else 0

    /** Captain: friends can join before a game, and online also once a match is over. */
    val takesPlayers: Boolean get() = isHost && (phase == MatchPhase.HOST_LOBBY || phase == MatchPhase.RESULTS && isOnlineGame)

    /** Everyone for the next game: who stayed, and who joined since. */
    val nextTeam: List<MatchPlayer> get() = if (!isInMatch) members else members.filter { m -> opponents.firstOrNull { it.id == m.id }?.gone != true }

    /** The special bars the next match will have with the team as it stands: "Moving, Crumbling". Null for plain bars only. */
    val barsNote: String? get() = MatchBars.summary(MatchBars.level(nextTeam.map { it.bars }), mode)

    /** Between matches: they want the next one. */
    fun wantsNext(player: MatchPlayer): Boolean =
        if (player.id == myId) meWantsRematch else opponents.firstOrNull { it.id == player.id }?.wantsRematch ?: (player.id in readyIds)

    /** Places left, with everyone invited in theirs. */
    val openSeats: Int get() = maxOf(0, (mode.requiredPlayers ?: MatchRules.MAX_PLAYERS) - nextTeam.size - waiting.size)

    /** The online team we're in, for friends who may want to join it. */
    val teamState: TeamState?
        get() = when {
            !isOnlineGame || !(isInMatch || isInOnlineTeam) || captainLeft -> null
            openSeats == 0 -> TeamState.FULL
            isInMatch -> TeamState.PLAYING
            else -> TeamState.OPEN
        }

    /** Someone who wants to join can: also one with a place kept already. */
    fun hasPlace(playerId: String): Boolean = isInOnlineTeam && !isMember(playerId) && (openSeats > 0 || waiting.any { it.id == playerId })

    /** A player's public ID: from the relay online, from their own phone over Wi‑Fi. */
    fun profileId(member: String): String? = playerIds[member] ?: members.firstOrNull { it.id == member }?.profile

    /** Everyone's here, for whom to look up among friends. */
    val profileIds: Set<String> get() = members.mapNotNullTo(HashSet()) { profileId(it.id) }

    /** In the team already, by player ID. */
    fun isMember(playerId: String): Boolean = members.any { profileId(it.id) == playerId }

    /** The captain, between games. */
    val canRemovePlayers: Boolean get() = canPickGame
    val isInMatch: Boolean get() = phase == MatchPhase.PLAYING || phase == MatchPhase.RESULTS

    /** Out of the run, on the team page: the match goes on, or the next one waits. */
    val inMatchLobby: Boolean get() = isInMatch && lobbyOpen
    val isReady: Boolean get() = myId in readyIds
    val hostName: String get() = members.firstOrNull()?.name ?: ""
    val everyoneReady: Boolean get() = members.drop(1).all { it.id in readyIds }
    val notReady: List<MatchPlayer> get() = members.drop(1).filter { it.id !in readyIds }

    /** Captain: Start Game. Games never start by themselves. */
    val canStart: Boolean
        get() = isHost && phase == MatchPhase.HOST_LOBBY && everyoneReady &&
            (mode.requiredPlayers?.let { members.size == it } ?: (members.size >= 2))

    /** The captain, before the game or once a match is over. */
    val canPickGame: Boolean get() = isHost && (phase == MatchPhase.HOST_LOBBY || phase == MatchPhase.RESULTS)
    val myIndex: Int get() = members.indexOfFirst { it.id == myId }.coerceAtLeast(0)
    val myTeam: Int get() = MatchRules.team(myIndex, mode)

    /**
     * Everyone's run once the match is decided, this player first, then as in [opponents].
     * [played]: its mode; the captain may have picked the next one already.
     */
    fun runs(played: MatchMode): List<MatchVerdict.Player> {
        fun left(score: Int, progress: Int) = MatchRunResult(score, 0.0, atBottom = false, forfeit = true, progress = progress)
        // The place no one else has: the team list may have changed since the match.
        val mine = (0..opponents.size).first { place -> opponents.none { it.colorIndex == place } }
        return listOf(MatchVerdict.Player("You", MatchRules.team(mine, played), myResult ?: left(0, myProgress))) +
            opponents.map { MatchVerdict.Player(it.name, MatchRules.team(it.colorIndex, played), it.result ?: left(it.score, it.progress)) }
    }

    /** Tag Team: the other player on this team. */
    val partner: Opponent? get() = if (mode.isTeam) opponents.firstOrNull { it.team == myTeam } else null
    val partnerInRun: Boolean get() = partner?.inRun == true

    /** Tag Team: both partners are playing, so points count ×1.2. */
    val bothInBonus: Boolean get() = phase == MatchPhase.PLAYING && myResult == null && myRescue == null && partnerInRun
    val stillPlaying: List<Opponent> get() = opponents.filter { it.result == null && !it.gone }
    val staying: List<Opponent> get() = opponents.filter { !it.gone }
    val everyoneWantsRematch: Boolean get() = nextTeam.all { it.id == myId || wantsNext(it) }

    /** Someone is left to play, and the captain is still here. */
    val canRematch: Boolean
        get() {
            if (cancelled || nextTeam.size < 2) return false
            val needed = mode.requiredPlayers
            if (needed != null && nextTeam.size < needed) return false
            return isHost || opponents.any { it.id == hostId && !it.gone }
        }

    /** Captain: the next match can begin. */
    val canStartAgain: Boolean get() = phase == MatchPhase.RESULTS && canRematch && everyoneWantsRematch

    /** Guest: the captain left, or the match was called off, so the team can't play on. */
    val captainLeft: Boolean get() = !isHost && (cancelled || opponents.any { it.id == hostId && it.gone })

    /** Fine except for a captain whose guests can't finish without them. */
    val canStartNewGame: Boolean
        get() = !isInMatch || !isHost || phase != MatchPhase.PLAYING || opponents.size < 2 || stillPlaying.isEmpty()

    /** Open games nearby, with who has joined each. */
    val games: List<NearbyGame>
        get() = nearby.mapNotNull { host ->
            val status = host.status as? NearbyPlayer.Status.Hosting ?: return@mapNotNull null
            val joined = nearby.filter { it.status == NearbyPlayer.Status.InGame(host.id) }.map { it.name }
            NearbyGame(host, status.mode, listOf(host.name) + joined, maxOf(status.count, 1 + joined.size) >= MatchRules.MAX_PLAYERS)
        }
}
