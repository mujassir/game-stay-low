package com.mujassir.staylow.ui

import androidx.annotation.DrawableRes
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.animateIntAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.horizontalDrag
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.semantics.text
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.setProgress
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.R
import com.mujassir.staylow.game.Sprites
import java.text.NumberFormat
import kotlin.math.PI
import kotlin.math.roundToInt
import kotlinx.coroutines.delay
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.text.font.FontWeight

fun number(value: Int): String = NumberFormat.getIntegerInstance().format(value)
fun number(value: Long): String = NumberFormat.getIntegerInstance().format(value)

/** "1 gem", "3 gems". */
fun count(value: Int, one: String, many: String = one + "s"): String = "${number(value)} ${if (value == 1) one else many}"

/** "4:07". */
fun clock(seconds: Long): String = "%d:%02d".format(seconds / 60, seconds % 60)

/** The spring iOS calls (response, dampingFraction). */
fun <T> swing(response: Float, damping: Float) = spring<T>(damping, (2 * PI / response).let { (it * it).toFloat() })

val EaseInOut = CubicBezierEasing(0.42f, 0f, 0.58f, 1f)
val EaseOut = CubicBezierEasing(0f, 0f, 0.58f, 1f)

/** [shrinkTo]: how far one line may shrink to fit its space, as a share of its size. */
@Composable
fun Label(
    text: String,
    style: TextStyle,
    modifier: Modifier = Modifier,
    color: Color = ink.text,
    align: TextAlign = TextAlign.Center,
    lines: Int = Int.MAX_VALUE,
    shrinkTo: Float? = null,
    caps: Boolean = false,
) = BasicText(
    text = if (caps) text.uppercase() else text,
    // Read aloud as written: some screen readers spell out capitals.
    modifier = if (caps) modifier.clearAndSetSemantics { this.text = AnnotatedString(text) } else modifier,
    style = style.copy(color = color, textAlign = align),
    maxLines = if (shrinkTo != null) 1 else lines,
    softWrap = shrinkTo == null && lines > 1,
    overflow = if (shrinkTo != null) TextOverflow.Clip else TextOverflow.Ellipsis,
    autoSize = shrinkTo?.let { TextAutoSize.StepBased(style.fontSize * it, style.fontSize, style.fontSize * 0.04f) },
)

@Composable
fun Glyph(@DrawableRes icon: Int, size: Int, tint: Color, modifier: Modifier = Modifier, label: String? = null) =
    Image(painterResource(icon), label, modifier.size(size.dp), colorFilter = ColorFilter.tint(tint))

enum class Token { RING, GEM, MAGNET, SLOWDOWN, SHIELD, BALL }

/** A picture from the playfield, such as the ring or the gem. */
@Composable
fun Picture(token: Token, size: Int, modifier: Modifier = Modifier) {
    val bitmap = remember(token) {
        when (token) {
            Token.RING -> Sprites.ring
            Token.GEM -> Sprites.gem
            Token.MAGNET -> Sprites.magnet
            Token.SLOWDOWN -> Sprites.slowdown
            Token.SHIELD -> Sprites.shield
            Token.BALL -> Sprites.ball
        }.asImageBitmap()
    }
    Image(bitmap, null, modifier.size(size.dp))
}

/** A button's sound and feel, without a look. */
@Composable
fun Modifier.press(source: MutableInteractionSource, enabled: Boolean = true, role: Role = Role.Button, action: () -> Unit): Modifier {
    val game = LocalGame.current
    return clickable(source, indication = null, enabled = enabled, role = role) {
        game.ui()
        action()
    }
}

