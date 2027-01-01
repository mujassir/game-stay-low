package com.mujassir.staylow.engine

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin

/**
 * The whole game, without drawing, sound or storage. A port of the iPhone game's `GameScene`:
 * the order of the steps in [step] decides scoring and collisions, so keep it.
 *
 * Not thread safe: call everything from one thread.
 */
class GameEngine(private val host: RunHost) {
    // MARK: Run

    var state = RunState.TITLE
        private set
    var mode: RunMode = RunMode.Arcade()
        private set
    var field = FieldSize(393.0, 852.0)
        private set
    var elapsed = 0.0
        private set
    var score = 0
        private set
    var barsCleared = 0
        private set

    /** Cleared in this run, without the ones a later start level skips. */
    val barsInRun: Int get() = barsCleared - skippedBars
    private var skippedBars = 0
    var countdownRemaining = 0.0
        private set
    var diedAtBottom = false
        private set
    var riseSpeed = Tuning.BASE_RISE
        private set
    var stats = RunStats()
        private set
    var courseSeed = 0uL
        private set

    /** Time since the run began, counting pauses: only for things that move on the spot. */
    var animTime = 0.0
        private set

    private var gentle = false
    private var headStartSpeed = 0.0
    private var pending = PlayDelta()

    /** Arcade hurdles and the ball's handling this run. `NONE` is the game as it was: levels, lessons and matches. */
    var skills = RunSkills.NONE
        private set

    /** Safe landings on each hurdle this run, toward bar mastery. */
    var landings: Map<BarKind, Int> = emptyMap()
        private set

    /** The hurdle that ended the run. */
    var deathBar: BarKind? = null
        private set

    /** The level when the first life was lost or the first Resume used; the level now before that. */
    val levelBeforeResume: Int get() = levelAtFirstResume ?: level
    private var levelAtFirstResume: Int? = null
    private var lastHurdle: BarKind? = null
    private var lastHurdleAt = 0.0
    private var seenKinds = HashSet<BarKind>()
    private val usesHurdles: Boolean get() = mapLevel == null && skills.plan.allowed.isNotEmpty()

    val mapLevel: MapLevel? get() = (mode as? RunMode.Level)?.level
    val practice: PracticeOptions? get() = (mode as? RunMode.Practice)?.options
    val isPractice: Boolean get() = mode is RunMode.Practice
    val match: MatchMode? get() = (mode as? RunMode.Match)?.match
    val room: ArcadeRoom get() = (mode as? RunMode.Match)?.let { ArcadeRoom.match(it.seed) } ?: ArcadeRoom.solo

    /** Speed level. It never shows during play; it drives music, pickups, missions and records. */
    val level: Int
        get() = (barsCleared + if (gentle) NewPlayerHelp.GENTLE_LEVEL_BONUS_BARS else 0) / Tuning.BARS_PER_LEVEL + 1

    val isInRun: Boolean
        get() = state == RunState.PLAY || state == RunState.PAUSED || state == RunState.COUNTDOWN

    val result: RunResult get() = RunResult(elapsed.toInt(), score, ringsCollected, stats)

    // MARK: Ball and bars

    var ballX = 0.0
        private set
    var ballY = 0.0
        private set
    var prevBallX = 0.0
        private set
    var prevBallY = 0.0
        private set
    private var ballVX = 0.0
    private var ballVY = 0.0
    private var onBar: Bar? = null

    private val barList = ArrayList<Bar>(24)
    val bars: List<Bar> get() = barList
    private var nextBarId = 0
    private var nextBarY = 0.0
    private var courseBarIndex = 0
    private var lastGapRoll = 0.5

    /** Where the start bar began, for the opening pop-up. */
    private var startY = 0.0

    // MARK: Pickups and power-ups

    var ringsCollected = 0
        private set
    private var bonusRings = 0

    /** Rings this run adds to the bank: collected plus the doubler's. */
    val ringsEarned: Int get() = ringsCollected + bonusRings
    private var ringsBanked = 0

    var gemsFound = 0
        private set
    var burstCharge = 0
        private set
    private var burstUses = 0
    val burstCost: Int
        get() = (Tuning.BURST_COSTS[min(burstUses, Tuning.BURST_COSTS.lastIndex)] * skills.handling.burstCost).roundToInt()
    val burstReady: Boolean get() = burstCharge >= burstCost
    var magnetRemaining = 0.0
        private set
    var slowdownRemaining = 0.0
        private set
    private var slowdownWait = 0.0
    var doubleSpeed = DoubleSpeedMode.OFF
        private set

    /** Lives left, the one being played included; 0 in runs without them. */
    var lives = 0
        private set

    /** Lives lost so far in this run. */
    var livesLost = 0
        private set

    /** Seconds until the ball is back after losing a life. The bars keep rising. */
    private var awayLeft = 0.0
    val isAway: Boolean get() = awayLeft > 0

    /** Seconds of Shield left. The first hit ends it. */
    var shieldRemaining = 0.0
        private set
    val hasLives: Boolean get() = ((mode as? RunMode.Arcade)?.lives ?: 1) > 1
    private val hasShields: Boolean get() = hasLives || (isPractice && teaching == null)

    /** Bars skipped in the current drop, and their points until a safe landing banks them. */
    var skipStreak = 0
        private set
    private var pendingSkipScore = 0
    private var dropStartedLow = false

    // MARK: Map levels

    /** Runs only during play, so a moving or blinking bar carries on where it was after a pause. */
    private var hurdleTime = 0.0
    var levelUsedResume = false
        private set
    var levelRingsAppeared = 0
        private set
    var levelRingsSkipped = 0
        private set
    var levelFeats = LevelFeats()
        private set
    private var barsPassed = 0
    private var finishSpawned = false
    private var sawWaveWait = 0.0
    private var sawWaveLeft = 0.0

    /** How far the saw has risen, eased in and out. */
    var sawRaise = 0.0
        private set
    var prevSawRaise = 0.0
        private set

    val levelBarsPassed: Int get() = min(barsPassed, mapLevel?.goalBars ?: 0)
    val levelRingShare: Double
        get() = StarRating.share(ringsCollected, levelRingsAppeared, levelRingsSkipped)

    var practiceDeaths = 0
        private set

    // MARK: Learn by playing

    private var teaching: LessonRunState? = null

    /** The goal being taught; null outside a lesson. A lesson is a Practice run with bars set out for one goal at a time. */
    val lesson: LessonProgress? get() = teaching?.progress

    /** The pale ball that shows the move, while the ball stands still. */
    var lessonGuide: LessonGuide? = null
        private set

    // MARK: Match

    private val ghostList = ArrayList<Ghost>()

    /** The other players' balls. */
    val ghosts: List<Ghost> get() = ghostList

    /** How far the course has risen since the start: bars sit at the same depth on every phone. */
    private var courseScroll = 0.0
    private var prevCourseScroll = 0.0

    /** Out of a match with others still in: seconds since GO, as the course keeps rising at the shared pace. */
    private var spectateClock: Double? = null

    /** Tag Team: the partner is in the run too, so points count ×1.2. */
    var teamBonus = false

    /** An attack on its way: its warning is showing. */
    var incomingAttack: MatchAttack? = null
        private set
    private var attackWarning = 0.0
    private var speedSpikeLeft = 0.0

    /** Low Ground: seconds in a row in the top third. */
    var highTime = 0.0
        private set
    private var suddenDeathSteps = 0
    private var matchRunOver = false

    /** Rings, bars or points toward a race's target; rings in Tag Team. */
    val matchProgress: Int
        get() = when (match) {
            MatchMode.RINGS_100, MatchMode.TAG_DUO, MatchMode.TAG_TEAM -> ringsCollected
            MatchMode.BARS_100 -> barsCleared
            MatchMode.SCORE_10K -> score
            else -> 0
        }

    val isSpectating: Boolean get() = state == RunState.DEAD && spectateClock != null

    // MARK: Input

    var moveInput = MoveInput.NONE
        private set
    private var slideTargetX = 0.0
    private var slideReverse = 0.0

    private val playHeight get() = field.playHeight
    private val ballMinX get() = Tuning.BALL_RADIUS + 4
    private val ballMaxX get() = field.width - Tuning.BALL_RADIUS - 4
    private val sawTop get() = playHeight - Tuning.SAW_HEIGHT - sawRaise

    /** The bottom half pays more for landings and drops. */
    private val inLowerHalf get() = ballY > playHeight * 0.5

    /** 2× works in the lower 75% of the playfield. */
    private val inDoubleSpeedZone get() = ballY > playHeight * 0.25
    val doubleSpeedActive: Boolean get() = doubleSpeed != DoubleSpeedMode.OFF && inDoubleSpeedZone

    /** The ball is close to the top line. */
    val inDanger: Boolean
        get() = state == RunState.PLAY && !isAway && ballY - Tuning.BALL_RADIUS < playHeight * 0.28 && teaching?.flows != false

    private fun points(base: Int): Int {
        val doubled = if (doubleSpeedActive) base * 2 else base
        // Halves round up, as on iPhone.
        return if (teamBonus && match?.isTeam == true) (doubled * MatchRules.BOTH_IN_BONUS).roundToInt() else doubled
    }

    // MARK: - Starting and stopping

    fun start(mode: RunMode, field: FieldSize, seed: ULong = Course.newSeed()) {
        this.mode = mode
        this.field = field
        courseSeed = mapLevel?.seed ?: (mode as? RunMode.Match)?.seed ?: seed
        practiceDeaths = 0
        skills = when (mode) {
            is RunMode.Arcade -> mode.skills
            is RunMode.Practice -> mode.skills
            // Everyone has the same bars and the same handling: no abilities, the Standard ball.
            is RunMode.Match -> RunSkills(plan = HurdlePlan.match(mode.bars, mode.match))
            else -> RunSkills.NONE
        }
        reset()
        applyStart()
        state = RunState.PLAY
        pending = if (isPractice) PlayDelta() else PlayDelta(rounds = 1)
        if (mode is RunMode.Match) {
            beginCountdown(mode.countdown)
            return
        }
        host.haptic(HapticCue.START)
        mapLevel?.let {
            popup(
                if (it.isBoss) "BOSS · LEVEL ${it.number}" else "LEVEL ${it.number}",
                size = 28,
                tone = if (it.isBoss) PopupTone.DANGER else PopupTone.INK,
                x = field.width / 2,
                y = startY - 90,
            )
        }
    }

