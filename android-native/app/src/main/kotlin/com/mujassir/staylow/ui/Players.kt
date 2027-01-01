package com.mujassir.staylow.ui

import android.graphics.BitmapFactory
import android.util.LruCache
import androidx.annotation.DrawableRes
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.R
import com.mujassir.staylow.game.Sprites
import com.mujassir.staylow.net.PlayerName
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * What players choose for their profile: a white symbol on [color], or without one a picture.
 * The relay keeps only the [id], and iPhones share them: never change or reuse one.
 */
class Avatar(val id: String, val name: String, @DrawableRes val art: Int, val color: Color? = null) {
    class Group(val title: String, val avatars: List<Avatar>)

    companion object {
        private val toys = listOf(
            // Boys
            Avatar("toyhero", "Hero", R.drawable.toyhero),
            Avatar("toycapboy", "Cap boy", R.drawable.toycapboy),
            Avatar("toytieboy", "Boy with a tie", R.drawable.toytieboy),
            // Girls
            Avatar("toygamergirl", "Gamer girl", R.drawable.toygamergirl),
            Avatar("toycasualgirl", "Casual girl", R.drawable.toycasualgirl),
            Avatar("toyschoolgirl", "School girl", R.drawable.toyschoolgirl),
            Avatar("toyastronaut", "Astronaut girl", R.drawable.toyastronaut),
            Avatar("toyprincess", "Princess", R.drawable.toyprincess),
            // Men
            Avatar("toysuitman", "Man in a suit", R.drawable.toysuitman),
            Avatar("toycoolguy", "Cool guy", R.drawable.toycoolguy),
            Avatar("toyghutra", "Man in a ghutra", R.drawable.toyghutra),
            Avatar("toychef", "Chef", R.drawable.toychef),
            Avatar("toyfootballer", "Footballer", R.drawable.toyfootballer),
            Avatar("toygrandpa", "Grandpa", R.drawable.toygrandpa),
            // Women
            Avatar("toysuitwoman", "Woman in a suit", R.drawable.toysuitwoman),
            Avatar("toyhijab", "Woman in hijab", R.drawable.toyhijab),
            Avatar("toydoctor", "Doctor", R.drawable.toydoctor),
            Avatar("toygrandma", "Grandma", R.drawable.toygrandma),
            // Heroes and legends
            Avatar("toysuperhero", "Superhero", R.drawable.toysuperhero),
            Avatar("toyninja", "Ninja", R.drawable.toyninja),
            Avatar("toyknight", "Knight", R.drawable.toyknight),
            Avatar("toyviking", "Viking", R.drawable.toyviking),
            Avatar("toypirate", "Pirate", R.drawable.toypirate),
            Avatar("toyking", "King", R.drawable.toyking),
            Avatar("toywitch", "Witch", R.drawable.toywitch),
            // Robots, aliens and bosses
            Avatar("toyrobot", "Robot", R.drawable.toyrobot),
            Avatar("toyalien", "Alien", R.drawable.toyalien),
            Avatar("toyskull", "Skull boss", R.drawable.toyskull),
            Avatar("toyicequeen", "Ice queen boss", R.drawable.toyicequeen),
        )

        /** Out of the picker, still drawn for players who have them. */
        private val retired = listOf(
            Avatar("toycasualboy", "Casual boy", R.drawable.toycasualboy),
            Avatar("toywarrior", "Warrior girl", R.drawable.toywarrior),
            Avatar("toydemon", "Demon boss", R.drawable.toydemon),
        )

        private val flat = listOf(
            Avatar("flatman", "Man", R.drawable.flatman),
            Avatar("flatbeard", "Bearded man", R.drawable.flatbeard),
            Avatar("flatcap", "Man in a cap", R.drawable.flatcap),
            Avatar("flatglasses", "Man in glasses", R.drawable.flatglasses),
            Avatar("flatwoman", "Woman", R.drawable.flatwoman),
            Avatar("flatcurly", "Woman with curly hair", R.drawable.flatcurly),
            Avatar("flathijab", "Woman in hijab", R.drawable.flathijab),
            Avatar("flatgrandpa", "Grandpa", R.drawable.flatgrandpa),
            Avatar("flatboy", "Boy", R.drawable.flatboy),
            Avatar("flatgirl", "Girl", R.drawable.flatgirl),
            Avatar("flatgamer", "Gamer boy", R.drawable.flatgamer),
            Avatar("flatbow", "Girl with a bow", R.drawable.flatbow),
            Avatar("flatskater", "Skater boy", R.drawable.flatskater),
            Avatar("flatredglasses", "Girl in glasses", R.drawable.flatredglasses),
            Avatar("flatbaby", "Baby", R.drawable.flatbaby),
            Avatar("flatdino", "Dino kid", R.drawable.flatdino),
            Avatar("flatninja", "Ninja", R.drawable.flatninja),
            Avatar("flatpirate", "Pirate", R.drawable.flatpirate),
            Avatar("flatknight", "Knight", R.drawable.flatknight),
            Avatar("flatwizard", "Wizard", R.drawable.flatwizard),
            Avatar("flatastronaut", "Astronaut", R.drawable.flatastronaut),
            Avatar("flatking", "King", R.drawable.flatking),
            Avatar("flatqueen", "Queen", R.drawable.flatqueen),
            Avatar("flatrobot", "Robot", R.drawable.flatrobot),
            Avatar("flathorned", "Horned boss", R.drawable.flathorned),
            Avatar("flatsaw", "Saw boss", R.drawable.flatsaw),
            Avatar("flatice", "Ice boss", R.drawable.flatice),
            Avatar("flatlava", "Lava boss", R.drawable.flatlava),
            Avatar("flatcyclops", "One-eyed boss", R.drawable.flatcyclops),
            Avatar("flatalien", "Alien boss", R.drawable.flatalien),
            Avatar("flatskull", "Skull boss", R.drawable.flatskull),
            Avatar("flatladyboss", "Lady boss", R.drawable.flatladyboss),
        )

        private val objects = listOf(
            Avatar("cat", "Cat", R.drawable.ic_avatar_cat, Color(.93f, .45f, .13f)),
            Avatar("dog", "Dog", R.drawable.ic_avatar_dog, Color(.55f, .36f, .20f)),
            Avatar("hare", "Hare", R.drawable.ic_cruelty_free, Color(.85f, .27f, .55f)),
            Avatar("tortoise", "Tortoise", R.drawable.ic_avatar_tortoise, Color(.16f, .56f, .29f)),
            Avatar("bird", "Bird", R.drawable.ic_raven, Color(.10f, .51f, .86f)),
            Avatar("fish", "Fish", R.drawable.ic_avatar_fish, Color(.04f, .55f, .60f)),
            Avatar("lizard", "Lizard", R.drawable.ic_avatar_lizard, Color(.37f, .55f, .06f)),
            Avatar("ladybug", "Ladybug", R.drawable.ic_bug_report, Color(.84f, .16f, .20f)),
            Avatar("bear", "Bear", R.drawable.ic_avatar_bear, Color(.68f, .42f, .10f)),
            Avatar("paw", "Paw", R.drawable.ic_pets, Color(.40f, .33f, .78f)),
            Avatar("bolt", "Bolt", R.drawable.ic_bolt, Color(.80f, .53f, 0f)),
            Avatar("flame", "Flame", R.drawable.ic_local_fire_department, Color(.90f, .30f, .08f)),
            Avatar("star", "Star", R.drawable.ic_star, Color(.55f, .20f, .85f)),
            Avatar("crown", "Crown", R.drawable.ic_crown, Color(.72f, .47f, 0f)),
            Avatar("moon", "Moon", R.drawable.ic_bedtime, Color(.20f, .22f, .55f)),
            Avatar("leaf", "Leaf", R.drawable.ic_eco, Color(.13f, .60f, .43f)),
        )

        /** As the picker shows them, top to bottom. */
        val groups = listOf(Group("3D", toys), Group("2D", flat), Group("Objects", objects))
        val all = groups.flatMap { it.avatars } + retired
        private val byId = all.associateBy { it.id }

        /** Null when there is none, or this version of the app doesn't know it. */
        fun known(id: String?) = byId[id]
    }
}

