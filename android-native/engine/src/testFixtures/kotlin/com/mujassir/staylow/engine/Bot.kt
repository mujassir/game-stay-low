package com.mujassir.staylow.engine

import kotlin.math.abs

/**
 * Plays by itself: rides a bar until the ball is fairly high, then walks off the end that has the
 * easiest bar below. It is far from perfect; it is there to exercise every rule.
 */
class Bot(private val engine: GameEngine, private val dropAt: Double = 0.62) {
    /** The bar it last rode: it must not climb back on. */
    private var left: Bar? = null

    fun steer() {
        val bar = engine.bars.lastOrNull { abs(it.y - Tuning.BALL_RADIUS - engine.ballY) < 0.01 && engine.ballX in it.x - 2..it.x + it.w + 2 }
        val playHeight = engine.field.playHeight
        if (bar != null) {
            left = bar
            val below = engine.bars.filter { it.y > bar.y + 1 && it.y < playHeight - 30 - engine.sawRaise }
            // Off the open side of a saw bar, once there is a bar to land on past it.
            val saw = below.minByOrNull { it.y }?.takeIf { it.kind == BarKind.SAW }
            val under = below.filter { it.kind != BarKind.SAW }.minByOrNull { it.y }
            if (under == null || (bar.y > playHeight * dropAt && !bar.isFinish)) {
                aim(bar.x + bar.w / 2)
                return
            }
            if (saw != null) {
                aim(if (saw.opensRight) bar.x + bar.w + 16 else bar.x - 16)
                return
            }
            val leftEnd = bar.x - 16
            val rightEnd = bar.x + bar.w + 16
            fun cost(x: Double) = when {
                x < 17 || x > engine.field.width - 17 -> 10_000.0
                else -> abs(under.x + under.w / 2 - x) + abs(engine.ballX - x) * 0.3
            }
            aim(if (cost(leftEnd) <= cost(rightEnd)) leftEnd else rightEnd)
        } else {
            // Clear of the bar it left, or it lands on it again.
            val last = left
            if (last != null && last.y + 4 >= engine.ballY + Tuning.BALL_RADIUS) {
                aim(if (engine.ballX > last.x + last.w / 2) last.x + last.w + 16 else last.x - 16)
                return
            }
            val saw = engine.bars.filter { it.kind == BarKind.SAW && it.y + 24 > engine.ballY }.minByOrNull { it.y }
            if (saw != null && saw.y - engine.ballY < 100) {
                aim(if (saw.opensRight) saw.openEdge + 14 else saw.openEdge - 14)
                return
            }
            // In the air: get over the nearest bar below.
            val under = engine.bars.filter { it !== left && it.solid && it.kind != BarKind.SAW && it.y > engine.ballY && it.y < playHeight - 30 - engine.sawRaise }
                .minByOrNull { it.y - engine.ballY + maxOf(0.0, it.x - engine.ballX, engine.ballX - it.x - it.w) * 2 }
            if (under != null) aim(engine.ballX.coerceIn(under.x + 10, under.x + under.w - 10)) else engine.setMove(MoveInput.NONE)
        }
    }

    private fun aim(x: Double) {
        engine.setMove(
            when {
                x < engine.ballX - 3 -> MoveInput.LEFT
                x > engine.ballX + 3 -> MoveInput.RIGHT
                else -> MoveInput.NONE
            },
        )
    }
}