    private fun reset() {
        clearBars()
        elapsed = 0.0
        score = 0
        barsCleared = 0
        skippedBars = 0
        countdownRemaining = 0.0
        diedAtBottom = false
        riseSpeed = Tuning.BASE_RISE
        stats = RunStats()
        animTime = 0.0
        gentle = false
        headStartSpeed = 0.0
        ringsCollected = 0
        bonusRings = 0
        ringsBanked = 0
        gemsFound = 0
        burstCharge = 0
        burstUses = 0
        magnetRemaining = 0.0
        slowdownRemaining = 0.0
        slowdownWait = 0.0
        lives = if (hasLives) (mode as RunMode.Arcade).lives else 0
        livesLost = 0
        awayLeft = 0.0
        shieldRemaining = 0.0
        doubleSpeed = DoubleSpeedMode.OFF
        discardPendingSkips()
        dropStartedLow = false
        landings = emptyMap()
        deathBar = null
        levelAtFirstResume = null
        lastHurdle = null
        seenKinds = HashSet()
        hurdleTime = 0.0
        levelUsedResume = false
        levelRingsAppeared = 0
        levelRingsSkipped = 0
        levelFeats = LevelFeats()
        barsPassed = 0
        finishSpawned = false
        sawWaveWait = Tuning.SAW_WAVE_INTERVAL
        lowerSaw()
        courseBarIndex = 0
        lastGapRoll = 0.5
        moveInput = MoveInput.NONE
        courseScroll = 0.0
        prevCourseScroll = 0.0
        spectateClock = null
        teamBonus = false
        highTime = 0.0
        suddenDeathSteps = 0
        matchRunOver = false
        clearAttacks()
        for (ghost in ghostList) ghost.forget()
        endLesson()

        // A quarter of the way up, so the first bars below the ball are on screen from the start.
        startY = min(playHeight - 110, playHeight * 0.75)
        val startBar = addBar(
            x = field.width / 2 - Tuning.START_BAR_WIDTH / 2,
            y = startY,
            w = Tuning.START_BAR_WIDTH,
            scored = true,
            courseIndex = -1,
        )
        // Only bars below the ball at the start; they fill the playfield as they rise.
        for (i in 1..Course.START_BARS) makeBar(startY + i * Tuning.BAR_GAP, 100.0, 190.0)
        nextBarY = startY + (Course.START_BARS + 1) * Tuning.BAR_GAP
        placeBall(field.width / 2, startY - Tuning.BALL_RADIUS)
        onBar = startBar
    }

    private fun applyStart() {
        when (val mode = mode) {
            // Matches start level, with nothing from the Shop, so everyone races the same.
            is RunMode.Level, is RunMode.Match -> Unit
            is RunMode.Practice -> {
                startAtLevel(max(1, mode.options.startLevel))
                if (mode.options.burstAlwaysFull) burstCharge = burstCost
            }
            is RunMode.Arcade -> {
                val headStart = mode.headStartLevel
                gentle = mode.gentle && headStart == null
                if (headStart != null) {
                    startAtLevel(headStart)
                    popup("Head start: Level $headStart", 24, PopupTone.GREEN, field.width / 2, startY - 80)
                }
            }
        }
    }

    private fun startAtLevel(level: Int) {
        skippedBars = (level - 1) * Tuning.BARS_PER_LEVEL
        barsCleared = skippedBars
        headStartSpeed = (level - 1) * Tuning.SPEED_PER_LEVEL
    }

    /** Pauses a run in play. The caller banks rings and saves the unfinished run. */
    fun pause(): Boolean {
        // No pause in a match: the others keep playing.
        if (state != RunState.PLAY || match != null) return false
        moveInput = MoveInput.NONE
        state = RunState.PAUSED
        flushPlay()
        host.haptic(HapticCue.UI)
        return true
    }

    /** Leaves Pause through a 3 s countdown. */
    fun unpause() {
        if (state != RunState.PAUSED) return
        host.haptic(HapticCue.UI)
        beginCountdown()
    }

    /** Continues after a death. The caller has taken the payment. */
    fun resumeAfterDeath(): Boolean {
        if (state != RunState.DEAD || match != null) return false
        if (mapLevel != null) levelUsedResume = true
        if (levelAtFirstResume == null) levelAtFirstResume = level
        // A Resume buys one more life, not a new set.
        if (hasLives) lives = 1
        host.haptic(HapticCue.START)
        placeOnRescueBar()
        doubleSpeed = DoubleSpeedMode.OFF
        magnetRemaining = 0.0
        slowdownRemaining = 0.0
        discardPendingSkips()
        beginCountdown()
        return true
    }

    fun returnToTitle() {
        if (isInRun) flushPlay()
        state = RunState.TITLE
        mode = RunMode.Arcade()
        moveInput = MoveInput.NONE
        countdownRemaining = 0.0
        clearBars()
        ghostList.clear()
        spectateClock = null
        clearAttacks()
        lowerSaw()
        endLesson()
        score = 0
        elapsed = 0.0
        barsCleared = 0
        skippedBars = 0
        ringsCollected = 0
        bonusRings = 0
        ringsBanked = 0
    }

    /** Rings earned since the last call. */
    fun takeUnbankedRings(): Int {
        if (isPractice) return 0
        val rings = max(0, ringsEarned - ringsBanked)
        ringsBanked = ringsEarned
        return rings
    }

    private fun beginCountdown(seconds: Double = Tuning.RESUME_DELAY) {
        moveInput = MoveInput.NONE
        countdownRemaining = seconds
        state = RunState.COUNTDOWN
    }

    /** Puts the ball on a fresh bar in the safe lower band, in the nearest bar's slot. */
    private fun placeOnRescueBar() {
        val targetY = playHeight * 0.72
        // A finish bar the rescue bar would replace or sit under comes again after it.
        barList.firstOrNull { it.isFinish }?.let {
            if (it.y <= targetY + Tuning.BAR_GAP) {
                barList.remove(it)
                finishSpawned = false
            }
        }
        var rescueY = targetY
        val nearest = barList.minByOrNull { abs(it.y - targetY) }
        if (nearest != null && abs(nearest.y - targetY) <= Tuning.BAR_GAP) {
            rescueY = nearest.y
            barList.remove(nearest)
        }
        // The ball moves below these bars without dropping past them: no points for them.
        for (bar in barList) if (bar.y < rescueY) bar.scored = true
        val rescue = addBar(
            x = field.width / 2 - Tuning.START_BAR_WIDTH / 2,
            y = rescueY,
            w = Tuning.START_BAR_WIDTH,
            scored = true,
        )
        placeBall(field.width / 2, rescueY - Tuning.BALL_RADIUS)
        onBar = rescue
        clearSawUnder(rescueY, SawBars.RESCUE_GAPS)
        // A finish bar taken away above must come back below the ball. The iPhone game (1.5.3) puts it
        // one gap under its old place, which can be above the ball, and the level can't be finished.
        nextBarY = max(nextBarY, barList.maxOf { it.y } + Tuning.BAR_GAP)
        ensureBars()
    }

    /** A saw bar this near under the ball can't be steered past in time: it comes back as a plain one. */
    private fun clearSawUnder(y: Double, gaps: Double) {
        val saw = barList.firstOrNull { it.kind == BarKind.SAW && it.y > y && it.y < y + Tuning.BAR_GAP * gaps } ?: return
        barList.remove(saw)
        // Without rings, as the saw bar was.
        addBar(saw.x, saw.y, saw.w, rolls = BarRolls.NONE.copy(rings = 0.0), courseIndex = saw.courseIndex)
    }

    private fun placeBall(x: Double, y: Double) {
        ballX = x
        ballY = y
        prevBallX = x
        prevBallY = y
        ballVX = 0.0
        ballVY = 0.0
        slideTargetX = x
    }

    // MARK: - Input

    /** Two thumbs: which halves of the pad are held. */
    fun setMove(input: MoveInput) {
        moveInput = input
    }

    /** One thumb: a thumb took over steering. The target starts at the ball, so it doesn't jump. */
    fun beginSlide() {
        slideTargetX = ballX
        slideReverse = 0.0
        moveInput = MoveInput.SLIDE
    }

    /** One thumb: the steering thumb moved [dx] points sideways. */
    fun slide(dx: Double) {
        // Burst stops the ball; the thumb takes over again from where the ball is.
        if (moveInput != MoveInput.SLIDE) beginSlide()
        // Turning back: start again from the ball, so it changes direction at once instead of
        // first chasing the target ahead of it. A few points of turn ignore touch jitter.
        if ((slideTargetX - ballX) * dx < 0) {
            slideReverse += abs(dx)
            if (slideReverse >= Tuning.SLIDE_REVERSE_DISTANCE) {
                slideTargetX = ballX
                slideReverse = 0.0
            }
        } else {
            slideReverse = 0.0
        }
        slideTargetX = (slideTargetX + dx * Tuning.SLIDE_GAIN).coerceIn(ballMinX, ballMaxX)
    }

    /** Single tap: off → manual (needs the lower 75%); manual or auto → off. */
    fun tapDoubleSpeed() {
        if (state != RunState.PLAY || isAway || mapLevel != null || match != null) return
        if (doubleSpeed != DoubleSpeedMode.OFF || !inDoubleSpeedZone) {
            doubleSpeed = DoubleSpeedMode.OFF
            host.haptic(HapticCue.UI)
        } else {
            doubleSpeed = DoubleSpeedMode.MANUAL
            host.haptic(HapticCue.START)
        }
    }

    /** Double tap or long press: arms auto, or turns it off. */
    fun armDoubleSpeed() {
        if (state != RunState.PLAY || isAway || mapLevel != null || match != null) return
        if (doubleSpeed == DoubleSpeedMode.AUTO) {
            doubleSpeed = DoubleSpeedMode.OFF
            host.haptic(HapticCue.UI)
        } else {
            doubleSpeed = DoubleSpeedMode.AUTO
            host.haptic(HapticCue.START)
        }
    }

    fun burst() = fireBurst(note = null)

    // MARK: - Step

    /** Moves the game on by [dt] seconds; the app calls it with a fixed 1/60. */
    fun step(dt: Double) {
        prevBallX = ballX
        prevBallY = ballY
        prevSawRaise = sawRaise
        prevCourseScroll = courseScroll
        for (bar in barList) bar.remember()
        if (state != RunState.PAUSED) animTime += dt
        when (state) {
            RunState.TITLE, RunState.PAUSED, RunState.CLEARED -> Unit
            RunState.COUNTDOWN -> {
                onBar?.let { ballY = it.y - Tuning.BALL_RADIUS }
                countdownRemaining = max(0.0, countdownRemaining - dt)
                if (countdownRemaining <= 0) {
                    state = RunState.PLAY
                    host.haptic(HapticCue.START)
                }
            }
            RunState.DEAD -> {
                // The ball falls on, out of the screen.
                if (ballY < field.height * 2) {
                    ballVY += Tuning.DEAD_GRAVITY * dt
                    ballY += ballVY * dt
                }
                spectate(dt)
            }
            RunState.PLAY -> play(dt)
        }
    }

    private fun play(dt: Double) {
        // A card of the lesson is up: the game stands still behind it.
        if (lesson?.isMoving == false) return
        elapsed += dt
        hurdleTime += dt
        val match = match
        if (match != null && !playMatch(match, dt)) return
        if (mapLevel?.sawWaves == true) updateSawWaves(dt)
        stats.noteTime(elapsed, score)
        pending = pending.copy(seconds = pending.seconds + dt)
        if (pending.seconds >= 2) flushPlay()

        // Manual 2×: leaving the lower 75% turns it off. Auto stays armed.
        if (doubleSpeed == DoubleSpeedMode.MANUAL && !inDoubleSpeedZone) doubleSpeed = DoubleSpeedMode.OFF
        if (mapLevel != null && !levelFeats.wentHigh && !inDoubleSpeedZone) {
            levelFeats = levelFeats.copy(wentHigh = true)
        }

        riseSpeed = currentRiseSpeed()
        for (bar in barList) bar.y -= riseSpeed * dt
        nextBarY -= riseSpeed * dt
        courseScroll += riseSpeed * dt
        if (isAway) {
            awayLeft = max(0.0, awayLeft - dt)
            ensureBars()
            if (!isAway) comeBack()
            return
        }
        if (mapLevel != null || usesHurdles) {
            updateHurdles(dt)
            if (state != RunState.PLAY) return
        }
        onBar?.let { if (it.kind != BarKind.PLAIN) touched(it.kind) }

        moveSideways(dt)
        moveVertically(dt)
        // A saw bar can end the run or take a life.
        if (state != RunState.PLAY || isAway) return

        // Pickup timers tick in real time: 2× doesn't speed them up.
        magnetRemaining = max(0.0, magnetRemaining - dt)
        slowdownRemaining = max(0.0, slowdownRemaining - dt)
        slowdownWait = max(0.0, slowdownWait - dt)
        shieldRemaining = max(0.0, shieldRemaining - dt)

        scoreBarsPassedAbove()
        // Safe on a bar: lock in any pending skip points.
        if (onBar != null) bankPendingSkips()
        collectRings()
        collectMagnets()
        if (magnetRemaining > 0) pullRingsAboveBall()
        collectSlowdowns()
        collectGems()
        collectLivesAndShields()

        if (teaching != null) {
            updateLesson(dt)
            if (lesson?.isMoving == false) return
        }

        if (ballY + Tuning.BALL_RADIUS >= sawTop) {
            if (shieldRemaining > 0) {
                bounceOffSaw()
            } else {
                die(atBottom = true)
                return
            }
        }
        if (ballY - Tuning.BALL_RADIUS <= Tuning.TOP_DEATH_LINE) {
            if (shieldRemaining > 0) {
                dropThroughTop()
            } else {
                die(atBottom = false)
                return
            }
        }
        ensureBars()
        if (match != null) host.onMatchStep()
    }

