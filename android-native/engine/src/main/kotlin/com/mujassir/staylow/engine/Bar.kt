package com.mujassir.staylow.engine

/** A ring on a bar. [slot] is its place when the bar was made, so its bob doesn't jump when others go. */
class Ring(val localX: Double, val slot: Int)

/** One bar. [y] is its top edge; y grows downward. */
class Bar internal constructor(
    val id: Int,
    var x: Double,
    var y: Double,
    val w: Double,
    /** The bar's place in the course; -1 for the start bar, null for bars outside it. */
    val courseIndex: Int?,
    /** How the bar behaves on map levels; null is a plain bar. */
    val hurdle: Hurdle?,
    /** The gold bar that ends a map level. */
    val isFinish: Boolean,
    /** Arcade: the bar's type; plain on map levels, which use [hurdle] alone. */
    val kind: BarKind = BarKind.PLAIN,
) {
    /** Hot: seconds left while the ball stays on it; null when the ball is off. */
    var hotLeft: Double? = null
        internal set

    /** Where the bar was one step ago, for smooth drawing between steps. */
    var prevX = x
        internal set
    var prevY = y
        internal set

    val rings = ArrayList<Ring>(4)

    /** Collecting all of its rings by touch pays the Sweep. */
    var sweepable = false
        internal set
    var hasMagnet = false
        internal set
    var magnetLocalX = w / 2
        internal set
    var hasSlowdown = false
        internal set
    var slowdownLocalX = w / 2
        internal set
    var hasGem = false
        internal set
    var gemLocalX = w / 2
        internal set
    var hasLife = false
        internal set
    var hasShield = false
        internal set

    /** Where the Life or the Shield is; a bar has one of them at most. */
    var savingLocalX = w / 2
        internal set
    var scored = false
        internal set

    /** The ball dropped through it when its Shield broke at the top line: it can't be landed on again. */
    var passed = false
        internal set

    /** Moving bars: the middle of the swing and how far it goes. */
    internal var baseX = 0.0
    internal var moveAmp = 0.0

    /** Moving and blinking bars: where in the cycle the bar starts. */
    internal var phase = 0.0

    /** Conveyor: -1 pushes left, 1 right. */
    var direction = 1.0
        internal set

    /** Saw: the end of the bar above that sticks out past the blades, and which side it is on. */
    internal var openEdge = 0.0

    /** Saw bars: where a ball that missed the bar above comes down, on the open side; [openEdge] when none can. */
    internal var fallsFrom = 0.0
    internal var opensRight = true

    /** Crumbling: seconds left once the ball has landed; null before. */
    var crumbleLeft: Double? = null
        internal set

    /** Blinking: false while faded out; the ball falls through. */
    var solid = true
        internal set

    /** Blinking: about to come back. */
    var returning = false
        internal set

    /** Learn by playing: when it began to fade in, on the engine's clock; null for bars that are simply there. */
    var appearsAt: Double? = null
        internal set

    /** Map levels: its rings were counted as skipped; its landing was counted. */
    internal var skipCounted = false
    internal var landingCounted = false

    internal val bottom get() = y + Tuning.BAR_HEIGHT

    val slowdownHover: Double
        get() = if (rings.isEmpty()) Tuning.SLOWDOWN_HOVER else Tuning.SLOWDOWN_HOVER_ABOVE_RINGS

    /** Ring centres sit this far above the bar's top. */
    internal fun remember() {
        prevX = x
        prevY = y
    }

    companion object {
        /** A plain bar outside any run, for pictures of the game. */
        fun still(id: Int, x: Double, y: Double, w: Double) = Bar(id, x, y, w, courseIndex = null, hurdle = null, isFinish = false)
    }
}

/** Saw bars: blades on top, from one wall, so the ball must drop past their one open side. In Arcade from level 32, and in Boss Rush. */
object SawBars {
    /** How far the bar above sticks out past the blades: more than the ball's width. */
    const val CLEARANCE = 28.0

    /** Room beside the bar above that makes a side good enough to choose by chance. */
    const val SIDE_ROOM = 80.0

    /** How far a ball dropping off the bar two above can steer to the bar between, even at top speed. */
    const val STEER = 24.0

    /** Resume: a saw bar this many gaps under the rescue bar, or nearer, was placed for other bars. */
    const val RESCUE_GAPS = 2.5

    /** The same when a Shield breaks at the top line and drops the ball through its bar. */
    const val DROP_GAPS = 1.7

    /** The bar below reaches from just inside the open edge to this far past it. */
    const val LANDING_INSIDE = 10.0
    const val LANDING_REACH = 48.0