/** The last pictures shown, so a list doesn't load them again. */
private val loaded = LruCache<Int, ImageBitmap>(24)

/** Null until it's there: the picker shows 62, too many to read at once on the main thread. */
@Composable
private fun picture(@DrawableRes id: Int): ImageBitmap? {
    val resources = LocalResources.current
    return produceState(loaded[id], id) {
        value = loaded[id] ?: withContext(Dispatchers.IO) {
            // Mipmaps keep it smooth at 24 dp.
            BitmapFactory.decodeResource(resources, id)?.apply { setHasMipMap(true) }?.asImageBitmap()
        }?.also { loaded.put(id, it) }
    }.value
}

/** The chosen picture, or the name's first letter. [photo] is the player's own, on their own phone: shown instead. */
@Composable
fun AvatarView(avatar: String?, name: String, size: Int, modifier: Modifier = Modifier, isOnline: Boolean = false, photo: ImageBitmap? = null) = Box(modifier) {
    if (photo != null) Image(photo, null, Modifier.size(size.dp).clip(CircleShape)) else Picture(avatar, name, size)
    if (isOnline) {
        Box(Modifier.align(Alignment.BottomEnd).offset(2.dp, 2.dp).background(Color.White, CircleShape).padding(2.dp).size((size * 0.27f).coerceAtLeast(11f).dp).background(onlineGreen, CircleShape))
    }
}

