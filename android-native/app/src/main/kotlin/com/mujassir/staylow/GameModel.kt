package com.mujassir.staylow

import android.content.Context
import android.os.PowerManager
import android.os.SystemClock
import android.provider.Settings as SystemSettings
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.content.res.ResourcesCompat
import com.mujassir.staylow.device.Haptics
import com.mujassir.staylow.device.PhoneParts
import com.mujassir.staylow.device.PlayGamesLink
import com.mujassir.staylow.device.PlayStore
import com.mujassir.staylow.device.Sounds
import com.mujassir.staylow.device.phoneParts
import com.mujassir.staylow.engine.Ability
import com.mujassir.staylow.engine.ArcadeRoom
import com.mujassir.staylow.engine.BarKind
import com.mujassir.staylow.engine.Board
import com.mujassir.staylow.engine.DoubleSpeedMode
import com.mujassir.staylow.engine.Effect
import com.mujassir.staylow.engine.FieldSize
import com.mujassir.staylow.engine.HapticCue
import com.mujassir.staylow.engine.LessonPhase
import com.mujassir.staylow.engine.LessonProgress
import com.mujassir.staylow.engine.LessonStep
import com.mujassir.staylow.engine.LevelFeats
import com.mujassir.staylow.engine.LevelResult
import com.mujassir.staylow.engine.Lives
import com.mujassir.staylow.engine.MatchAttack
import com.mujassir.staylow.engine.MatchMode
import com.mujassir.staylow.engine.MatchRules
import com.mujassir.staylow.engine.MoveInput
import com.mujassir.staylow.engine.NewPlayerHelp
import com.mujassir.staylow.progression.ControlStyle
import com.mujassir.staylow.engine.PracticeOptions
import com.mujassir.staylow.engine.RunState
import com.mujassir.staylow.engine.SkillBook
import com.mujassir.staylow.engine.SoundCue
import com.mujassir.staylow.engine.Tuning
import com.mujassir.staylow.game.Effects
import com.mujassir.staylow.game.FieldText
import com.mujassir.staylow.game.Playfield
import com.mujassir.staylow.net.GameInvite
import com.mujassir.staylow.net.PlayerName
import com.mujassir.staylow.progression.CareerFacts
import com.mujassir.staylow.progression.FileStorage
import com.mujassir.staylow.progression.GameSession
import com.mujassir.staylow.progression.Graphics
import com.mujassir.staylow.progression.LadderState
import com.mujassir.staylow.progression.MapTitle
import com.mujassir.staylow.progression.PlayMode
import com.mujassir.staylow.progression.Profile
import com.mujassir.staylow.progression.RunOutput
import com.mujassir.staylow.progression.Season
import com.mujassir.staylow.progression.SeasonMedal
import com.mujassir.staylow.progression.SeasonTier
import com.mujassir.staylow.progression.Storage
import com.mujassir.staylow.ui.Artist
import com.mujassir.staylow.ui.HowToLesson
import com.mujassir.staylow.ui.HowToPage
import com.mujassir.staylow.ui.RanksTab
import com.mujassir.staylow.ui.ScreenSize
import com.mujassir.staylow.ui.Steering
import com.mujassir.staylow.ui.WhatsNew
import java.io.File
import java.time.Clock
import kotlin.math.ceil
import kotlin.math.min
import kotlinx.coroutines.launch

enum class Screen { HOME, MAP, ARCADE, PRACTICE, MISSIONS, INVENTORY, SHOP, FORGE, LEADERBOARD, SETTINGS, MULTIPLAYER, FRIENDS, RANKS, NOTIFICATIONS }

/** What the screens read during a run. Each value changes on its own, so a new score doesn't redraw the buttons. */
@Stable
class Hud {
    var score by mutableIntStateOf(0)
    var rings by mutableIntStateOf(0)
    var bars by mutableIntStateOf(0)
    var level by mutableIntStateOf(1)
    var burstCharge by mutableIntStateOf(0)
    var burstCost by mutableIntStateOf(50)
    var doubleSpeed by mutableStateOf(DoubleSpeedMode.OFF)
    var autoBurstBadge by mutableStateOf<String?>(null)

