package com.mujassir.staylow.progression

import com.mujassir.staylow.engine.BallWeight
import com.mujassir.staylow.engine.BarKind
import com.mujassir.staylow.engine.Board
import com.mujassir.staylow.engine.PracticeOptions
import com.mujassir.staylow.engine.QuickDeathTracker
import com.mujassir.staylow.engine.RunResult
import kotlinx.serialization.Serializable

enum class ControlStyle(val title: String) {
    /** Hold the left or right half of the screen. */
    TWO_THUMBS("Two thumbs"),

    /** Put a thumb down anywhere and slide it; the ball follows the movement. */
    ONE_THUMB("One thumb"),
}

enum class SlideArea(val title: String) {
    WHOLE_SCREEN("Whole screen"),

    /** The playfield ends above a strip at the bottom for the thumb and the buttons. */
    THUMB_STRIP("Thumb strip"),
}

/** The look of Home and the menus. The map and the runs are always light. */
enum class MenuTheme(val title: String) {
    /** The phone's own light or dark look. */
    SYSTEM("System"),
    LIGHT("Light"),
    DARK("Dark"),
}

@Serializable
data class Settings(
    val music: Boolean = true,
    /** 0 to 1: background music and death sounds. */
    val musicVolume: Float = 0.5f,
    val pickupVolume: Float = 0.25f,
    val haptics: Boolean = true,
    /** 0 to 2: how loud the others are in voice chat. */
    val voiceVolume: Float = 1f,
    val controls: ControlStyle = ControlStyle.TWO_THUMBS,
    /** Used with One thumb. Read when a run starts. */
    val slideArea: SlideArea = SlideArea.THUMB_STRIP,
    /** The player's own choice; null follows the control style. */
    val buttonsOnRightChoice: Boolean? = null,
    /** In a match, the other players' balls are drawn. */
    val showsOthers: Boolean = true,
    val menuTheme: MenuTheme = MenuTheme.SYSTEM,
    override val updatedAt: Long = 0,
    override val updatedBy: String = "",
) : Stamped {
    val buttonsOnRight: Boolean get() = buttonsOnRightChoice ?: (controls == ControlStyle.ONE_THUMB)
    val usesThumbStrip: Boolean get() = controls == ControlStyle.ONE_THUMB && slideArea == SlideArea.THUMB_STRIP
}

/** An Arcade run on the local top 10. */
@Serializable
data class TopRun(val id: String, val score: Int, val level: Int, val date: Long)

enum class PlayMode { MAP, ARCADE }

@Serializable
data class LastPlayed(
    val mode: PlayMode,
    override val updatedAt: Long,
    override val updatedBy: String,
) : Stamped

/** Everything that follows the player: backed up, and merged with Play Games Saved Games. */
@Serializable
data class SavedProgress(
    val schema: Int = 1,
    /** By install id. */
    val wallets: Map<String, Wallet> = emptyMap(),
    val topRuns: List<TopRun> = emptyList(),
    val resumesEver: Int = 0,
    val gamesPlayed: Int = 0,
    /** Best value ever per board, so achievements earned while signed out aren't lost. */
    val boardBests: Map<Board, Int> = emptyMap(),
    val giftDay: String? = null,
    val giftStreak: Int = 0,
    /** [giftDay] was set for a new install, not by a claim, so a real streak from the cloud wins. */
    val giftIsPlaceholder: Boolean = false,
    val hotForgeDay: String = "",
    val welcomeClaimed: Boolean = false,
    val tutorialSeen: Boolean = false,
    val map: MapProgress = MapProgress(),
    val missions: Missions,
    val shop: ShopState = ShopState(),
    val settings: Settings = Settings(),
    val lastPlayed: LastPlayed? = null,
    /** Career, season and skills. */
    val ladders: LadderState = LadderState(),
) {
    // Two devices spending the same rings offline can briefly go below zero; show 0.
    val rings: Int get() = wallets.values.sumOf { it.ringsEarned - it.ringsSpent }.coerceAtLeast(0)
    val gems: Int get() = wallets.values.sumOf { it.gemsEarned - it.gemsSpent }.coerceAtLeast(0)
    val bestScore: Int get() = topRuns.firstOrNull()?.score ?: 0

    /** Best Arcade speed level, for the Shop's limits. */
    val bestLevel: Int get() = maxOf(missions.overall.bestLevel, topRuns.maxOfOrNull { it.level } ?: 0)

    /** Gives the same result from either side. */
    fun merged(o: SavedProgress): SavedProgress {
        val gift = if (
            compareValuesBy(
                this, o, { it.realGiftDay }, { it.realStreak }, { it.giftDay ?: "" }, { it.giftStreak },
            ) >= 0
        ) this else o
        return SavedProgress(
            schema = maxOf(schema, o.schema),
            wallets = wallets.mergedWith(o.wallets, Wallet::merged),
            topRuns = ranked((topRuns + o.topRuns).distinctBy { it.id }),
            resumesEver = maxOf(resumesEver, o.resumesEver),
            gamesPlayed = maxOf(gamesPlayed, o.gamesPlayed),
            boardBests = boardBests.mergedWith(o.boardBests, ::maxOf),
            giftDay = gift.giftDay,
            giftStreak = gift.giftStreak,
            giftIsPlaceholder = gift.giftIsPlaceholder,
            hotForgeDay = maxOf(hotForgeDay, o.hotForgeDay),
            welcomeClaimed = welcomeClaimed || o.welcomeClaimed,
            tutorialSeen = tutorialSeen || o.tutorialSeen,
            map = map.merged(o.map),
            missions = missions.merged(o.missions),
            shop = shop.merged(o.shop),
            settings = newer(settings, o.settings),
            lastPlayed = if (lastPlayed != null && o.lastPlayed != null) newer(lastPlayed, o.lastPlayed) else lastPlayed ?: o.lastPlayed,
            ladders = ladders.merged(o.ladders),
        )
    }

    private val realGiftDay get() = if (giftIsPlaceholder) "" else giftDay ?: ""
    private val realStreak get() = if (giftIsPlaceholder) 0 else giftStreak

    companion object {
        const val TOP_RUNS = 10

        fun ranked(runs: List<TopRun>): List<TopRun> =
            runs.sortedWith(compareByDescending<TopRun> { it.score }.thenByDescending { it.date }.thenBy { it.id })
                .take(TOP_RUNS)
    }
}

