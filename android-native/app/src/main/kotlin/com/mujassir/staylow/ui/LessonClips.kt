package com.mujassir.staylow.ui

import com.mujassir.staylow.engine.Hurdle
import com.mujassir.staylow.engine.Tuning
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

// The moving pictures in How to Play. Each is a few bars, a ball and what its thumb does when; the
// game's own rules (falling, combos, the green half, each kind of bar) do the rest, so the numbers
// that pop are the ones a run gives. Nothing here is scored, banked, heard or saved.
// iPhone: Game/LessonClips.swift has the same clips.

/** What is drawn besides bars and balls. */
enum class Shows {
    /** The lower half, where landings pay double. */
    GREEN_ZONE, TOP_LINE, SAW,

    /** The player's thumbs. */
    THUMBS, BURST, DOUBLE,

    /** The rings so far, at the top. */
    BANK,

    /** A boss's saw, rising and sinking. */
    WAVES,

    /** No numbers pop. */
    QUIET,
}

/** Lengths are in the clip's own points, y down. The small ones on the chapters' cards are narrower. */
data class LessonClip(
    val height: Float,
    val bars: List<Bar>,
    val players: List<Player>,
    val cues: List<Cue> = emptyList(),
    val seconds: Double,
    /** The moment shown with reduced motion. */
    val still: Double,
    /** How fast the bars rise. */
    val rise: Float = 0f,
    val gift: Gift? = null,
    val goal: Goal? = null,
    val shows: Set<Shows> = emptySet(),
    val width: Float = 320f,
) {
    /** [x] is the middle and [y] the top edge; [rings] are from the middle. */
    data class Bar(
        val x: Float, val y: Float, val width: Float, val hurdle: Hurdle? = null, val rings: List<Float> = emptyList(), val isFinish: Boolean = false,
    )

    /** [color] is another player's; null is the game's orange. [isInAir] starts above its bar, on the way down. */
    data class Player(val bar: Int, val x: Float, val name: String? = null, val color: Int? = null, val isInAir: Boolean = false)

    sealed interface Act {
        /** Hold a side until the ball gets to [x], then let go. */
        data class Go(val x: Float) : Act
        data object TapBurst : Act
        data object TapDouble : Act

        /** Back on a bar after a fall. */
        data class Revive(val bar: Int, val x: Float) : Act
    }

    data class Cue(val at: Double, val act: Act, val player: Int = 0)

    enum class Pickup { MAGNET, SLOWDOWN }

    /** [x] is from the bar's middle. */
    data class Gift(val kind: Pickup, val bar: Int, val x: Float)

    /** Bars cleared at the start, and to clear. */
    data class Goal(val from: Int, val of: Int)
}

/** A clip being played. */
class LessonRun(val clip: LessonClip) {
    class Ring(val x: Float) {
        var isTaken = false
    }

    class Bar(var x: Float, var y: Float, val width: Float, val hurdle: Hurdle?, val isFinish: Boolean, val rings: List<Ring>) {
        val baseX = x
        val canSweep = rings.size >= Tuning.SWEEP_MIN_RINGS
        var isCleared = false
        var isGone = false

        /** Blinking: solid only while shown. */
        var isSolid = true
        var crumbleLeft: Float? = null
        val left get() = x - width / 2
        val right get() = x + width / 2
    }

    class Ball(var x: Float, var y: Float, var bar: Int?, val name: String?, val color: Int?) {
        var speed = 0f
        var fall = 0f

        /** Held until here; null with the thumb off. */
        var target: Float? = null
        var skipped = 0
        var pending = 0

        /** 1 on landing, then down to 0. */
        var squash = 0f
        var isOut = false

        /** Which side is held: -1, 0 or 1. */
        val held: Float get() = target.let { if (it == null || isOut) 0f else if (it < x) -1f else 1f }
    }

    enum class Tone { PLAIN, GOOD, GOLD, DANGER }

    class Popup(val text: String, val tone: Tone, val size: Float, val x: Float, val y: Float) {
        var age = 0f
        val share get() = age / POPUP_LIFE
    }

    /** A bar in pieces. */
    class Broken(val x: Float, val y: Float, val width: Float, val hurdle: Hurdle?) {
        var age = 0f
        val share get() = age / BROKEN_LIFE
    }