    /** Seconds left, rounded up for the label; the rings around the icons use [magnetShare] and [slowdownShare]. */
    var magnetSeconds by mutableIntStateOf(0)
    var slowdownSeconds by mutableIntStateOf(0)
    var magnetShare by mutableDoubleStateOf(0.0)
    var slowdownShare by mutableDoubleStateOf(0.0)
    var shieldSeconds by mutableIntStateOf(0)
    var shieldShare by mutableDoubleStateOf(0.0)

    /** Lives left; 0 in runs without them. */
    var lives by mutableIntStateOf(0)
    var countdown by mutableIntStateOf(0)
    var inDanger by mutableStateOf(false)

    var mapLevel by mutableStateOf<Int?>(null)
    var room by mutableStateOf(ArcadeRoom.solo)
    var barsPassed by mutableIntStateOf(0)
    var ringPercent by mutableIntStateOf(100)
    var ringShare by mutableDoubleStateOf(1.0)
    var usedResume by mutableStateOf(false)
    var feats by mutableStateOf(LevelFeats())

    var isPractice by mutableStateOf(false)

    /** Learn by playing: the step being taught; null outside a lesson. */
    var lesson by mutableStateOf<LessonProgress?>(null)
    var practiceGems by mutableIntStateOf(0)
    var practiceDeaths by mutableIntStateOf(0)
    var seconds by mutableIntStateOf(0)

    /** Fixed for the run, whatever Settings says by now. */
    var hasThumbStrip by mutableStateOf(false)

    /** The kind of match being played. */
    var match by mutableStateOf<MatchMode?>(null)

    /** A kind of bar met for the first time, and an ability lent for this run: each gets a note at the top. */
    var newBar by mutableStateOf<BarKind?>(null)
    var taste by mutableStateOf<Ability?>(null)

    /** Timed Sprints: whole seconds to go. */
    var timeLeft by mutableIntStateOf(0)

    /** Races: rings, bars or points so far. */
    var matchProgress by mutableIntStateOf(0)
    var attack by mutableStateOf<MatchAttack?>(null)

    /** Low Ground: tenths of a second until out, while too high. */
    var highTenths by mutableStateOf<Int?>(null)
}

/** A map level just passed: what the map plays next. */
class MapPass(val result: LevelResult, val title: MapTitle?, val opensNext: Boolean)

/** What opened a lesson. [LEVEL] and [ARCADE] are a new player's first, before the map's level or the Arcade run they asked for. */
enum class LessonOrigin {
    /** Back to the How to Play page it started from. */
    GUIDE,
    LEVEL, ARCADE,

    /** Practice on what ended the last runs. */
    GAME_OVER;

    val isNewPlayer get() = this == LEVEL || this == ARCADE
}

