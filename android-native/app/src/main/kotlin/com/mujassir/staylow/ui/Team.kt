package com.mujassir.staylow.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredHeight
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.key
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.R
import com.mujassir.staylow.SafetyPerson
import com.mujassir.staylow.Sheet
import com.mujassir.staylow.Together
import com.mujassir.staylow.engine.MatchMode
import com.mujassir.staylow.engine.MatchPlayer
import com.mujassir.staylow.engine.MatchRules
import com.mujassir.staylow.engine.ModeGroup
import com.mujassir.staylow.net.MatchPhase
import com.mujassir.staylow.net.MatchState
import com.mujassir.staylow.net.Relation

// A team's game and players, for Arcade and Play Nearby.

val ModeGroup.icon: Int
    get() = when (this) {
        ModeGroup.SURVIVE -> R.drawable.ic_shield
        ModeGroup.SPRINT -> R.drawable.ic_timer
        ModeGroup.TEAM -> R.drawable.ic_group
    }

/** The team's game. The leader taps it to change it. */
@Composable
fun TeamGameRow(match: MatchState, onChange: () -> Unit) {
    val note = if (match.canPickGame) null else if (match.isHost) "You can change the game once the match is over." else "${match.hostName} picks the game."
    val content = @Composable {
        Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 10.dp), horizontalArrangement = Arrangement.spacedBy(11.dp), verticalAlignment = Alignment.CenterVertically) {
            Glyph(match.mode.group.icon, 24, ink.accentInk)
            Column(Modifier.weight(1f)) {
                Label(match.mode.title, Type.text(16, FontWeight.Bold), align = TextAlign.Start, shrinkTo = 0.8f)
                Label(note ?: match.mode.summary, Type.text(13), color = ink.mutedText, align = TextAlign.Start)
                // The special bars the match will have, from everyone's career and season.
                match.barsNote?.let { Label("Bars: $it", Type.text(13, FontWeight.Bold), color = ink.accentInk, align = TextAlign.Start) }
            }
            if (note == null) Row(verticalAlignment = Alignment.CenterVertically) {
                Label("Change", Type.label(12), color = ink.gem, caps = true)
                Glyph(R.drawable.ic_chevron_right, 18, ink.gem)
            }
        }
    }
    if (note == null) RaisedKey(onChange, Modifier.fillMaxWidth(), radius = 14, depth = 4, label = "Change the game, ${match.mode.title}") { content() }
    else Box(Modifier.fillMaxWidth().menuBox(Color(0xFFFFE3C4), Color(0xFFFFE3C4), 14, 0, 0f).semantics(mergeDescendants = true) {}) { OnKey(content) }
}

/**
 * Everyone in the team and the friends invited: how each one stands is under their name, and the
 * voice button and ✕ have their own columns.
 */
@Composable
fun TeamPlayers(together: Together, match: MatchState) {
    match.members.forEachIndexed { i, member ->
        key(member.id) {
            if (i > 0) Rule()
            TeamRow(together, match, member, i)
        }
    }
    for (friend in match.waiting) if (!match.isMember(friend.id)) key(friend.id) {
        Rule()
        Row(Modifier.fillMaxWidth().heightIn(min = 62.dp), verticalAlignment = Alignment.CenterVertically) {
            TeamFace(friend.avatar, friend.name, Modifier.weight(1f).alpha(0.55f)) { Standing(friend.status.title, false, friend.status.spoken) }
            if (match.isHost) RemoveKey("Take back the invite to ${friend.name}") { together.center.stopWaiting(friend.id) }
        }
    }
}