/** A raised arcade key: the face sinks into its lip while pressed. */
@Composable
fun RaisedKey(
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    fill: Color = ink.key,
    edge: Color = ink.keyEdge,
    radius: Int = 18,
    depth: Int = 5,
    enabled: Boolean = true,
    /** How visible it is while disabled. */
    dimmed: Float = 0.38f,
    outline: Color? = null,
    outlineWidth: Float = 3f,
    label: String? = null,
    content: @Composable BoxScope.() -> Unit,
) {
    val source = remember { MutableInteractionSource() }
    val pressed by source.collectIsPressedAsState()
    val sunk by animateFloatAsState(if (pressed && enabled) 1f else 0f, tween(80, easing = EaseOut), label = "key")
    val outlined = ink.isOutlined
    Box(
        modifier
            .graphicsLayer { alpha = if (enabled) 1f else dimmed }
            .press(source, enabled, action = onClick)
            .then(if (label != null) Modifier.semantics { contentDescription = label } else Modifier)
            .drawBehind {
                if (outlined) return@drawBehind menuBox(fill, edge, radius.toFloat(), depth.toFloat(), sunk = sunk, isKey = true)
                val lip = depth.dp.toPx()
                val face = Size(size.width, size.height - lip)
                val corner = CornerRadius(radius.dp.toPx().coerceAtMost(face.minDimension / 2))
                drawRoundRect(edge, Offset(0f, lip), face, corner)
                drawRoundRect(fill, Offset(0f, lip * sunk), face, corner)
                if (outline != null) {
                    val line = outlineWidth.dp.toPx()
                    drawRoundRect(
                        outline, Offset(line / 2, lip * sunk + line / 2), Size(face.width - line, face.height - line), corner,
                        style = Stroke(line),
                    )
                }
            }
            .padding(bottom = depth.dp)
            .graphicsLayer { translationY = depth.dp.toPx() * sunk },
        contentAlignment = Alignment.Center,
    ) {
        OnKey { if (label != null) Box(Modifier.clearAndSetSemantics {}, contentAlignment = Alignment.Center, content = content) else content() }
    }
}

@Composable
fun MenuButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    primary: Boolean = false,
    enabled: Boolean = true,
    /** Plain grey while disabled, instead of faded. */
    greysOut: Boolean = false,
    label: String? = null,
    trailing: (@Composable () -> Unit)? = null,
) = RaisedKey(
    onClick,
    modifier.fillMaxWidth().heightIn(min = 59.dp),
    fill = if (greysOut && !enabled) ink.keyOff else if (primary) ink.accent else ink.key,
    edge = if (primary && !(greysOut && !enabled)) ink.accentEdge else ink.keyEdge,
    enabled = enabled,
    dimmed = if (greysOut) 1f else 0.38f,
    label = label,
) {
    Row(
        Modifier.padding(horizontal = 12.dp, vertical = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Label(text, Type.display(if (ink.isOutlined && primary) 20 else 16), Modifier.weight(1f, fill = false), if (greysOut && !enabled) ink.mutedText else if (primary) ink.onAccent else ink.text, shrinkTo = 0.6f, caps = true)
        trailing?.invoke()
    }
}

/** An icon over a label. */
@Composable
fun GameTile(
    title: String,
    @DrawableRes icon: Int,
    tint: Color,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    height: Int = 92,
) = RaisedKey(onClick, modifier.fillMaxWidth().height((height + 5).dp)) {
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Glyph(icon, (height * 0.36).roundToInt(), tint)
        Label(title, Type.label(13), Modifier.padding(horizontal = 6.dp), shrinkTo = 0.7f, caps = true)
    }
}

@Composable
fun Badge(count: Int, modifier: Modifier = Modifier) {
    if (count <= 0) return
    Box(
        modifier.then(if (ink.isOutlined) Modifier.background(Color.White, CircleShape).padding(2.dp) else Modifier).widthIn(min = 22.dp).background(ink.badge, CircleShape).padding(horizontal = 6.dp, vertical = 3.dp).clearAndSetSemantics {},
        contentAlignment = Alignment.Center,
    ) { Label(number(count), Type.label(12), color = Color.White) }
}

/** The player's rings and gems. Each [ringsBump] or [gemsBump] makes a pill jump, as a reward lands in it. */
@Composable
fun BankPills(
    modifier: Modifier = Modifier,
    rings: Int = LocalGame.current.progress.rings,
    gems: Int = LocalGame.current.progress.gems,
    ringsBump: Int = 0,
    gemsBump: Int = 0,
    ringsModifier: Modifier = Modifier,
    gemsModifier: Modifier = Modifier,
) = Row(modifier, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
    BankPill(Token.RING, 18, rings, if (ink.isOutlined) ink.text else ink.gold, "Rings", ringsBump, ringsModifier)
    BankPill(Token.GEM, 19, gems, if (ink.isOutlined) ink.text else ink.gem, "Gems", gemsBump, gemsModifier)
}