    /** A ring on its way to the ball. */
    class Pulled(val x: Float, val y: Float, var age: Float) {
        val share get() = min(1f, age / PULLED_LIFE)
    }

    /** The burst's. */
    class Wave(val x: Float, val y: Float) {
        var age = 0f
    }

    var seconds = 0.0
        private set
    val bars = clip.bars.mapTo(ArrayList()) { Bar(it.x, it.y, it.width, it.hurdle, it.isFinish, it.rings.map(::Ring)) }
    val balls = clip.players.mapTo(ArrayList()) {
        Ball(it.x, if (it.isInAir) -BALL_RADIUS else clip.bars[it.bar].y - BALL_RADIUS, it.bar.takeUnless { _ -> it.isInAir }, it.name, it.color)
    }
    val popups = ArrayList<Popup>()
    val broken = ArrayList<Broken>()
    val pulled = ArrayList<Pulled>()
    var charge = 46
        private set
    var ringsTaken = 0
        private set
    var barsCleared = 0
        private set
    var giftIsTaken = false
        private set

    /** Seconds a pickup has left. */
    var magnetLeft = 0f
        private set
    var slowLeft = 0f
        private set
    var isDouble = false
        private set
    var isFinished = false
        private set

    /** Since the last tap on a button, for its press. */
    var tapAge = 9f
        private set
    var wave: Wave? = null
        private set
    private var cuesDone = 0

    init {
        for (player in clip.players) bars[player.bar].isCleared = true
    }

    val isOver: Boolean get() = seconds >= clip.seconds

    /** A boss's saw: one slow rise in each loop. */
    val sawRise: Float
        get() {
            if (Shows.WAVES !in clip.shows) return 0f
            val share = (seconds - WAVE_AT) / 1.9
            return if (share > 0 && share < 1) 46 * sin(share * PI).toFloat() else 0f
        }
    private val sawTop get() = clip.height - SAW_HEIGHT - sawRise

    fun advance(time: Double) {
        var left = min(time, clip.seconds)
        while (left > 0) {
            tick(min(STEP, left))
            left -= STEP
        }
    }

    private fun tick(time: Double) {
        val before = seconds
        seconds += time
        val dt = time.toFloat()
        while (cuesDone < clip.cues.size && clip.cues[cuesDone].at <= seconds) act(clip.cues[cuesDone++])
        age(dt)
        if (Shows.WAVES in clip.shows && before < WAVE_AT && seconds >= WAVE_AT) pop("Saw rising!", Tone.DANGER, 16f, clip.width / 2, clip.height * 0.62f)
        moveBars(dt)
        for (i in balls.indices) if (!balls[i].isOut) move(i, dt)
        if (balls.firstOrNull()?.isOut == false) pickUp()
    }

    private fun age(dt: Float) {
        tapAge += dt
        wave?.let { it.age += dt }
        magnetLeft = max(0f, magnetLeft - dt)
        slowLeft = max(0f, slowLeft - dt)
        for (popup in popups) popup.age += dt
        popups.removeAll { it.age > POPUP_LIFE }
        for (piece in broken) piece.age += dt
        broken.removeAll { it.age > BROKEN_LIFE }
        for (ring in pulled) ring.age += dt
        pulled.removeAll { it.age > PULLED_LIFE }
        for (ball in balls) ball.squash = max(0f, ball.squash - dt * 5)
    }

    private fun act(cue: LessonClip.Cue) = when (val act = cue.act) {
        is LessonClip.Act.Go -> balls[cue.player].target = act.x
        LessonClip.Act.TapBurst -> {
            tapAge = 0f
            burst()
        }
        LessonClip.Act.TapDouble -> {
            tapAge = 0f
            isDouble = !isDouble
        }
        is LessonClip.Act.Revive -> {
            val y = bars[act.bar].y
            balls[cue.player] = Ball(act.x, y - BALL_RADIUS, act.bar, balls[cue.player].name, balls[cue.player].color).apply { squash = 1f }
            pop("Resume!", Tone.GOOD, 18f, act.x, y - 44)
        }
    }

    // MARK: Bars

