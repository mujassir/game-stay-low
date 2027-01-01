package com.mujassir.staylow.progression

import com.mujassir.staylow.engine.Ability
import com.mujassir.staylow.engine.BarKind
import com.mujassir.staylow.engine.Course
import com.mujassir.staylow.engine.Effect
import com.mujassir.staylow.engine.FieldSize
import com.mujassir.staylow.engine.GameEngine
import com.mujassir.staylow.engine.HapticCue
import com.mujassir.staylow.engine.LessonStep
import com.mujassir.staylow.engine.LevelMap
import com.mujassir.staylow.engine.LevelResult
import com.mujassir.staylow.engine.Lives
import com.mujassir.staylow.engine.MatchAssist
import com.mujassir.staylow.engine.MatchMode
import com.mujassir.staylow.engine.MatchRunResult
import com.mujassir.staylow.engine.NewPlayerHelp
import com.mujassir.staylow.engine.PlayDelta
import com.mujassir.staylow.engine.PracticeOptions
import com.mujassir.staylow.engine.RunHost
import com.mujassir.staylow.engine.RunMode
import com.mujassir.staylow.engine.RunState
import com.mujassir.staylow.engine.SoundCue

/** What the app plays and draws for a run. */
interface RunOutput {
    fun haptic(cue: HapticCue) {}
    fun sound(cue: SoundCue) {}
    fun effect(effect: Effect) {}
}

/** What a match needs to hear from this phone's run. */
interface MatchRun {
    fun onStep()

    /** Tag Team: down. True when a partner can still come to the rescue. */
    fun onDown(result: MatchRunResult): Boolean
    fun onEnded(result: MatchRunResult)
    fun onBurst()
    fun onAssist(assist: MatchAssist, seconds: Double)
}

/** One player's runs: starts and stops the engine, and banks, charges and records what each run is worth. */
class GameSession(val profile: Profile, private val output: RunOutput = object : RunOutput {}) : RunHost {
    val engine = GameEngine(this)
    var matchRun: MatchRun? = null

    /** Looks worn in this run. Read as it starts, so one that ends mid-run lasts until the run does. */
    var looks: Map<LookKind, Look> = emptyMap()
        private set
    private var passes: Set<AutoBurstPass> = emptySet()
    private var oncePerRunUsed = false

    /** Resumes in this run paid at the current tier's doubling price. */
    private var resumesPaid = 0

    /** This death's resume is free: the help after quick deaths in a row. */
    var freeResume = false
        private set
    var helpTip: NewPlayerHelp.Tip? = null
        private set

    /** The map level just passed, until the next run. */
    var levelResult: LevelResult? = null
        private set

    /** The title this pass earned, if any. */
    var titleEarned: MapTitle? = null
        private set

    /** Best score before this run; 0 for a first run. */
    var bestBefore = 0
        private set

    /** The level whose current try has a heart riding on it. */
    private var chargedLevel: Int? = null
    private var needsRecording = false

    /** Career and season: what this run gave. On Game Over, what it would give; a Resume may still carry it on. */
    var ladderReward: LadderReward? = null
        private set

    /** A kind of bar the player just met for the first time, for the note on the play screen. */
    var newBar: BarKind? = null
        private set

    /** An ability lent for this run. */
    val runTaste: Ability? get() = engine.skills.taste

    init {
        readLooks()
    }

    val resumePrice: ResumePrice get() = Economy.resumePrice(profile.progress.resumesEver, resumesPaid)
    val beatBest: Boolean get() = bestBefore > 0 && engine.score > bestBefore

    private fun readLooks() {
        looks = LookKind.entries.associateWith { profile.progress.shop.worn(it, profile.nowMs) }
    }

    private fun begin(mode: RunMode, field: FieldSize, seed: ULong) {
        readLooks()
        val now = profile.nowMs
        passes = AutoBurstPass.entries.filter { profile.progress.shop.remaining(it, now) > 0 }.toSet()
        oncePerRunUsed = false
        resumesPaid = 0
        freeResume = false
        helpTip = null
        levelResult = null
        titleEarned = null
        ladderReward = null
        newBar = null
        bestBefore = profile.progress.bestScore
        engine.start(mode, field, seed)
    }

