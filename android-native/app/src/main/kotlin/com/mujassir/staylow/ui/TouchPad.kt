package com.mujassir.staylow.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.systemGestureExclusion
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.input.pointer.PointerId
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.GameModel
import com.mujassir.staylow.engine.MoveInput
import com.mujassir.staylow.progression.ControlStyle
import kotlin.math.abs

/**
 * Steers the ball. The newest finger is in charge; lifting it hands control back to the one still down.
 * Two thumbs holds a side of the screen; One thumb moves the ball by how far the thumb moves.
 */
class Steering(private val game: GameModel) {
    private class Finger(val id: PointerId, val startX: Float, var x: Float, var countedAsDrag: Boolean = false)

    private val fingers = ArrayList<Finger>()

    /** Drags seen since the app opened. */
    private var drags = 0
    private val slides get() = game.progress.settings.controls == ControlStyle.ONE_THUMB

    fun reset() = fingers.clear()

    fun down(id: PointerId, x: Float) {
        fingers += Finger(id, x, x)
        if (slides) game.engine.beginSlide()
    }

    fun move(id: PointerId, x: Float) {
        val finger = fingers.find { it.id == id } ?: return
        val dx = x - finger.x
        finger.x = x
        if (slides) {
            if (finger === fingers.last() && dx != 0f) game.engine.slide(dx.toDouble())
        } else if (!finger.countedAsDrag && abs(x - finger.startX) >= DRAG_DISTANCE) {
            // Someone expecting to steer by dragging: tell them about One thumb.
            finger.countedAsDrag = true
            drags++
            if (drags >= DRAGS_NEEDED) game.suggestSliding()
        }
    }

    fun up(id: PointerId) {
        val wasSteering = fingers.lastOrNull()?.id == id
        fingers.removeAll { it.id == id }
        // A quick flick keeps going: the ball finishes the move after the thumb lifts.
        if (slides && wasSteering && fingers.isNotEmpty()) game.engine.beginSlide()
    }

    /** Two thumbs: holds the side the newest finger is on now. */
    fun hold(middle: Float) {
        if (slides) return
        val finger = fingers.lastOrNull()
        game.engine.setMove(if (finger == null) MoveInput.NONE else if (finger.x < middle) MoveInput.LEFT else MoveInput.RIGHT)
    }

    private companion object {
        const val DRAG_DISTANCE = 44f
        const val DRAGS_NEEDED = 2
    }
}

/** The whole screen, under the buttons. */
@Composable
fun TouchPad(game: GameModel, modifier: Modifier = Modifier) {
    val edge = with(LocalDensity.current) { 200.dp.toPx() }
    Box(
        modifier
            // Android allows 200 dp of each edge; the bottom is where thumbs are.
            .systemGestureExclusion {
                val size = it.size
                Rect(0f, size.height - edge, size.width.toFloat(), size.height.toFloat())
            }
            .pointerInput(game) {
                // In field points, so tablets steer the same.
                fun points(x: Float) = (x / size.width * game.engine.field.width).toFloat()
                val steering = game.steering
                steering.reset()
                awaitPointerEventScope {
                    while (true) {
                        for (change in awaitPointerEvent().changes) {
                            when {
                                change.pressed && !change.previousPressed -> steering.down(change.id, points(change.position.x))
                                // A cancelled touch arrives here as a lift.
                                !change.pressed -> steering.up(change.id)
                                else -> steering.move(change.id, points(change.position.x))
                            }
                            change.consume()
                        }
                        steering.hold(points(size.width / 2f))
                    }
                }
            },
    )
}
