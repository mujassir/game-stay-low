package com.mujassir.staylow.net

import com.mujassir.staylow.engine.Bar
import com.mujassir.staylow.engine.FieldSize
import com.mujassir.staylow.engine.GameEngine
import com.mujassir.staylow.engine.GhostTrack
import com.mujassir.staylow.engine.MoveInput
import com.mujassir.staylow.engine.RunState
import com.mujassir.staylow.engine.Tuning
import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.sqrt
import kotlin.random.Random
import kotlinx.coroutines.delay
import kotlinx.coroutines.test.currentTime
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** The other player's ball, frame by frame, over connections like the ones players have. IDs as in the iPhone's MultiplayerPerformanceTests. */
class OtherBallTest {
    private enum class Network(val delayMs: (Random) -> Long) {
        GOOD({ it.nextLong(30, 51) }),
        MOBILE({ if (it.nextDouble() < 0.05) 250 else it.nextLong(50, 141) }),
        BAD({ if (it.nextDouble() < 0.05) 700 else it.nextLong(80, 251) }),
    }

    private class Look {
        var frames = 0
        var hidden = 0
        var hides = 0
        var inBar = 0
        var ownInBar = 0
        var throughBar = 0

        /** Times their own ball, turned back just off an edge, cut the bar's corner. Not shown here: it would go through the bar. */
        var cutCorners = 0
        var tooFast = 0
        var floating = 0
        fun share(n: Int) = n.toDouble() / max(1, frames)
        private fun percent(n: Int) = "%.1f%%".format(100 * share(n))
        override fun toString() = "in a bar ${percent(inBar)} (their own ball ${percent(ownInBar)}), through a bar $throughBar×, too fast $tooFast×, " +
            "floating ${percent(floating)}, hidden ${percent(hidden)} in $hides goes ($cutCorners cut corners) of $frames frames"
    }

    /** Drops to the next bar once it has ridden this high, on the side nearer to it: two players don't move alike. */
    private fun steer(engine: GameEngine, patience: Double) {
        val x = engine.ballX
        val y = engine.ballY
        val r = Tuning.BALL_RADIUS
        val bars = engine.bars.sortedBy { it.y }
        fun go(to: Double) = engine.setMove(if (to < x - 4) MoveInput.LEFT else if (to > x + 4) MoveInput.RIGHT else MoveInput.NONE)
        fun away(bar: Bar, from: Double) = maxOf(0.0, bar.x + 6 - from, from - bar.x - bar.w + 6)
        val bar = bars.firstOrNull { abs(it.y - r - y) < 0.01 && x > it.x - r && x < it.x + it.w + r }
        if (bar == null) {
            // Falling: the first bar it can still get over.
            val below = bars.filter { it.y > y + r }
            val next = below.firstOrNull { away(it, x) < Tuning.MOVE_SPEED * sqrt(2 * (it.y - r - y) / Tuning.GRAVITY) * 0.9 } ?: below.firstOrNull() ?: return
            return go(x.coerceIn(next.x + 12, next.x + next.w - 12))
        }
        val next = bars.firstOrNull { it.y > bar.y }
        if (y >= engine.field.playHeight * patience || next == null) return go(bar.x + bar.w / 2)
        val left = bar.x > r + 8
        val right = bar.x + bar.w < engine.field.width - r - 8
        go(if (left && (!right || away(next, bar.x) < away(next, bar.x + bar.w))) bar.x - 20 else bar.x + bar.w + 20)
    }

    /** A full Burst, without collecting rings for it. */
    private fun burst(engine: GameEngine) {
        GameEngine::class.java.getDeclaredField("burstCharge").apply { isAccessible = true }.setInt(engine, engine.burstCost)
        assertTrue(engine.burst())
    }