@Composable
private fun BankPill(token: Token, icon: Int, amount: Int, tint: Color, name: String, bump: Int, modifier: Modifier) {
    val scale = remember { Animatable(1f) }
    LaunchedEffect(bump) {
        if (bump == 0) return@LaunchedEffect
        scale.animateTo(1.16f, tween(70))
        scale.animateTo(1f, tween(220))
    }
    val shown by animateIntAsState(amount, tween(250), label = "bank")
    Row(
        modifier
            .graphicsLayer { scaleX = scale.value; scaleY = scale.value }
            .then(if (ink.isOutlined) Modifier.menuPill(ink.pill, ink.rim) else Modifier.background(ink.pill, CircleShape))
            .heightIn(min = 36.dp)
            .padding(horizontal = if (ink.isOutlined) 11.dp else 14.dp)
            .clearAndSetSemantics { contentDescription = "$name ${number(amount)}" },
        horizontalArrangement = Arrangement.spacedBy(7.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Picture(token, icon)
        Label(number(shown), Type.label(16), color = tint)
    }
}

/** The map's background: a soft violet glow near the top. */
fun Modifier.backdrop(): Modifier = drawBehind {
    drawRect(Ink.canvas)
    drawRect(
        Brush.radialGradient(
            0.03f to Ink.glow.copy(alpha = 0.4f), 1f to Ink.glow.copy(alpha = 0f),
            center = Offset(size.width / 2, size.height * 0.26f), radius = 360.dp.toPx(),
        ),
    )
}

@Composable
fun GameTitle(text: String, modifier: Modifier = Modifier, size: Int = 30, color: Color = ink.text, tint: TitleTint = TitleTint.BLUE) =
    if (ink.isOutlined) RaisedTitle(text, size, tint, modifier) else Label(text, Type.display(size), modifier.semantics { heading() }, color, shrinkTo = 0.6f, caps = true)

@Composable
fun IconKey(@DrawableRes icon: Int, label: String, onClick: () -> Unit, modifier: Modifier = Modifier, width: Int = 48, height: Int = 48) =
    RaisedKey(onClick, modifier.size(width.dp, height.dp), radius = if (ink.isOutlined) 15 else 12, depth = 4, label = label) { Glyph(icon, 24, ink.text) }

/** Back and [corner] at the top, with the title below. */
@Composable
fun PageHeader(
    title: String, onBack: () -> Unit, modifier: Modifier = Modifier, backLabel: String = "Back", tint: TitleTint = TitleTint.BLUE,
    corner: (@Composable () -> Unit)? = null,
    middle: (@Composable () -> Unit)? = null,
) = Column(modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
    Box(Modifier.fillMaxWidth(), Alignment.Center) {
        Row(Modifier.fillMaxWidth().heightIn(min = 48.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) {
            IconKey(R.drawable.ic_chevron_left, backLabel, onBack)
            corner?.invoke()
        }
        if (middle != null) Box(Modifier.padding(horizontal = 58.dp)) { middle() }
    }
    GameTitle(title, size = 34, tint = tint)
}

/** A tab or option. */
@Composable
fun GameChip(
    text: String,
    selected: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    height: Int = 44,
    size: Int = 14,
    enabled: Boolean = true,
    label: String? = null,
    note: String? = null,
    /** Its face and lip while selected, when not yellow. */
    picked: Color? = null,
    pickedEdge: Color? = null,
) {
    val source = remember { MutableInteractionSource() }
    val on by animateFloatAsState(if (selected) 1f else 0f, tween(150, easing = EaseOut), label = "chip")
    val colors = ink
    val chosen = if (!selected) null else if (picked != null) Color.White else ink.onAccent
    Box(
        modifier
            .heightIn(min = height.dp)
            .alpha(if (enabled) 1f else 0.4f)
            .press(source, enabled, action = onClick)
            .semantics {
                this.selected = selected
                if (label != null) contentDescription = label
            }
            .drawBehind {
                if (colors.isOutlined) return@drawBehind menuBox(lerp(colors.key, picked ?: colors.accent, on), lerp(colors.keyEdge, pickedEdge ?: colors.accentEdge, on), 14f, 4f, isKey = true)
                val lip = 3.dp.toPx()
                val face = Size(this.size.width, this.size.height - lip)
                val corner = CornerRadius(12.dp.toPx())
                drawRoundRect(lerp(colors.keyEdge, colors.accentEdge, on), Offset(0f, lip), face, corner)
                drawRoundRect(lerp(colors.key, colors.accent, on), Offset.Zero, face, corner)
                val line = 1.5.dp.toPx()
                drawRoundRect(
                    colors.keyEdge.copy(alpha = 1 - on), Offset(line / 2, line / 2), Size(face.width - line, face.height - line), corner,
                    style = Stroke(line),
                )
            }
            .padding(bottom = 3.dp)
            .padding(horizontal = 6.dp, vertical = 6.dp),
        contentAlignment = Alignment.Center,
    ) {
        Column(if (label != null) Modifier.clearAndSetSemantics {} else Modifier, horizontalAlignment = Alignment.CenterHorizontally) {
            Label(text, Type.label(size), color = chosen ?: MenuText.takeIf { ink.isOutlined } ?: ink.text, shrinkTo = 0.65f, caps = !ink.isOutlined)
            if (note != null) Label(note, Type.text(12, FontWeight.SemiBold), color = chosen ?: MenuDay.softText.takeIf { ink.isOutlined } ?: ink.softText, shrinkTo = 0.7f)
        }
    }
}

/** Equal chips in a row. */
@Composable
fun <T> Chips(
    choices: List<T>,
    selected: T,
    onSelect: (T) -> Unit,
    modifier: Modifier = Modifier,
    height: Int = 44,
    size: Int = 14,
    spokenAs: ((T) -> String)? = null,
    text: (T) -> String,
) = Row(modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
    for (choice in choices) {
        GameChip(text(choice), choice == selected, { onSelect(choice) }, Modifier.weight(1f), height, size, label = spokenAs?.invoke(choice))
    }
}

@Composable
fun GameCard(
    modifier: Modifier = Modifier,
    radius: Int = 18,
    outline: Color = Color.Transparent,
    padding: PaddingValues = PaddingValues(14.dp),
    spacing: Int = 10,
    align: Alignment.Horizontal = Alignment.Start,
    content: @Composable ColumnScope.() -> Unit,
) = Column(
    modifier
        .fillMaxWidth()
        .then(
            if (ink.isOutlined) Modifier.menuBox(ink.card, ink.cardEdge, radius + 4, shine = 0f, rim = ink.rim).padding(bottom = 5.dp)
            else Modifier.background(ink.key, RoundedCornerShape(radius.dp)).border(2.dp, outline, RoundedCornerShape(radius.dp)),
        )
        .padding(padding),
    verticalArrangement = Arrangement.spacedBy(spacing.dp),
    horizontalAlignment = align,
    content = content,
)

@Composable
fun GameProgressBar(share: Float, color: Color, modifier: Modifier = Modifier, height: Int = 10) = if (ink.isOutlined) BallTrack(share, modifier) else Box(
    modifier.height(height.dp).clip(CircleShape).background(ink.divider).clearAndSetSemantics {},
) { Box(Modifier.fillMaxHeight().fillMaxWidth(share.coerceIn(0f, 1f)).background(color, CircleShape)) }

@Composable
fun StatTile(title: String, value: String, modifier: Modifier = Modifier, color: Color = ink.text) = Column(
    modifier
        .heightIn(min = 68.dp)
        .background(ink.well, RoundedCornerShape(14.dp))
        .padding(horizontal = 6.dp, vertical = 10.dp)
        .clearAndSetSemantics { contentDescription = "$title $value" },
    horizontalAlignment = Alignment.CenterHorizontally,
    verticalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterVertically),
) {
    Label(title, Type.label(15), color = ink.mutedText, shrinkTo = 0.7f, caps = true)
    Label(value, Type.display(22), color = color, shrinkTo = 0.5f)
}

@Composable
fun Switch(on: Boolean, modifier: Modifier = Modifier) {
    if (ink.isOutlined) return BallSwitch(on, modifier)
    val position by animateFloatAsState(if (on) 1f else 0f, tween(150), label = "switch")
    Box(
        modifier.size(51.dp, 31.dp).drawBehind {
            drawRoundRect(lerp(Ink.keyEdge, Ink.controlTint, position), cornerRadius = CornerRadius(size.height))
            val radius = size.height / 2 - 2.dp.toPx()
            val start = size.height / 2
            drawCircle(Color.White, radius, Offset(start + (size.width - size.height) * position, start))
        },
    )
}

/** The whole row switches. */
@Composable
fun ToggleRow(title: String, on: Boolean, onChange: (Boolean) -> Unit, modifier: Modifier = Modifier) {
    val source = remember { MutableInteractionSource() }
    Row(
        modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .press(source, role = Role.Switch) { onChange(!on) }
            .semantics { stateDescription = if (on) "On" else "Off" }
            .padding(horizontal = 4.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween,
    ) {
        Label(title, Type.label(if (ink.isOutlined) 16 else 14), Modifier.weight(1f), align = TextAlign.Start, caps = !ink.isOutlined)
        Switch(on)
    }
}

/** A volume slider in 20 steps up to [max]. [onRelease] plays a sample. */
@Composable
fun VolumeRow(title: String, value: Float, onChange: (Float) -> Unit, modifier: Modifier = Modifier, max: Float = 1f, onRelease: () -> Unit = {}) {
    val change by rememberUpdatedState(onChange)
    val released by rememberUpdatedState(onRelease)
    fun stepped(share: Float) = (share.coerceIn(0f, 1f) * 20).roundToInt() / 20f * max
    Column(
        modifier.fillMaxWidth().padding(horizontal = 4.dp).clearAndSetSemantics {
            contentDescription = title
            stateDescription = "${(value * 100).roundToInt()}%"
            progressBarRangeInfo = ProgressBarRangeInfo(value, 0f..max, 19)
            setProgress {
                change(stepped(it / max))
                released()
                true
            }
        },
    ) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            Label(title, Type.label(12), caps = !ink.isOutlined)
            Label("${(value * 100).roundToInt()}%", Type.label(12))
        }
        Box(
            Modifier
                .fillMaxWidth()
                .height(44.dp)
                .pointerInput(Unit) {
                    val knob = 14.dp.toPx()
                    fun share(x: Float) = (x - knob) / (size.width - 2 * knob)
                    awaitEachGesture {
                        val down = awaitFirstDown()
                        down.consume()
                        change(stepped(share(down.position.x)))
                        horizontalDrag(down.id) {
                            it.consume()
                            change(stepped(share(it.position.x)))
                        }
                        released()
                    }
                }
                .padding(bottom = 9.dp),
            contentAlignment = Alignment.BottomStart,
        ) { BallTrack(value / max, Modifier.fillMaxWidth(), 25, 12) }
    }
}