    internal fun currentRiseSpeed(): Double {
        if (teaching != null) return lessonRiseSpeed
        val map = mapLevel
        var base = if (map != null) {
            min(map.maxSpeed, map.startSpeed + elapsed * map.speedRamp)
        } else {
            min(Tuning.MAX_RISE, Tuning.BASE_RISE + headStartSpeed + elapsed * Tuning.RISE_PER_SECOND)
        }
        // A little slower while a new bar type starts, so two kinds of difficulty don't arrive together.
        if (usesHurdles && mode !is RunMode.Match) base = max(Tuning.BASE_RISE, base - skills.plan.easedSteps(level) * Tuning.SPEED_PER_LEVEL)
        if (gentle) base *= NewPlayerHelp.GENTLE_RISE_FACTOR
        val speed = if (slowdownRemaining > 0) {
            max(min(Tuning.BASE_RISE, base), base - Tuning.SLOWDOWN_REDUCTION)
        } else {
            base
        }
        // 2× only makes the bars rise faster; the ball moves and falls as usual.
        val doubled = if (doubleSpeedActive) speed * 2 else speed
        val match = match ?: return doubled
        return doubled * match.riseFactor(elapsed) * if (speedSpikeLeft > 0) MatchAttack.SPEED_FACTOR else 1.0
    }

    private fun moveSideways(dt: Double) {
        val riding = onBar
        val handling = skills.handling
        val top = (if (riding?.hurdle == Hurdle.STICKY) Tuning.MOVE_SPEED * 0.5 else Tuning.MOVE_SPEED) * handling.speedFactor
        val wanted = when (moveInput) {
            MoveInput.LEFT -> -top
            MoveInput.RIGHT -> top
            MoveInput.SLIDE -> if (dt > 0) ((slideTargetX - ballX) / dt).coerceIn(-top, top) else 0.0
            MoveInput.NONE -> 0.0
        }
        if (riding?.hurdle == Hurdle.ICY) {
            // Ice: slow to start and stop; with no thumb the ball keeps sliding.
            if (moveInput == MoveInput.NONE) {
                ballVX *= max(0.0, 1 - handling.iceFriction * dt)
            } else {
                val step = handling.iceAnswer * dt
                ballVX += (wanted - ballVX).coerceIn(-step, step)
            }
        } else {
            ballVX = wanted
        }
        ballX += ballVX * dt
        if (riding?.hurdle == Hurdle.CONVEYOR) ballX += riding.direction * handling.conveyorPush * dt
        if (ballX < ballMinX) {
            ballX = ballMinX
            ballVX = 0.0
        } else if (ballX > ballMaxX) {
            ballX = ballMaxX
            ballVX = 0.0
        }
    }

    private fun moveVertically(dt: Double) {
        val riding = onBar
        if (riding != null) {
            ballY = riding.y - Tuning.BALL_RADIUS
            if (ballX < riding.x - 1 || ballX > riding.x + riding.w + 1) dropOffBar()
            return
        }
        val prevBottom = ballY + Tuning.BALL_RADIUS
        ballVY = min(Tuning.MAX_FALL, ballVY + Tuning.GRAVITY * dt)
        ballY += ballVY * dt
        val bottom = ballY + Tuning.BALL_RADIUS
        if (hitsSaw(prevBottom, bottom)) return
        val landed = tryLand(prevBottom, risen = riseSpeed * dt)
        // Skips go into pending first, then the landing banks them.
        scoreSkippedBars(prevBottom, bottom, landed)
        if (landed != null) commitLanding(landed)
    }

    /** Falling onto a saw bar's blades ends the run. Its sides and underside are harmless. */
    private fun hitsSaw(prevBottom: Double, bottom: Double): Boolean {
        if (ballVY < 0) return false
        val saw = barList.firstOrNull {
            it.kind == BarKind.SAW && ballX > it.x && ballX < it.x + it.w &&
                prevBottom <= it.y + Tuning.BAR_HEIGHT && bottom >= it.y - SawBars.TEETH
        } ?: return false
        ballY = saw.y - SawBars.TEETH - Tuning.BALL_RADIUS
        if (shieldRemaining > 0) {
            // As off the saw below: thrown back up, to come down on the bar above or past the open side.
            breakShield()
            ballVY = -Lives.SHIELD_BOUNCE
            return true
        }
        touched(BarKind.SAW)
        die(atBottom = false)
        return true
    }

    private fun leaveBar() {
        dropStartedLow = inLowerHalf
        onBar = null
    }

    private fun dropOffBar() {
        leaveBar()
        ballVY = Tuning.LEAVE_SPEED
        host.haptic(HapticCue.LEAVE_BAR)
    }

    /** [risen]: how far the bars came up this step. Without it a fast bar could pass the ball between two steps. */
    private fun tryLand(prevBottom: Double, risen: Double): Bar? {
        // Not past the ends, where it would catch a ball that has just rolled off.
        fun reach(bar: Bar) = if (ballX > bar.x - 1 && ballX < bar.x + bar.w + 1) risen + 4 else 4.0
        if (ballVY < 0) return null
        val bottom = ballY + Tuning.BALL_RADIUS
        val bar = barList.firstOrNull {
            ballX > it.x - 2 && ballX < it.x + it.w + 2 &&
                it.solid && !it.passed && it.kind != BarKind.SAW &&
                // A bar already behind the saw can't save the ball.
                it.y < sawTop &&
                prevBottom <= it.y + reach(it) && bottom >= it.y && bottom <= it.y + 24
        } ?: return null
        ballY = bar.y - Tuning.BALL_RADIUS
        if (bar.hurdle == Hurdle.BOUNCY && skills.handling.bounces(steering = moveInput != MoveInput.NONE)) {
            // Thrown back up instead of riding it.
            ballVY = -skills.handling.bounceSpeed
            dropStartedLow = inLowerHalf
            if (bar.kind != BarKind.PLAIN) touched(bar.kind)
        } else {
            ballVY = 0.0
            if (bar.hurdle == Hurdle.CRUMBLING && bar.crumbleLeft == null) bar.crumbleLeft = skills.handling.crumbleTime
            onBar = bar
        }
        host.haptic(HapticCue.LAND)
        host.effect(Effect.Landing(ballX, bar.y))
        return bar
    }

    // MARK: - Hurdles

    private fun touched(kind: BarKind) {
        lastHurdle = kind
        lastHurdleAt = elapsed
    }

    private fun updateHurdles(dt: Double) {
        var broken = false
        var burned = false
        for (bar in barList) {
            val kind = bar.kind
            if (kind != BarKind.PLAIN && bar.y < playHeight && seenKinds.add(kind)) host.onBarSeen(kind)
            if (kind == BarKind.HOT) {
                if (bar === onBar) {
                    val left = (bar.hotLeft ?: skills.handling.hotTime) - dt
                    bar.hotLeft = left
                    if (left <= 0) {
                        if (shieldRemaining > 0) {
                            // The Shield takes the burn, and the bar starts heating again.
                            breakShield()
                            bar.hotLeft = null
                        } else {
                            burned = true
                        }
                    }
                } else {
                    bar.hotLeft = null
                }
            }
            when (bar.hurdle) {
                Hurdle.MOVING -> {
                    // Brake: the bar swings slower under the ball.
                    if (bar === onBar) bar.phase -= 1.6 * dt * (1 - skills.handling.movingRideFactor)
                    val x = bar.baseX + bar.moveAmp * sin(hurdleTime * 1.6 + bar.phase)
                    val dx = x - bar.x
                    bar.x = x
                    if (bar === onBar) {
                        ballX += dx
                        slideTargetX += dx
                    }
                }
                Hurdle.BLINKING -> {
                    val beat = (hurdleTime + bar.phase / (2 * PI) * Tuning.BLINK_CYCLE) % Tuning.BLINK_CYCLE
                    val solid = beat < Tuning.BLINK_SOLID
                    if (!solid && bar.solid && bar === onBar) dropOffBar()
                    bar.solid = solid
                    bar.returning = beat > Tuning.BLINK_WARNING
                }
                Hurdle.CRUMBLING -> bar.crumbleLeft?.let {
                    bar.crumbleLeft = it - dt
                    if (it - dt <= 0) broken = true
                }
                else -> Unit
            }
        }
        if (burned) {
            touched(BarKind.HOT)
            die(atBottom = false)
            return
        }
        if (!broken) return
        for (i in barList.indices.reversed()) {
            val bar = barList[i]
            if ((bar.crumbleLeft ?: continue) > 0) continue
            if (bar === onBar) dropOffBar()
            barList.removeAt(i)
            host.effect(Effect.BarBroke(bar))
        }
    }

    /** Bosses: the saw rises for a few seconds, then sinks back, over and over. */
    private fun updateSawWaves(dt: Double) {
        sawWaveWait -= dt
        if (sawWaveWait <= 0) {
            sawWaveWait = Tuning.SAW_WAVE_INTERVAL
            sawWaveLeft = Tuning.SAW_WAVE_SECONDS
            popup("Saw rising!", 20, PopupTone.DANGER, field.width / 2, playHeight * 0.7)
            host.haptic(HapticCue.LEAVE_BAR)
        }
        moveSaw(dt)
    }

    private fun moveSaw(dt: Double) {
        sawWaveLeft = max(0.0, sawWaveLeft - dt)
        val target = if (sawWaveLeft > 0) Tuning.SAW_WAVE_RISE else 0.0
        val step = dt * Tuning.SAW_WAVE_RISE * 2
        sawRaise = if (target > sawRaise) min(target, sawRaise + step) else max(target, sawRaise - step)
    }

    private fun lowerSaw() {
        sawWaveLeft = 0.0
        sawRaise = 0.0
        prevSawRaise = 0.0
    }

    // MARK: - Scoring

