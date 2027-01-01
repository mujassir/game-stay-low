package com.mujassir.staylow.ui

import com.mujassir.staylow.engine.MatchMode

/** What Share sends from the end screens. Never another player's name. iPhone: Game/ShareText.swift, the same words. */
internal object ShareText {
    private const val LINK = "https://staylow.io"

    fun score(score: Int, level: Int, newBest: Boolean): String =
        if (newBest) "New best in Stay Low: ${number(score)}, level $level! Can you beat it? $LINK"
        else "I scored ${number(score)} in Stay Low and reached level $level! Can you beat it? $LINK"

    fun win(mode: MatchMode): String = "${if (mode.isTeam) "My team" else "I"} won a ${mode.option} match in Stay Low! Play me: $LINK"
}
