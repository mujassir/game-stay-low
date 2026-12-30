package com.mujassir.staylow.engine

enum class RunState { TITLE, COUNTDOWN, PLAY, PAUSED, DEAD, CLEARED }

enum class DoubleSpeedMode {
    OFF,

    /** Single tap: on in the lower 75%; leaving that range turns it off. */
    MANUAL,

    /** Double tap or long press: stays armed, and comes back in the lower 75%. */
    AUTO,
}

/** What the player's thumb is asking the ball to do. */
enum class MoveInput { NONE, LEFT, RIGHT, SLIDE }

enum class HapticCue { UI, START, LAND, LEAVE_BAR, RING, BURST, DEATH, CELEBRATE, STAR_1, STAR_2, STAR_3 }

enum class SoundCue { PICKUP, BURST, DEATH_TOP, DEATH_BOTTOM, LIFE_LOST, STAR_1, STAR_2, STAR_3, WIN }

enum class PickupKind { GEM, MAGNET, SLOWDOWN, LIFE, SHIELD }

/** Which of the playfield's colours a pop-up uses. */
enum class PopupTone { INK, GREEN, DANGER }

/** Something to draw once. Positions are in game points from the top left. */
sealed interface Effect {
    data class Landing(val x: Double, val y: Double) : Effect
    data class RingPop(val x: Double, val y: Double) : Effect

    /** Rings the magnet pulled off one bar, first to last. */
    data class RingsPulled(val points: List<Pair<Double, Double>>) : Effect
    data class PickupPop(val kind: PickupKind, val x: Double, val y: Double) : Effect
    data class Popup(val text: String, val size: Int, val tone: PopupTone, val x: Double, val y: Double) : Effect

    /** [bars] were just removed; [note] says what paid for an Auto Burst. */
    data class Burst(val x: Double, val y: Double, val bars: List<Bar>, val points: Int, val note: String?) : Effect
    data class Death(val x: Double, val y: Double) : Effect

    /** The Shield took a hit and is gone. */
    data class ShieldBroke(val x: Double, val y: Double) : Effect
    data class BarBroke(val bar: Bar) : Effect
    data class Cleared(val x: Double, val y: Double) : Effect
}

/** What a run needs from, and tells, the rest of the game. */
interface RunHost {
    val ringDoublerActive: Boolean get() = false
    val gemDoublerActive: Boolean get() = false

    /** Spends an Auto Burst pass or save. Returns what paid for it, or null if there is none. */
    fun useAutoBurst(): String? = null

    /** Gems found, doubler included. Banked at once, so they survive a quit. */
    fun onGems(count: Int) {}

    /** Play for the missions, about every 2 s and when a run stops. */
    fun onPlay(delta: PlayDelta) {}
    fun onDeath() {}

    /** Arcade: a kind of hurdle came on screen, once a run for each kind. */
    fun onBarSeen(kind: BarKind) {}
    fun onLevelCleared() {}

    /** After each step of a match run: the moment to tell the others where the ball is. */
    fun onMatchStep() {}

    /** Tag Team: this player died. True when they are down and can still be rescued. */
    fun onMatchDown(result: MatchRunResult): Boolean = false
    fun onMatchRunEnded(result: MatchRunResult, bars: Int) {}
    fun onMatchBurst() {}

    /** Tag Team: a pickup the partner gets a share of. */
    fun onMatchAssist(assist: MatchAssist, seconds: Double) {}
    fun haptic(cue: HapticCue) {}
    fun sound(cue: SoundCue) {}
    fun effect(effect: Effect) {}
}

/** The playfield, fixed for a whole run. */
data class FieldSize(
    val width: Double,
    /** The whole screen, including the thumb strip. */
    val height: Double,
    /** Thumb strip and bottom safe area below the playfield; 0 without the strip. */
    val bottomInset: Double = 0.0,
) {
    val playHeight: Double get() = height - bottomInset
}

/** What kind of run to start. */
sealed interface RunMode {
    /** [headStartLevel] comes from the Shop and replaces the gentle start. */
    data class Arcade(
        val gentle: Boolean = false,
        val headStartLevel: Int? = null,
        val skills: RunSkills = RunSkills.NONE,
        /** [Lives.START] in the game. 1 is a run that ends at the first fall, with no Life or Shield on the bars. */
        val lives: Int = 1,
    ) : RunMode

    /** [skills]: practice on one kind of bar, with an ability lent or not. */
    data class Practice(val options: PracticeOptions, val skills: RunSkills = RunSkills.NONE) : RunMode
    data class Level(val level: MapLevel) : RunMode

    /** A shared course: everyone has the same bars. [countdown] is how long until GO. */
    /** [bars]: the match's bar level, 0 to 5: which special bars it has. */
    data class Match(val seed: ULong, val match: MatchMode, val countdown: Double, val bars: Int = 0) : RunMode
}