    private fun moveBars(dt: Float) {
        // Out: the run has stopped.
        val stopped = balls.firstOrNull()?.isOut == true || isFinished
        val speed = if (stopped) 0f else clip.rise * (if (slowLeft > 0) 0.25f else 1f) * factor
        for ((i, bar) in bars.withIndex()) {
            bar.y -= speed * dt
            when (bar.hurdle) {
                Hurdle.MOVING -> {
                    val x = bar.baseX + (if (clip.width < 200) 24 else 64) * sin(seconds * 1.6).toFloat()
                    for (ball in balls) if (ball.bar == i) ball.x += x - bar.x
                    bar.x = x
                }
                Hurdle.BLINKING -> {
                    bar.isSolid = seconds % Tuning.BLINK_CYCLE < Tuning.BLINK_SOLID
                    if (!bar.isSolid) drop(i)
                }
                Hurdle.CRUMBLING -> bar.crumbleLeft?.let { left ->
                    bar.crumbleLeft = left - dt
                    if (left - dt <= 0 && !bar.isGone) {
                        shatter(bar)
                        drop(i)
                    }
                }
                else -> Unit
            }
        }
    }

    private fun drop(bar: Int) {
        for (ball in balls) if (ball.bar == bar) letGo(ball)
    }

    private fun letGo(ball: Ball) {
        ball.bar = null
        ball.fall = LEAVE_SPEED
    }

    private fun shatter(bar: Bar) {
        if (bar.isGone) return
        bar.isGone = true
        broken += Broken(bar.x, bar.y, bar.width, bar.hurdle)
    }

    /** Every bar on screen breaks, and one comes in at the bottom under the ball. */
    private fun burst() {
        val ball = balls[0]
        val shown = bars.filter { !it.isGone && it.y > 0 && it.y < clip.height }
        shown.forEach(::shatter)
        wave = Wave(ball.x, ball.y)
        charge = 0
        pop("BURST! +${shown.size * 2 * Tuning.LAND_POINTS * factor}", Tone.GOLD, 20f, clip.width / 2, 66f)
        bars += Bar(ball.x.coerceIn(clip.width * 0.3f, clip.width * 0.7f), clip.height - 34, clip.width * 0.47f, null, false, emptyList()).apply { isCleared = true }
        letGo(ball)
        ball.skipped = 0
        ball.pending = 0
    }

    // MARK: Balls

    private val factor get() = if (isDouble) 2 else 1

    private fun move(i: Int, dt: Float) {
        val ball = balls[i]
        val riding = ball.bar?.let { bars[it] }
        val top = ROLL_SPEED * if (riding?.hurdle == Hurdle.STICKY) 0.5f else 1f
        if (riding?.hurdle == Hurdle.ICY) {
            // Slow to start, and it slides on once the thumb is off.
            if (ball.target == null) ball.speed *= max(0f, 1 - 0.6f * dt)
            else ball.speed += (ball.held * top - ball.speed).coerceIn(-240 * dt, 240 * dt)
        } else {
            ball.speed = ball.held * top
        }
        val before = ball.x
        ball.x += ball.speed * dt
        ball.target?.let { target ->
            if ((target - before) * (target - ball.x) <= 0) {
                if (riding?.hurdle != Hurdle.ICY) ball.x = target
                ball.target = null
            }
        }
        if (riding?.hurdle == Hurdle.CONVEYOR) ball.x += Tuning.CONVEYOR_SPEED.toFloat() * dt
        ball.x = ball.x.coerceIn(BALL_RADIUS + 4, clip.width - BALL_RADIUS - 4)
        if (riding != null) {
            ball.y = riding.y - BALL_RADIUS
            if (ball.x < riding.left - 1 || ball.x > riding.right + 1) letGo(ball)
        } else {
            fall(i, dt)
        }
        checkEnds(ball)
    }

    private fun fall(i: Int, dt: Float) {
        val ball = balls[i]
        val before = ball.y + BALL_RADIUS
        ball.fall = min(MAX_FALL, ball.fall + GRAVITY * dt)
        ball.y += ball.fall * dt
        val bottom = ball.y + BALL_RADIUS
        if (ball.fall < 0) return
        for ((b, bar) in bars.withIndex()) {
            // Bars rise while the ball falls.
            if (bar.isGone || !bar.isSolid || before > bar.y + 4 || bottom < bar.y) continue
            if (ball.x > bar.left - 2 && ball.x < bar.right + 2) return land(i, b)
            if (i == 0 && !bar.isCleared) {
                clear(bar)
                ball.pending += Tuning.SKIP_POINTS[min(ball.skipped, Tuning.SKIP_POINTS.lastIndex)] * factor
                ball.skipped++
            }
        }
    }