/** An Arcade run not recorded yet, kept on disk in case the app is closed first. */
@Serializable
data class UnfinishedRun(
    val result: RunResult,
    val level: Int,
    /** For the career: the level before the run's first Resume, and safe landings on hurdles. */
    val levelBeforeResume: Int = level,
    val landings: Map<BarKind, Int> = emptyMap(),
)

/** What belongs to this install only: never backed up or synced. */
@Serializable
data class DeviceState(
    val installId: String,
    val hearts: Hearts = Hearts(),
    val practice: PracticeOptions = PracticeOptions(),
    val unfinishedRun: UnfinishedRun? = null,
    /** The ball weight worn on this phone. */
    val ballWeight: BallWeight = BallWeight.STANDARD,
    /** Multiplayer wins in a row right now. */
    val winStreak: Int = 0,
    val quickDeaths: QuickDeathTracker = QuickDeathTracker(),
    /** The "Sliding?" suggestion was shown. */
    val slideTipShown: Boolean = false,
    /** Best value per board not sent to Play Games yet. */
    val pendingScores: Map<Board, Int> = emptyMap(),
    val review: ReviewState = ReviewState(),
    /** How often pictures are drawn. An old phone and a new one can differ. */
    val graphics: Graphics = Graphics.BALANCED,
    /** What's New version last seen. */
    val seenVersion: String? = null,
    /** How to Play cards already seen, by name. */
    val howToSeen: Set<String> = emptySet(),
    val together: TogetherState = TogetherState(),
    val notify: NotifyState = NotifyState(),
    /** The notification list's Earlier part. */
    val notices: NoticeLog = NoticeLog(),
)

/** What the game can notify about while it's closed. */
enum class NotifyKind(val title: String) {
    INVITES("Friends’ game invites"),
    FRIENDS("Friend requests"),
    STRANGERS("Invites from recent players"),
    HEARTS("Hearts full"),
}

/** What this phone keeps for notifications. Whether they're allowed at all is Android's to keep. */
@Serializable
data class NotifyState(
    val invites: Boolean = true,
    val friends: Boolean = true,
    val strangers: Boolean = false,
    val hearts: Boolean = false,
    /** Android showed its question. */
    val asked: Boolean = false,
    /** How often we asked first, and when last. */
    val offers: Int = 0,
    val offeredAt: Long? = null,
    /** What the relay last heard: this phone's address and the choices. */
    val sent: String? = null,
    val sentAt: Long = 0,
) {
    fun wants(kind: NotifyKind): Boolean = when (kind) {
        NotifyKind.INVITES -> invites
        NotifyKind.FRIENDS -> friends
        NotifyKind.STRANGERS -> strangers
        NotifyKind.HEARTS -> hearts
    }

    fun with(kind: NotifyKind, on: Boolean): NotifyState = when (kind) {
        NotifyKind.INVITES -> copy(invites = on)
        NotifyKind.FRIENDS -> copy(friends = on)
        NotifyKind.STRANGERS -> copy(strangers = on)
        NotifyKind.HEARTS -> copy(hearts = on)
    }

    /** Twice at most, a week apart. */
    fun mayOffer(now: Long): Boolean = offers < 2 && (offeredAt == null || now - offeredAt >= 7 * 24 * 60 * 60 * 1000L)
}

/** What this phone keeps for games with others. */
@Serializable
data class TogetherState(
    /** The name other players see; empty until the player has one. */
    val name: String = "",
    /** Multiplayer was opened before: from then on, phones nearby can ask this one to play. */
    val used: Boolean = false,
    /** Codes this phone shared as captain. */
    val ownCodes: List<String> = emptyList(),
    /** The player profile as the relay last sent it. */
    val profile: String? = null,
    val profileDeleted: Boolean = false,
    /** Voice chat asked for the microphone. The answer is Android's to keep. */
    val micAsked: Boolean = false,
)

/** When to ask for a rating: after real play and a happy moment, at most once per version. */
@Serializable
data class ReviewState(
    val happyMoment: Boolean = false,
    val askedVersion: String? = null,
    /** Highest level milestone already counted; null until first set from the player's best. */
    val milestone: Int? = null,
) {
    companion object {
        const val MIN_ROUNDS = 20
        const val MIN_PLAY_DAYS = 3
        const val MILESTONE_STEP = 5
        fun milestone(level: Int): Int = level / MILESTONE_STEP * MILESTONE_STEP
    }
}