    private fun isIn(bars: List<Bar>, x: Double, y: Double) = bars.any {
        hypot(x - x.coerceIn(it.x, it.x + it.w), y - y.coerceIn(it.y, it.y + Tuning.BAR_HEIGHT)) < Tuning.BALL_RADIUS - 2.5
    }

    private fun watch(network: Network, course: Int, look: Look, bursts: Boolean = false) = runTest {
        val world = World(this)
        val ana = world.phone("Ana", "PHONE000", FieldSize(402.0, 874.0))
        // The odd courses with another size of phone, where bars sit elsewhere on the screen.
        val bo = world.phone("Bo", "PHONE001", if (course % 2 == 0) FieldSize(402.0, 874.0) else FieldSize(440.0, 956.0))
        world.courseSeed = course.toULong()
        ana.center.createGame()
        delay(500)
        bo.center.joinCode(ana.state.hostCode!!)
        delay(500)
        bo.center.toggleReady()
        delay(500)
        val random = Random(5)
        ana.center.startGame()
        delay(200)
        world.travelMs = { network.delayMs(random) }
        ana.pilot = { steer(ana.engine, 0.55) }
        bo.pilot = { steer(bo.engine, 0.42) }
        val mine = ana.engine
        val theirs = bo.engine
        while (mine.state != RunState.PLAY || theirs.state != RunState.PLAY) delay(5)

        var last: Pair<Double, Double>? = null
        var theirLast: Pair<Double, Double>? = null
        var theirBefore = emptyMap<Int, Double>()
        var before = emptyMap<Int, Double>()
        var stillFor = 0
        val began = currentTime
        for (tick in 0 until 30 * 60) {
            // One phone, then the other, jumps ahead on the course.
            if (bursts && tick % 420 == 300) burst(theirs)
            if (bursts && tick % 840 == 500) burst(mine)
            delay(began + (tick + 1) * 1000L / 60 - currentTime)
            if (mine.state != RunState.PLAY || theirs.state != RunState.PLAY) break
            look.frames++
            // A ball rolling off an edge dips into its corner in the game itself.
            if (isIn(theirs.bars, theirs.ballX, theirs.ballY)) look.ownInBar++
            val theirRise = theirs.bars.firstNotNullOfOrNull { bar -> theirBefore[bar.id]?.let { it - bar.y } } ?: 0.0
            theirBefore = theirs.bars.associate { it.id to it.y }
            theirLast?.let { (fromX, lastY) ->
                val fromY = lastY - theirRise
                val cut = theirs.bars.any {
                    val at = fromX + (theirs.ballX - fromX) * (it.y - fromY) / (theirs.ballY - fromY)
                    fromY < it.y && theirs.ballY >= it.y && at > it.x && at < it.x + it.w
                }
                if (cut) look.cutCorners++
            }
            theirLast = theirs.ballX to theirs.ballY
            val bars = mine.bars
            val rise = bars.firstNotNullOfOrNull { bar -> before[bar.id]?.let { it - bar.y } } ?: 0.0
            before = bars.associate { it.id to it.y }
            val ghost = mine.ghosts.single()
            if (!ghost.isShown) {
                look.hidden++
                if (last != null) look.hides++
                last = null
                stillFor = 0
                continue
            }
            val x = mine.ghostX(ghost)
            val y = mine.ghostY(ghost)
            val r = Tuning.BALL_RADIUS
            if (isIn(bars, x, y)) look.inBar++
            last?.let { (lastX, lastY) ->
                // Along the course: the bars' own rise doesn't count.
                val fromY = lastY - rise
                val dx = x - lastX
                val dy = y - fromY
                val frame = 1.0 / 60
                if (abs(dx) / frame > Tuning.MOVE_SPEED * 1.6 || abs(dy) / frame > 1_300) look.tooFast++
                val crosses = bars.any {
                    if ((fromY < it.y) == (y < it.y) || dy == 0.0) return@any false
                    val at = lastX + dx * (it.y - fromY) / dy
                    at > it.x + 3 && at < it.x + it.w - 3
                }
                if (crosses) look.throughBar++
                stillFor = if (hypot(dx, dy) < 0.2) stillFor + 1 else 0
                val onBar = bars.any { abs(it.y - r - y) < 2.5 && x > it.x - r && x < it.x + it.w + r }
                if (stillFor > 3 && !onBar) look.floating++
            }
            last = x to y
        }
    }

