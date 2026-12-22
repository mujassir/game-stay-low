package com.mujassir.staylow

import android.Manifest
import android.content.Intent
import android.os.Looper
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.performTextInput
import com.mujassir.staylow.engine.Bot
import com.mujassir.staylow.engine.MatchAttack
import com.mujassir.staylow.engine.MatchMode
import com.mujassir.staylow.engine.MatchOutcome
import com.mujassir.staylow.engine.RunState
import com.mujassir.staylow.net.InviteCode
import com.mujassir.staylow.net.MatchPhase
import com.mujassir.staylow.net.MatchProblem
import com.mujassir.staylow.net.VoiceState
import com.mujassir.staylow.progression.Profile
import java.time.Duration
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.robolectric.Shadows.shadowOf

/** Whole games playing together in one process: one on the screen, the others by hand. */
class TogetherTest : Shots() {
    private val air = Air()
    private val relay = FakeRelay()
    private val others = ArrayList<GameModel>()
    private var game: GameModel? = null

    @After
    fun closeRelay() = relay.close()

    private fun player(name: String, setUp: Profile.() -> Unit = {}) =
        testGame(parts = testParts(air, relay.url)) { changeTogether { copy(name = name) }; setUp() }

    private fun other(name: String) = player(name).also {
        others += it
        it.open(Screen.MULTIPLAYER)
    }