/** End-of-run buttons wait a second, so a steering thumb can't press one by accident. */
@Composable
fun TouchGuard(modifier: Modifier = Modifier, spacing: Int = 12, onUnlock: () -> Unit = {}, content: @Composable ColumnScope.() -> Unit) {
    var open by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        delay(1_000)
        open = true
        onUnlock()
    }
    val alpha by animateFloatAsState(if (open) 1f else 0.35f, tween(200), label = "guard")
    Box(modifier.graphicsLayer { this.alpha = alpha }) {
        Column(verticalArrangement = Arrangement.spacedBy(spacing.dp), horizontalAlignment = Alignment.CenterHorizontally, content = content)
        if (!open) {
            Box(Modifier.matchParentSize().blockTouches())
        }
    }
}

/** Grows and fades in once [shown], [order] steps after the first. */
@Composable
fun PopIn(shown: Boolean, order: Int = 0, modifier: Modifier = Modifier, content: @Composable BoxScope.() -> Unit) {
    val still = LocalGame.current.reduceMotion
    val progress = remember { Animatable(0f) }
    LaunchedEffect(shown) {
        if (!shown) return@LaunchedEffect
        if (still) progress.animateTo(1f, tween(250)) else {
            delay(order * 80L)
            progress.animateTo(1f, swing(0.4f, 0.65f))
        }
    }
    Box(
        modifier.graphicsLayer {
            val p = progress.value
            alpha = p.coerceIn(0f, 1f)
            if (!still) {
                scaleX = 0.8f + 0.2f * p
                scaleY = scaleX
                translationY = 24.dp.toPx() * (1 - p)
            }
        },
        contentAlignment = Alignment.Center,
        content = content,
    )
}