    private fun commitLanding(bar: Bar) {
        if (bar.kind != BarKind.PLAIN) landings = landings + (bar.kind to (landings[bar.kind] ?: 0) + 1)
        if (mapLevel != null) {
            if (skipStreak > 1) {
                levelFeats = levelFeats.copy(
                    combos = levelFeats.combos + skipStreak,
                    lowCombos = if (dropStartedLow) levelFeats.lowCombos + skipStreak else levelFeats.lowCombos,
                )
            }
            val hurdle = bar.hurdle
            if (hurdle != null && !bar.landingCounted) {
                bar.landingCounted = true
                levelFeats = levelFeats.copy(
                    landings = levelFeats.landings + (hurdle to levelFeats.landedOn(hurdle) + 1),
                )
            }
        }
        if (bar.isFinish) {
            completeLevel()
            return
        }
        val skipPoints = pendingSkipScore
        bankPendingSkips()
        noteLessonLanding(bar, skipStreak, skipPoints)
        if (skipStreak > 1) {
            // Green when the drop paid double.
            popup(
                "${skipStreak}x Combo",
                size = 22 + min(skipStreak, 6),
                tone = if (dropStartedLow) PopupTone.GREEN else PopupTone.INK,
                x = ballX,
                y = bar.y - Tuning.RING_HOVER,
            )
        }
        skipStreak = 0
        if (!bar.scored) {
            markCleared(bar)
            score += points(if (inLowerHalf) Tuning.LAND_POINTS * 2 else Tuning.LAND_POINTS)
        }
    }

    private fun bankPendingSkips() {
        if (pendingSkipScore <= 0) return
        // Pending already includes any 2× that was on when each skip was earned.
        stats.noteBankedDrop(pendingSkipScore, skipStreak)
        score += pendingSkipScore
        pendingSkipScore = 0
    }

    private fun discardPendingSkips() {
        pendingSkipScore = 0
        skipStreak = 0
    }

    /** Bars whose top the ball fell through this step without landing. */
    private fun scoreSkippedBars(prevBottom: Double, bottom: Double, landed: Bar?) {
        if (ballVY < 0) return
        for (i in barList.indices) {
            val bar = barList[i]
            if (!bar.scored && bar !== landed && prevBottom <= bar.y + 4 && bottom > bar.y) skip(bar)
        }
    }

    /** Bars that rose fully above the ball without being used. */
    private fun scoreBarsPassedAbove() {
        val ballTop = ballY - Tuning.BALL_RADIUS
        for (i in barList.indices) {
            val bar = barList[i]
            if (!bar.scored && bar.bottom < ballTop) skip(bar)
        }
    }

    private fun skip(bar: Bar) {
        markCleared(bar)
        if (mapLevel != null && !bar.skipCounted) {
            // Rings left on a skipped bar count at half toward the stars.
            bar.skipCounted = true
            levelRingsSkipped += bar.rings.size
        }
        val base = Tuning.SKIP_POINTS[min(skipStreak, Tuning.SKIP_POINTS.lastIndex)]
        skipStreak += 1
        pendingSkipScore += points(if (dropStartedLow) base * 2 else base)
    }

    private fun markCleared(bar: Bar) {
        val previousLevel = level
        bar.scored = true
        barsCleared += 1
        bar.courseIndex?.let { if (it >= 0) barsPassed = max(barsPassed, it + 1) }
        if (mapLevel == null && level > previousLevel) {
            host.haptic(HapticCue.START)
            // A sure magnet on every second level-up (levels 3, 5, 7…).
            if ((level - 1) % Tuning.LEVEL_UPS_PER_MAGNET == 0) spawnLevelUpMagnet()
        }
    }

    private fun spawnLevelUpMagnet() {
        val bar = barList.filter { it.kind != BarKind.SAW }.maxByOrNull { it.y } ?: return
        for (other in barList) other.hasMagnet = false
        bar.hasMagnet = true
        bar.magnetLocalX = giftSlot(
            bar.w, bar.rings,
            avoid = if (bar.hasGem) bar.gemLocalX else if (bar.hasLife || bar.hasShield) bar.savingLocalX else null,
        )
        dropCoveredRings(bar, bar.magnetLocalX)
        bar.sweepable = bar.rings.size >= Tuning.SWEEP_MIN_RINGS
    }

    // MARK: - Pickups

    private fun touches(x: Double, y: Double, distance: Double): Boolean {
        val dx = ballX - x
        val dy = ballY - y
        return dx * dx + dy * dy <= distance * distance
    }

    private fun collectRings() {
        for (i in barList.indices) {
            val bar = barList[i]
            val y = bar.y - Tuning.RING_HOVER
            for (r in bar.rings.indices.reversed()) {
                val x = bar.x + bar.rings[r].localX
                if (!touches(x, y, RING_REACH)) continue
                bar.rings.removeAt(r)
                if (bar.skipCounted) levelRingsSkipped = max(0, levelRingsSkipped - 1)
                score += points(Tuning.RING_POINTS)
                countRing()
                host.haptic(HapticCue.RING)
                if (bar.sweepable && bar.rings.isEmpty()) {
                    bar.sweepable = false
                    score += points(Tuning.SWEEP_POINTS)
                    if (mapLevel != null) levelFeats = levelFeats.copy(fullBars = levelFeats.fullBars + 1)
                }
                host.effect(Effect.RingPop(x, y))
            }
        }
    }

    /** Counts the ring itself; points are only for touching it. */
    private fun countRing() {
        ringsCollected += 1
        if (!isPractice && host.ringDoublerActive) bonusRings += 1
        // Missions and Burst count the ring itself, not the doubler's extra.
        pending = pending.copy(rings = pending.rings + 1)
        if (burstCharge < burstCost) burstCharge += 1
        host.sound(SoundCue.PICKUP)
    }

    /** The magnet empties every bar on screen above the ball. These rings pay no points. */
    private fun pullRingsAboveBall() {
        val ballTop = ballY - Tuning.BALL_RADIUS
        for (bar in barList) {
            if (bar.rings.isEmpty() || bar.y <= 0 || bar.bottom >= ballTop) continue
            val points = bar.rings.map { bar.x + it.localX to bar.y - Tuning.RING_HOVER }
            bar.rings.clear()
            bar.sweepable = false
            // Counted at half when the bar was skipped; now they count in full.
            if (bar.skipCounted) levelRingsSkipped = max(0, levelRingsSkipped - points.size)
            repeat(points.size) { countRing() }
            host.haptic(HapticCue.RING)
            host.effect(Effect.RingsPulled(points))
        }
    }

    private fun collectMagnets() {
        for (bar in barList) {
            val x = bar.x + bar.magnetLocalX
            val y = bar.y - Tuning.RING_HOVER
            if (!bar.hasMagnet || !touches(x, y, MAGNET_REACH)) continue
            bar.hasMagnet = false
            magnetRemaining = Tuning.PICKUP_DURATION
            if (match?.isTeam == true) host.onMatchAssist(MatchAssist.MAGNET, Tuning.PICKUP_DURATION)
            pending = pending.copy(magnets = pending.magnets + 1)
            picked(PickupKind.MAGNET, x, y)
        }
    }

    private fun collectSlowdowns() {
        for (bar in barList) {
            if (!bar.hasSlowdown) continue
            val x = bar.x + bar.slowdownLocalX
            val y = bar.y - bar.slowdownHover
            // Simply riding its bar is enough.
            if (bar !== onBar && !touches(x, y, SLOWDOWN_REACH)) continue
            bar.hasSlowdown = false
            slowdownRemaining = Tuning.PICKUP_DURATION
            if (match?.isTeam == true) host.onMatchAssist(MatchAssist.SLOWDOWN, Tuning.PICKUP_DURATION)
            picked(PickupKind.SLOWDOWN, x, y)
        }
    }

    private fun collectGems() {
        for (bar in barList) {
            val x = bar.x + bar.gemLocalX
            val y = bar.y - Tuning.RING_HOVER
            if (!bar.hasGem || !touches(x, y, GEM_REACH)) continue
            bar.hasGem = false
            pending = pending.copy(gems = pending.gems + 1)
            val found = if (!isPractice && host.gemDoublerActive) 2 else 1
            gemsFound += found
            if (!isPractice) host.onGems(found)
            picked(PickupKind.GEM, x, y)
        }
    }

    private fun collectLivesAndShields() {
        for (bar in barList) {
            if (!bar.hasLife && !bar.hasShield) continue
            val x = bar.x + bar.savingLocalX
            val y = bar.y - Tuning.RING_HOVER
            if (!touches(x, y, if (bar.hasLife) LIFE_REACH else SHIELD_REACH)) continue
            if (bar.hasLife) {
                bar.hasLife = false
                if (lives < Lives.MOST) {
                    lives += 1
                    popup("+1 life", 22, PopupTone.GREEN, ballX, y)
                } else {
                    score += Lives.FULL_POINTS
                    popup("+${Lives.FULL_POINTS}", 22, PopupTone.GREEN, ballX, y)
                }
                picked(PickupKind.LIFE, x, y)
            } else {
                bar.hasShield = false
                shieldRemaining = Lives.SHIELD_SECONDS
                popup("Shield!", 22, PopupTone.GREEN, ballX, y)
                picked(PickupKind.SHIELD, x, y)
            }
        }
    }

    // MARK: - Shield and lives

    private fun breakShield() {
        shieldRemaining = 0.0
        host.haptic(HapticCue.BURST)
        host.effect(Effect.ShieldBroke(ballX, ballY))
    }

    /** The saw would have ended it: the ball is thrown up instead, to land on a bar. */
    private fun bounceOffSaw() {
        breakShield()
        leaveBar()
        ballY = sawTop - Tuning.BALL_RADIUS - 1
        ballVY = -Lives.SHIELD_BOUNCE
    }

    /** The top line would have ended it: the ball falls through its bar, and any right under it. */
    private fun dropThroughTop() {
        breakShield()
        leaveBar()
        ballY = Tuning.TOP_DEATH_LINE + Tuning.BALL_RADIUS + 1
        ballVY = Tuning.LEAVE_SPEED
        for (bar in barList) {
            if (bar.y >= ballY + Tuning.BALL_RADIUS + Tuning.BAR_GAP * 0.75) continue
            bar.passed = true
            // Not a skip: no points for it.
            bar.scored = true
        }
        // There is no time to steer past a saw bar right under them.
        clearSawUnder(ballY, SawBars.DROP_GAPS)
    }

    private fun loseLife() {
        lives -= 1
        livesLost += 1
        // From here on the run isn't on one life: the One Life board and the career's levels with no Resume stop here.
        stats.noteDeath(score)
        if (levelAtFirstResume == null) levelAtFirstResume = level
        awayLeft = Lives.AWAY_SECONDS
        onBar = null
        ballVX = 0.0
        ballVY = 0.0
        // The thumb still steers: it may be down the whole time.
        discardPendingSkips()
        magnetRemaining = 0.0
        slowdownRemaining = 0.0
        doubleSpeed = DoubleSpeedMode.OFF
        host.haptic(HapticCue.DEATH)
        host.sound(SoundCue.LIFE_LOST)
        host.effect(Effect.Death(ballX, ballY))
        popup(if (lives == 1) "Last life" else "$lives lives left", 28, PopupTone.DANGER, field.width / 2, playHeight * 0.42)
    }

    private fun comeBack() {
        placeOnRescueBar()
        shieldRemaining = Lives.RETURN_SHIELD
        host.haptic(HapticCue.START)
    }

    private fun picked(kind: PickupKind, x: Double, y: Double) {
        host.sound(SoundCue.PICKUP)
        host.haptic(HapticCue.START)
        host.effect(Effect.PickupPop(kind, x, y))
    }

    // MARK: - Burst