    private fun land(i: Int, b: Int) {
        val ball = balls[i]
        val bar = bars[b]
        ball.y = bar.y - BALL_RADIUS
        ball.squash = 1f
        if (bar.hurdle == Hurdle.BOUNCY) {
            ball.fall = -300f
            return
        }
        ball.bar = b
        ball.fall = 0f
        if (bar.hurdle == Hurdle.CRUMBLING) bar.crumbleLeft = Tuning.CRUMBLE_SECONDS.toFloat()
        if (i != 0) return
        val y = bar.y - 42
        if (bar.isFinish) {
            isFinished = true
            pop("Finish!", Tone.GOLD, 20f, ball.x, y)
        } else if (ball.skipped > 1) {
            pop("${ball.skipped}x Combo\n+${ball.pending}", Tone.GOOD, 18f, ball.x, y)
        } else if (!bar.isCleared) {
            val isLow = Shows.GREEN_ZONE in clip.shows && ball.y > clip.height / 2
            val points = Tuning.LAND_POINTS * (if (isLow) 2 else 1) * factor
            val pays = points > Tuning.LAND_POINTS
            pop("+$points", if (pays) Tone.GOOD else Tone.PLAIN, if (pays) 20f else 16f, ball.x, y)
        }
        if (!bar.isCleared) clear(bar)
        ball.skipped = 0
        ball.pending = 0
    }

    private fun clear(bar: Bar) {
        bar.isCleared = true
        if (!bar.isFinish) barsCleared++
    }

    /** The red line and the saw. */
    private fun checkEnds(ball: Ball) {
        if (Shows.TOP_LINE in clip.shows && ball.y - BALL_RADIUS <= 8) {
            ball.isOut = true
            pop("Too high!", Tone.DANGER, 20f, clip.width / 2, clip.height / 2)
        } else if (Shows.SAW in clip.shows && ball.y + BALL_RADIUS >= sawTop + 4) {
            ball.isOut = true
            val keeps = Shows.BANK in clip.shows
            pop(if (keeps) "Rings are kept!" else "Too low!", if (keeps) Tone.GOLD else Tone.DANGER, 20f, clip.width / 2, clip.height * if (keeps) 0.34f else 0.5f)
        }
    }

    // MARK: Rings and pickups

    private fun pickUp() {
        val ball = balls[0]
        for (bar in bars) {
            if (bar.isGone) continue
            for ((r, ring) in bar.rings.withIndex()) {
                if (ring.isTaken) continue
                val x = bar.x + ring.x
                val y = bar.y - RING_LIFT
                if (abs(x - ball.x) < 14 && abs(y - ball.y) < 24) {
                    take(ring)
                    pop("+${Tuning.RING_POINTS * factor}", Tone.GOLD, 13f, x, y - 18)
                    if (bar.canSweep && bar.rings.all { it.isTaken }) {
                        popups.removeAll { it.text == "+${Tuning.RING_POINTS}" }
                        pop("Sweep +${Tuning.SWEEP_POINTS}", Tone.GOOD, 20f, bar.x, bar.y - 68)
                    }
                } else if (magnetLeft > 0 && bar.y < ball.y) {
                    // They set off one after another.
                    pulled += Pulled(x, y, -0.07f * r)
                    take(ring)
                }
            }
        }
        val gift = clip.gift ?: return
        if (!giftIsTaken && ball.bar == gift.bar && abs(bars[gift.bar].x + gift.x - ball.x) < 14) {
            giftIsTaken = true
            if (gift.kind == LessonClip.Pickup.MAGNET) magnetLeft = PICKUP_SECONDS else slowLeft = PICKUP_SECONDS
        }
    }

    private fun take(ring: Ring) {
        ring.isTaken = true
        ringsTaken++
        charge = min(BURST_COST, charge + 1)
    }

    private fun pop(text: String, tone: Tone, size: Float, x: Float, y: Float) {
        // Inside the picture.
        if (Shows.QUIET !in clip.shows) popups += Popup(text, tone, size, x.coerceIn(58f, clip.width - 58), max(y, 30f))
    }

