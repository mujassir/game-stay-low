package com.mujassir.staylow.ui

import androidx.annotation.DrawableRes
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.R

/** Notes shown once after an update. */
object WhatsNew {
    class Item(@param:DrawableRes val icon: Int, val title: String, val text: String)
    class Release(val version: String, val items: List<Item>)

    /** Newest first. 1.0.0 lists what changed during its test, so it covers only the builds testers had. */
    val releases: List<Release> = listOf(
        Release(
            "1.0.0",
            listOf(
                Item(R.drawable.ic_home, "A New Look", "Home and every menu are redrawn, with new icons. Pick day or night in Settings."),
                Item(R.drawable.ic_star, "Learn by Playing", "A new How to Play where everything moves, with lessons in the real game."),
                Item(R.drawable.ic_person, "You’re on Home", "Your avatar and name are at the top. Tap them to change either one."),
                Item(R.drawable.ic_trophy, "Clearer Matches", "See everyone’s progress, and why the winner won."),
                Item(R.drawable.ic_visibility, "Hide Other Balls", "A new button in matches shows or hides the other players’ balls."),
            ),
        ),
    )

    /** The notes for [version], or the newest before it. */
    fun current(version: String, all: List<Release> = releases): Release? = all.firstOrNull { compare(it.version, version) <= 0 }

    /** The current notes, unless the player has seen them. */
    fun unseen(version: String, seen: String?, all: List<Release> = releases): Release? =
        current(version, all)?.takeIf { seen == null || compare(it.version, seen) > 0 }

    /** Part by part, so 1.10 comes after 1.9. */
    fun compare(a: String, b: String): Int {
        val x = a.split('.').map { it.toIntOrNull() ?: 0 }
        val y = b.split('.').map { it.toIntOrNull() ?: 0 }
        for (i in 0 until maxOf(x.size, y.size)) {
            val difference = (x.getOrElse(i) { 0 }).compareTo(y.getOrElse(i) { 0 })
            if (difference != 0) return difference
        }
        return 0
    }
}

@Composable
fun WhatsNewPanel(release: WhatsNew.Release, onClose: () -> Unit) = Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
    Dim(0.55f, onTap = null)
    Panel(Modifier.padding(24.dp).widthIn(max = 380.dp)) {
        GameTitle("What's New")
        Label("Version ${release.version}", Type.label(13), color = ink.mutedText)
        Column(Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            for (item in release.items) {
                Row(
                    Modifier.fillMaxWidth().background(ink.well, RoundedCornerShape(16.dp)).padding(12.dp),
                    horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically,
                ) {
                    FaceKey(ink.accent to ink.accentEdge, item.icon, MenuText)
                    Column(Modifier.weight(1f)) {
                        Label(item.title, Type.label(15), align = TextAlign.Start)
                        Label(item.text, Type.text(14), color = ink.softText, align = TextAlign.Start)
                    }
                }
            }
        }
        MenuButton("Continue", onClose, primary = true)
    }
}
