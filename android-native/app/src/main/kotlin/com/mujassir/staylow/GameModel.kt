package com.mujassir.staylow

import android.content.Context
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
import com.mujassir.staylow.device.PlayGamesLink
import com.mujassir.staylow.device.PlayStore
import com.mujassir.staylow.device.Sounds
import com.mujassir.staylow.engine.Board
import com.mujassir.staylow.engine.DoubleSpeedMode
import com.mujassir.staylow.engine.Effect
import com.mujassir.staylow.engine.FieldSize
import com.mujassir.staylow.engine.HapticCue
import com.mujassir.staylow.engine.LevelFeats
import com.mujassir.staylow.engine.LevelResult
import com.mujassir.staylow.engine.MoveInput
import com.mujassir.staylow.engine.PracticeOptions
import com.mujassir.staylow.engine.RunState
import com.mujassir.staylow.engine.SoundCue
import com.mujassir.staylow.engine.Tuning
import com.mujassir.staylow.game.Effects
import com.mujassir.staylow.game.FieldText
import com.mujassir.staylow.game.Playfield
import com.mujassir.staylow.progression.FileStorage
import com.mujassir.staylow.progression.GameSession
import com.mujassir.staylow.progression.MapTitle
import com.mujassir.staylow.progression.PlayMode
import com.mujassir.staylow.progression.Profile
import com.mujassir.staylow.progression.RunOutput
import com.mujassir.staylow.progression.Storage
import com.mujassir.staylow.ui.Artist
import com.mujassir.staylow.ui.ScreenSize
import com.mujassir.staylow.ui.Steering
import com.mujassir.staylow.ui.WhatsNew
import java.io.File
import java.time.Clock
import kotlin.math.ceil
import kotlin.math.min

enum class Screen { HOME, MAP, ARCADE, PRACTICE, MISSIONS, INVENTORY, SHOP, FORGE, LEADERBOARD, SETTINGS }

/** What the screens read during a run. Each value changes on its own, so a new score doesn't redraw the buttons. */
@Stable
class Hud {
    var score by mutableIntStateOf(0)
    var rings by mutableIntStateOf(0)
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
    var countdown by mutableIntStateOf(0)
    var inDanger by mutableStateOf(false)

    var mapLevel by mutableStateOf<Int?>(null)
    var barsPassed by mutableIntStateOf(0)
    var ringPercent by mutableIntStateOf(100)
    var ringShare by mutableDoubleStateOf(1.0)
    var usedResume by mutableStateOf(false)
    var feats by mutableStateOf(LevelFeats())

    var isPractice by mutableStateOf(false)
    var practiceGems by mutableIntStateOf(0)
    var practiceDeaths by mutableIntStateOf(0)
    var seconds by mutableIntStateOf(0)

    /** Fixed for the run, whatever Settings says by now. */
    var hasThumbStrip by mutableStateOf(false)
}

/** A map level just passed: what the map plays next. */
class MapPass(val result: LevelResult, val title: MapTitle?, val opensNext: Boolean)