    companion object {
        const val BALL_RADIUS = 12.1f
        const val BAR_HEIGHT = 12f
        const val RING_LIFT = 20f
        const val SAW_HEIGHT = 22f
        const val PICKUP_SECONDS = 10f
        val BURST_COST = Tuning.BURST_COSTS[0]
        private const val POPUP_LIFE = 1.25f
        private const val BROKEN_LIFE = 0.7f
        private const val PULLED_LIFE = 0.45f
        private const val WAVE_AT = 0.6

        // Slower than a run, so each step can be followed.
        private const val ROLL_SPEED = 120f
        private const val GRAVITY = 900f
        private const val MAX_FALL = 520f
        private const val LEAVE_SPEED = 40f
        private const val STEP = 1.0 / 120

        /** The clip at one moment. */
        fun at(time: Double, clip: LessonClip) = LessonRun(clip).apply { advance(time) }
    }
}

// MARK: - The clips

private fun bar(x: Int, y: Int, width: Int, hurdle: Hurdle? = null, rings: List<Int> = emptyList(), isFinish: Boolean = false) =
    LessonClip.Bar(x.toFloat(), y.toFloat(), width.toFloat(), hurdle, rings.map { it.toFloat() }, isFinish)

private fun on(bar: Int, x: Int, name: String? = null, color: Int? = null, inAir: Boolean = false) = listOf(LessonClip.Player(bar, x.toFloat(), name, color, inAir))
private fun go(at: Double, x: Int, player: Int = 0) = LessonClip.Cue(at, LessonClip.Act.Go(x.toFloat()), player)
private fun card(
    bars: List<LessonClip.Bar>, players: List<LessonClip.Player>, cues: List<LessonClip.Cue>, seconds: Double, still: Double, vararg shows: Shows,
) = LessonClip(100f, bars, players, cues, seconds, still, shows = shows.toSet(), width = 170f)

object LessonClips {
    // Basics

    val roll = LessonClip(150f, listOf(bar(160, 78, 220)), on(0, 90), listOf(go(0.4, 235), go(2.2, 90)), 4.0, still = 1.0, shows = setOf(Shows.THUMBS))
    val drop = LessonClip(160f, listOf(bar(95, 50, 130), bar(215, 124, 150)), on(0, 65), listOf(go(0.5, 235)), 3.4, still = 2.1)
    val tooHigh = LessonClip(
        170f, listOf(bar(160, 88, 150), bar(90, 150, 110), bar(235, 205, 110)), on(0, 160), seconds = 3.2, still = 1.9, rise = 30f,
        shows = setOf(Shows.TOP_LINE, Shows.SAW),
    )
    val tooLow = LessonClip(
        170f, listOf(bar(105, 62, 140), bar(70, 124, 90)), on(0, 90), listOf(go(0.5, 235)), 3.0, still = 1.6, shows = setOf(Shows.TOP_LINE, Shows.SAW),
    )

    // Score

    val lowPaysDouble = LessonClip(
        190f, listOf(bar(72, 40, 100), bar(170, 88, 110), bar(240, 158, 130)), on(0, 50), listOf(go(0.4, 180), go(2.2, 255)), 4.4, still = 3.4,
        shows = setOf(Shows.GREEN_ZONE),
    )
    val combo = LessonClip(
        200f, listOf(bar(80, 38, 110), bar(68, 82, 90), bar(68, 124, 90), bar(212, 172, 150)), on(0, 60), listOf(go(0.5, 200)), 3.6, still = 2.2,
    )
    val sweep = LessonClip(150f, listOf(bar(160, 112, 260, rings = listOf(-30, 5, 40, 75))), on(0, 60), listOf(go(0.5, 270)), 3.8, still = 2.35)

    // Power-ups

    val burst = LessonClip(
        200f, listOf(bar(200, 52, 110), bar(180, 112, 200, rings = listOf(-40, -10, 20, 50)), bar(235, 168, 120)), on(1, 100),
        listOf(go(0.5, 250), LessonClip.Cue(2.7, LessonClip.Act.TapBurst)), 4.8, still = 2.4, rise = 6f, shows = setOf(Shows.BURST),
    )
    val double = LessonClip(
        200f, listOf(bar(165, 116, 150), bar(245, 188, 120), bar(150, 262, 140)), on(0, 170),
        listOf(LessonClip.Cue(1.0, LessonClip.Act.TapDouble), go(1.5, 262)), 4.2, still = 2.8, rise = 14f, shows = setOf(Shows.DOUBLE),
    )
    val magnet = LessonClip(
        190f, listOf(bar(160, 156, 230), bar(90, 62, 110, rings = listOf(-26, 0, 26)), bar(235, 100, 110, rings = listOf(-26, 0, 26))), on(0, 80),
        listOf(go(0.5, 190)), 4.0, still = 1.7, rise = 3f, gift = LessonClip.Gift(LessonClip.Pickup.MAGNET, 0, 20f),
    )
    val slowdown = LessonClip(
        190f, listOf(bar(160, 164, 210), bar(75, 218, 110), bar(240, 262, 120), bar(110, 310, 120)), on(0, 90),
        listOf(go(0.6, 210)), 5.0, still = 2.6, rise = 36f, gift = LessonClip.Gift(LessonClip.Pickup.SLOWDOWN, 0, 35f),
    )

