package com.mujassir.staylow.ui

import com.mujassir.staylow.engine.Bar
import com.mujassir.staylow.engine.DoubleSpeedMode
import com.mujassir.staylow.engine.Effect
import com.mujassir.staylow.engine.PickupKind

/** What a step points at; everything else is dimmed. */
enum class Spot { BURST_BUTTON, DOUBLE_BUTTON, ZONE, PICKUP }

/** The demo's playfield at one moment. [rise] lifts bars, rings, pickup and ball together. */
data class DemoWorld(
    val bars: List<DemoBar>,
    val rings: List<DemoRing> = emptyList(),
    val ballX: Float = 0f,
    val ballY: Float = 0f,
    val rise: Float = 0f,
    val charge: Int = 0,
    val doubleSpeed: DoubleSpeedMode = DoubleSpeedMode.OFF,
    val score: Int = 0,
    val pickup: PickupKind? = null,
    val pickupX: Float = 0f,
    val pickupY: Float = 0f,
    /** 1 when it can be seen. */
    val pickupShown: Float = 0f,
    val magnetOn: Boolean = false,
    val showsZone: Boolean = false,
    val slowLeft: Int? = null,
    val tapOn: Spot? = null,
    val taps: Int = 1,
) {
    val ballTop get() = ballY - rise
    val inZone get() = ballTop > ZONE_TOP
    val doubles get() = doubleSpeed != DoubleSpeedMode.OFF && inZone

    fun land(bar: Int, x: Float) = copy(ballX = x, ballY = bars.first { it.id == bar }.y - 18)

    fun plus(charge: Int = 0, score: Int = 0) = copy(charge = (this.charge + charge).coerceAtMost(CAPACITY), score = this.score + score)

    fun take(rings: IntRange, x: Float? = null, y: Float? = null) =
        copy(rings = this.rings.mapIndexed { i, ring -> if (i in rings) ring.copy(x = x ?: ring.x, y = y ?: ring.y, taken = 1f) else ring })

    /** Between this world and [to]. What can't be in between is already [to]'s. */
    fun toward(to: DemoWorld, t: Float): DemoWorld {
        fun mix(a: Float, b: Float) = a + (b - a) * t
        return to.copy(
            rings = to.rings.mapIndexed { i, ring ->
                val from = rings.getOrNull(i) ?: ring
                ring.copy(x = mix(from.x, ring.x), y = mix(from.y, ring.y), taken = mix(from.taken, ring.taken))
            },
            ballX = mix(ballX, to.ballX), ballY = mix(ballY, to.ballY), rise = mix(rise, to.rise), pickupShown = mix(pickupShown, to.pickupShown),
        )
    }

    companion object {
        const val WIDTH = 320f
        const val HEIGHT = 520f
        const val CAPACITY = 5

        /** 2× works below the top quarter. */
        const val ZONE_TOP = HEIGHT * 0.25f
    }
}

data class DemoBar(val id: Int, val x: Float, val y: Float, val width: Float)
data class DemoRing(val x: Float, val y: Float, val taken: Float = 0f)

enum class Ease { LINEAR, IN, IN_OUT }

/** One step. No [caption] keeps the last one. [change] happens over [time] seconds; the next step starts after [hold]. */
class Beat(
    val caption: String? = null,
    val spot: Spot? = null,
    val ease: Ease = Ease.IN_OUT,
    val time: Float = 0.4f,
    val hold: Float,
    val burst: Boolean = false,
    val change: (DemoWorld) -> DemoWorld = { it },
)

class DemoScript(val start: DemoWorld, val beats: List<Beat>)

enum class PowerUp(val title: String, val script: DemoScript) {
    BURST("Burst", burstDemo()),
    DOUBLE_SPEED("2×", doubleSpeedDemo()),
    MAGNET("Magnet", magnetDemo()),
    SLOWDOWN("Slowdown", slowdownDemo()),
}

/** Plays a script. [onBurst] shows the game's own Burst. */
class DemoPlayer(private val script: DemoScript, private val onBurst: (Effect.Burst) -> Unit) {
    private var from = script.start
    private var to = script.start
    private var beat = -1
    private var time = 0f
    var world = script.start
        private set
    var caption = ""
        private set
    val spot get() = if (finished) null else script.beats.getOrNull(beat)?.spot
    var finished = false
        private set

    init {
        next()
    }