    private fun fireBurst(note: String?): Boolean {
        // Map levels have no Burst.
        if (state != RunState.PLAY || isAway || mapLevel != null || !burstReady) return false
        teaching?.let {
            if (it.progress.phase != LessonPhase.DOING) return false
            when (it.progress.step) {
                LessonStep.BURST -> it.progress = it.progress.copy(count = 1)
                LessonStep.FREE_PLAY -> Unit
                else -> return false
            }
        }
        burstCharge = 0
        burstUses = min(burstUses + 1, Tuning.BURST_COSTS.lastIndex)
        if (practice?.burstAlwaysFull == true) burstCharge = burstCost
        discardPendingSkips()
        moveInput = MoveInput.NONE

        // Double land points for every bar, including those below the screen. They don't count toward levels.
        val blown = barList.toList()
        val points = points(blown.size * Tuning.LAND_POINTS * 2)
        score += points
        val x = ballX
        val y = ballY
        clearBars()
        // The bars the other balls were on are gone from this screen.
        for (ghost in ghostList) ghost.forget()
        host.haptic(HapticCue.BURST)
        host.sound(SoundCue.BURST)
        host.effect(Effect.Burst(x, y, blown, points, note))
        seatOnBurstBar()
        if (match != null) host.onMatchBurst()
        return true
    }

    /** The next bar comes in at the bottom, under the ball, and the ball sits on it. */
    private fun seatOnBurstBar() {
        val barY = playHeight - Tuning.BURST_BAR_INSET
        val w = Tuning.BURST_BAR_WIDTH
        val x = min(max(ballX - w / 2, Tuning.BAR_MARGIN), field.width - Tuning.BAR_MARGIN - w)
        val bar = addBar(x = x, y = barY, w = w)
        placeBall(ballX.coerceIn(x, x + w), barY - Tuning.BALL_RADIUS)
        onBar = bar
        nextBarY = barY + Tuning.BAR_GAP
        commitLanding(bar)
        ensureBars()
    }

    // MARK: - Course

    private fun clearBars() {
        barList.clear()
        onBar = null
    }

    /** The course's next bar. Its place is a share of the free width, so every screen gets the same layout, scaled. */
    private fun makeBar(y: Double, minW: Double, maxW: Double): Bar {
        val index = courseBarIndex++
        val rolls = Course.rolls(courseSeed, index)
        lastGapRoll = rolls.gap
        val map = mapLevel
        // Arcade hurdles: odd bars only, with the share doubled on them, so every hurdle has a plain bar right
        // under it. By the bar's place in the course, so a seed gives the same bars.
        val kind = if (usesHurdles && index % 2 == 1) {
            skills.plan.kind(index / Tuning.BARS_PER_LEVEL + 1, rolls.hurdle / 2, rolls.pick)
        } else {
            BarKind.PLAIN
        }
        if (kind == BarKind.SAW || map?.hasSaw(index) == true) {
            // A bar with a Life on it is one to land on.
            if (!hasLives || !Lives.hasLife(courseSeed, index)) addSawBar(y, rolls, index)?.let { return it }
        } else if (kind != BarKind.PLAIN) {
            val w = if (kind == BarKind.NARROW) lerp(Tuning.NARROW_MIN, Tuning.NARROW_MAX, rolls.width) else lerp(minW, maxW, rolls.width)
            val margin = Tuning.BAR_MARGIN
            val x = lerp(margin, max(margin + 1, field.width - w - margin), rolls.x)
            return addBar(x, y, w, rolls = rolls, courseIndex = index, hurdle = kind.hurdle, kind = kind)
        }
        // Plain above and below a saw bar.
        val plain = map == null || map.hasSaw(index) || map.hasSaw(index - 1) || map.hasSaw(index + 1)
        val hurdle = if (plain) null else LevelMap.pick(map.hurdles, rolls.hurdle)
        if (hurdle == Hurdle.SIDE) {
            // Stuck to a wall, leaving one open lane.
            val w = lerp(field.width * 0.52, field.width * 0.66, rolls.width)
            return addBar(if (rolls.side < 0.5) 0.0 else field.width - w, y, w, rolls = rolls, courseIndex = index, hurdle = hurdle)
        }
        val w = lerp(map?.minBarWidth ?: minW, map?.maxBarWidth ?: maxW, rolls.width)
        val margin = Tuning.BAR_MARGIN
        val (x, wide) = underSaw(lerp(margin, max(margin + 1, field.width - w - margin), rolls.x), w)
        return addBar(x, y, wide, rolls = rolls, courseIndex = index, hurdle = hurdle)
    }

    /**
     * A saw bar from one wall to just inside the far end of the bar above. That end is the only way down: dropping
     * straight off it always clears the blades, and the other end is over them. Null when there is no plain bar
     * above to place it by.
     */
    private fun addSawBar(y: Double, rolls: BarRolls, index: Int): Bar? {
        val (above, before) = barList.sortedByDescending { it.y }.let { it.firstOrNull() to it.getOrNull(1) }
        if (above == null || above.kind != BarKind.PLAIN || above.hurdle != null || above.isFinish) return null
        val end = above.x + above.w
        val roomRight = field.width - end
        var opensRight = if (min(above.x, roomRight) >= SawBars.SIDE_ROOM) rolls.side >= 0.5 else roomRight >= above.x
        // From the bar before, a side bar for one, the ball must reach the bar above or the open side.
        val drops = before?.let { drops(it) }.orEmpty()
        if (drops.isNotEmpty()) {
            if (opensRight && drops.max() < above.x - SawBars.STEER) opensRight = false
            if (!opensRight && drops.min() > end + SawBars.STEER) opensRight = true
        }
        val left = if (opensRight) 0.0 else above.x + SawBars.CLEARANCE
        val right = if (opensRight) end - SawBars.CLEARANCE else field.width
        return addBar(left, y, right - left, courseIndex = index, kind = BarKind.SAW).also {
            it.opensRight = opensRight
            it.openEdge = if (opensRight) end else above.x
            val reached = drops.any { d -> d in above.x - SawBars.STEER..end + SawBars.STEER }
            val past = if (reached) emptyList() else drops.filter { d -> if (opensRight) d > end else d < above.x }
            it.fallsFrom = past.minByOrNull { d -> abs(d - it.openEdge) } ?: it.openEdge
        }
    }

    /** Where a ball can leave [bar]: past its ends, unless a wall or blades are there. */
    private fun drops(bar: Bar): List<Double> {
        if (bar.kind == BarKind.SAW) return listOf(bar.openEdge)
        val x = if (bar.hurdle == Hurdle.MOVING) bar.baseX else bar.x
        return listOf(x - 1, x + bar.w + 1).filter { it > Tuning.BALL_RADIUS + 4 && it < field.width - Tuning.BALL_RADIUS - 4 }
    }

    /** Where a bar [w] wide goes instead of [x] when the one above is a saw bar: under its open side. */
    private fun underSaw(x: Double, w: Double): Pair<Double, Double> {
        val saw = barList.maxByOrNull { it.y }?.takeIf { it.kind == BarKind.SAW } ?: return x to w
        val edge = saw.openEdge
        val placed = if (saw.opensRight) {
            min(max(x, edge + SawBars.LANDING_REACH - w), edge - SawBars.LANDING_INSIDE)
        } else {
            max(min(x, edge - SawBars.LANDING_REACH), edge + SawBars.LANDING_INSIDE - w)
        }
        val left = max(Tuning.BAR_MARGIN, min(placed, field.width - Tuning.BAR_MARGIN - w))
        // A ball that could not reach the bar above falls past it: the bar below comes to meet it.
        return if (saw.opensRight) {
            left to max(w, saw.fallsFrom - SawBars.LANDING_REACH - left)
        } else {
            min(left, saw.fallsFrom + SawBars.LANDING_REACH).let { it to left + w - it }
        }
    }

    private fun addBar(
        x: Double,
        y: Double,
        w: Double,
        scored: Boolean = false,
        rolls: BarRolls = BarRolls.NONE,
        courseIndex: Int? = null,
        hurdle: Hurdle? = null,
        isFinish: Boolean = false,
        kind: BarKind = BarKind.PLAIN,
    ): Bar {
        val bar = Bar(nextBarId++, x, y, w, courseIndex, hurdle, isFinish, kind)
        bar.scored = scored
        // Nothing to fetch from the blades.
        val bare = scored || kind == BarKind.SAW
        if (!bare && !isFinish) addRings(bar, rolls.rings)
        if (!bare) addGift(bar, rolls)
        bar.sweepable = bar.rings.size >= Tuning.SWEEP_MIN_RINGS
        bar.phase = rolls.side * 2 * PI
        bar.direction = if (rolls.side < 0.5) -1.0 else 1.0
        if (hurdle == Hurdle.MOVING) {
            val margin = Tuning.BAR_MARGIN
            bar.moveAmp = ((field.width - w - 2 * margin) / 2).coerceIn(0.0, 64.0)
            bar.baseX = min(max(x, margin + bar.moveAmp), field.width - w - margin - bar.moveAmp)
            bar.x = bar.baseX + bar.moveAmp * sin(bar.phase)
        }
        if (mapLevel != null) levelRingsAppeared += bar.rings.size
        bar.remember()
        barList.add(bar)
        return bar
    }

    private fun addRings(bar: Bar, roll: Double) {
        val most = if (bar.w >= 120) Tuning.MAX_RINGS_PER_BAR else 3
        val count = when {
            practice?.manyRings == true -> most
            roll < 0.10 -> 0
            roll < 0.32 -> 1
            roll < 0.60 -> 2
            roll < 0.82 -> 3
            else -> most
        }
        // A tight group in the middle of the bar, whatever its width.
        val first = bar.w * 0.5 - (count - 1) * Tuning.RING_SPACING * 0.5
        for (i in 0 until count) {
            bar.rings.add(Ring(min(bar.w - 8, max(8.0, first + i * Tuning.RING_SPACING)), i))
        }
    }

    /** At most one of Life, Shield, magnet, slowdown and gem, checked in that order. */
    private fun addGift(bar: Bar, rolls: BarRolls) {
        when {
            hasLives && bar.courseIndex?.let { Lives.hasLife(courseSeed, it) } == true -> {
                bar.hasLife = true
                bar.savingLocalX = giftSlot(bar.w, bar.rings)
                dropCoveredRings(bar, bar.savingLocalX)
            }
            shieldComes(bar, rolls.pick) -> {
                bar.hasShield = true
                bar.savingLocalX = giftSlot(bar.w, bar.rings)
                dropCoveredRings(bar, bar.savingLocalX)
            }
            magnetComes(rolls.magnet) -> {
                bar.hasMagnet = true
                bar.magnetLocalX = giftSlot(bar.w, bar.rings)
                dropCoveredRings(bar, bar.magnetLocalX)
            }
            slowdownComes(rolls.slowdown) -> {
                slowdownWait = Tuning.SLOWDOWN_INTERVAL
                bar.hasSlowdown = true
                bar.slowdownLocalX = giftSlot(bar.w, bar.rings)
            }
            gemComes(rolls.gem) -> {
                bar.hasGem = true
                bar.gemLocalX = giftSlot(bar.w, bar.rings)
                dropCoveredRings(bar, bar.gemLocalX)
            }
        }
    }

    private fun shieldComes(bar: Bar, roll: Double): Boolean {
        val index = bar.courseIndex ?: return false
        if (!hasShields) return false
        if (practice?.shieldOften == true) {
            return index % 2 == 0 && shieldRemaining <= 0 && barList.none { it.hasShield } && roll < PracticeOptions.OFTEN_CHANCE
        }
        return Lives.hasShield(courseSeed, index)
    }