    // Levels

    val goldBar = LessonClip(
        180f, listOf(bar(80, 58, 110), bar(205, 100, 120), bar(160, 152, 304, isFinish = true)), on(0, 60), listOf(go(0.5, 215), go(2.3, 120)), 5.0,
        still = 4.0, goal = LessonClip.Goal(44, 45), shows = setOf(Shows.QUIET),
    )
    val boss = LessonClip(
        180f, listOf(bar(115, 84, 140), bar(230, 160, 140), bar(100, 230, 140)), on(0, 95), listOf(go(2.5, 235)), 4.8, still = 1.5, rise = 10f,
        shows = setOf(Shows.SAW, Shows.WAVES, Shows.TOP_LINE),
    )

    // Friends

    val together = LessonClip(
        180f, listOf(bar(95, 62, 150), bar(230, 110, 140), bar(105, 158, 160)),
        on(0, 48, "You") + on(1, 200, "Pixel", 1) + on(0, 118, "Mango", 2),
        listOf(go(0.4, 280, 2), go(1.2, 70, 1), go(2.4, 184), go(4.2, 140, 2)), 6.0, still = 3.0, shows = setOf(Shows.QUIET),
    )

    // Rings

    val keepRings = LessonClip(
        180f, listOf(bar(125, 92, 210, rings = listOf(-30, 5, 40, 75))), on(0, 50), listOf(go(0.5, 275)), 4.4, still = 2.1, shows = setOf(Shows.SAW, Shows.BANK),
    )
    val resume = LessonClip(
        180f, listOf(bar(90, 70, 120), bar(200, 110, 150)), on(0, 60),
        listOf(go(0.4, 210), go(2.2, 300), LessonClip.Cue(5.0, LessonClip.Act.Revive(1, 200f))), 7.0, still = 5.6, shows = setOf(Shows.SAW),
    )

    // On the chapters' cards

    val basicsCard = card(listOf(bar(46, 44, 72), bar(122, 82, 76)), on(0, 28), listOf(go(0.5, 134)), 2.8, 0.2, Shows.QUIET)
    val scoreCard = card(listOf(bar(85, 80, 144, rings = listOf(-14, 10, 34))), on(0, 30), listOf(go(0.4, 138)), 2.8, 0.2)
    val powerCard = card(
        listOf(bar(58, 34, 76), bar(112, 62, 80), bar(60, 90, 70)), on(0, 64), listOf(LessonClip.Cue(1.1, LessonClip.Act.TapBurst)), 3.0, 0.2, Shows.QUIET,
    )
    val levelsCard = card(listOf(bar(44, 42, 68), bar(85, 82, 156, isFinish = true)), on(0, 28), listOf(go(0.6, 104)), 3.2, 2.6, Shows.QUIET)
    val friendsCard = card(listOf(bar(50, 42, 80), bar(118, 82, 90)), on(0, 26) + on(0, 62, color = 1), listOf(go(0.4, 140, 1), go(1.2, 104)), 3.2, 0.2, Shows.QUIET)
    val learnCard = card(listOf(bar(85, 52, 120)), on(0, 50), listOf(go(0.4, 125), go(1.9, 50)), 3.2, 0.9, Shows.THUMBS)
    val barsCard = card(listOf(bar(85, 36, 60, Hurdle.MOVING), bar(85, 80, 150, Hurdle.CONVEYOR)), on(0, 85), emptyList(), 2 * PI / 1.6, 0.5, Shows.QUIET)

    private val smallBars = (listOf<Hurdle?>(null) + Hurdle.entries).associateWith(::makeSmallBar)