    private fun next() {
        beat++
        time = 0f
        val step = script.beats.getOrNull(beat)
        if (step == null) {
            finished = true
            return
        }
        step.caption?.let { caption = it }
        if (step.burst) fire()
        from = world
        to = step.change(to)
        if (step.time == 0f) from = to
        world = from.toward(to, 0f)
    }

    fun advance(seconds: Float) {
        if (finished) return
        time += seconds
        val step = script.beats[beat]
        val t = if (step.time > 0) (time / step.time).coerceAtMost(1f) else 1f
        world = from.toward(
            to,
            when (step.ease) {
                Ease.LINEAR -> t
                Ease.IN -> t * t
                Ease.IN_OUT -> t * t * (3 - 2 * t)
            },
        )
        if (time >= step.hold) next()
    }

    /** Every bar on screen breaks, for twice its landing points. */
    private fun fire() {
        val hit = to.bars.filter { it.y - to.rise in -10f..DemoWorld.HEIGHT + 10 }
        val points = hit.size * 200
        onBurst(
            Effect.Burst(
                to.ballX.toDouble(), to.ballTop.toDouble(),
                hit.map { Bar.still(it.id, x = it.x - it.width / 2.0, y = it.y - to.rise - 6.0, w = it.width.toDouble()) }, points, note = null,
            ),
        )
        to = to.copy(bars = emptyList(), charge = 0, score = to.score + points)
    }
}

private fun burstDemo(): DemoScript {
    val world = DemoWorld(
        // More bars wait below, so new ones keep rising into view, as in a run.
        bars = listOf(
            DemoBar(1, 230f, 260f, 130f), DemoBar(2, 175f, 340f, 170f), DemoBar(3, 250f, 430f, 120f),
            DemoBar(4, 160f, 520f, 140f), DemoBar(5, 240f, 610f, 130f), DemoBar(6, 150f, 700f, 140f),
        ),
        rings = listOf(140f, 170f, 200f, 230f).map { DemoRing(it, 322f) },
        charge = 1,
    ).land(1, 240f)
    val button = Spot.BURST_BUTTON
    val beats = buildList {
        add(Beat("Picking up rings fills Burst.", button, time = 0f, hold = 1.4f))
        add(Beat(null, button, Ease.LINEAR, 0.5f, 0.5f) { it.copy(ballX = 150f) })
        add(Beat(null, button, Ease.IN, 0.35f, 0.4f) { it.land(2, 125f).plus(score = 100) })
        for (i in 0..3) {
            add(Beat(null, button, Ease.LINEAR, 0.3f, 0.35f) { it.copy(ballX = it.rings[i].x).take(i..i).plus(1, if (i == 3) 125 else 25) })
        }
        add(Beat("Burst is full — tap it!", button, hold = 2.2f))
        add(Beat("Stuck going up? Hit Burst.", null, Ease.LINEAR, 3f, 3.2f) { it.copy(rise = 270f) })
        add(Beat(null, button, hold = 1f) { it.copy(tapOn = button) })
        add(
            // The safe bar at the bottom.
            Beat("Burst clears every bar and drops you safely to the bottom.", time = 0f, hold = 0.35f, burst = true) {
                it.copy(tapOn = null, bars = listOf(DemoBar(9, 180f, 730f, 180f)))
            },
        )
        add(
            Beat(null, null, Ease.IN, 0.8f, 1f) {
                it.land(9, 200f).copy(bars = it.bars + listOf(DemoBar(10, 230f, 810f, 130f), DemoBar(11, 150f, 890f, 140f), DemoBar(12, 240f, 970f, 120f)))
            },
        )
        add(Beat(null, null, Ease.LINEAR, 4f, 4.2f) { it.copy(rise = 400f) })
    }
    return DemoScript(world, beats)
}