/** The whole game: the player's data, the run, and which screen shows. Lives as long as the app. */
@Stable
class GameModel(
    private val context: Context,
    private val storage: Storage = FileStorage(File(context.filesDir, "save")),
    clock: Clock = Clock.systemDefaultZone(),
    val haptics: Haptics = Haptics(context),
    val sounds: Sounds? = Sounds(context),
    parts: PhoneParts = phoneParts(context),
    /** Everyone who plays on this phone; null in tests of one player. */
    val players: PhonePlayers? = null,
    /** Only the phone's first player has the Play Games account: scores, achievements and the cloud save. */
    usesPlayGames: Boolean = true,
) {
    val profile = Profile(storage, clock)
    var progress by mutableStateOf(profile.progress)
        private set
    var device by mutableStateOf(profile.device)
        private set
    val playGames = PlayGamesLink(context, profile, usesPlayGames)
    val store = PlayStore(context)

    val fieldText = FieldText(ResourcesCompat.getFont(context, R.font.archivo_display)!!)
    val effects = Effects(fieldText)
    val session = GameSession(
        profile,
        object : RunOutput {
            override fun haptic(cue: HapticCue) = haptics.play(cue)
            override fun sound(cue: SoundCue) {
                sounds?.play(cue)
            }
            override fun effect(effect: Effect) = effects.play(effect)
        },
    )
    val engine get() = session.engine
    val playfield = Playfield(engine, effects, fieldText) { progress.settings.showsOthers }
    val artist = Artist(fieldText)
    val hud = Hud()
    val steering = Steering(this)
    val together = Together(this, context, parts, OwnPhotos(storage))

    var runState by mutableStateOf(RunState.TITLE)
        private set

    /** Goes up once per drawn frame. Read it only while drawing. */
    var frame by mutableLongStateOf(0)
        private set
    var reduceMotion by mutableStateOf(false)
        private set

    /** The phone's battery saver is on. */
    var isSavingPower by mutableStateOf(false)
        private set

    /** The one in use now. */
    val graphics: Graphics get() = device.graphics.inUse(isSavingPower)

    var screen by mutableStateOf(Screen.HOME)

    /** Career, season and skills. */
    var ranksTab by mutableStateOf(RanksTab.RANK)

    /** A new season rank, a career number that opens something and a season that ended, each waiting for its pop-up. */
    var newSeasonRank by mutableStateOf(profile.pendingSeasonRank)
        private set
    var newTitle by mutableStateOf(profile.pendingTitle)
        private set
    var seasonRecap by mutableStateOf(profile.pendingRecap)
        private set

    /** This month's season. */
    val season: Season get() = progress.ladders.seasonOn(profile.ladderDay)

    /** Where a practice run goes back to. */
    var practiceReturn = Screen.PRACTICE
        private set

    /** Where Friends goes back to. */
    var friendsReturn = Screen.ARCADE
        private set

    /** Where the Forge goes back to. */
    var forgeReturn = Screen.HOME
        private set

    /** True until a new player is done with the first lesson; false with How to Play open from Home, during its lessons too. */
    var tutorial by mutableStateOf<Boolean?>(if (profile.progress.tutorialSeen) null else true)
        private set
    var howToPage by mutableStateOf<HowToPage>(HowToPage.Chapters)

    /** What opened the lesson, and so where it leads. */
    var lessonOrigin by mutableStateOf(LessonOrigin.LEVEL)
        private set

    /** Where the first lesson starts: only emulator checks change it. */
    private var firstGoal = 0
    var showsGift by mutableStateOf(false)
        private set
    private var giftLaterUntil = 0L
    var whatsNew by mutableStateOf<WhatsNew.Release?>(null)

    /** The "Sliding?" panel, in place of Pause. */
    var suggestsSliding by mutableStateOf(false)
        private set
    var outOfHearts by mutableStateOf(false)
    var mapPass by mutableStateOf<MapPass?>(null)

    /** Set by the screen's layout. */
    var size: ScreenSize? = null

    private var spare = 0.0

    init {
        profile.onChange = {
            val before = progress
            progress = profile.progress
            device = profile.device
            newSeasonRank = profile.pendingSeasonRank
            newTitle = profile.pendingTitle
            seasonRecap = profile.pendingRecap
            together.notifications.planHearts()
            if (before.settings != progress.settings) applySettings()
            if (before != progress) playGames.saveLater()
        }
        session.matchRun = together
        applySettings()
        readMotionSetting()
        readPowerSaver()
        together.showPresence(onMenus = true)
        val version = BuildConfig.VERSION_NAME
        if (tutorial == true && profile.device.seenVersion == null) profile.markVersionSeen(version)
        if (tutorial == null) whatsNew = WhatsNew.unseen(version, profile.device.seenVersion)
        checkGift()
    }

    private fun applySettings() {
        haptics.enabled = progress.settings.haptics
        sounds?.apply(progress.settings)
        together.voice.volume = progress.settings.voiceVolume.toDouble()
    }

    private fun readMotionSetting() {
        reduceMotion = SystemSettings.Global.getFloat(context.contentResolver, SystemSettings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f
        effects.reduceMotion = reduceMotion
    }

    fun readPowerSaver() {
        isSavingPower = context.getSystemService(PowerManager::class.java).isPowerSaveMode
    }

    // MARK: - Moving around

    fun ui() = haptics.play(HapticCue.UI)

    fun open(screen: Screen) {
        if (screen == Screen.FORGE) forgeReturn = this.screen
        if (screen == Screen.FRIENDS) friendsReturn = this.screen
        if (screen == Screen.MISSIONS || screen == Screen.HOME) profile.refreshMissions()
        if (this.screen == Screen.MULTIPLAYER && screen != Screen.MULTIPLAYER) together.center.closePage()
        this.screen = screen
        if (screen == Screen.MULTIPLAYER) together.openPage()
        if (screen == Screen.HOME) checkGift()
    }

    /** Which part of Friends opens; Back leaves from there. */
    var friendsPart by mutableStateOf(FriendsPart.FRIENDS)
        private set

    fun openFriends(part: FriendsPart = FriendsPart.FRIENDS) {
        friendsPart = part
        open(Screen.FRIENDS)
    }

    /** The ranks were opened from the player's own page, so Back goes there. */
    private var ranksFromProfile = false

    fun openRanks(tab: RanksTab = RanksTab.RANK, fromProfile: Boolean = false) {
        ranksTab = tab
        ranksFromProfile = fromProfile
        if (fromProfile) together.sheet = null
        open(Screen.RANKS)
    }

    fun leaveRanks() {
        open(Screen.HOME)
        if (ranksFromProfile) openProfile()
        ranksFromProfile = false
    }

    /** The player's own page; without a profile, the one that makes it. */
    fun openProfile() {
        together.sheet = if (together.player.me != null) Sheet.EditPlayer else Sheet.MakeProfile()
    }

    fun openForgeFromGift() {
        showsGift = false
        forgeReturn = Screen.HOME
        screen = Screen.FORGE
    }

    fun replayTutorial() {
        howToPage = HowToPage.Chapters
        tutorial = false
    }

    /** From How to Play to a page it tells about. */
    fun leaveHowTo(screen: Screen) {
        tutorial = null
        open(screen)
    }

    fun closeTutorial() {
        tutorial = null
        profile.finishTutorial(claimsBonus = false)
        checkGift()
    }

    fun closeWhatsNew() {
        whatsNew = null
        profile.markVersionSeen(BuildConfig.VERSION_NAME)
        checkGift()
    }

    /** In a game on Arcade before it starts, or asked into one by a link. */
    private val playsOnline: Boolean get() = together.center.state.value.let { it.inTeam || it.linkInvite != null }

    // MARK: - Daily gift

    /** Offers today's gift on a menu with nothing over it. */
    fun checkGift() {
        if (showsGift || runState != RunState.TITLE || tutorial != null || whatsNew != null) return
        if (screen == Screen.FORGE || screen == Screen.MULTIPLAYER || playsOnline) return
        if (SystemClock.elapsedRealtime() < giftLaterUntil) return
        showsGift = profile.nextGift != null
    }

    fun closeGift(later: Boolean = false) {
        showsGift = false
        if (later) giftLaterUntil = SystemClock.elapsedRealtime() + 30 * 60_000
    }

    // MARK: - Runs

    private fun field(): FieldSize {
        val size = size ?: return FieldSize(393.0, 852.0)
        val strip = progress.settings.usesThumbStrip
        hud.hasThumbStrip = strip
        return size.field(strip)
    }

    /** Home's Play: the mode played last. */
    fun play() {
        if (profile.playMode == PlayMode.MAP) startLevel(progress.map.currentLevel) else startArcade()
    }

    fun startArcade() {
        if (!progress.tutorialSeen) {
            startFirstLesson(LessonOrigin.ARCADE)
            return
        }
        begin { session.startArcade(field()) }
    }

    /** Without a heart to spend, opens the map with the way to get one. */
    fun startLevel(number: Int) {
        if (!profile.canStart(number)) {
            leaveRun(Screen.MAP)
            outOfHearts = true
            return
        }
        begin { session.startLevel(number, field()) }
    }

    // MARK: - Matches

    fun startMatch(seed: ULong, mode: MatchMode, countdown: Double, bars: Int = 0) {
        // Whatever was on screen.
        showsGift = false
        tutorial = null
        whatsNew = null
        begin { session.startMatch(seed, mode, countdown, field(), bars) }
    }

    /** Out of the match, to the page it was started from. */
    fun leaveMatch() {
        session.quit()
        effects.clear()
        publish()
        playGames.sendScores()
    }

    /** Exit after a match. */
    fun exitMatch() {
        together.center.exitToHome()
        screen = Screen.HOME
        checkGift()
    }

    /** The page a game with others is on, from wherever the player is: Arcade online, else Multiplayer. A match goes on until it's over. */
    fun showTeam(online: Boolean) {
        if (runState != RunState.TITLE) {
            if (engine.match != null) return
            leaveRun(Screen.HOME)
        }
        // A friend's game comes before a new player's lesson. That waits for their first Arcade run, or the next launch.
        if (tutorial == true) tutorial = null
        showsGift = false
        // Opening Arcade would end a game with players nearby.
        val nearby = together.center.state.value
        if (online && screen == Screen.MULTIPLAYER && nearby.isInOnlineTeam) {
            screen = Screen.ARCADE
            return
        }
        if (online && screen == Screen.MULTIPLAYER && nearby.inTeam && nearby.members.size != 1) return
        open(if (online) Screen.ARCADE else Screen.MULTIPLAYER)
    }

    fun acceptInvite() {
        showTeam(online = false)
        together.center.acceptInvite()
    }

    /** Yes to a friend's invite. */
    fun join(invite: GameInvite) {
        together.scope.launch { together.profile.answered(invite, declined = false) }
        showTeam(online = true)
        together.center.joinCode(invite.code, PlayerName.shown(invite.name))
    }

    // MARK: - Learn by playing

    /** These goals on the real play screen, with nothing banked. The whole lesson asks how to steer, once the player has tried it. */
    fun startLesson(steps: List<LessonStep> = LessonStep.entries, origin: LessonOrigin = LessonOrigin.GUIDE, at: Int = 0) {
        lessonOrigin = origin
        begin { session.startLesson(steps, field(), asksControls = steps == LessonStep.entries, at = at) }
    }

    /** A new player starts on the play screen itself: once it is laid out, with nothing over it. */
    fun beginFirstLesson() {
        if (tutorial == true && runState == RunState.TITLE && together.sheet == null) startFirstLesson(LessonOrigin.LEVEL)
    }

    private fun startFirstLesson(origin: LessonOrigin) {
        tutorial = true
        startLesson(origin = origin, at = firstGoal)
    }

    /** The lesson's controls question is answered: on to the next goal with them. */
    fun pickLessonControls(style: ControlStyle) {
        val lesson = hud.lesson ?: return
        if (lesson.phase != LessonPhase.CONTROLS) return
        profile.changeSettings { copy(controls = style) }
        begin { session.startLesson(lesson.steps, field(), at = lesson.index + 1) }
    }

    /** After a fall. */
    fun continueLesson() {
        engine.continueLesson()
        publish()
    }

    /** From Game Over: only the goal that went wrong. */
    fun practise(tip: NewPlayerHelp.Tip) {
        screen = Screen.HOME
        startLesson(listOf(tip.step), LessonOrigin.GAME_OVER)
    }

    /** Done or skipped. */
    fun leaveLesson(done: Boolean) {
        val lesson = hud.lesson ?: return
        if (done) profile.markHowToSeen(lesson.steps.flatMap(HowToLesson::taughtBy).map { it.name })
        when (lessonOrigin) {
            LessonOrigin.GUIDE -> leaveRun(screen)
            LessonOrigin.LEVEL, LessonOrigin.ARCADE -> {
                tutorial = null
                firstGoal = 0
                // Pays the welcome gift once.
                profile.finishTutorial(claimsBonus = true)
                screen = Screen.HOME
                if (lessonOrigin == LessonOrigin.LEVEL) startLevel(progress.map.currentLevel) else startArcade()
            }
            LessonOrigin.GAME_OVER -> if (done) play() else leaveRun(Screen.HOME)
        }
    }

    /** Debug builds: the new player's lesson, from the goal called [name]: drop, stayLow, landLow, combo, burst or freePlay, as on iPhone. */
    fun applyLessonDemo(name: String) {
        if (!BuildConfig.DEBUG) return
        val goal = LessonStep.entries.find { it.name.replace("_", "").equals(name, ignoreCase = true) } ?: return
        if (runState != RunState.TITLE) leaveRun(Screen.HOME)
        whatsNew = null
        showsGift = false
        firstGoal = goal.ordinal
        tutorial = true
    }

    fun startPractice(options: PracticeOptions) {
        practiceReturn = Screen.PRACTICE
        begin { session.startPractice(options, field()) }
    }

    /** Practice on one kind of bar, with [lend] for the run: from the Skills page and from Game Over. */
    fun startSkillPractice(bar: BarKind, lend: Ability?) {
        practiceReturn = Screen.RANKS
        ranksTab = RanksTab.SKILLS
        begin { session.startSkillPractice(bar, lend, field()) }
    }

    private fun begin(start: () -> Unit) {
        effects.clear()
        spare = 0.0
        mapPass = null
        outOfHearts = false
        suggestsSliding = false
        start()
        effects.field = engine.field
        effects.looks = session.looks
        playfield.newRun(session.looks)
        playGames.sendScores()
        publish()
    }

    fun pause() {
        // The game stands still behind a lesson's card.
        if (hud.lesson?.isMoving == false) return
        engine.setMove(MoveInput.NONE)
        if (session.pause()) publish()
    }

    /** A Two thumbs player keeps dragging sideways: show them One thumb, once ever. */
    fun suggestSliding() {
        if (device.slideTipShown || runState != RunState.PLAY || hud.lesson != null) return
        suggestsSliding = true
        profile.markSlideTipShown()
        pause()
    }

    fun unpause() {
        suggestsSliding = false
        session.unpause()
        publish()
    }

    fun resumeAfterDeath() {
        if (session.resume()) publish()
    }

    /** Ends the run and shows [screen]. */
    fun leaveRun(screen: Screen) {
        suggestsSliding = false
        session.quit()
        effects.clear()
        this.screen = screen
        publish()
        playGames.sendScores()
        checkGift()
    }

    /** From Level complete to the map, which plays the pass. */
    fun showPassOnMap(opensNext: Boolean) {
        mapPass = session.levelResult?.let { MapPass(it, session.titleEarned, opensNext) }
        leaveRun(Screen.MAP)
    }

    /** Whether frames are needed: nothing moves in menus, while paused, or once a fallen ball is long gone. */
    val isMoving: Boolean
        get() = when (runState) {
            RunState.TITLE, RunState.PAUSED -> false
            RunState.CLEARED -> effects.isActive
            RunState.DEAD -> engine.isSpectating || effects.isActive || engine.ballY < engine.field.height + 60
            RunState.COUNTDOWN, RunState.PLAY -> true
        }

    /** One screen frame, [seconds] after the last. The engine always steps by the same amount. */
    fun advance(seconds: Double) {
        val dt = min(seconds, MAX_FRAME)
        spare += dt
        while (spare >= STEP) {
            spare -= STEP
            engine.step(STEP)
        }
        if (engine.match != null) engine.updateGhosts(together.clock())
        effects.update(dt, engine.ballX, engine.ballY)
        publish()
    }

    /** How far between the last two steps the picture is. */
    val part: Double get() = if (runState == RunState.PAUSED) 1.0 else spare / STEP

    /** Copies what changed to the screens. */
    fun publish() {
        val e = engine
        val h = hud
        h.score = e.score
        h.rings = e.ringsEarned
        h.bars = e.barsInRun
        h.level = e.level
        h.burstCharge = min(e.burstCharge, e.burstCost)
        h.burstCost = e.burstCost
        h.doubleSpeed = e.doubleSpeed
        h.magnetSeconds = ceil(e.magnetRemaining).toInt()
        h.slowdownSeconds = ceil(e.slowdownRemaining).toInt()
        h.magnetShare = share(e.magnetRemaining)
        h.slowdownShare = share(e.slowdownRemaining)
        h.shieldSeconds = ceil(e.shieldRemaining).toInt()
        h.shieldShare = share(e.shieldRemaining * Tuning.PICKUP_DURATION / Lives.SHIELD_SECONDS)
        h.lives = e.lives
        h.countdown = ceil(e.countdownRemaining).toInt()
        h.inDanger = e.inDanger && e.state == RunState.PLAY
        h.mapLevel = e.mapLevel?.number
        h.room = e.room
        h.barsPassed = e.levelBarsPassed
        h.ringShare = e.levelRingShare
        h.ringPercent = (e.levelRingShare * 100).toInt()
        h.usedResume = e.levelUsedResume
        h.feats = e.levelFeats
        h.isPractice = e.isPractice
        h.lesson = e.lesson
        h.practiceGems = e.gemsFound
        h.practiceDeaths = e.practiceDeaths
        h.seconds = e.elapsed.toInt()
        h.autoBurstBadge = session.autoBurstBadge
        h.newBar = session.newBar
        h.taste = session.runTaste
        publishMatch()
        if (runState != e.state) together.showPresence(onMenus = e.state == RunState.TITLE)
        updateMusic(e.level)
        frame++
    }

    private fun publishMatch() {
        val e = engine
        val h = hud
        val match = e.match
        h.match = match
        if (match == null) return
        h.timeLeft = ceil((match.timeLimit ?: 0.0) - e.elapsed).toInt().coerceAtLeast(0)
        h.matchProgress = e.matchProgress
        h.attack = e.incomingAttack
        h.highTenths = if (e.highTime > 0) ceil((MatchRules.LOW_GROUND_LIMIT - e.highTime) * 10).toInt().coerceAtLeast(0) else null
    }

    private var musicLevel = 1

    private fun updateMusic(level: Int) {
        val e = engine
        if (runState != e.state || level != musicLevel) {
            val changed = runState != e.state
            runState = e.state
            musicLevel = level
            when (e.state) {
                RunState.PLAY, RunState.COUNTDOWN -> sounds?.playRun(level)
                // The death sound plays alone for a while.
                RunState.DEAD -> Unit
                RunState.TITLE, RunState.PAUSED, RunState.CLEARED -> if (changed) sounds?.playMenu()
            }
        }
    }

    /** In small steps, so the ring around the icon isn't redrawn every frame. */
    private fun share(remaining: Double) = ceil(remaining / Tuning.PICKUP_DURATION * 240) / 240

    // MARK: - App lifecycle

    fun enterForeground() {
        readMotionSetting()
        readPowerSaver()
        profile.refreshMissions()
        profile.refreshLadders()
        sounds?.setForeground(true)
        together.enterForeground()
        checkGift()
    }

    fun enterBackground() {
        pause()
        sounds?.setForeground(false)
        together.enterBackground()
        playGames.saveNow()
        (storage as? FileStorage)?.flush()
    }

    /** Another player takes over: nothing of this one goes on. */
    fun close() {
        if (runState != RunState.TITLE) leaveRun(Screen.HOME)
        playGames.close()
        together.close()
        profile.close()
        (storage as? FileStorage)?.flush()
    }

    val bestScore: Int get() = maxOf(progress.bestScore, progress.boardBests[Board.HIGH_SCORE] ?: 0)

    /** Debug builds: sets up a player for checks. fresh, striker, almostRookie, monthEnd, newRank or legend, as on iPhone. */
    /** Emulator checks: Home shows the name bar and its badges without a profile. Only `applyLadderDemo` sets it. */
    var showsDemoPlayer by mutableStateOf(false)
        private set

    fun applyLadderDemo(name: String) {
        if (!BuildConfig.DEBUG) return
        showsDemoPlayer = true
        tutorial = null
        whatsNew = null
        showsGift = false
        profile.finishTutorial(claimsBonus = false)
        val month = Season.month(profile.ladderDay)
        profile.debugSetLadders {
            when (name) {
                "striker" -> LadderState(
                    facts = CareerFacts(
                        points = 12_520, mapLevelsPassed = 34, mapStars = 82, arcadeBestLevel = 12, arcadeBestSeconds = 140,
                        arcadeBestLevelNoResume = 9, matches = 24, wins = 7, bestWinStreak = 2,
                        groupsWon = setOf("survive", "sprint"), modesWon = setOf("survive", "sprint60"),
                    ),
                    book = SkillBook(
                        landings = mapOf(BarKind.CONVEYOR to 137, BarKind.BOUNCY to 250),
                        pointLevels = mapOf(Ability.BRAKE to 3, Ability.GRIP to 2, Ability.LIGHT_FEET to 1),
                        gemSlots = mapOf(Ability.GRIP to listOf(3)),
                        bonusPoints = 4,
                        leveled = true,
                    ),
                    season = Season(month, points = 2_340, wins = 6, bestLevel = 12, played = true, daysPlayed = 9),
                    medals = listOf(SeasonMedal(Season.monthBefore(month), SeasonTier.GOLD, 1_420, 3, 10, 11)),
                    seeded = true,
                )
                "almostRookie" -> LadderState(
                    facts = CareerFacts(points = 2_495, mapLevelsPassed = 20, mapStars = 44, arcadeBestLevel = 4, arcadeBestSeconds = 70),
                    seeded = true,
                )
                "monthEnd" -> LadderState(
                    facts = CareerFacts(points = 9_000, mapLevelsPassed = 30, arcadeBestLevel = 9, matches = 12, wins = 9),
                    season = Season(Season.monthBefore(month), points = 5_400, wins = 9, bestLevel = 14, played = true, daysPlayed = 17),
                    seeded = true,
                )
                "newRank", "legend" -> LadderState(
                    facts = CareerFacts(
                        points = 12_520, mapLevelsPassed = 34, mapStars = 82, arcadeBestLevel = 12, arcadeBestSeconds = 140,
                        matches = 24, wins = 7, bestWinStreak = 2,
                    ),
                    season = Season(month, points = if (name == "legend") 14_250 else 1_990, wins = 12, bestLevel = 26, played = true),
                    seeded = true,
                )
                else -> LadderState(seeded = true)
            }
        }
        profile.refreshLadders()
        // A short run takes them over the line, from Gold III to Platinum I.
        if (name == "newRank") profile.recordLadderRun(5, 60, 5, emptyMap(), deathBar = null)
    }

    companion object {
        const val STEP = 1.0 / 60

        /** A longer stall slows the game down instead of jumping it ahead. */
        const val MAX_FRAME = 0.033
    }
}