/** Says what the green dot shows. */
fun Modifier.online(isOnline: Boolean) = if (isOnline) semantics { stateDescription = "Online" } else this

private val onlineGreen = Color(.13f, .77f, .29f)

@Composable
private fun Picture(avatar: String?, name: String, size: Int) {
    val found = Avatar.known(avatar)
    Box(
        Modifier.size(size.dp).background(if (found == null) (if (ink.isOutlined) ink.track else ink.gem) else found.color ?: Color.Black.copy(alpha = .08f), CircleShape).clearAndSetSemantics {}, contentAlignment = Alignment.Center,
    ) {
        if (found != null && found.color == null) {
            picture(found.art)?.let { Image(it, null, Modifier.fillMaxSize().clip(CircleShape)) }
        } else if (found != null) {
            Glyph(found.art, (size * 0.58f).toInt(), Color.White)
        } else {
            val letter = name.trim().let { if (it.isEmpty()) "?" else it.substring(0, it.offsetByCodePoints(0, 1)) }
            Label(letter, Type.label((size * 0.44f).toInt()), color = if (ink.isOutlined) ink.text else Color.White, caps = true)
        }
    }
}

internal val ownBall = Color(1f, .55f, .12f)

/** A player's ball in the match's colours. [place] counts from 0, the captain; the player's own ball is orange. */
@Composable
fun PlayerBall(place: Int, isMe: Boolean = false, size: Int = 12, number: Int? = null) {
    val color = if (isMe) ownBall else Color(Sprites.playerColors[place.mod(Sprites.playerColors.size)])
    Box(
        Modifier.size(size.dp).clearAndSetSemantics {}.drawBehind {
            drawCircle(color)
            if (number != null || size > 20) {
                drawCircle(Brush.radialGradient(listOf(Color.White.copy(alpha = 0.45f), Color.Transparent), Offset(this.size.width * .32f, this.size.height * .28f), this.size.width * .55f))
                drawCircle(Color.Black.copy(alpha = 0.18f), (this.size.width - 1.dp.toPx()) / 2, style = Stroke(1.dp.toPx()))
            }
        },
        contentAlignment = Alignment.Center,
    ) { if (number != null) Label("$number", Type.label(size / 2), color = Color.White) }
}