/** The whole game: the player's data, the run, and which screen shows. Lives as long as the app. */
@Stable
class GameModel(
    private val context: Context,
    private val storage: Storage = FileStorage(File(context.filesDir, "save")),
    clock: Clock = Clock.systemDefaultZone(),
    val haptics: Haptics = Haptics(context),
    val sounds: Sounds? = Sounds(context),
) {
    val profile = Profile(storage, clock)
    var progress by mutableStateOf(profile.progress)
        private set
    var device by mutableStateOf(profile.device)
        private set
    val playGames = PlayGamesLink(context, profile)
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
    val playfield = Playfield(engine, effects, fieldText)
    val artist = Artist(fieldText)
    val hud = Hud()
    val steering = Steering(this)

    var runState by mutableStateOf(RunState.TITLE)
        private set

    /** Goes up once per drawn frame. Read it only while drawing. */
    var frame by mutableLongStateOf(0)
        private set
    var reduceMotion by mutableStateOf(false)
        private set

    var screen by mutableStateOf(Screen.HOME)

    /** Where the Forge goes back to. */
    var forgeReturn = Screen.HOME
        private set

    /** The tutorial over everything; true on the first launch, false for a replay from Home. */
    var tutorial by mutableStateOf<Boolean?>(if (profile.progress.tutorialSeen) null else true)
        private set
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
            if (before.settings != progress.settings) applySettings()
            if (before != progress) playGames.saveLater()
        }
        applySettings()
        readMotionSetting()
        val version = BuildConfig.VERSION_NAME
        if (tutorial == true && profile.device.seenVersion == null) profile.markVersionSeen(version)
        if (tutorial == null) whatsNew = WhatsNew.unseen(version, profile.device.seenVersion)
        checkGift()
    }

    private fun applySettings() {
        haptics.enabled = progress.settings.haptics
        sounds?.apply(progress.settings)
    }

    private fun readMotionSetting() {
        reduceMotion = SystemSettings.Global.getFloat(context.contentResolver, SystemSettings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f
        effects.reduceMotion = reduceMotion
    }

    // MARK: - Moving around

    fun ui() = haptics.play(HapticCue.UI)

    fun open(screen: Screen) {
        if (screen == Screen.FORGE) forgeReturn = this.screen
        if (screen == Screen.MISSIONS || screen == Screen.HOME) profile.refreshMissions()
        this.screen = screen
        if (screen == Screen.HOME) checkGift()
    }

    fun openForgeFromGift() {
        showsGift = false
        forgeReturn = Screen.HOME
        screen = Screen.FORGE
    }

    fun replayTutorial() {
        tutorial = false
    }

    /** The first tutorial leads straight into a run, and pays the welcome gift once. */
    fun closeTutorial() {
        val first = tutorial == true
        tutorial = null
        profile.finishTutorial(claimsBonus = first)
        if (first) startArcade() else checkGift()
    }

    fun closeWhatsNew() {
        whatsNew = null
        profile.markVersionSeen(BuildConfig.VERSION_NAME)
        checkGift()
    }

    // MARK: - Daily gift

    /** Offers today's gift on a menu with nothing over it. */
    fun checkGift() {
        if (showsGift || runState != RunState.TITLE || tutorial != null || whatsNew != null || screen == Screen.FORGE) return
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
            tutorial = true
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

    fun startPractice(options: PracticeOptions) = begin { session.startPractice(options, field()) }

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
        engine.setMove(MoveInput.NONE)
        if (session.pause()) publish()
    }

    /** A Two thumbs player keeps dragging sideways: show them One thumb, once ever. */
    fun suggestSliding() {
        if (device.slideTipShown || runState != RunState.PLAY) return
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
            RunState.DEAD -> effects.isActive || engine.ballY < engine.field.height + 60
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
        h.level = e.level
        h.burstCharge = min(e.burstCharge, e.burstCost)
        h.burstCost = e.burstCost
        h.doubleSpeed = e.doubleSpeed
        h.magnetSeconds = ceil(e.magnetRemaining).toInt()
        h.slowdownSeconds = ceil(e.slowdownRemaining).toInt()
        h.magnetShare = share(e.magnetRemaining)
        h.slowdownShare = share(e.slowdownRemaining)
        h.countdown = ceil(e.countdownRemaining).toInt()
        h.inDanger = e.inDanger && e.state == RunState.PLAY
        h.mapLevel = e.mapLevel?.number
        h.barsPassed = e.levelBarsPassed
        h.ringShare = e.levelRingShare
        h.ringPercent = (e.levelRingShare * 100).toInt()
        h.usedResume = e.levelUsedResume
        h.feats = e.levelFeats
        h.isPractice = e.isPractice
        h.practiceGems = e.gemsFound
        h.practiceDeaths = e.practiceDeaths
        h.seconds = e.elapsed.toInt()
        h.autoBurstBadge = session.autoBurstBadge
        updateMusic(e.level)
        frame++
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
        profile.refreshMissions()
        sounds?.setForeground(true)
        checkGift()
    }

    fun enterBackground() {
        pause()
        sounds?.setForeground(false)
        playGames.saveNow()
        (storage as? FileStorage)?.flush()
    }

    val bestScore: Int get() = maxOf(progress.bestScore, progress.boardBests[Board.HIGH_SCORE] ?: 0)

    companion object {
        const val STEP = 1.0 / 60

        /** A longer stall slows the game down instead of jumping it ahead. */
        const val MAX_FRAME = 0.033
    }
}