@Composable
private fun TeamRow(together: Together, match: MatchState, member: MatchPlayer, place: Int) {
    val isMe = member.id == match.myId
    val lobby = match.inMatchLobby
    val them = match.opponents.firstOrNull { it.id == member.id }
    val gone = lobby && !isMe && (them == null || them.gone)
    val playing = lobby && match.phase == MatchPhase.PLAYING && them != null && them.result == null && !them.gone
    val ready = when {
        place == 0 || member.id == match.hostId -> true
        !lobby -> member.id in match.readyIds
        isMe -> match.meWantsRematch && !match.captainLeft
        else -> them?.wantsRematch == true
    }
    // 2 v 2: which side they're on.
    val team = if (match.mode == MatchMode.TAG_TEAM && !lobby) "Team ${MatchRules.team(place, match.mode) + 1}" else null
    // Captain, online: Notify shows them that we're waiting, whatever screen they're on.
    val reminds = match.isInOnlineTeam && match.isHost && !lobby && !ready
    val nudged = reminds && member.id in match.nudged
    val notifies = reminds && !nudged

    Row(Modifier.fillMaxWidth().heightIn(min = 62.dp), verticalAlignment = Alignment.CenterVertically) {
        // A friend has no menu here (#107): theirs is in the Friends list.
        val id = if (isMe) null else match.profileId(member.id)?.takeIf { together.player.relation(it) != Relation.FRIENDS }
        TeamFace(
            if (isMe) together.avatar else member.avatar, if (isMe) "${member.name} (you)" else member.name,
            Modifier.weight(1f).alpha(if (gone) 0.55f else 1f), isLeader = place == 0, tall = playing || notifies,
            // Add Friend, and in online games Report and Block.
            menu = if (id == null) null else ({ together.sheet = Sheet.Menu(member.name, safetyChoices(together, SafetyPerson(id, member.name), isOnline = member.id in match.playerIds)) }),
            menuLabel = "More for ${member.name}", photo = if (isMe) together.photos.photo else null,
        ) {
            when {
                playing -> {
                    Standing("Playing", true)
                    UnderPill("Watch", "Watch ${member.name}", together.center::watch)
                }
                notifies -> {
                    if (team != null) Standing(team, false)
                    UnderPill("Notify", "Notify ${member.name} to get ready") { together.center.remindToReady(member.id) }
                }
                gone -> Standing("Left", false)
                else -> {
                    val text = if (ready) "Ready" else if (nudged) "Notified" else if (lobby && !match.isOnlineGame) "Not ready" else "Joined"
                    if (ready) Glyph(R.drawable.ic_check, 14, ink.accentInk)
                    Standing(listOfNotNull(text, team).joinToString(" · "), ready)
                }
            }
        }
        if (gone) return@Row
        val voices = together.talk.inVoice
        if (member.id in voices) VoiceKey(together, member.id, isMe)
        // Keeps everyone's buttons in the same columns.
        else if (voices.isNotEmpty()) Spacer(Modifier.width(40.dp))
        if (match.canRemovePlayers) {
            if (isMe) Spacer(Modifier.width(34.dp)) else RemoveKey("Remove ${member.name} from the ${if (match.isOnlineGame) "game" else "team"}") { together.center.remove(member.id) }
        }
    }
}

private const val FACE = 42

/** A team member's avatar and name, with how they stand [under] the name. [tall]: that has a button. */
@Composable
private fun TeamFace(
    avatar: String?, name: String, modifier: Modifier, isLeader: Boolean = false, tall: Boolean = false,
    menu: (() -> Unit)? = null, menuLabel: String = "", photo: ImageBitmap? = null, under: @Composable RowScope.() -> Unit,
) {
    val height = (if (tall) 26 else 18).dp
    val source = remember { MutableInteractionSource() }
    Box(modifier) {
        Row(
            if (menu == null) Modifier else Modifier.press(source, action = menu).semantics { contentDescription = menuLabel },
            horizontalArrangement = Arrangement.spacedBy(11.dp), verticalAlignment = Alignment.CenterVertically,
        ) {
            AvatarView(avatar, name, FACE, photo = photo)
            Column(Modifier.padding(vertical = 4.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                    Label(name, Type.text(17, FontWeight.SemiBold), Modifier.weight(1f, fill = false), align = TextAlign.Start, lines = 1)
                    if (isLeader) Glyph(R.drawable.ic_crown, 16, ink.gold, label = "Leader")
                    if (menu != null) Glyph(R.drawable.ic_chevron_right, 16, ink.mutedText, Modifier.rotate(90f))
                }
                Spacer(Modifier.height(height + if (tall) 2.dp else 0.dp))
            }
        }
        // Over the room left for it, so a button there isn't part of the menu.
        Row(
            Modifier.align(Alignment.BottomStart).padding(start = (FACE + 11).dp, bottom = 4.dp).height(height),
            horizontalArrangement = Arrangement.spacedBy((if (tall) 8 else 4).dp), verticalAlignment = Alignment.CenterVertically, content = under,
        )
    }
}

@Composable
private fun Standing(text: String, isStrong: Boolean, spoken: String = text) =
    Label(
        text, Type.text(13, FontWeight.SemiBold), if (spoken == text) Modifier else Modifier.clearAndSetSemantics { contentDescription = spoken }, color = if (isStrong) ink.accentInk else ink.mutedText, align = TextAlign.Start, lines = 1,
    )

@Composable
private fun UnderPill(text: String, label: String, onClick: () -> Unit) {
    val source = remember { MutableInteractionSource() }
    // Taller than it looks, so a thumb finds it.
    Box(
        Modifier.requiredHeight(40.dp).press(source, action = onClick).semantics { contentDescription = label }, contentAlignment = Alignment.Center,
    ) {
        Box(Modifier.height(26.dp).background(ink.accent, CircleShape).padding(horizontal = 12.dp), contentAlignment = Alignment.Center) {
            Label(text, Type.label(12), color = ink.onAccent, lines = 1, caps = true)
        }
    }
}

@Composable
private fun RemoveKey(label: String, onRemove: () -> Unit) {
    val source = remember { MutableInteractionSource() }
    Box(Modifier.offset(x = 6.dp).size(40.dp, 44.dp).press(source, action = onRemove).semantics { contentDescription = label }, contentAlignment = Alignment.Center) {
        Box(Modifier.size(28.dp).background(ink.divider.copy(alpha = 0.7f), CircleShape), contentAlignment = Alignment.Center) { Glyph(R.drawable.ic_close, 16, ink.mutedText) }
    }
}