@Composable
fun Spinner(modifier: Modifier = Modifier, size: Int = 20) {
    val turn by rememberInfiniteTransition(label = "spinner").animateFloat(0f, 360f, infiniteRepeatable(tween(900, easing = LinearEasing)), label = "spinner")
    val color = ink.mutedText
    Box(
        modifier.size(size.dp).drawBehind {
            val line = 2.5.dp.toPx()
            drawArc(
                color, turn, 260f, false, Offset(line / 2, line / 2), androidx.compose.ui.geometry.Size(this.size.width - line, this.size.height - line),
                style = Stroke(line, cap = StrokeCap.Round),
            )
        },
    )
}

/** A smaller key with an icon. */
@Composable
fun SmallKey(text: String, onClick: () -> Unit, modifier: Modifier = Modifier, @DrawableRes icon: Int? = null, primary: Boolean = false, enabled: Boolean = true, label: String? = null) =
    RaisedKey(
        onClick, modifier.heightIn(min = 48.dp), if (primary) ink.accent else ink.key, if (primary) ink.accentEdge else ink.keyEdge,
        radius = 12, depth = 4, enabled = enabled, outline = if (primary) null else ink.keyEdge, outlineWidth = 1.5f, label = label,
    ) {
        val color = if (primary) ink.onAccent else ink.text
        Row(Modifier.padding(horizontal = 10.dp, vertical = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            if (icon != null) Glyph(icon, 20, color)
            Label(text, Type.label(14), Modifier.weight(1f, fill = false), color, shrinkTo = 0.7f, caps = true)
        }
    }

/** A button inside a row. */
@Composable
fun Pill(text: String, onClick: () -> Unit, primary: Boolean = true, enabled: Boolean = true, label: String? = null) {
    val source = remember { MutableInteractionSource() }
    // Taller than it looks, so a thumb finds it.
    Box(
        Modifier.heightIn(min = 44.dp).alpha(if (enabled) 1f else 0.5f).press(source, enabled, action = onClick)
            .then(if (label != null) Modifier.semantics { contentDescription = label } else Modifier),
        contentAlignment = Alignment.Center,
    ) {
        Label(
            text, Type.label(13),
            Modifier.background(if (primary) ink.accent else ink.divider, CircleShape).padding(horizontal = 12.dp, vertical = 8.dp),
            if (primary) ink.onAccent else ink.text, lines = 1, caps = true,
        )
    }
}

/** An icon that acts, with no key around it. */
@Composable
fun IconTap(@DrawableRes icon: Int, label: String, onClick: () -> Unit, modifier: Modifier = Modifier, tint: Color = ink.text, enabled: Boolean = true) {
    val source = remember { MutableInteractionSource() }
    Box(
        modifier.size(40.dp, 44.dp).alpha(if (enabled) 1f else 0.4f).press(source, enabled, action = onClick).semantics { contentDescription = label },
        contentAlignment = Alignment.Center,
    ) { Glyph(icon, 22, tint) }
}

/** How things stand, at the end of a row. */
@Composable
fun Tag(text: String, color: Color = ink.mutedText, modifier: Modifier = Modifier) = Label(text, Type.label(12), modifier, color, TextAlign.End, lines = 1, caps = true)

@Composable
fun Rule() = Spacer(Modifier.fillMaxWidth().height(1.dp).background(ink.divider))

/** One line of typing. */
@Composable
fun GameField(
    value: String,
    onChange: (String) -> Unit,
    label: String,
    modifier: Modifier = Modifier,
    hint: String = "",
    capitals: KeyboardCapitalization = KeyboardCapitalization.Words,
    action: ImeAction = ImeAction.Done,
    onAction: () -> Unit = {},
) {
    val focus = LocalFocusManager.current
    // The caret starts behind what's there already, also when a tap beside it starts the typing.
    var typed by remember { mutableStateOf(TextFieldValue(value, TextRange(value.length))) }
    BasicTextField(
        typed.copy(text = value),
        {
            typed = it
            if (it.text != value) onChange(it.text)
        },
        modifier.fillMaxWidth().heightIn(min = 44.dp).semantics { contentDescription = label },
        textStyle = Type.text(17, FontWeight.SemiBold).copy(color = ink.text),
        singleLine = true,
        cursorBrush = SolidColor(ink.cursor),
        keyboardOptions = KeyboardOptions(capitalization = capitals, autoCorrectEnabled = false, imeAction = action),
        keyboardActions = KeyboardActions(onAny = {
            focus.clearFocus()
            onAction()
        }),
        decorationBox = { field ->
            Box(contentAlignment = Alignment.CenterStart) {
                if (value.isEmpty()) Label(hint, Type.text(17, FontWeight.SemiBold), Modifier.clearAndSetSemantics {}, ink.mutedText, TextAlign.Start, lines = 1)
                field()
            }
        },
    )
}

/** A name to type, under its title. A tap anywhere here starts typing, not only one on the letters. */
@Composable
fun NameField(name: String, onChange: (String) -> Unit) {
    val focus = remember { FocusRequester() }
    Column(Modifier.fillMaxWidth().pointerInput(Unit) { detectTapGestures { focus.requestFocus() } }) {
        Tag("Name")
        GameField(name, { onChange(PlayerName.cut(it)) }, "Name", Modifier.focusRequester(focus), hint = "Your name")
    }
}

/** A game code as it is typed. The caret stays behind a dash that was added. */
@Composable
fun CodeField(code: String, onChange: (String) -> Unit, onAction: () -> Unit) {
    val focus = LocalFocusManager.current
    var selection by remember { mutableStateOf(TextRange(code.length)) }
    val style = Type.label(28).copy(color = ink.text, textAlign = TextAlign.Center)
    BasicTextField(
        TextFieldValue(code, selection),
        {
            if (it.text != code) {
                onChange(it.text)
                selection = TextRange(Int.MAX_VALUE)
            } else {
                selection = it.selection
            }
        },
        Modifier.fillMaxWidth().heightIn(min = 60.dp).clip(androidx.compose.foundation.shape.RoundedCornerShape(14.dp)).background(ink.well).semantics { contentDescription = "Code" },
        textStyle = style,
        singleLine = true,
        cursorBrush = SolidColor(ink.cursor),
        keyboardOptions = KeyboardOptions(KeyboardCapitalization.Characters, autoCorrectEnabled = false, keyboardType = KeyboardType.Ascii, imeAction = ImeAction.Go),
        keyboardActions = KeyboardActions(onAny = {
            focus.clearFocus()
            onAction()
        }),
        decorationBox = { field ->
            Box(contentAlignment = Alignment.Center) {
                if (code.isEmpty()) Label("UYU-234", style, Modifier.clearAndSetSemantics {}, ink.mutedText.copy(alpha = 0.45f), lines = 1)
                field()
            }
        },
    )
}

/** The field on its own white card, inside a sheet. */
@Composable
fun BoxedField(value: String, onChange: (String) -> Unit, label: String, hint: String = "", capitals: KeyboardCapitalization = KeyboardCapitalization.Words, onAction: () -> Unit = {}) =
    Box(Modifier.fillMaxWidth().clip(androidx.compose.foundation.shape.RoundedCornerShape(12.dp)).background(ink.well).padding(horizontal = 14.dp)) {
        GameField(value, onChange, label, hint = hint, capitals = capitals, onAction = onAction)
    }

/** "2nd". */
fun ordinal(place: Int): String = "$place" + when {
    place % 100 in 11..13 -> "th"
    place % 10 == 1 -> "st"
    place % 10 == 2 -> "nd"
    place % 10 == 3 -> "rd"
    else -> "th"
}
