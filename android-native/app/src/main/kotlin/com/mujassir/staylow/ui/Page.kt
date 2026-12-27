package com.mujassir.staylow.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.mujassir.staylow.Screen

/** A menu page: a header, anything that stays put under it, then a scrolling column. */
@Composable
fun Page(
    title: String,
    safe: SafeArea,
    onBack: () -> Unit = LocalGame.current.let { { it.open(Screen.HOME) } },
    backLabel: String = "Back",
    tint: TitleTint = TitleTint.BLUE,
    /** At the top right. */
    corner: (@Composable () -> Unit)? = null,
    /** Between Back and the corner. */
    middle: (@Composable () -> Unit)? = null,
    pinned: (@Composable ColumnScope.() -> Unit)? = null,
    footer: (@Composable ColumnScope.() -> Unit)? = null,
    content: @Composable ColumnScope.() -> Unit,
) = Box(Modifier.fillMaxSize().padding(top = safe.top.dp), contentAlignment = Alignment.TopCenter) {
    Column(
        Modifier.fillMaxSize().widthIn(max = 460.dp).padding(horizontal = 16.dp).padding(top = 12.dp),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        PageHeader(title, onBack, backLabel = backLabel, tint = tint, corner = corner, middle = middle)
        pinned?.invoke(this)
        Column(
            Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(top = 2.dp, bottom = (if (footer == null) 24 + safe.bottom else 12f).dp),
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp), content = content,
        )
        if (footer != null) {
            Column(Modifier.fillMaxWidth().padding(bottom = (16 + safe.bottom).dp), horizontalAlignment = Alignment.CenterHorizontally, content = footer)
        }
    }
}

@Composable
fun Note(text: String, modifier: Modifier = Modifier, align: TextAlign = TextAlign.Center) =
    Label(text, Type.text(13), modifier, ink.mutedText, align)

@Composable
fun SectionTitle(text: String, modifier: Modifier = Modifier) = Label(text, Type.display(16), modifier, caps = true)

@Composable
fun CardText(text: String, modifier: Modifier = Modifier) = Label(text, Type.text(13, FontWeight.Medium), modifier, ink.softText, TextAlign.Start)