    private fun magnetComes(roll: Double): Boolean {
        val often = practice?.magnetOften == true
        val allowed = often || mapLevel?.magnets ?: (level >= Tuning.MAGNET_MIN_LEVEL)
        return allowed && magnetRemaining <= 0 && barList.none { it.hasMagnet } &&
            roll < if (often) PracticeOptions.OFTEN_CHANCE else Tuning.MAGNET_CHANCE
    }

    private fun slowdownComes(roll: Double): Boolean {
        val often = practice?.slowdownOften == true
        val allowed = often || mapLevel?.slowdowns ?: (level >= Tuning.SLOWDOWN_MIN_LEVEL)
        return allowed && slowdownRemaining <= 0 && barList.none { it.hasSlowdown } &&
            (often || slowdownWait <= 0) &&
            roll < if (often) PracticeOptions.OFTEN_CHANCE else Tuning.SLOWDOWN_CHANCE
    }

    /** None in matches. */
    private fun gemComes(roll: Double): Boolean =
        match == null && mapLevel?.gems != false && barList.none { it.hasGem } &&
            roll < if (practice?.gemsOften == true) PracticeOptions.OFTEN_CHANCE else Tuning.GEM_CHANCE

    private fun dropCoveredRings(bar: Bar, x: Double) {
        bar.rings.removeAll { abs(it.localX - x) < Tuning.COVER_DISTANCE }
    }

    private fun ensureBars() {
        // A lesson sets out its own bars until they rise.
        if (teaching?.flows == false) return
        val map = mapLevel
        while (nextBarY < field.height + 200) {
            val lesson = teaching
            if (lesson?.progress?.step == LessonStep.COMBO) {
                addComboBar(lesson, nextBarY)
                nextBarY += Tuning.BAR_GAP
                continue
            }
            if (map != null) {
                if (finishSpawned) break
                if (courseBarIndex >= map.goalBars) {
                    // The whole width, so the ball can't miss it.
                    finishSpawned = true
                    addBar(x = 0.0, y = nextBarY, w = field.width, isFinish = true)
                    nextBarY += Tuning.BAR_GAP
                    break
                }
                makeBar(nextBarY, map.minBarWidth, map.maxBarWidth)
            } else {
                val difficulty = if (match != null) Course.matchDifficulty(courseBarIndex) else min(1.0, elapsed / 60)
                // A lesson's are wider after a fall.
                val extra = min(lesson?.progress?.falls ?: 0, 2) * 25
                makeBar(nextBarY, 110 - difficulty * 25 + extra, 200 - difficulty * 40 + extra)
            }
            nextBarY += Tuning.BAR_GAP + lerp(-6.0, 10.0, lastGapRoll)
        }
        for (i in barList.indices.reversed()) {
            if (barList[i].y >= -80) continue
            if (barList[i] === onBar) leaveBar()
            barList.removeAt(i)
        }
        val lowest = barList.maxOfOrNull { it.y } ?: return
        nextBarY = max(nextBarY, lowest + Tuning.BAR_GAP)
    }

    // MARK: - Test hooks

    /** Tests: a bar of [kind] in the middle of the field, alone, with the ball resting on it or falling onto it. */
    internal fun testPut(kind: BarKind, falling: Boolean = false): Bar {
        clearBars()
        val w = if (kind == BarKind.NARROW) 70.0 else 170.0
        val bar = addBar(
            field.width / 2 - w / 2, playHeight * 0.6, w, scored = true,
            rolls = BarRolls.NONE.copy(side = 0.75), courseIndex = 1, hurdle = kind.hurdle, kind = kind,
        )
        bar.rings.clear()
        // Far below, so the course doesn't lay new bars into the test.
        nextBarY = field.height + 400
        if (falling) {
            placeBall(bar.x + bar.w / 2, bar.y - Tuning.BALL_RADIUS - 30)
            ballVY = 200.0
        } else {
            placeBall(bar.x + bar.w / 2, bar.y - Tuning.BALL_RADIUS)
            onBar = bar
        }
        return bar
    }

    /** Tests: the ball in the air at a place, falling. */
    internal fun testPlaceBall(x: Double, y: Double) {
        onBar = null
        placeBall(x, y)
        ballVY = 200.0
    }

    /** Tests: the ball at rest on the bar at [index], [share] of the way along it, [seconds] into the run, which sets the rise speed. */
    internal fun testRide(index: Int, seconds: Double, share: Double = 0.5): Bar {
        val bar = barList.first { it.courseIndex == index }
        placeBall((bar.x + bar.w * share).coerceIn(Tuning.BALL_RADIUS + 4, field.width - Tuning.BALL_RADIUS - 4), bar.y - Tuning.BALL_RADIUS)
        onBar = bar
        elapsed = seconds
        return bar
    }

    internal fun testShield(seconds: Double) { shieldRemaining = seconds }
    internal fun testCharge() { burstCharge = burstCost }

    /** Tests: a Life or a Shield where the ball rests on this bar. */
    internal fun Bar.testGive(life: Boolean) {
        hasLife = life
        hasShield = !life
        savingLocalX = w / 2
    }

    internal val testOnBar: Boolean get() = onBar != null
    internal val testBallVY: Double get() = ballVY

    /** Tests: scrolls the course up by [count] bar gaps, as play does, laying new bars below. */
    internal fun testScrollCourse(count: Int, each: (List<Bar>) -> Unit) {
        repeat(count) {
            for (bar in barList) bar.y -= Tuning.BAR_GAP
            nextBarY -= Tuning.BAR_GAP
            ensureBars()
            each(barList)
        }
    }

    /** Tests: scrolls until the bar at [index] is low on the screen, keeping what is above it on the course. */
    internal fun testScrollTo(index: Int) {
        while (barList.none { it.courseIndex == index && it.y < playHeight * 0.75 }) testScrollCourse(1) {}
    }

    // MARK: - Ends

    private fun completeLevel() {
        state = RunState.CLEARED
        moveInput = MoveInput.NONE
        bankPendingSkips()
        flushPlay()
        magnetRemaining = 0.0
        slowdownRemaining = 0.0
        lowerSaw()
        host.haptic(HapticCue.CELEBRATE)
        host.effect(Effect.Cleared(ballX, ballY))
        host.onLevelCleared()
    }

    private fun die(atBottom: Boolean) {
        if (teaching != null) {
            fallInLesson(atBottom)
            return
        }
        // A full Auto Burst fires instead of either death. Practice has its own, free.
        if (burstReady && mapLevel == null && match == null) {
            val note = if (isPractice) "Practice".takeIf { practice?.autoBurst == true } else host.useAutoBurst()
            if (note != null) {
                fireBurst(note)
                return
            }
        }
        if (lives > 1) {
            loseLife()
            return
        }
        if (hasLives) {
            lives = 0
            livesLost += 1
        }
        diedAtBottom = atBottom
        deathBar = lastHurdle?.takeIf { elapsed - lastHurdleAt < Tuning.HURDLE_BLAME_SECONDS }
        state = RunState.DEAD
        onBar = null
        moveInput = MoveInput.NONE
        // Skips that never landed safely don't count.
        discardPendingSkips()
        stats.noteDeath(score)
        flushPlay()
        if (isPractice) practiceDeaths += 1
        magnetRemaining = 0.0
        slowdownRemaining = 0.0
        doubleSpeed = DoubleSpeedMode.OFF
        host.haptic(HapticCue.DEATH)
        host.sound(if (atBottom) SoundCue.DEATH_BOTTOM else SoundCue.DEATH_TOP)
        host.effect(Effect.Death(ballX, ballY))
        if (match != null) dieInMatch(forfeit = false) else host.onDeath()
    }

    // MARK: - Learn by playing

    /**
     * Teaches [steps] in the Practice run just started. It starts at a later goal, [at], once the controls are
     * picked: the thumb strip may have changed the field.
     */
    fun startLesson(steps: List<LessonStep>, asksControls: Boolean = false, at: Int = 0) {
        if (at !in steps.indices || !isPractice || state != RunState.PLAY) return
        teaching = LessonRunState(LessonProgress(steps, at, asksControls = asksControls))
        beginLessonStep(fresh = true)
    }

    /** Continue, after a fall: the same goal with what was done so far, and slower bars. */
    fun continueLesson() {
        val lesson = teaching ?: return
        if (!lesson.progress.phase.isFall || state != RunState.PLAY) return
        lesson.progress = lesson.progress.copy(phase = LessonPhase.DOING)
        beginLessonStep(fresh = true)
    }

    private fun endLesson() {
        teaching = null
        lessonGuide = null
    }

    private val lessonRiseSpeed: Double
        get() {
            val lesson = teaching ?: return 0.0
            val riding = onBar
            // A breather while it says well done; a ball in the air still needs its bar.
            if (lesson.progress.phase == LessonPhase.PRAISE && riding != null) return 0.0
            val factor = LessonProgress.speedFactor(lesson.progress.falls)
            return when (lesson.progress.step) {
                // Bring the ball's bar up to where the next drop starts.
                LessonStep.DROP -> if (riding == null || riding.y <= playHeight * 0.4 + 1) 0.0 else min(420.0, (riding.y - playHeight * 0.4) * 5 + 30)
                LessonStep.STAY_LOW -> 55 * factor
                LessonStep.LAND_LOW -> 50 * factor
                // Room for the long drop: quicker up from the bottom, slower near the top.
                LessonStep.COMBO -> when {
                    riding == null -> 30.0
                    riding.y > playHeight * 0.45 -> min(180.0, (riding.y - playHeight * 0.45) * 3 + 30)
                    else -> (if (riding.y < playHeight * 0.3) 14 else 24) * factor
                }
                LessonStep.BURST -> 20.0
                // As a new player's first run.
                LessonStep.FREE_PLAY -> {
                    val seconds = LessonStep.FREE_PLAY_SECONDS - lesson.timeLeft
                    (Tuning.BASE_RISE + seconds * Tuning.RISE_PER_SECOND) * NewPlayerHelp.GENTLE_RISE_FACTOR * factor
                }
            }
        }

    /**
     * Sets out the bars for the goal. [fresh] also puts the ball on a bar of its own: the first goal, and
     * after a fall. Otherwise it goes on from the bar it is on.
     */
    private fun beginLessonStep(fresh: Boolean) {
        val lesson = teaching ?: return
        val step = lesson.progress.step
        discardPendingSkips()
        lessonGuide = null
        if (fresh) moveInput = MoveInput.NONE
        val starts = fresh || onBar == null
        if (starts) {
            clearBars()
            val y = playHeight * if (step == LessonStep.DROP || step == LessonStep.COMBO) 0.4 else 0.55
            onBar = addLessonBar(field.width / 2 - 100, y, 200.0, scored = true)
            placeBall(field.width / 2, y - Tuning.BALL_RADIUS)
        }
        val riding = onBar ?: return
        lesson.idle = 0.0
        lesson.barsAtStart = barsCleared - lesson.progress.count
        when (step) {
            LessonStep.DROP -> addDropBars(riding)
            LessonStep.COMBO -> {
                clearBarsUnder(riding)
                lesson.comboLeft = riding.x
                lesson.comboRight = riding.x + riding.w
                lesson.comboGoesRight = riding.x + riding.w / 2 <= field.width / 2
                lesson.comboPlace = 0
                nextBarY = riding.y + Tuning.BAR_GAP
            }
            LessonStep.STAY_LOW -> {
                clearBarsUnder(riding)
                nextBarY = riding.y + Tuning.BAR_GAP
            }
            LessonStep.LAND_LOW, LessonStep.BURST, LessonStep.FREE_PLAY -> if (starts) nextBarY = riding.y + Tuning.BAR_GAP
        }
        if (step == LessonStep.BURST) burstCharge = burstCost
        ensureBars()
    }

