package com.mujassir.staylow.progression

import com.mujassir.staylow.engine.Bot
import com.mujassir.staylow.engine.FieldSize
import com.mujassir.staylow.engine.MatchAssist
import com.mujassir.staylow.engine.MatchMode
import com.mujassir.staylow.engine.MatchRunResult
import com.mujassir.staylow.engine.RunState
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class MatchSessionTest {
    private class Memory : Storage {
        val files = HashMap<String, String>()
        override fun read(name: String) = files[name]
        override fun write(name: String, text: String) { files[name] = text }
        override fun readBytes(name: String): ByteArray? = null
        override fun writeBytes(name: String, bytes: ByteArray?) = error("no pictures here")
    }

    private class Heard : MatchRun {
        var steps = 0
        var ended: MatchRunResult? = null
        override fun onStep() { steps++ }
        override fun onDown(result: MatchRunResult) = false
        override fun onEnded(result: MatchRunResult) { ended = result }
        override fun onBurst() {}
        override fun onAssist(assist: MatchAssist, seconds: Double) {}
    }

    @Test
    fun aMatchBanksRingsButRecordsNoScore() {
        val session = GameSession(Profile(Memory(), java.time.Clock.systemUTC()))
        val heard = Heard()
        session.matchRun = heard
        val before = session.profile.progress
        session.startMatch(7uL, MatchMode.SPRINT_60, 3.0, FieldSize(393.0, 852.0))
        assertNull(session.autoBurstBadge)
        assertFalse(session.pause())
        val bot = Bot(session.engine)
        repeat(70 * 60) {
            if (session.engine.state == RunState.PLAY) bot.steer()
            session.engine.step(1.0 / 60)
        }
        val result = heard.ended!!
        assertTrue(heard.steps > 0 && result.score > 0 && session.engine.ringsEarned > 0)
        assertFalse(session.resume())
        val earned = session.engine.ringsEarned
        session.quit()
        val after = session.profile.progress
        assertEquals(before.rings + earned, after.rings)
        assertTrue(after.topRuns.isEmpty())
        assertEquals(0, after.bestScore)
        assertEquals(1, after.missions.overall.rounds)
        assertNull(session.profile.device.unfinishedRun)

        // Leaving half way banks what was collected, once.
        session.startMatch(8uL, MatchMode.SURVIVE, 3.0, FieldSize(393.0, 852.0))
        repeat(12 * 60) {
            if (session.engine.state == RunState.PLAY) bot.steer()
            session.engine.step(1.0 / 60)
        }
        val rings = session.engine.ringsEarned
        session.quit()
        assertEquals(after.rings + rings, session.profile.progress.rings)
        assertTrue(session.profile.progress.topRuns.isEmpty())
    }
}
