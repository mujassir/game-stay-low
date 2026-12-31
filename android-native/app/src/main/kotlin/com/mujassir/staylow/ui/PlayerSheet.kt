package com.mujassir.staylow.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.R
import com.mujassir.staylow.SafetyPerson
import com.mujassir.staylow.Sheet
import com.mujassir.staylow.Together
import com.mujassir.staylow.net.Friend
import com.mujassir.staylow.net.Person
import com.mujassir.staylow.net.PlayerProfile
import com.mujassir.staylow.net.Relation
import com.mujassir.staylow.net.status

/** A player's picture and name in a list: a tap shows their profile. */
@Composable
fun Modifier.opensProfile(onOpen: (() -> Unit)?): Modifier {
    if (onOpen == null) return semantics(mergeDescendants = true) {}
    val game = LocalGame.current
    return clickable(remember { MutableInteractionSource() }, indication = null, onClickLabel = "View profile", role = Role.Button) {
        game.ui()
        onOpen()
    }
}

/** Another player's profile: what the relay tells of them, and all that can be done with them. */
@Composable
internal fun PlayerSheet(together: Together, opened: Person, close: () -> Unit) {
    val player = together.player
    val person = player.latest(opened)
    val relation = player.relation(person.id)
    val friend = (person as? Friend)?.takeIf { relation == Relation.FRIENDS }
    val safety = SafetyPerson(person.id, person.shownName)
    val free = person.id !in together.busy
    Dialog(person.shownName, close) {
        AvatarView(person.avatar, person.shownName, 96, isOnline = person.online == true)
        person.status?.let { Label(it, Type.text(15, FontWeight.SemiBold), color = ink.softText) }
        Column(
            Modifier.fillMaxWidth().background(ink.divider.copy(alpha = ink.divider.alpha * 0.5f), RoundedCornerShape(14.dp)).padding(horizontal = 16.dp, vertical = 12.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            if (friend?.nickname != null) {
                Fact("Name") { FactText(friend.name) }
                Rule()
            }
            Fact("Player ID") {
                SelectionContainer {
                    FactText(PlayerProfile.formatted(person.id), Modifier.semantics { contentDescription = "Player ID " + person.id.toList().joinToString(" ") })
                }
            }
            player.played(person.id)?.let {
                Rule()
                Fact("Last played together") { FactText(ago(it)) }
            }
        }
        when (relation) {
            Relation.FRIENDS -> if (friend != null) {
                // In a team already, the + in the list asks them in.
                if (!together.match.inTeam) MenuButton("Play Together", {
                    close()
                    together.playWith(friend)
                }, primary = true)
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    SmallKey("Nickname", { together.sheet = Sheet.Nickname(friend) }, Modifier.weight(1f), R.drawable.ic_edit, enabled = free)
                    SmallKey(
                        if (friend.pinned) "Unpin" else "Pin to Top", { together.act(friend.id) { together.profile.edit(friend.id, pinned = !friend.pinned) } },
                        Modifier.weight(1f), if (friend.pinned) R.drawable.ic_keep_off else R.drawable.ic_keep, enabled = free,
                    )
                }
            }
            Relation.NONE -> MenuButton("Add Friend", { together.addFriend(safety) }, primary = true, enabled = free)
            Relation.RECEIVED -> MenuButton("Accept Friend Request", { together.addFriend(safety) }, primary = true, enabled = free)
            Relation.SENT -> {
                Label("You asked to be friends.", Type.text(15), color = ink.softText)
                MenuButton("Cancel Request", { together.act(person.id) { together.profile.remove(person.id) } }, enabled = free)
            }
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceEvenly) {
            if (friend != null) TextLink("Remove", { together.sheet = Sheet.RemoveFriend(friend) })
            TextLink("Report", { together.sheet = Sheet.Report(safety) })
            TextLink("Block", { together.sheet = Sheet.Block(safety) }, color = ink.gameOver)
        }
        MenuButton("Close", close)
    }
}

@Composable
private fun Fact(title: String, value: @Composable () -> Unit) = Row(
    Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically,
) {
    Label(title, Type.text(14), Modifier.weight(1f), ink.mutedText, TextAlign.Start)
    value()
}

@Composable
private fun FactText(text: String, modifier: Modifier = Modifier) = Label(text, Type.text(15, FontWeight.SemiBold), modifier, align = TextAlign.End, lines = 1)