    @Test
    fun s1TheOtherBallKeepsToTheBarsOnEveryConnection() {
        val looks = Network.entries.associateWith { network -> Look().also { for (course in 1..4) watch(network, course, it) } }
        for ((network, look) in looks) println("PERF ball, ${network.name.lowercase()}: $look")
        for ((network, look) in looks) {
            assertTrue("the bots should last a while: ${look.frames}", look.frames > 2_400)
            assertTrue("$network $look", look.inBar <= look.ownInBar * 1.15)
            assertEquals("$network through a bar", 0, look.throughBar)
            assertEquals("$network too fast", 0, look.tooFast)
            assertEquals("$network floating", 0, look.floating)
            // Out of sight when its way isn't known in time. These bots last twice as long as the
            // iPhone test's and drop more often, so a little more than there on mobile.
            val most = when (network) {
                Network.GOOD -> 0.03
                Network.MOBILE -> 0.03
                Network.BAD -> 0.10
            }
            assertTrue("$network $look", look.share(look.hidden) < most)
            // Also between phones of different sizes, which the odd courses have.
            if (network == Network.GOOD) assertTrue("out of sight on a good connection: $look", look.hides <= look.cutCorners)
        }
    }

    @Test
    fun s5AfterBurstsTheOtherBallStillSitsOnBars() {
        val look = Look()
        for (course in 1..4) watch(Network.MOBILE, course, look, bursts = true)
        println("PERF ball, mobile, with Bursts: $look")
        assertTrue("${look.frames}", look.frames > 1_500)
        assertEquals("through a bar", 0, look.throughBar)
        assertEquals("too fast", 0, look.tooFast)
        assertEquals("floating", 0, look.floating)
        assertTrue("$look", look.share(look.inBar) <= 0.06)
        assertTrue("$look", look.share(look.hidden) < 0.5)
    }

    private class Roll(val hidden: Int, val fastest: Double, val end: Double)

    /** A ball rolling right along one long bar at top speed, stopping at 520, with this long a gap in the news. */
    private fun roll(gap: Double): Roll {
        val track = GhostTrack()
        val news = ArrayDeque<Pair<Double, Double>>()
        for (i in 0 until 60) {
            val sent = i / 15.0
            news += sent to if (sent > 0.8 && sent < 0.8 + gap) 0.8 + gap + 0.05 else sent + 0.05
        }
        var hidden = 0
        var fastest = 0.0
        var last = Double.NaN
        var seen = false
        for (frame in 0 until 270) {
            val now = frame / 60.0
            while (news.isNotEmpty() && news.first().second <= now) {
                val (sent, at) = news.removeFirst()
                track.add(sent, 20 + minOf(500.0, 260 * sent), 100.0, at, 0.0, 800.0)
            }
            if (track.update(now)) {
                assertEquals("on its bar", 100.0, track.y, 0.0)
                if (!last.isNaN()) fastest = max(fastest, (track.x - last) * 60)
                last = track.x
                seen = true
            } else {
                if (seen) hidden++
                last = Double.NaN
            }
        }
        return Roll(hidden, fastest, last)
    }