    fun startArcade(field: FieldSize, seed: ULong = Course.newSeed()) {
        settleRun()
        chargedLevel = null
        profile.setPlayMode(PlayMode.ARCADE)
        val gentle = NewPlayerHelp.isGentle(profile.progress.missions.overall.rounds)
        begin(RunMode.Arcade(gentle, profile.takeHeadStart()?.level, profile.beginArcadeRun(), Lives.START), field, seed)
    }

    /** False, starting nothing, when the level costs a heart and none are left. */
    fun startLevel(number: Int, field: FieldSize): Boolean {
        settleRun()
        chargedLevel = null
        if (profile.costsHeart(number)) {
            if (!profile.spendHeart()) return false
            chargedLevel = number
        }
        profile.setPlayMode(PlayMode.MAP)
        begin(RunMode.Level(LevelMap.level(number)), field, 0uL)
        return true
    }

    fun startPractice(options: PracticeOptions, field: FieldSize) {
        settleRun()
        chargedLevel = null
        profile.setPractice(options)
        begin(RunMode.Practice(options), field, Course.newSeed())
    }

    /** Practice on one kind of bar, with an ability lent or not: "Try it" on the Skills page. Counts toward nothing. */
    fun startSkillPractice(bar: BarKind, lend: Ability?, field: FieldSize) {
        settleRun()
        chargedLevel = null
        begin(RunMode.Practice(PracticeOptions(), profile.practiceSkills(bar, lend)), field, Course.newSeed())
    }

    /** Learn by playing: [steps] on the real play screen. Counts toward nothing, like Practice, whose own choices stay. */
    fun startLesson(steps: List<LessonStep>, field: FieldSize, asksControls: Boolean = false, at: Int = 0) {
        settleRun()
        chargedLevel = null
        begin(RunMode.Practice(PracticeOptions()), field, Course.newSeed())
        engine.startLesson(steps, asksControls, at)
    }

    /** A match: rings and missions count, but its score stays off the leaderboard. */
    fun startMatch(seed: ULong, mode: MatchMode, countdown: Double, field: FieldSize, bars: Int = 0) {
        // The team's game starts over a run alone, which counts as far as it got.
        if (engine.match == null && engine.isInRun && !engine.isPractice) needsRecording = true
        settleRun()
        chargedLevel = null
        begin(RunMode.Match(seed, mode, countdown, bars), field, seed)
    }

    /** Pauses a run in play. The app may be closed while paused, so rings and the result are kept now. */
    fun pause(): Boolean {
        if (!engine.pause()) return false
        bankRings()
        keepUnfinished()
        return true
    }

    fun unpause() = engine.unpause()

    val canResume: Boolean get() = engine.isPractice || freeResume || profile.canAfford(resumePrice)

    /** Continues after a death, paying for it unless it is free. */
    fun resume(): Boolean {
        if (engine.state != RunState.DEAD) return false
        if (engine.isPractice || freeResume) {
            // Free, and it doesn't raise the next price.
            freeResume = false
        } else {
            val price = resumePrice
            if (!profile.payResume(price)) return false
            // A new tier starts at its own base price.
            resumesPaid = if (resumePrice.tier == price.tier) resumesPaid + 1 else 0
        }
        helpTip = null
        return engine.resumeAfterDeath()
    }

    /** Leaves the run. Quitting halfway records it like a Game Over does. */
    fun quit() {
        if (engine.match != null) bankRings() else if (engine.isInRun && !engine.isPractice) needsRecording = true
        val wasPractice = engine.isPractice
        val hadRun = engine.state != RunState.TITLE
        settleRun()
        engine.returnToTitle()
        chargedLevel = null
        freeResume = false
        helpTip = null
        if (hadRun && !wasPractice) profile.noteRunEnded()
    }

    /** Banks and records the last run once. Map levels bank rings but have no leaderboard score. */
    private fun settleRun() {
        if (!needsRecording) return
        needsRecording = false
        bankRings()
        if (engine.mapLevel != null) return
        // A run alone, never a match: those are recorded when the match is decided.
        if (engine.match == null) {
            ladderReward = profile.recordLadderRun(
                engine.level, engine.result.seconds, engine.levelBeforeResume, engine.landings, engine.deathBar,
            )
        }
        profile.recordRun(engine.result, engine.level)
    }