    private fun play(millis: Long, each: () -> Unit = {}) {
        repeat((millis / STEP).toInt()) {
            shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(STEP))
            each()
            for (other in others) if (other.isMoving) other.advance(STEP / 1000.0)
            pass(STEP)
        }
    }

    /** For answers that come over a real local connection. */
    private fun wait(what: String, done: () -> Boolean) {
        repeat(150) {
            if (done()) return
            Thread.sleep(10)
            play(STEP)
        }
        throw AssertionError("never: $what; ${game?.together?.match}")
    }

    private fun showing(text: String) = rule.onAllNodes(hasText(text, substring = true)).fetchSemanticsNodes().isNotEmpty()
    private fun tap(name: String, part: Boolean = false) {
        rule.press(name, part)
        play(300)
    }

    private fun start(name: String = "Ana", setUp: Profile.() -> Unit = {}) = player(name, setUp).also {
        game = it
        show(it)
    }

    /** Ana's team with everyone in it, over Wi‑Fi. */
    private fun team(vararg names: String): GameModel {
        val ana = start()
        ana.open(Screen.MULTIPLAYER)
        for (name in names) other(name)
        play(400)
        for ((i, name) in names.withIndex()) {
            tap("Add $name")
            others[i].acceptInvite()
            play(400)
        }
        assertEquals(names.size + 1, ana.together.match.members.size)
        return ana
    }

    private fun go(ana: GameModel) {
        for (other in others) if (!other.together.match.isReady) other.together.center.toggleReady()
        play(300)
        tap("Start Game")
        play(400)
        assertEquals(RunState.COUNTDOWN, ana.runState)
        for (other in others) assertEquals(RunState.COUNTDOWN, other.runState)
    }

    @Test
    fun aGameNearbyFromTheListToARematch() {
        val ana = start()
        ana.open(Screen.ARCADE)
        play(100)
        tap("Multiplayer")
        assertTrue(showing("Looking for players"))
        shot("multiplayer-empty")
        val bo = other("Bo")
        play(400)
        shot("multiplayer")
        tap("Add Bo")
        assertEquals("Ana", bo.together.match.pendingInvite?.hostName)
        bo.acceptInvite()
        play(400)
        shot("team")
        // Saying yes to an invite is being ready.
        assertTrue(ana.together.match.canStart)
        go(ana)
        play(3_300)
        assertEquals(RunState.PLAY, ana.runState)

        val pilots = listOf(Bot(ana.engine), Bot(bo.engine))
        play(9_000) { pilots.forEach(Bot::steer) }
        assertTrue("Bo's ball moves on Ana's screen", ana.engine.ghosts.single().isShown)
        ana.engine.receiveAttack(MatchAttack.SPEED_SPIKE)
        play(300) { pilots.forEach(Bot::steer) }
        shot("match")

        // Nobody can pause, and Back does nothing.
        ana.pause()
        rule.activity.onBackPressedDispatcher.onBackPressed()
        assertEquals(RunState.PLAY, ana.runState)

        // Ana lets the bar carry her out.
        play(16_000) { if (ana.runState == RunState.PLAY) ana.engine.setMove(com.mujassir.staylow.engine.MoveInput.NONE); if (ana.together.match.outcome == null) pilots[1].steer() }
        assertEquals(RunState.DEAD, ana.runState)
        wait("a result") { ana.together.match.outcome != null }
        assertEquals(MatchOutcome.LOSE, ana.together.match.outcome)
        assertEquals(MatchOutcome.WIN, bo.together.match.outcome)
        assertTrue("nothing on the leaderboard", ana.progress.topRuns.isEmpty())
        play(1_500)
        shot("match-lost")
        assertTrue(showing("Bo"))

        tap("Rematch")
        bo.together.center.requestRematch()
        play(400)
        assertEquals(RunState.COUNTDOWN, ana.runState)
        bo.exitMatch()
        assertEquals(RunState.TITLE to Screen.HOME, bo.runState to bo.screen)
        wait("the win") { ana.together.match.outcome == MatchOutcome.WIN }
        play(1_600)
        shot("match-won-cheer")
        play(3_600)
        shot("match-won")
        tap("Exit")
        assertEquals(RunState.TITLE to Screen.HOME, ana.runState to ana.screen)
        assertEquals(MatchPhase.IDLE, ana.together.match.phase)
    }

    @Test
    fun threePlayersWatchAndLobby() {
        val ana = team("Bo", "Chidi")
        shot("team-three")
        go(ana)
        val pilots = others.map { Bot(it.engine) }
        play(16_000) { pilots.forEach(Bot::steer) }
        assertEquals(RunState.DEAD, ana.runState)
        assertNull(ana.together.match.outcome)
        shot("match-out")
        tap("Watch")
        play(300) { pilots.forEach(Bot::steer) }
        assertTrue(showing("still in"))
        shot("match-watching")
        rule.activity.onBackPressedDispatcher.onBackPressed()
        play(1_300) { pilots.forEach(Bot::steer) }
        tap("Lobby")
        assertTrue(showing("still playing"))
        shot("match-lobby")
        tap("Leave team")
        assertEquals(RunState.TITLE to Screen.MULTIPLAYER, ana.runState to ana.screen)
        assertTrue(others.all { it.together.match.cancelled })
    }

    @Test
    fun tagTeamRescue() {
        val ana = team("Bo")
        tap("Tap to change the game", part = true)
        shot("pick-a-game")
        tap("2 Players")
        assertEquals(MatchMode.TAG_DUO, others[0].together.match.mode)
        go(ana)
        play(3_300)
        val bo = others[0]
        val pilot = Bot(bo.engine)
        var down = 0
        play(16_000) {
            pilot.steer()
            if (ana.together.match.myRescue != null && ++down == 60) shot("rescue")
        }
        assertTrue("Ana was down and came back, or Bo is still collecting", ana.together.match.teamRescues > 0 || ana.together.match.myRescue != null)
    }

    @Test
    fun profileFirstThenACodeAndVoice() {
        shadowOf(rule.activity.application).denyPermissions(Manifest.permission.RECORD_AUDIO)
        val ana = start()
        ana.open(Screen.ARCADE)
        play(100)
        tap("Invite")
        assertTrue(ana.together.sheet is Sheet.MakeProfile)
        shot("make-profile")
        tap("Make It")
        wait("a profile") { ana.together.player.me != null && ana.together.match.roomOpen }
        play(300)
        val code = ana.together.match.hostCode!!
        assertTrue(showing(InviteCode.formatted(code)))
        shot("team-online")
        val sent = shadowOf(rule.activity.application).nextStartedActivity
        val text = sent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)!!.getStringExtra(Intent.EXTRA_TEXT)!!
        assertTrue(text, text.contains("https://mujassir.com/staylow/join/?code=${InviteCode.formatted(code)}&from=Ana"))

        // Bo opens the link.
        val bo = player("Bo").also { others += it }
        assertTrue(bo.together.openLink(text.substringAfter("game: ").substringBefore("\n")))
        assertEquals("Ana", bo.together.center.state.value.linkInvite?.from)
        bo.together.center.joinLinkedGame()
        play(600)
        assertEquals(2, ana.together.match.members.size)
        wait("the microphone question") { ana.together.sheet is Sheet.Mic }
        play(300)
        shot("mic-reason")
        tap("Not Now")
        wait("voice") { ana.together.talk.status == VoiceState.Status.ON }
        assertTrue(ana.together.talk.micDenied)
        play(200)
        shot("team-voice")

        tap("More for Bo")
        shot("menu")
        tap("Report")
        tap("Cheating")
        wait("the report") { ana.together.sheet is Sheet.ReportSent }
        play(100)
        shot("report-sent")
        tap("Block Too")
        wait("Bo gone") { ana.together.match.members.size == 1 }
        assertTrue(synchronized(relay.calls) { relay.calls.any { it.startsWith("POST /v1/blocks/2ABCDEF3") } })
        assertEquals(MatchProblem.HostLeft, bo.together.match.problem)
    }

    @Test
    fun voiceInPlay() {
        shadowOf(rule.activity.application).grantPermissions(Manifest.permission.RECORD_AUDIO)
        val ana = start { changeTogether { copy(profile = """{"id":"7KQ4M2XP","name":"Ana","findable":true}""") } }
        ana.open(Screen.MULTIPLAYER)
        ana.together.shareCode()
        wait("a room") { ana.together.match.roomOpen }
        val bo = other("Bo")
        bo.together.center.joinCode(ana.together.match.hostCode!!)
        play(600)
        go(ana)
        wait("voice") { ana.together.talk.status == VoiceState.Status.ON }
        assertFalse(ana.together.talk.micDenied)
        play(4_000)
        shot("match-voice")
        tap("Mute")
        assertTrue(ana.together.talk.isMuted)
    }

    @Test
    fun aLinkBeforeTheFirstRunWaitsForTheTutorial() {
        val new = GameModel(rule.activity, MemoryStorage(), TestClock(), sounds = null, parts = testParts(air, relay.url))
        game = new
        show(new)
        assertTrue(new.together.openLink("staylow://join?code=ABC-234&from=Zo%C3%AB"))
        assertFalse(new.together.openLink("https://example.com/staylow/join/?code=ABC-234"))
        new.closeTutorial()
        play(400)
        assertEquals(RunState.TITLE to Screen.MULTIPLAYER, new.runState to new.screen)
        assertTrue(showing("Zoë invited you to race"))
        shot("link-invite")
        tap("Join")
        assertTrue(new.together.sheet is Sheet.MakeProfile)
        tap("Not Now")
        assertNotNull(new.together.match.linkInvite)
    }

    @Test
    fun askedOnAnyMenuButNeverInARun() {
        val ana = start()
        val bo = other("Bo")
        play(300)
        assertTrue("not before Multiplayer was ever opened", bo.together.match.nearby.isEmpty())
        ana.open(Screen.MULTIPLAYER)
        ana.open(Screen.HOME)
        play(300)
        bo.together.center.add(bo.together.match.nearby.single())
        play(900)
        assertTrue(showing("Bo asks you to join"))
        shot("invite-banner")
        tap("Cancel")
        assertNull(ana.together.match.pendingInvite)
        ana.startArcade()
        play(300)
        assertTrue(bo.together.match.nearby.isEmpty())
    }

    @Test
    fun friendsPages() {
        val ana = start { changeTogether { copy(profile = """{"id":"7KQ4M2XP","name":"Ana","findable":true,"avatar":"cat"}""") } }
        ana.open(Screen.SETTINGS)
        wait("friends") { ana.together.player.friendsLoaded }
        play(200)
        shot("settings-player")
        tap("Edit")
        shot("edit-player")
        tap("Cancel")
        ana.open(Screen.FRIENDS)
        wait("recent players") { ana.together.player.recent.isNotEmpty() }
        play(200)
        shot("friends")
        tap("More for Bo")
        shot("friend-menu")
        tap("Nickname")
        shot("nickname")
        tap("Cancel")
        tap("More, 1 friend request")
        tap("Friend Requests (1)")
        shot("requests")
        tap("Accept")
        wait("friends with Chidi") { ana.together.player.received.isEmpty() }
        rule.activity.onBackPressedDispatcher.onBackPressed()
        play(100)
        tap("More")
        tap("Find Players")
        rule.onAllNodes(hasContentDescription("Name or player ID")).onFirst().performTextInput("Ha")
        play(500)
        wait("Hana") { showing("Hana") }
        shot("find-players")
        rule.activity.onBackPressedDispatcher.onBackPressed()
        play(100)
        tap("More")
        tap("Blocked Players")
        shot("blocked")
        tap("Unblock")
        wait("unblocked") { synchronized(relay.calls) { "DELETE /v1/blocks/GGGGGGG2" in relay.calls } }
    }

    private companion object {
        const val STEP = 16L
    }
}