private fun doubleSpeedDemo(): DemoScript {
    val world = DemoWorld(listOf(DemoBar(1, 200f, 330f, 170f), DemoBar(2, 150f, 450f, 160f))).land(1, 200f)
    val button = Spot.DOUBLE_BUTTON
    return DemoScript(
        world,
        listOf(
            Beat("Tap 2× to double the speed and your points.", button, time = 0f, hold = 2.2f),
            Beat(null, button, hold = 1f) { it.copy(tapOn = button) },
            Beat("Works while you’re in the lower part of the screen.", Spot.ZONE, hold = 1.2f) {
                it.copy(tapOn = null, doubleSpeed = DoubleSpeedMode.MANUAL, showsZone = true)
            },
            Beat(null, Spot.ZONE, Ease.LINEAR, 2f, 2f) { it.copy(rise = 80f).plus(score = 400) },
            Beat("Climb too high and it switches off.", Spot.ZONE, Ease.LINEAR, 2f, 2f) { it.copy(rise = 180f).plus(score = 400) },
            Beat(null, Spot.ZONE, Ease.LINEAR, 1f, 1.6f) { it.copy(rise = 220f, doubleSpeed = DoubleSpeedMode.OFF).plus(score = 100) },
            Beat("Double tap or hold for Auto — it turns back on each time you drop low again.", button, hold = 0.8f) { it.copy(tapOn = button, taps = 2) },
            Beat(null, button, hold = 1f) { it.copy(tapOn = null, doubleSpeed = DoubleSpeedMode.AUTO) },
            Beat(null, Spot.ZONE, Ease.LINEAR, 0.6f, 0.6f) { it.copy(ballX = 100f) },
            Beat(null, Spot.ZONE, Ease.IN, 0.5f, 0.5f) { it.land(2, 100f).plus(score = 200) },
            Beat(null, Spot.ZONE, Ease.LINEAR, 2.5f, 3f) { it.copy(rise = 260f).plus(score = 600) },
        ),
    )
}

private fun magnetDemo(): DemoScript {
    val rows = listOf(272f to listOf(215f, 240f, 265f), 192f to listOf(115f, 140f, 165f), 112f to listOf(205f, 230f, 255f))
    val world = DemoWorld(
        listOf(DemoBar(1, 200f, 380f, 180f), DemoBar(2, 240f, 290f, 110f), DemoBar(3, 140f, 210f, 110f), DemoBar(4, 230f, 130f, 110f)),
        rings = rows.flatMap { (y, xs) -> xs.map { DemoRing(it, y) } },
        pickup = PickupKind.MAGNET, pickupX = 255f, pickupY = 360f, pickupShown = 1f,
    ).land(1, 140f)
    val beats = buildList {
        add(Beat("Grab the Magnet when you see it.", Spot.PICKUP, time = 0f, hold = 2.2f))
        add(Beat(null, Spot.PICKUP, Ease.LINEAR, 0.9f, 0.9f) { it.copy(ballX = 255f) })
        add(Beat(hold = 0.5f) { it.copy(pickupShown = 0f, magnetOn = true) })
        add(Beat("It pulls in every ring above you.", hold = 0.8f))
        for (row in 0..2) add(Beat(null, null, Ease.IN, 0.45f, 0.55f) { it.take(row * 3..row * 3 + 2, it.ballX, it.ballY).plus(2, 75) })
        add(Beat("Great for filling Burst fast.", Spot.BURST_BUTTON, hold = 2.4f))
        add(Beat("Unlocks at level 3.", hold = 2.4f) { it.copy(magnetOn = false) })
    }
    return DemoScript(world, beats)
}

private fun slowdownDemo(): DemoScript {
    val world = DemoWorld(
        listOf(
            DemoBar(1, 200f, 300f, 170f), DemoBar(2, 150f, 400f, 150f), DemoBar(3, 240f, 480f, 120f), DemoBar(4, 120f, 560f, 120f), DemoBar(5, 230f, 640f, 130f),
        ),
        pickup = PickupKind.SLOWDOWN, pickupX = 255f, pickupY = 278f, pickupShown = 1f,
    ).land(1, 150f)
    fun second(left: Int, rise: Float, caption: String? = null, hold: Float = 1f) =
        Beat(caption, null, Ease.LINEAR, 1f, hold) { it.copy(rise = rise, slowLeft = left) }
    return DemoScript(
        world,
        listOf(
            Beat("Grab Slowdown when things get fast.", Spot.PICKUP, time = 0f, hold = 1f),
            Beat(null, Spot.PICKUP, Ease.LINEAR, 1f, 1f) { it.copy(rise = 70f) },
            Beat(null, Spot.PICKUP, Ease.LINEAR, 1f, 1f) { it.copy(rise = 140f, ballX = 255f) },
            Beat(hold = 0.4f) { it.copy(pickupShown = 0f, slowLeft = 10) },
            second(9, 150f, "Everything slows for 10 seconds — time to get low."),
            Beat(null, null, Ease.LINEAR, 1f, 1f) { it.copy(rise = 160f, slowLeft = 8, ballX = 300f) },
            Beat(null, null, Ease.IN, 0.8f, 1f) { it.copy(rise = 170f, slowLeft = 7).land(3, 290f).plus(score = 100) },
            second(6, 180f, "Unlocks at level 10."),
            second(5, 190f),
            second(4, 200f, hold = 1.4f),
        ),
    )
}