    /** Two places in the air, then nothing: it falls on for a moment, then goes out of sight. */
    @Test
    fun s7WithoutNewsABallInTheAirFallsOnForAMoment() {
        val track = GhostTrack()
        // From the edge of a bar at 100 points down, falling freely.
        for (i in 0..3) (i / 15.0).let { track.add(it, 200.0, 100 + 800 * it * it, it) }
        var lastSeen = 0.0
        for (frame in 0 until 60) {
            val now = frame / 60.0
            if (!track.update(now)) continue
            lastSeen = now
            assertEquals(200.0, track.x, 0.01)
            assertTrue("${track.y}", track.y < 100 + 780 * 0.4)
        }
        // The last news is of 0.2, played a tenth of a second behind.
        assertEquals(0.2 + 0.1 + GhostTrack.FALL_TIME, lastSeen, 0.04)
    }

    /** Their bar ends sooner than ours: it goes over our edge, not down through the bar. */
    @Test
    fun s8OverTheEdgeWhenTheirBarIsNarrower() {
        val track = GhostTrack()
        track.add(0.0, 270.0, 100.0, 0.0, 100.0, 300.0)
        track.add(1 / 15.0, 285.0, 100.0, 1 / 15.0, 100.0, 300.0)
        track.add(2 / 15.0, 292.0, 112.0, 2 / 15.0)
        track.add(3 / 15.0, 300.0, 140.0, 3 / 15.0)
        var fell = false
        for (frame in 7 until 18) {
            assertTrue("out of sight at $frame", track.update(frame / 60.0))
            if (track.y > 100.5 && !fell) {
                fell = true
                assertTrue("${track.x}", track.x > 290)
            }
        }
        assertTrue(fell)
    }

    /** Thrown up by a bouncy bar (470) or the Shield (700): in sight all the way up and down. */
    @Test
    fun s9ABallThrownUpStaysInSight() {
        for (speed in listOf(470.0, 700.0)) {
            // The throw on a message (as sitting on the bar), and between two.
            for (late in listOf(0.0, 0.03)) {
                val track = GhostTrack()
                val thrown = 4 / 15.0 + late
                val back = thrown + 2 * speed / 1_600
                var sent = 0
                var top = 300.0
                for (frame in 0 until 120) {
                    val now = frame / 60.0
                    while (sent < 30 && sent / 15.0 <= now) {
                        val time = sent++ / 15.0
                        val t = time - thrown
                        val y = if (time >= back) 300.0 else if (t < -0.001) 300 + 300 * t else 300 - speed * t + 800 * t * t
                        if (time >= back || t >= -0.001 && 300 - y < 1) track.add(time, 200.0, y, now, 100.0, 300.0) else track.add(time, 200.0, y, now)
                    }
                    if (!track.update(now)) {
                        assertTrue("out of sight at $now, thrown at $speed", now <= 0.2)
                        continue
                    }
                    // Played a tenth of a second behind; it came from higher up.
                    if (now > thrown + 0.1) top = minOf(top, track.y)
                }
                assertEquals(300 - speed * speed / 3_200, top, 4.0)
                assertEquals(300.0, track.y, 0.0)
            }
        }
    }

    /** Higher up all at once, with no throw between: not flown to. */
    @Test
    fun s10AJumpUpTooFastStillHides() {
        val track = GhostTrack()
        var hidden = false
        for (i in 0 until 60) {
            val now = i / 60.0
            if (i % 4 == 0) track.add(now, 200.0, if (now < 0.5) 300.0 else 100.0, now)
            if (!track.update(now) && now > 0.4) hidden = true
        }
        assertTrue(hidden)
    }

    @Test
    fun s6LateNewsRollsUpToASpeedLimitThenHides() {
        val short = roll(0.2)
        val long = roll(0.9)
        println("PERF late news: hidden ${short.hidden} and ${long.hidden} frames, fastest ${short.fastest} and ${long.fastest}")
        assertEquals("catches up in sight", 0, short.hidden)
        assertTrue("too far: out of sight, then there: ${long.hidden}", long.hidden in 1..12)
        for (run in listOf(short, long)) {
            assertTrue("${run.fastest}", run.fastest <= GhostTrack.MOST_ACROSS + 1)
            assertEquals(520.0, run.end, 1.0)
        }
    }
}