/** The raised card behind Pause, Game Over and the like. */
@Composable
fun Panel(
    modifier: Modifier = Modifier,
    stroke: Color = ink.keyEdge,
    padding: PaddingValues = PaddingValues(horizontal = 22.dp, vertical = 28.dp),
    spacing: Int = 16,
    scrolls: Boolean = false,
    content: @Composable ColumnScope.() -> Unit,
) = Column(
    modifier
        .fillMaxWidth()
        .shadow(20.dp, RoundedCornerShape(24.dp), ambientColor = Color.Black.copy(alpha = 0.3f), spotColor = Color.Black.copy(alpha = 0.3f))
        .then(
            if (ink.isOutlined) Modifier.menuBox(ink.card, if (stroke == ink.gameOverStroke) Color(0xFFD8323C) else ink.cardEdge, 26, 6, 0f, rim = ink.rim).padding(bottom = 6.dp)
            else Modifier.background(ink.canvas, RoundedCornerShape(24.dp)).border(2.dp, stroke, RoundedCornerShape(24.dp)),
        )
        .then(if (scrolls) Modifier.verticalScroll(rememberScrollState()) else Modifier)
        .padding(padding),
    verticalArrangement = Arrangement.spacedBy(spacing.dp),
    horizontalAlignment = Alignment.CenterHorizontally,
    content = content,
)

