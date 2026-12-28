package com.mujassir.staylow.ui

import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import com.mujassir.staylow.R
import com.mujassir.staylow.engine.Hurdle
import com.mujassir.staylow.engine.Tuning
import com.mujassir.staylow.game.FieldText
import com.mujassir.staylow.game.Sprites
import com.mujassir.staylow.game.hurdleColors
import com.mujassir.staylow.progression.ControlStyle
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/** The sky behind a picture. */
internal val PictureSky = Brush.verticalGradient(listOf(Color(0xFFA9E6FF), Color(0xFFDDF6FF)))

/** Plays clips one after another. */
private class ClipPlayer(private val clips: List<LessonClip>) {
    private var index = 0
    var run = LessonRun(clips[0])
        private set

    fun advance(seconds: Double) {
        run.advance(seconds)
        if (!run.isOver) return
        index = (index + 1) % clips.size
        run = LessonRun(clips[index])
    }
}

/**
 * Plays How to Play's clips one after another, over and over. Always by day, like the run.
 * With reduced motion, a still of the first. [controls] are the thumbs to show; null for the player's own.
 */
@Composable
fun LessonClipView(clips: List<LessonClip>, modifier: Modifier = Modifier, isPaused: Boolean = false, controls: ControlStyle? = null) {
    val game = LocalGame.current
    val still = game.reduceMotion
    val player = remember(clips) { ClipPlayer(clips) }
    val stillRun = remember(clips, still) { if (still) LessonRun.at(clips[0].still, clips[0]) else null }
    var frame by remember { mutableLongStateOf(0L) }
    LaunchedEffect(player, still, isPaused) {
        var last = 0L
        while (!still && !isPaused) withFrameNanos {
            // After a long break it goes on where it was.
            if (last != 0L) player.advance(((it - last) / 1e9).coerceIn(0.0, 0.05))
            last = it
            frame = it
        }
    }
    val icons = ClipIcons(
        painterResource(R.drawable.ic_menu_ball), painterResource(R.drawable.ic_home_ring), painterResource(R.drawable.ic_menu_magnet),
        painterResource(R.drawable.ic_menu_slow), painterResource(R.drawable.ic_menu_burst), painterResource(R.drawable.ic_arrow_back),
        painterResource(R.drawable.ic_arrow_forward), painterResource(R.drawable.ic_pan_tool_alt),
    )
    val slides = (controls ?: game.progress.settings.controls) == ControlStyle.ONE_THUMB
    val width = clips[0].width
    val height = clips.maxOf { it.height }
    Spacer(
        modifier.fillMaxWidth().aspectRatio(width / height).clipToBounds().clearAndSetSemantics {}.drawBehind {
            frame
            scale(size.width / width, Offset.Zero) { ClipArtist(this, stillRun ?: player.run, Size(width, height), slides, icons, game.artist, game.fieldText).draw() }
        },
    )
}

@Composable
fun LessonClipView(clip: LessonClip, modifier: Modifier = Modifier, isPaused: Boolean = false) =
    LessonClipView(remember(clip) { listOf(clip) }, modifier, isPaused)

private class ClipIcons(
    val ball: Painter, val ring: Painter, val magnet: Painter, val slow: Painter, val burst: Painter, val left: Painter, val right: Painter, val hand: Painter,
)