    private fun clearBarsUnder(riding: Bar) = barList.removeAll { it.y > riding.y + 1 }

    private fun addLessonBar(x: Double, y: Double, w: Double, scored: Boolean = false, rolls: BarRolls = NO_RINGS) = addBar(x, y, w, scored, rolls)

    /** One on each side, out to the wall, meeting in the middle: either way off lands, thumb held or not. */
    private fun addDropBars(riding: Bar) {
        clearBarsUnder(riding)
        val half = field.width / 2 + 10
        addLessonBar(0.0, riding.y + Tuning.BAR_GAP * 1.3, half).appearsAt = animTime
        addLessonBar(field.width - half, riding.y + Tuning.BAR_GAP * 2.1, half).appearsAt = animTime
    }

    /** Two short bars under the closed end, then a wide one that catches a ball off the open end. */
    private fun addComboBar(lesson: LessonRunState, y: Double) {
        val width = field.width
        val right = lesson.comboGoesRight
        if (lesson.comboPlace < LessonStep.BARS_TO_SKIP) {
            val w = max(60.0, (if (right) lesson.comboRight else width - lesson.comboLeft) - 12)
            addLessonBar(if (right) 0.0 else width - w, y, w)
            lesson.comboPlace += 1
        } else {
            val w = max(150.0, (if (right) width - lesson.comboRight else lesson.comboLeft) + 24)
            val x = if (right) width - w else 0.0
            // Rings say where the gap leads.
            addLessonBar(x, y, w, rolls = BarRolls.NONE)
            lesson.comboLeft = x
            lesson.comboRight = x + w
            lesson.comboGoesRight = !right
            lesson.comboPlace = 0
        }
    }

    /** Fell: says why until Continue. While being told well done, it's on to the next goal instead. */
    private fun fallInLesson(atBottom: Boolean) {
        val lesson = teaching ?: return
        discardPendingSkips()
        lessonGuide = null
        moveInput = MoveInput.NONE
        if (lesson.progress.phase != LessonPhase.DOING) {
            nextLessonStep(fresh = true)
            return
        }
        host.haptic(HapticCue.DEATH)
        onBar = null
        lesson.progress = lesson.progress.copy(falls = lesson.progress.falls + 1, phase = if (atBottom) LessonPhase.TOO_LOW else LessonPhase.TOO_HIGH)
    }

    /** Landed on [bar] after [skipped] others, which paid [points]. A ball that came back to the bar it left went nowhere. */
    private fun noteLessonLanding(bar: Bar, skipped: Int, points: Int) {
        val lesson = teaching ?: return
        val progress = lesson.progress
        if (progress.phase != LessonPhase.DOING || bar.scored) return
        val isLow = inLowerHalf
        val isCombo = skipped >= LessonStep.BARS_TO_SKIP
        // Under a combo's own words.
        fun say(text: String, tone: PopupTone) = popup(text, 22, tone, ballX, bar.y + if (isCombo) 10.0 else -Tuning.RING_HOVER)
        fun count() { lesson.progress = progress.copy(count = progress.count + 1) }
        when (progress.step) {
            LessonStep.DROP -> {
                count()
                if (lesson.progress.count < progress.step.target) onBar?.let(::addDropBars)
            }
            LessonStep.STAY_LOW -> {
                if (isLow) lesson.lowLandings += 1
                if (isCombo) lesson.hasCombo = true
            }
            LessonStep.LAND_LOW -> {
                if (isLow) count()
                if (isCombo) lesson.hasCombo = true
                say(if (isLow) "+200" else "+100", if (isLow) PopupTone.GREEN else PopupTone.INK)
            }
            LessonStep.COMBO -> if (isCombo) {
                count()
                say("+$points", PopupTone.GREEN)
            } else if (skipped == 1) {
                say("1 of 2", PopupTone.INK)
            }
            LessonStep.BURST, LessonStep.FREE_PLAY -> Unit
        }
    }

    private fun updateLesson(dt: Double) {
        val lesson = teaching ?: return
        val step = lesson.progress.step
        lessonGuide?.let { it.risen += riseSpeed * dt }
        if (lesson.progress.phase == LessonPhase.PRAISE) {
            lesson.praiseLeft -= dt
            if (lesson.praiseLeft <= 0 && onBar != null) nextLessonStep(fresh = false)
            return
        }
        if (step == LessonStep.FREE_PLAY) {
            lesson.timeLeft = max(0.0, lesson.timeLeft - dt)
            val seconds = ceil(lesson.timeLeft).toInt()
            if (seconds != lesson.progress.secondsLeft) lesson.progress = lesson.progress.copy(secondsLeft = seconds)
            if (lesson.timeLeft <= 0) finishLesson(lesson)
            return
        }
        if (step == LessonStep.STAY_LOW) {
            val passed = min(step.target, barsCleared - lesson.barsAtStart)
            if (passed != lesson.progress.count) lesson.progress = lesson.progress.copy(count = passed)
        }
        if (lesson.progress.count >= step.target && onBar != null) {
            lesson.progress = lesson.progress.copy(count = step.target, phase = LessonPhase.PRAISE)
            lesson.praiseLeft = step.praiseSeconds
            lessonGuide = null
            host.haptic(HapticCue.START)
            return
        }
        // Still on its bar, whatever the thumb does: against a wall counts too.
        lesson.idle = if (onBar != null && abs(ballVX) < 1) lesson.idle + dt else 0.0
        if (step == LessonStep.DROP || step == LessonStep.STAY_LOW) {
            val right = lessonMove()?.let { it.exit > ballX } ?: lesson.progress.rollsRight
            if (right != lesson.progress.rollsRight) lesson.progress = lesson.progress.copy(rollsRight = right)
        }
        val isBarSettled = step != LessonStep.DROP || lessonRiseSpeed == 0.0
        val needsGuide = step == LessonStep.DROP || step == LessonStep.COMBO || (step != LessonStep.BURST && lesson.progress.falls > 0)
        if (lesson.idle == 0.0 || !isBarSettled) {
            lessonGuide = null
        } else if (needsGuide && lesson.idle > 0.5 && lessonGuide == null) {
            lessonGuide = lessonMove()?.let { LessonGuide(ballX, ballY, it, animTime) }
        }
    }

    private fun nextLessonStep(fresh: Boolean) {
        val lesson = teaching ?: return
        val progress = lesson.progress
        if (progress.index >= progress.steps.lastIndex) {
            finishLesson(lesson)
            return
        }
        if (progress.asksControls && progress.index == 0) {
            moveInput = MoveInput.NONE
            lesson.progress = progress.copy(phase = LessonPhase.CONTROLS)
            return
        }
        val next = progress.steps[progress.index + 1]
        val count = when (next) {
            // At least one on purpose, now that the half is lit.
            LessonStep.LAND_LOW -> min(lesson.lowLandings, next.target - 1)
            LessonStep.COMBO -> if (lesson.hasCombo) 1 else 0
            else -> 0
        }
        if (next == LessonStep.FREE_PLAY) {
            // Starts like a run: its own score, and Burst to fill.
            score = 0
            burstCharge = 0
            burstUses = 0
        }
        lesson.progress = progress.copy(index = progress.index + 1, phase = LessonPhase.DOING, count = count, falls = 0)
        beginLessonStep(fresh)
    }

    private fun finishLesson(lesson: LessonRunState) {
        lesson.progress = lesson.progress.copy(phase = LessonPhase.FINISHED)
        moveInput = MoveInput.NONE
        lessonGuide = null
        host.haptic(HapticCue.CELEBRATE)
    }

    /** Where the ball can drop off its bar, and how far it then falls; the skip goal needs the long way. */
    internal fun lessonMove(): LessonRunState.Move? {
        val step = lesson?.step ?: return null
        val riding = onBar ?: return null
        val under = barList.filter { it.y > riding.y + 1 && it.y < sawTop - Tuning.BALL_RADIUS }.sortedBy { it.y }
        for (exit in listOf(riding.x + riding.w + 14, riding.x - 14)) {
            if (exit < ballMinX || exit > ballMaxX) continue
            val i = under.indexOfFirst { exit > it.x && exit < it.x + it.w }
            if (i < 0 || step == LessonStep.COMBO && i < LessonStep.BARS_TO_SKIP) continue
            return LessonRunState.Move(exit, under[i].y - riding.y)
        }
        return null
    }

    // MARK: - Match

    /** The other players in the coming match, by id, each with a colour. */
    fun prepareGhosts(players: List<Pair<String, Int>>) {
        ghostList.clear()
        players.mapTo(ghostList) { (id, color) -> Ghost(id, color) }
    }

    private val track get() = max(1.0, field.width - 2 * Tuning.BAR_MARGIN)

    /**
     * A player's ball at [time] on their clock, drawn on this phone's copy of its bar. A ball on
     * no shared bar isn't drawn: there is nothing here for it to sit on.
     */
    fun receiveGhost(id: String, time: Double, ball: MatchBall, now: Double) {
        if (match == null || !ball.x.isFinite() || !ball.y.isFinite()) return
        val ghost = ghostList.firstOrNull { it.id == id } ?: return
        val index = ball.bar ?: return
        val resting = abs(ball.y + Tuning.BALL_RADIUS) < 1
        fun onScreen(index: Int) = barList.firstOrNull { it.courseIndex == index && it.y > 0 && it.y - Tuning.BALL_RADIUS < playHeight }
        var anchor = onScreen(index) ?: if (resting) null else barList.firstOrNull { it.courseIndex == index }
        if (anchor != null) {
            ghost.standIn = null
        } else {
            // Not here, e.g. after a Burst moved one phone ahead: only while it sits on a bar, on
            // the one about as high on this screen.
            if (!resting || ball.screenX == null || ball.screenY == null) return
            anchor = ghost.standIn?.let { onScreen(index + it) }
            if (anchor == null) {
                val height = ball.screenY * playHeight + Tuning.BALL_RADIUS
                anchor = barList.filter { it.courseIndex != null && it.y > 0 && it.y < playHeight }.minByOrNull { abs(it.y - height) }
                ghost.standIn = anchor?.courseIndex?.let { it - index }
            }
        }
        if (anchor == null) return
        val end = anchor.y - Tuning.BALL_RADIUS + courseScroll
        val y = if (resting) end else anchor.y + ball.y + courseScroll
        var x = anchor.x + (if (resting) ball.x.coerceIn(0.0, 1.0) else ball.x.coerceIn(-2.0, 3.0)) * anchor.w
        if (ball.screenX != null && ball.screenY != null) x = ghost.evenOut(x, y, Tuning.BAR_MARGIN + ball.screenX * track, resting, index, end)
        if (resting) ghost.track.add(time, x, y, now, anchor.x - 1, anchor.x + anchor.w + 1) else ghost.track.add(time, x, y, now)
    }

    fun hideGhost(id: String) {
        ghostList.firstOrNull { it.id == id }?.forget()
    }