    /** The teeth cut this far above the bar; they are drawn a little taller. */
    const val TEETH = 6.0
    const val BLADE_SIDE = 24.0
    const val BLADE_SPACING = 16.0

    /** Boss Rush: the first place in the course that can have one. */
    const val FIRST_INDEX = 5

    /** Boss Rush: about 1 bar in 12 on its first level ([i] 0), up to about 1 in 7 on its last. */
    fun share(i: Int): Double = 0.08 + 0.07 * i / 15
}

/** The numbers the game is tuned with. Points, seconds and points per second. */
object Tuning {
    const val BAR_GAP = 78.0
    const val BAR_HEIGHT = 12.0
    const val BAR_MARGIN = 20.0
    const val BALL_RADIUS = 12.1
    const val LAND_POINTS = 100
    const val RING_POINTS = 25
    const val RING_SIZE = 16.0
    const val RING_HOVER = 26.0
    const val RING_SPACING = 20.0
    const val MAX_RINGS_PER_BAR = 4
    const val SWEEP_POINTS = 100
    const val SWEEP_MIN_RINGS = 3
    const val BARS_PER_LEVEL = 20

    /** Reach of the saw's teeth above the playfield's bottom. */
    const val SAW_HEIGHT = 28.0

    /** How far above the playfield's bottom the Burst bar comes in. */
    const val BURST_BAR_INSET = 52.0
    const val BURST_BAR_WIDTH = 160.0
    const val START_BAR_WIDTH = 200.0
    const val PICKUP_DURATION = 10.0
    const val MAGNET_MIN_LEVEL = 5
    const val MAGNET_CHANCE = 0.10
    const val LEVEL_UPS_PER_MAGNET = 2
    const val MAGNET_SIZE = 22.0
    const val SLOWDOWN_MIN_LEVEL = 10
    const val SLOWDOWN_CHANCE = 0.10

    /** Play time from one Slowdown appearing until the next may appear. */
    const val SLOWDOWN_INTERVAL = 30.0
    const val SLOWDOWN_HOVER = 18.0
    const val SLOWDOWN_HOVER_ABOVE_RINGS = 48.0
    const val SLOWDOWN_SIZE = 30.0

    /** Active Slowdown takes this much off the rise speed. */
    const val SLOWDOWN_REDUCTION = 100.0
    const val SPEED_PER_LEVEL = 20.0
    const val GEM_CHANCE = 0.05
    const val GEM_SIZE = 22.0

    /** A gem or magnet covers rings closer than this. */
    const val COVER_DISTANCE = 22.0

    /** A gift keeps this far from ring centres where it can. */
    const val GIFT_CLEARANCE = 28.0
    const val MOVE_SPEED = 260.0

    /** Slide: ball movement per point of thumb movement. */
    const val SLIDE_GAIN = 2.0

    /** Slide: thumb movement back against the ball's heading that turns it round. */
    const val SLIDE_REVERSE_DISTANCE = 3.0
    const val GRAVITY = 1600.0
    const val MAX_FALL = 780.0
    const val LEAVE_SPEED = 40.0
    const val DEAD_GRAVITY = 900.0
    const val BASE_RISE = 70.0
    const val RISE_PER_SECOND = 1.8
    const val MAX_RISE = 400.0
    const val RESUME_DELAY = 3.0
    const val TOP_DEATH_LINE = 8.0
    const val BOUNCE_SPEED = -470.0
    const val CRUMBLE_SECONDS = 0.6
    const val BLINK_CYCLE = 2.4
    const val BLINK_SOLID = 1.6
    const val BLINK_WARNING = 2.1
    const val CONVEYOR_SPEED = 85.0
    const val ICE_ACCELERATION = 520.0
    const val ICE_FRICTION = 0.6
    const val NARROW_MIN = 56.0
    const val NARROW_MAX = 80.0

    /** A death this soon after touching a hurdle is put down to it. */
    const val HURDLE_BLAME_SECONDS = 2.5

    /** Bosses: seconds between the saw's rises, how long each lasts and how high it goes. */
    const val SAW_WAVE_INTERVAL = 9.0
    const val SAW_WAVE_SECONDS = 3.0
    const val SAW_WAVE_RISE = 70.0

    /** Burst costs: 50, 100, then 150 every time. */
    val BURST_COSTS = intArrayOf(50, 100, 150)

    /** Points for each bar skipped in one drop; the last value repeats. */
    val SKIP_POINTS = intArrayOf(200, 300, 400, 500)
}