/** Draws a clip with the game's bars, ball, rings and saw, in the menus' ink outlines. */
private class ClipArtist(
    private val scope: DrawScope, private val run: LessonRun, private val size: Size, private val slides: Boolean,
    private val icons: ClipIcons, private val art: Artist, private val text: FieldText,
) {
    private val clip = run.clip

    /**
     * Every icon is drawn at this size and scaled. A painter keeps one picture, so a second size in the same
     * frame would spoil the first; and it's in real pixels, as the clip is enlarged to fit.
     */
    private val iconSide = 30 * scope.size.width / size.width
    private fun shows(what: Shows) = what in clip.shows

    fun draw() = with(scope) {
        drawRect(Brush.verticalGradient(listOf(Color(0xFFA9E6FF), Color(0xFFDDF6FF)), 0f, this@ClipArtist.size.height), size = this@ClipArtist.size)
        if (shows(Shows.GREEN_ZONE)) zone()
        if (shows(Shows.THUMBS)) sides()
        if (shows(Shows.TOP_LINE)) {
            drawRect(Brush.verticalGradient(listOf(danger.copy(alpha = 0.28f), danger.copy(alpha = 0f)), 0f, 34f), size = Size(this@ClipArtist.size.width, 34f))
            drawRect(Color(0xFFFF4D57), size = Size(this@ClipArtist.size.width, 6f))
        }
        run.wave?.let(::burstWave)
        for ((i, bar) in run.bars.withIndex()) if (!bar.isGone) drawBar(bar, i)
        run.broken.forEach(::drawBroken)
        for (ring in run.pulled) if (ring.age > 0) drawPulled(ring)
        for (i in run.balls.indices.reversed()) drawBall(run.balls[i])
        if (shows(Shows.SAW)) saw()
        if (shows(Shows.THUMBS)) thumbs()
        if (shows(Shows.BURST)) burstKey()
        if (shows(Shows.DOUBLE)) doubleKey()
        if (shows(Shows.BANK)) bank()
        clip.goal?.let { label("${min(it.of, it.from + run.barsCleared)} / ${it.of} bars", this@ClipArtist.size.width / 2, 20f, 14f, MenuText) }
        badge()
        run.popups.forEach(::drawPopup)
    }

    // MARK: The field

    private fun zone() {
        scope.drawRect(Color(0xFF7FD66B).copy(alpha = 0.55f), Offset(0f, size.height / 2), Size(size.width, size.height / 2))
        label("Green zone", 14 + text.width("Green zone", 12f) / 2, size.height - 14, 12f, good, edge = false)
    }

    private fun saw() {
        val bottom = size.height - run.sawRise
        if (run.sawRise > 0) scope.drawRect(Color(.56f, .06f, .11f), Offset(0f, bottom - 1), Size(size.width, run.sawRise + 1))
        // The sprite's teeth reach 30 up.
        art.saw(scope, size.width, bottom - LessonRun.SAW_HEIGHT + 30, run.seconds, spins = true)
    }

    private fun drawBar(bar: LessonRun.Bar, index: Int) {
        val alpha = if (bar.isSolid) 1f else 0.2f
        val shake = if (bar.crumbleLeft != null) sin(run.seconds * 70).toFloat() * 1.6f else 0f
        val left = bar.left + shake
        box(left, bar.y, bar.width, if (bar.isFinish) Color(0xFFFFC71F) else fill(bar.hurdle), alpha)
        if (bar.hurdle == Hurdle.CONVEYOR) {
            // The marks run the way it pushes.
            val shift = (run.seconds * Tuning.CONVEYOR_SPEED % 22).toFloat()
            scope.clipPath(Path().apply { addRect(Rect(left + 6, bar.y, left + bar.width - 6, bar.y + LessonRun.BAR_HEIGHT)) }) {
                var x = left - 22
                while (x < left + bar.width + 22) {
                    word("›", x + shift, bar.y + LessonRun.BAR_HEIGHT / 2 - 1, 13f, HomeInk.copy(alpha = 0.75f))
                    x += 22
                }
            }
        }
        if (bar.isFinish) finish(bar)
        for (ring in bar.rings) {
            if (!ring.isTaken) picture(icons.ring, bar.x + ring.x, bar.y - LessonRun.RING_LIFT + bob(4.2, ring.x.toDouble(), 1.6), 18f, alpha)
        }
        val gift = clip.gift ?: return
        if (gift.bar == index && !run.giftIsTaken) {
            picture(if (gift.kind == LessonClip.Pickup.MAGNET) icons.magnet else icons.slow, bar.x + gift.x, bar.y - 24 + bob(3.6, 0.0, 2.5), 28f)
        }
    }

    private fun bob(speed: Double, offset: Double, size: Double) = (sin(run.seconds * speed + offset) * size).toFloat()

    private fun fill(hurdle: Hurdle?) = if (hurdle == null) Color(0xFF52BDF0) else Color(hurdleColors.getValue(hurdle).fill)

    private fun box(x: Float, y: Float, width: Float, fill: Color, alpha: Float = 1f) = with(scope) {
        val height = LessonRun.BAR_HEIGHT
        drawRoundRect(lerp(fill, MenuShadow, 0.3f).copy(alpha = alpha), Offset(x - LINE, y + 1.5f), Size(width + 2 * LINE, height + 2 * LINE), CornerRadius(height / 2 + LINE))
        drawRoundRect(Color.White.copy(alpha = alpha), Offset(x - LINE, y - LINE), Size(width + 2 * LINE, height + 2 * LINE), CornerRadius(height / 2 + LINE))
        drawRoundRect(fill.copy(alpha = alpha), Offset(x, y), Size(width, height), CornerRadius(height / 2))
        drawRoundRect(Color.White.copy(alpha = 0.35f * alpha), Offset(x + 5, y + 2), Size(max(0f, width - 10), 3f), CornerRadius(1.5f))
    }

    /** The flag at the end of a level. It waves more once the ball is there. */
    private fun finish(bar: LessonRun.Bar) {
        val x = bar.right - 34
        val y = bar.y - 36
        scope.drawRect(Color(0xFF7C89A8), Offset(x - 1.5f, y), Size(3f, 36f))
        val swing = if (run.isFinished) 3.2 else 1.2
        for (column in 0..4) for (row in 0..2) {
            val wave = (sin(run.seconds * 7 - column * 0.9) * swing * column / 4).toFloat()
            scope.drawRect(if ((column + row) % 2 == 0) HomeInk else Color.White, Offset(x + 1.5f + column * 6, y + row * 6 + wave), Size(6.3f, 6.3f))
        }
        if (run.isFinished) label("Finish!", bar.x, bar.y - 58, 20f, gold)
    }

    private fun drawBroken(piece: LessonRun.Broken) {
        val share = piece.share
        val count = max(3, (piece.width / 24).toInt())
        val width = piece.width / count
        for (i in 0 until count) {
            val side = i - (count - 1) / 2f
            scope.withTransform({
                translate(piece.x + side * width * (1 + share * 0.8f), piece.y + 6 - 26 * share + 90 * share * share + (if (i % 2 == 0) 6 else -4) * share)
                rotate(side * 50 * share, Offset.Zero)
            }) { box(-width / 2 + 2, -6f, width - 4, fill(piece.hurdle), (1 - share).coerceIn(0f, 1f)) }
        }
    }

    private fun drawPulled(ring: LessonRun.Pulled) {
        val eased = ring.share * ring.share
        val ball = run.balls[0]
        picture(icons.ring, ring.x + (ball.x - ring.x) * eased, ring.y + (ball.y - ring.y) * eased, 18 - 6 * eased)
    }

    // MARK: Balls

    private fun drawBall(ball: LessonRun.Ball) {
        val radius = LessonRun.BALL_RADIUS
        if (ball.y - radius >= size.height) return
        if (ball.bar == null && ball.fall > 130 && !ball.isOut) {
            for ((dx, length) in streaks) {
                scope.drawRoundRect(MenuText.copy(alpha = 0.25f), Offset(ball.x + dx - 1.5f, ball.y - radius - 6 - length), Size(3f, length), CornerRadius(1.5f))
            }
        }
        val alpha = if (ball.isOut) 0.6f else 1f
        val center = Offset(0f, -radius)
        scope.withTransform({
            translate(ball.x, ball.y + radius)
            scale(1 + ball.squash * 0.2f, 1 - ball.squash * 0.24f, Offset.Zero)
        }) {
            if (ball.color != null) {
                art.sprite(this, Sprites.playerBall(ball.color), 0f, -radius, 2 * radius, alpha = alpha)
                drawCircle(Color.White.copy(alpha = alpha), radius, center, style = Stroke(LINE))
            } else {
                picture(icons.ball, 0f, -radius, 2 * radius + 2, alpha)
            }
            if (run.magnetLeft > 0 && ball.color == null) {
                val pulse = cycle(0.8)
                drawCircle(danger.copy(alpha = pulse * 0.7f), radius + 4 + 16 * (1 - pulse), center, style = Stroke(2.5f))
            }
        }
        if (ball.name != null) label(ball.name, ball.x, ball.y - radius - 11, 12f, MenuText)
    }

    /** 0 to 1 every [seconds]. */
    private fun cycle(seconds: Double) = (run.seconds % seconds / seconds).toFloat()

    // MARK: Thumbs and buttons

    /** Two thumbs: the held half lights up. */
    private fun sides() {
        if (slides) return
        val held = run.balls[0].held
        if (held != 0f) scope.drawRect(yellow.copy(alpha = 0.28f), Offset(if (held < 0) 0f else size.width / 2, 0f), Size(size.width / 2, size.height))
        scope.drawLine(
            MenuText.copy(alpha = 0.35f), Offset(size.width / 2, 12f), Offset(size.width / 2, size.height - 12), 2f, StrokeCap.Round,
            PathEffect.dashPathEffect(floatArrayOf(2f, 6f)),
        )
    }

    private fun thumbs() {
        val held = run.balls[0].held
        val y = size.height - 24
        if (slides) {
            // One thumb: it moves, and the ball follows.
            scope.drawRoundRect(MenuText.copy(alpha = 0.2f), Offset(size.width * 0.16f, y - 2), Size(size.width * 0.68f, 4f), CornerRadius(2f))
            thumb(size.width / 2 + (run.balls[0].x - size.width / 2) * 0.6f + held * 14, y, icons.hand, held != 0f)
        } else {
            thumb(size.width * 0.2f, y, icons.left, held < 0)
            thumb(size.width * 0.8f, y, icons.right, held > 0)
        }
    }

    private fun thumb(x: Float, y: Float, icon: Painter, isDown: Boolean) {
        val at = Offset(x, y)
        val radius = if (isDown) 15f else 14f
        if (isDown) {
            val pulse = cycle(0.7)
            scope.drawCircle(yellow.copy(alpha = 0.8f * (1 - pulse) + 0.2f), radius + 3 + 6 * pulse, at)
        }
        val alpha = if (isDown) 1f else 0.55f
        scope.drawCircle(Color(if (isDown) 0xFFB87700 else 0xFF8FA3C0).copy(alpha = alpha), radius, at)
        scope.drawCircle((if (isDown) yellow else Color.White).copy(alpha = alpha), radius - 2.4f, at)
        art.glyph(scope, icon, x, y, 17f, HomeInk, alpha)
    }

    /** A button's rimmed face; its middle. */
    private fun key(fill: Color): Offset {
        val at = Offset(32f, size.height - 34 + if (run.tapAge < 0.18f) 4 else 0)
        scope.drawCircle(lerp(fill, Color(0xFF6B7A99), 0.55f), 23f, Offset(32f, size.height - 29))
        scope.drawCircle(Color.White, 23f, at)
        scope.drawCircle(fill, 20.5f, at)
        return at
    }

    private fun burstKey() {
        if (run.charge >= LessonRun.BURST_COST) {
            val pulse = cycle(0.8)
            scope.drawCircle(orange.copy(alpha = 0.6f * (1 - pulse)), 23 + 12 * pulse, Offset(32f, size.height - 34))
        }
        val at = key(Color.White)
        // Orange rises as the rings come in.
        val share = run.charge / LessonRun.BURST_COST.toFloat()
        scope.clipPath(Path().apply { addOval(Rect(at, 20.5f)) }) { drawRect(orange, Offset(at.x - 21, at.y + 20.5f - 41 * share), Size(42f, 42f)) }
        picture(icons.burst, at.x, at.y, 27f)
        label("${run.charge}/${LessonRun.BURST_COST}", 32f, size.height - 68, 12f, MenuText)
    }

    private fun doubleKey() {
        val at = key(if (run.isDouble) yellow else Color.White)
        word("2×", at.x, at.y, 16f, HomeInk)
        if (!run.isDouble) return
        // Everything goes by faster.
        for (i in 0..5) {
            val x = i * 61 % 300 / 300f * size.width
            val y = size.height - ((run.seconds * 150 + i * 47) % (size.height + 30)).toFloat()
            scope.drawRoundRect(Color.White.copy(alpha = 0.7f), Offset(x, y), Size(2.5f, 22f), CornerRadius(1.2f))
        }
    }

    /** A pickup's seconds, counting down. */
    private fun badge() {
        val isMagnet = run.magnetLeft > 0
        val left = if (isMagnet) run.magnetLeft else run.slowLeft
        if (left <= 0) return
        val at = Offset(size.width - 30, 30f)
        scope.drawCircle(Color.White, 19f, at)
        scope.drawArc(
            Color(0xFF17A2E6), -90f, 360 * left / LessonRun.PICKUP_SECONDS, false, at - Offset(19f, 19f), Size(38f, 38f), style = Stroke(4f, cap = StrokeCap.Round),
        )
        picture(if (isMagnet) icons.magnet else icons.slow, at.x, at.y, 22f)
        label("${ceil(left).toInt()}", at.x - 34, at.y, 16f, MenuText)
    }

    private fun bank() {
        val x = size.width - 50
        scope.drawRoundRect(Color.White, Offset(x - 34, 10f), Size(74f, 28f), CornerRadius(14f))
        picture(icons.ring, x - 18, 24f, 18f)
        word("${120 + run.ringsTaken}", x + 12, 24f, 15f, MenuText)
    }

    // MARK: Pieces

    private fun burstWave(wave: LessonRun.Wave) {
        val share = wave.age / 0.6f
        if (share < 1) scope.drawCircle(orange.copy(alpha = 1 - share), 260 * share, Offset(wave.x, wave.y), style = Stroke(12 * (1 - share) + 1))
    }

    private fun drawPopup(popup: LessonRun.Popup) {
        val color = when (popup.tone) {
            LessonRun.Tone.PLAIN -> MenuText
            LessonRun.Tone.GOOD -> good
            LessonRun.Tone.GOLD -> gold
            LessonRun.Tone.DANGER -> danger
        }
        // Springs in, then drifts up.
        val grown = if (popup.age < 0.1f) 0.5f + 7 * popup.age else max(1f, 1.2f - (popup.age - 0.1f) * 2)
        scope.withTransform({
            translate(popup.x, popup.y - 16 * popup.share)
            scale(grown, grown, Offset.Zero)
        }) { label(popup.text, 0f, 0f, popup.size, color, ((1 - popup.share) * 2.5f).coerceIn(0f, 1f)) }
    }

    /** Words around ([x], [y]), with a white edge so they read over bars. */
    private fun label(words: String, x: Float, y: Float, size: Float, color: Color, alpha: Float = 1f, edge: Boolean = true) {
        val lines = words.split('\n')
        for ((i, line) in lines.withIndex()) word(line, x, y + (i - (lines.size - 1) / 2f) * size * 1.15f, size, color, alpha, edge)
    }

    private fun word(word: String, x: Float, y: Float, size: Float, color: Color, alpha: Float = 1f, edge: Boolean = false) = scope.drawIntoCanvas {
        text.draw(it.nativeCanvas, word, x, y, size, color.toArgb(), alpha, outline = if (edge) android.graphics.Color.WHITE else null, outlineWidth = 3.2f)
    }

    private fun picture(painter: Painter, x: Float, y: Float, side: Float, alpha: Float = 1f) = with(scope) {
        scale(side / iconSide, Offset(x, y)) { translate(x - iconSide / 2, y - iconSide / 2) { with(painter) { draw(Size(iconSide, iconSide), alpha) } } }
    }

    private companion object {
        const val LINE = 2.2f
        val good = Color(0xFF1F7A2E)
        val danger = Color(0xFFD92B3A)
        val gold = Color(0xFFA86A00)
        val yellow = Color(0xFFFFD21F)
        val orange = Color(0xFFFF9E14)
        val streaks = listOf(-7f to 12f, 0f to 20f, 7f to 12f)
    }
}