/** Dims everything behind a sheet or dialog. Tapping it calls [onTap]; null ignores taps. */
@Composable
fun Dim(alpha: Float, onTap: (() -> Unit)?, modifier: Modifier = Modifier) = Box(
    modifier
        .fillMaxSize()
        .background(Color.Black.copy(alpha = alpha))
        .pointerInput(onTap) { detectTapGestures { onTap?.invoke() } },
)

@Composable
fun Stars(earned: Int, size: Int, modifier: Modifier = Modifier, spacing: Int = 4) =
    Row(modifier.clearAndSetSemantics {}, horizontalArrangement = Arrangement.spacedBy(spacing.dp)) {
        for (i in 1..3) StarMark(i <= earned, size)
    }

@Composable
fun StarMark(earned: Boolean, size: Int, modifier: Modifier = Modifier) =
    if (ink.isOutlined) MenuIcon(if (earned) R.drawable.ic_menu_star else R.drawable.ic_menu_star_off, size, modifier) else Glyph(
    if (earned) R.drawable.ic_star else R.drawable.ic_star_outline, size, if (earned) StarGold else ink.keyEdge, modifier,
)

val StarGold = Color(1f, .74f, .05f)

/** A small text button. */
@Composable
fun TextLink(text: String, onClick: () -> Unit, modifier: Modifier = Modifier, color: Color = ink.softText, @DrawableRes icon: Int? = null) {
    val source = remember { MutableInteractionSource() }
    Row(
        modifier.heightIn(min = 44.dp).press(source, action = onClick).padding(horizontal = 12.dp),
        horizontalArrangement = Arrangement.spacedBy(4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Label(text, Type.label(14), color = color)
        if (icon != null) Glyph(icon, 18, color)
    }
}

/** A question with a confirm and a cancel button, over everything. */
@Composable
fun Question(title: String, text: String, confirm: String, onConfirm: () -> Unit, onCancel: () -> Unit) =
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        Dim(0.5f, onCancel)
        Panel(Modifier.padding(horizontal = 28.dp).widthIn(max = 360.dp), padding = PaddingValues(22.dp), spacing = 14) {
            Label(title, Type.label(20), Modifier.semantics { heading() })
            Label(text, Type.text(15), color = ink.softText)
            MenuButton(confirm, onConfirm, primary = true)
            MenuButton("Cancel", onCancel)
        }
    }

/** Swallows every touch, so nothing underneath feels it. */
/** Takes every touch. Only for a cover on top: a button inside would lose its tap as soon as the finger moved. */
fun Modifier.blockTouches(): Modifier = pointerInput(Unit) {
    awaitPointerEventScope { while (true) awaitPointerEvent().changes.forEach { it.consume() } }
}

/** Keeps taps from reaching what's underneath, while everything inside still scrolls and works. */
fun Modifier.blockTaps(): Modifier = pointerInput(Unit) { detectTapGestures { } }