    /** On its card in the collection: the same move, on a small bar. */
    fun smallBar(hurdle: Hurdle?): LessonClip = smallBars.getValue(hurdle)

    private fun makeSmallBar(hurdle: Hurdle?): LessonClip {
        fun clip(bars: List<LessonClip.Bar>, players: List<LessonClip.Player>, seconds: Double, vararg cues: LessonClip.Cue) =
            LessonClip(72f, bars, players, cues.toList(), seconds, still = 0.2, shows = setOf(Shows.QUIET), width = 110f)
        return when (hurdle) {
            Hurdle.SIDE -> clip(listOf(bar(32, 30, 64, hurdle), bar(78, 60, 64, hurdle)), on(0, 26), 3.0, go(0.5, 86))
            Hurdle.ICY -> clip(listOf(bar(55, 54, 98, hurdle)), on(0, 18), 2.2, go(0.3, 30))
            Hurdle.BOUNCY -> clip(listOf(bar(55, 58, 78, hurdle)), on(0, 55, inAir = true), 4.0)
            Hurdle.MOVING -> clip(listOf(bar(55, 54, 50, hurdle)), on(0, 55), 2 * PI / 1.6)
            Hurdle.CRUMBLING -> clip(listOf(bar(55, 34, 70, hurdle), bar(55, 60, 70)), on(0, 55, inAir = true), 2.6)
            Hurdle.BLINKING -> clip(listOf(bar(55, 54, 78, hurdle)), emptyList(), 2.4)
            Hurdle.CONVEYOR -> clip(listOf(bar(55, 54, 78, hurdle)), on(0, 22), 0.75)
            null, Hurdle.STICKY -> clip(listOf(bar(55, 54, 78, hurdle)), on(0, 36), 3.0, go(0.3, 74), go(1.7, 36))
        }
    }

    private val bigBars = (listOf<Hurdle?>(null) + Hurdle.entries).associateWith(::makeBar)

    /** What each kind of bar does; null is a plain one. */
    fun bar(hurdle: Hurdle?): LessonClip = bigBars.getValue(hurdle)

    private fun makeBar(hurdle: Hurdle?): LessonClip = when (hurdle) {
        null -> LessonClip(140f, listOf(bar(90, 46, 130), bar(220, 108, 150)), on(0, 60), listOf(go(0.5, 240)), 3.4, still = 0.2)
        Hurdle.SIDE -> LessonClip(
            150f, listOf(bar(95, 46, 190, hurdle), bar(225, 114, 190, hurdle)), on(0, 70), listOf(go(0.5, 260), go(2.9, 180)), 4.2, still = 0.2,
        )
        Hurdle.ICY -> LessonClip(130f, listOf(bar(160, 92, 290, hurdle)), on(0, 50), listOf(go(0.4, 110)), 3.6, still = 1.8, shows = setOf(Shows.THUMBS))
        Hurdle.BOUNCY -> LessonClip(
            150f, listOf(bar(80, 46, 110), bar(215, 118, 160, hurdle)), on(0, 60), listOf(go(0.4, 215)), 4.2, still = 2.0, shows = setOf(Shows.QUIET),
        )
        Hurdle.MOVING -> LessonClip(130f, listOf(bar(160, 88, 120, hurdle)), on(0, 160), seconds = 2 * PI / 1.6, still = 0.5)
        Hurdle.CRUMBLING -> LessonClip(
            170f, listOf(bar(85, 44, 120), bar(205, 92, 120, hurdle), bar(215, 146, 170)), on(0, 60), listOf(go(0.4, 200)), 3.8, still = 1.9,
            shows = setOf(Shows.QUIET),
        )
        // The same thumb on a plain bar, to compare.
        Hurdle.STICKY -> LessonClip(
            150f, listOf(bar(160, 50, 270), bar(160, 116, 270, hurdle)), on(0, 45) + on(1, 45), listOf(go(0.5, 275), go(0.5, 275, 1)), 5.0, still = 1.8,
        )
        Hurdle.BLINKING -> LessonClip(
            150f, listOf(bar(85, 50, 130), bar(225, 114, 140, hurdle)), on(0, 80), listOf(go(1.9, 230)), 3.95, still = 3.4, shows = setOf(Shows.QUIET),
        )
        Hurdle.CONVEYOR -> LessonClip(130f, listOf(bar(160, 88, 280, hurdle)), on(0, 45), seconds = 2.7, still = 1.0)
    }
}
