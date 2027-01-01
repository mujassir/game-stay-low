package com.mujassir.staylow.ui

import com.mujassir.staylow.engine.MatchMode

/** What Share sends from the end screens. Never another player's name. iPhone: Game/ShareText.swift, the same words. */
internal object ShareText {
    private const val LINK = "https://staylow.io"

    fun score(score: Int, bars: Int, newBest: Boolean): String =
        if (newBest) "New best in Stay Low: ${number(score)}, ${bars(bars)} cleared! Can you beat it? $LINK"
        else "I scored ${number(score)} in Stay Low and cleared ${bars(bars)}! Can you beat it? $LINK"

    /** "1 bar", "164 bars". */
    fun bars(count: Int): String = "${number(count)} ${if (count == 1) "bar" else "bars"}"

    fun win(mode: MatchMode): String = "${if (mode.isTeam) "My team" else "I"} won a ${mode.option} match in Stay Low! Play me: $LINK"
}
