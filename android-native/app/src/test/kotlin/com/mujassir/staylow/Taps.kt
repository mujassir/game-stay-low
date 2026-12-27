package com.mujassir.staylow

import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.SemanticsNodeInteractionsProvider
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.performSemanticsAction

/** Taps the button called [name], as a screen reader would. */
fun SemanticsNodeInteractionsProvider.press(name: String, part: Boolean = false) =
    onAllNodes(hasClickAction() and (hasText(name, part) or hasContentDescription(name, part))).onFirst().performSemanticsAction(SemanticsActions.OnClick)