    fun updateGhosts(now: Double) {
        for (i in ghostList.indices) {
            val ball = ghostList[i].track
            val wasShown = ball.isShown
            val fromX = ball.x
            val fromY = ball.y
            // Never through a bar, also one only this phone has (after a Burst).
            if (ball.update(now) && wasShown && crossesBar(fromX, fromY, ball.x, ball.y)) ball.hideForNow(now)
        }
    }

    /** Whether the way down between two places (as in [GhostTrack]) goes through a bar. */
    private fun crossesBar(fromX: Double, fromY: Double, toX: Double, toY: Double): Boolean {
        for (i in barList.indices) {
            val bar = barList[i]
            val top = bar.y + courseScroll
            if (fromY >= top || toY < top) continue
            val x = fromX + (toX - fromX) * (top - fromY) / (toY - fromY)
            if (x > bar.x && x < bar.x + bar.w) return true
        }
        return false
    }

    fun ghostX(ghost: Ghost): Double = ghost.track.x.coerceIn(ballMinX, ballMaxX)

    /** [part]: how far between the last two steps, as for the bars. */
    fun ghostY(ghost: Ghost, part: Double = 1.0): Double =
        ghost.track.y - prevCourseScroll - (courseScroll - prevCourseScroll) * part

    /** The ball by the bar it is on, or the next one below: every phone has that bar, whatever its size. */
    fun matchBall(): MatchBall {
        // On the bar a Burst made, which only this phone has: as if on the next one.
        val own = onBar?.takeIf { it.courseIndex == null }
        val anchor = onBar?.takeIf { it.courseIndex != null }
            ?: barList.filter { it.courseIndex != null && it.y >= ballY }.minByOrNull { it.y }
        val screenX = (ballX - Tuning.BAR_MARGIN) / track
        val screenY = ballY / max(1.0, playHeight)
        return if (anchor != null) {
            val bar = own ?: anchor
            MatchBall((ballX - bar.x) / bar.w, if (own != null) -Tuning.BALL_RADIUS else ballY - anchor.y, anchor.courseIndex, screenX, screenY)
        } else {
            MatchBall(screenX, ballY + courseScroll - startY, null, screenX, screenY)
        }
    }

    /** The mode's own rules. False once they ended the run. */
    private fun playMatch(match: MatchMode, dt: Double): Boolean {
        val limit = match.timeLimit
        if (limit != null && elapsed >= limit) {
            elapsed = limit
            endMatchRun(finished = false)
            return false
        }
        val target = match.target
        if (target != null && matchProgress >= target) {
            endMatchRun(finished = true)
            return false
        }
        if (match == MatchMode.SUDDEN_DEATH) {
            val steps = (elapsed / MatchRules.SUDDEN_DEATH_STEP).toInt()
            if (steps > suddenDeathSteps) {
                suddenDeathSteps = steps
                popup("Faster!", 26, PopupTone.DANGER, field.width / 2, field.height * 0.4)
                host.haptic(HapticCue.UI)
            }
        }
        if (match == MatchMode.LOW_GROUND) {
            highTime = if (ballY < playHeight * MatchRules.LOW_GROUND_ZONE) highTime + dt else 0.0
            if (highTime >= MatchRules.LOW_GROUND_LIMIT) {
                highTime = 0.0
                die(atBottom = false)
                return false
            }
        }
        updateAttacks(dt)
        return true
    }

    private fun updateAttacks(dt: Double) {
        incomingAttack?.let {
            attackWarning -= dt
            if (attackWarning <= 0) {
                incomingAttack = null
                apply(it)
            }
        }
        speedSpikeLeft = max(0.0, speedSpikeLeft - dt)
        moveSaw(dt)
    }

    private fun apply(attack: MatchAttack) {
        host.haptic(HapticCue.LEAVE_BAR)
        when (attack) {
            MatchAttack.SPEED_SPIKE -> speedSpikeLeft = MatchAttack.SECONDS
            MatchAttack.SAW_CREEP -> sawWaveLeft = MatchAttack.SECONDS
            MatchAttack.COLD_BARS ->
                barList.filter { it.y > ballY && it.rings.isNotEmpty() }.sortedBy { it.y }.take(MatchAttack.COLD_BAR_COUNT).forEach {
                    it.rings.clear()
                    it.sweepable = false
                }
        }
    }

    private fun clearAttacks() {
        incomingAttack = null
        attackWarning = 0.0
        speedSpikeLeft = 0.0
        lowerSaw()
    }

    private val inMatchRun get() = match != null && (state == RunState.PLAY || state == RunState.COUNTDOWN)

    fun receiveAttack(attack: MatchAttack) {
        if (!inMatchRun) return
        incomingAttack = attack
        attackWarning = MatchAttack.WARNING
        host.haptic(HapticCue.UI)
    }

    fun receiveAssist(assist: MatchAssist, seconds: Double, from: String?) {
        if (!inMatchRun || match?.isTeam != true) return
        when (assist) {
            MatchAssist.MAGNET -> magnetRemaining = max(magnetRemaining, seconds)
            MatchAssist.SLOWDOWN -> slowdownRemaining = max(slowdownRemaining, seconds)
        }
        noteInMatch("${assist.title} from ${from ?: "your partner"}!", PopupTone.GREEN)
    }

    /** A line about the match over the playfield, while playing. */
    fun noteInMatch(text: String, tone: PopupTone, size: Int = 20) {
        if (!inMatchRun) return
        popup(text, size, tone, field.width / 2, field.height * 0.38)
        host.haptic(HapticCue.UI)
    }

    /** Someone else reached a race's target, so this run is over too. */
    fun endRace() {
        if (inMatchRun) endMatchRun(finished = false)
    }

    /** Everyone else is out: the run ends here as the winner. */
    fun endLastStanding() {
        if (!inMatchRun) return
        popup("Last one standing!", 24, PopupTone.DANGER, field.width / 2, field.height * 0.4)
        endMatchRun(finished = true)
    }

    /** Away from the match for too long. */
    fun forfeitMatch() {
        if (!inMatchRun) return
        stopMatchRun()
        stats.noteDeath(score)
        flushPlay()
        dieInMatch(forfeit = true)
    }

    /** Time is up, or the race is over: like a death, without the crash. */
    private fun endMatchRun(finished: Boolean) {
        stopMatchRun()
        diedAtBottom = false
        flushPlay()
        host.haptic(HapticCue.UI)
        finishMatchRun(forfeit = false, finished = finished)
    }

    private fun stopMatchRun() {
        state = RunState.DEAD
        onBar = null
        moveInput = MoveInput.NONE
        countdownRemaining = 0.0
        discardPendingSkips()
        magnetRemaining = 0.0
        slowdownRemaining = 0.0
        doubleSpeed = DoubleSpeedMode.OFF
        clearAttacks()
    }

    /** Tag Team: down first, while a partner can still come to the rescue. */
    private fun dieInMatch(forfeit: Boolean) {
        clearAttacks()
        spectateClock = elapsed
        if (!forfeit && match?.isTeam == true && host.onMatchDown(matchResult(forfeit = false, finished = false))) return
        finishMatchRun(forfeit, finished = false)
    }

    private fun matchResult(forfeit: Boolean, finished: Boolean) =
        MatchRunResult(score, elapsed, diedAtBottom, forfeit, matchProgress, finished)

    private fun finishMatchRun(forfeit: Boolean, finished: Boolean) {
        if (matchRunOver) return
        matchRunOver = true
        if (spectateClock == null) spectateClock = elapsed
        host.onMatchRunEnded(matchResult(forfeit, finished))
    }

    /** Tag Team: nobody is left to rescue this player. */
    fun endDownedRun() {
        if (match != null && state == RunState.DEAD) finishMatchRun(forfeit = false, finished = false)
    }

    /** Tag Team: the partner collected the rings. Back on a safe bar, at the shared pace. */
    fun reviveInMatch() {
        if (match == null || state != RunState.DEAD || matchRunOver) return
        spectateClock?.let { elapsed = it }
        spectateClock = null
        highTime = 0.0
        host.haptic(HapticCue.START)
        placeOnRescueBar()
        beginCountdown()
    }

    /** The match is over: the course stops. */
    fun stopSpectating() {
        spectateClock = null
    }

    /** The plain rise every phone has at this time; no one's 2× or slowdown. */
    private fun spectate(dt: Double) {
        val now = (spectateClock ?: return) + dt
        spectateClock = now
        val speed = min(Tuning.MAX_RISE, Tuning.BASE_RISE + now * Tuning.RISE_PER_SECOND) * (match?.riseFactor(now) ?: 1.0)
        for (bar in barList) bar.y -= speed * dt
        nextBarY -= speed * dt
        courseScroll += speed * dt
        ensureBars()
    }

    private fun flushPlay() {
        val delta = pending
        pending = PlayDelta()
        // Practice counts toward nothing.
        if (isPractice || (delta.seconds <= 0 && delta.rounds <= 0)) return
        val arcade = mapLevel == null
        // Best score and level stay Arcade's.
        host.onPlay(delta.copy(score = if (arcade) score else 0, level = if (arcade) level else 0, gameRings = ringsCollected))
    }

    private fun popup(text: String, size: Int, tone: PopupTone, x: Double, y: Double) =
        host.effect(Effect.Popup(text, size, tone, x, y))

    companion object {
        private val NO_RINGS = BarRolls.NONE.copy(rings = 0.0)
        private const val RING_REACH = Tuning.BALL_RADIUS + Tuning.RING_SIZE * 0.5 + 4
        private const val MAGNET_REACH = Tuning.BALL_RADIUS + Tuning.MAGNET_SIZE * 0.5 + 4
        private const val LIFE_REACH = Tuning.BALL_RADIUS + Lives.LIFE_SIZE * 0.5 + 4
        private const val SHIELD_REACH = Tuning.BALL_RADIUS + Lives.SHIELD_SIZE * 0.5 + 4
        private const val GEM_REACH = Tuning.BALL_RADIUS + Tuning.GEM_SIZE * 0.5 + 4
        private const val SLOWDOWN_REACH = Tuning.BALL_RADIUS + Tuning.SLOWDOWN_SIZE + 14

        internal fun lerp(a: Double, b: Double, roll: Double) = a + roll * (b - a)

        /** The spot on a bar that stays clearest of its rings and of [avoid]. */
        internal fun giftSlot(w: Double, rings: List<Ring>, avoid: Double? = null): Double {
            if (rings.isEmpty() && avoid == null) return w * 0.5
            val margin = max(12.0, w * 0.14)
            val minX = margin
            val maxX = max(minX + 1, w - margin)
            val sorted = rings.map { it.localX }.sorted()

            fun room(x: Double): Double {
                val nearest = sorted.minOfOrNull { abs(it - x) } ?: Double.MAX_VALUE
                return if (avoid == null) nearest else min(nearest, abs(avoid - x))
            }

            // Both ends, the middle, between rings, and just outside the outer rings.
            val candidates = buildList {
                add(minX)
                add(maxX)
                add(w * 0.5)
                sorted.zipWithNext { a, b -> add((a + b) * 0.5) }
                if (sorted.isNotEmpty()) {
                    add(sorted.first() - Tuning.GIFT_CLEARANCE)
                    add(sorted.last() + Tuning.GIFT_CLEARANCE)
                }
            }.map { min(maxX, max(minX, it)) }
            val best = candidates.maxBy(::room)
            if (room(best) >= Tuning.GIFT_CLEARANCE) return best
            // Still too close: the freer end.
            return if (room(minX) >= room(maxX)) minX else maxX
        }
    }
}