    private fun bankRings() = profile.earn(rings = engine.takeUnbankedRings())

    private fun keepUnfinished() {
        if (engine.isPractice || engine.mapLevel != null) return
        profile.keepUnfinished(engine.result, engine.level, engine.levelBeforeResume, engine.landings)
    }

    // MARK: - Auto Burst

    private val passReady get() = AutoBurstPass.UNLIMITED in passes || (AutoBurstPass.ONCE_PER_RUN in passes && !oncePerRunUsed)

    /** The badge on the Burst button: "∞" or "×3"; null when Auto Burst won't fire. */
    val autoBurstBadge: String?
        get() {
            engine.practice?.let { return if (it.autoBurst) "∞" else null }
            val shop = profile.progress.shop
            if (engine.mapLevel != null || engine.match != null || !shop.choices.autoBurst) return null
            if (AutoBurstPass.UNLIMITED in passes) return "∞"
            val ready = shop.autoBurstSaves + if (passReady) 1 else 0
            return if (ready > 0) "×$ready" else null
        }

    // MARK: - RunHost

    override val ringDoublerActive: Boolean get() = profile.isActive(Doubler.RINGS)
    override val gemDoublerActive: Boolean get() = profile.isActive(Doubler.GEMS)

    override fun useAutoBurst(): String? {
        if (!profile.progress.shop.choices.autoBurst) return null
        if (AutoBurstPass.UNLIMITED in passes) return "Unlimited pass"
        // Passes first, so saves wait for later.
        if (AutoBurstPass.ONCE_PER_RUN in passes && !oncePerRunUsed) {
            oncePerRunUsed = true
            return "This run's pass save"
        }
        if (!profile.useAutoBurstSave()) return null
        return when (val left = profile.progress.shop.autoBurstSaves) {
            0 -> "No saves left"
            1 -> "1 save left"
            else -> "$left saves left"
        }
    }

    override fun onGems(count: Int) = profile.earn(gems = count)
    override fun onPlay(delta: PlayDelta) = profile.recordPlay(delta)

    override fun onBarSeen(kind: BarKind) {
        if (profile.meet(kind)) newBar = kind
    }

    override fun onDeath() {
        if (engine.isPractice) return
        needsRecording = true
        if (engine.mapLevel == null) {
            ladderReward = profile.previewLadderRun(
                engine.level, engine.result.seconds, engine.levelBeforeResume, engine.landings, engine.deathBar,
            )
        }
        // A quick death is about how long one life lasts. After a Resume it's the whole run's time, as before.
        val lives = if (engine.livesLost == Lives.START) Lives.START else 1
        freeResume = profile.noteDeath(engine.elapsed / lives)
        helpTip = if (freeResume) NewPlayerHelp.tip(engine.diedAtBottom) else null
        keepUnfinished()
        // Now, so they can pay for a resume.
        bankRings()
    }

    override fun onLevelCleared() {
        val level = engine.mapLevel ?: return
        needsRecording = false
        bankRings()
        // A pass gives the try's heart back.
        if (chargedLevel == level.number) profile.refundHeart()
        chargedLevel = null
        val titleBefore = profile.progress.map.title
        levelResult = profile.recordPass(
            level = level,
            ringShare = engine.levelRingShare,
            runRings = engine.ringsEarned,
            runGems = engine.gemsFound,
            usedResume = engine.levelUsedResume,
            feats = engine.levelFeats,
        )
        titleEarned = profile.progress.map.title?.takeIf { it != titleBefore }
    }

    override fun onMatchStep() {
        matchRun?.onStep()
    }

    override fun onMatchDown(result: MatchRunResult): Boolean {
        bankRings()
        return matchRun?.onDown(result) ?: false
    }

    override fun onMatchRunEnded(result: MatchRunResult) {
        bankRings()
        matchRun?.onEnded(result)
    }

    override fun onMatchBurst() {
        matchRun?.onBurst()
    }

    override fun onMatchAssist(assist: MatchAssist, seconds: Double) {
        matchRun?.onAssist(assist, seconds)
    }

    override fun haptic(cue: HapticCue) = output.haptic(cue)
    override fun sound(cue: SoundCue) = output.sound(cue)
    override fun effect(effect: Effect) = output.effect(effect)
}
