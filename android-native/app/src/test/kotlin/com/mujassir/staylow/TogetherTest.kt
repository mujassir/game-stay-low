package com.mujassir.staylow

import android.Manifest
import android.content.Intent
import android.graphics.Color
import android.os.Looper
import android.provider.Settings
import androidx.compose.runtime.Composer
import androidx.compose.runtime.CompositionTracer
import androidx.compose.runtime.InternalComposeTracingApi
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onLast
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTouchInput
import com.mujassir.staylow.engine.Bot
import com.mujassir.staylow.engine.MatchAttack
import com.mujassir.staylow.engine.MatchMode
import androidx.compose.ui.semantics.SemanticsProperties
import com.mujassir.staylow.engine.MatchOutcome
import com.mujassir.staylow.engine.PlayDelta
import com.mujassir.staylow.engine.RunState
import com.mujassir.staylow.net.InviteCode
import com.mujassir.staylow.net.MatchPhase
import com.mujassir.staylow.net.MatchProblem
import com.mujassir.staylow.net.VoiceState
import com.mujassir.staylow.progression.MenuTheme
import com.mujassir.staylow.progression.Profile
import java.time.Duration
import kotlinx.coroutines.launch
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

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
            air.seconds += STEP / 1000.0
            shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(STEP))
            each()
            for (other in others) if (other.isMoving) other.advance(STEP / 1000.0)
            pass(STEP)
        }
    }

    /** For answers that come over a real local connection. */
    private fun wait(what: String, done: () -> Boolean) {
        repeat(300) {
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
        shot("arcade-new")
        tap("More")
        shot("arcade-menu")
        tap("Play Offline (Nearby)")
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
        var shown = 0
        var frames = 0
        play(9_000) {
            pilots.forEach(Bot::steer)
            frames++
            if (ana.engine.ghosts.single().isShown) shown++
        }
        assertTrue("Bo's ball moves on Ana's screen: $shown of $frames", shown > frames * 0.85)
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

    /** Your own photo, in the team and after the match: there, on your own phone, and nowhere else. */
    @Test
    fun yourPhotoIsOnlyOnYourOwnRow() {
        fun photo(color: Int) = OwnPhoto(OwnPhoto.square(picture(512, 512, color))!!)
        // The avatar the relay has for both.
        val ana = start { madeProfile("Ana", "cat") }
        ana.together.photos.pick(photo(Color.MAGENTA))
        ana.open(Screen.ARCADE)
        play(300)
        shot("photo-arcade")
        ana.open(Screen.MULTIPLAYER)
        val bo = player("Bo") { madeProfile("Bo", "cat") }.also { others += it }
        bo.together.photos.pick(photo(Color.YELLOW))
        bo.open(Screen.MULTIPLAYER)
        play(400)
        tap("Add Bo")
        bo.acceptInvite()
        play(400)
        shot("photo-team")
        assertEquals("what Bo's phone knows of Ana", "cat", bo.together.match.members.first { it.id == ana.together.match.myId }.avatar)
        assertEquals("and hers of Bo", "cat", ana.together.match.members.first { it.id == bo.together.match.myId }.avatar)
        go(ana)
        play(3_300)
        bo.exitMatch()
        wait("the win") { ana.together.match.outcome == MatchOutcome.WIN }
        play(5_200)
        shot("photo-match-won")
    }

    /** S2: how often parts of the screen are worked out again in a match, and by what. */
    @OptIn(InternalComposeTracingApi::class)
    @Test
    fun aMatchRedrawsOnlyWhatChanged() {
        val ana = team("Bo")
        go(ana)
        play(3_300)
        val pilots = listOf(Bot(ana.engine), Bot(others[0].engine))
        val runs = HashMap<String, Int>()
        var work = 0
        Composer.setTracer(object : CompositionTracer {
            override fun isTraceInProgress() = true
            override fun traceEventEnd() {}
            override fun traceEventStart(key: Int, dirty1: Int, dirty2: Int, info: String) {
                if ("com.mujassir" !in info) return
                work++
                runs.merge(info.substringBefore(" (").substringAfterLast('.'), 1, Int::plus)
            }
        })
        val seconds = 8
        var busy = 0
        try {
            play(seconds * 1_000L) {
                if (work > 0) busy++
                work = 0
                pilots.forEach(Bot::steer)
            }
        } finally {
            Composer.setTracer(null)
        }
        assertEquals(listOf(RunState.PLAY, RunState.PLAY), listOf(ana.runState, others[0].runState))
        val whole = listOf("Overlay", "BackActions", "Hud", "PlayerAsks", "MatchHud").associateWith { (runs[it] ?: 0).toDouble() / seconds }
        println("PERF frames with anything redone: ${busy / seconds} a second; whole screen parts, times a second: $whole")
        println("PERF all: ${runs.entries.sortedByDescending { it.value }.take(16)}")
        assertTrue("$whole", whole.filterKeys { it != "MatchHud" }.values.all { it < 0.5 })
        assertTrue("$busy", busy / seconds < 15)
    }

    /** Two names on each side, with the game's number, and a button that hides the others' balls. */
    @Test
    fun everyonesNumberAndHidingTheirBalls() {
        val ana = team("Bo", "Chidi", "Dana")
        ana.together.center.setMode(MatchMode.RINGS_100)
        go(ana)
        play(3_300)
        val pilots = listOf(Bot(ana.engine)) + others.map { Bot(it.engine) }
        val steer = { pilots.forEach(Bot::steer) }
        play(6_000, steer)
        for (name in listOf("You", "Bo", "Chidi", "Dana")) {
            val spoken = rule.onAllNodes(hasContentDescription("$name, ", substring = true)).fetchSemanticsNodes().single()
                .config[SemanticsProperties.ContentDescription].single()
            assertTrue(spoken, spoken.matches(Regex("$name, \\d+/100(, out)?")))
        }
        shot("match-four-rings")
        touch("Hide other players’ balls", steer)
        play(300, steer)
        assertFalse(ana.progress.settings.showsOthers)
        shot("match-four-hidden")
        touch("Show other players’ balls", steer)
        play(300, steer)
        assertTrue(ana.progress.settings.showsOthers)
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

    /**
     * A finger always moves a little, unlike a test's click: buttons must still work (the lobby once ignored every tap).
     * In play, [each] keeps the balls steered: left alone, one rolls on the way it last went, off its bar and out.
     */
    private fun touch(name: String, each: () -> Unit = {}) {
        rule.onAllNodes(hasClickAction() and (hasText(name) or hasContentDescription(name))).onFirst().performTouchInput {
            down(center)
            advanceEventTime(30)
            moveBy(Offset(2f, 1f))
            advanceEventTime(30)
            up()
        }
        play(300, each)
    }

    @Test
    fun aFingerWorksInTheLobbyAfterARematch() {
        val ana = team("Bo")
        go(ana)
        play(16_000)
        assertEquals(MatchPhase.RESULTS, ana.together.match.phase)
        play(4_000)
        others[0].together.center.requestRematch()
        play(300)
        touch("Rematch")
        assertEquals(RunState.COUNTDOWN, ana.runState)
        play(16_000)
        assertEquals(MatchPhase.RESULTS, ana.together.match.phase)
        play(4_000)
        touch("Lobby")
        assertTrue(ana.together.match.lobbyOpen)
        others[0].together.center.requestRematch()
        play(300)
        touch("Start Game")
        assertEquals(RunState.COUNTDOWN, ana.runState)
    }

    @Test
    fun aFingerCanTapReadyInTheLobbyAsATeamPlayer() {
        shadowOf(rule.activity.application).grantPermissions(Manifest.permission.RECORD_AUDIO)
        val zed = player("Zed").also { others += it }
        zed.together.center.createGame()
        play(200)
        val ana = friendly()
        ana.together.join(zed.together.match.hostCode!!)
        play(400)
        assertEquals(MatchPhase.GUEST_LOBBY, ana.together.match.phase)
        assertNull("a question covers the team", ana.together.sheet)
        touch("Ready")
        assertTrue(zed.together.match.canStart)
        zed.together.center.startGame()
        play(17_000)
        assertEquals(MatchPhase.RESULTS, ana.together.match.phase)
        play(4_000)
        touch("Lobby")
        assertEquals(MatchPhase.GUEST_LOBBY, ana.together.match.phase)
        touch("Ready")
        assertTrue(ana.together.match.isReady)
        zed.together.center.requestRematch()
        play(400)
        assertEquals(RunState.COUNTDOWN, ana.runState)
    }

    @Test
    fun arcadeSaysWhenTheCaptainLeftAfterAMatch() {
        shadowOf(rule.activity.application).grantPermissions(Manifest.permission.RECORD_AUDIO)
        val zed = player("Zed").also { others += it }
        zed.together.center.createGame()
        play(200)
        val ana = friendly()
        ana.together.join(zed.together.match.hostCode!!)
        play(400)
        touch("Ready")
        zed.together.center.startGame()
        play(21_000)
        touch("Lobby")
        touch("Ready")
        zed.together.center.leave()
        play(400)
        assertEquals(RunState.TITLE to Screen.ARCADE, ana.runState to ana.screen)
        assertEquals(MatchPhase.IDLE, ana.together.match.phase)
        rule.onNode(hasText("The host left the game.")).assertExists()
    }

    /** Online, the lobby is Play with Friends with only the team's card. */
    @Test
    fun theLobbyOnlineIsArcade() {
        shadowOf(rule.activity.application).grantPermissions(Manifest.permission.RECORD_AUDIO)
        fun players() = showing("Recently Played")
        val ana = friendly()
        ana.together.center.createGame()
        play(200)
        val (zed, bo) = listOf("Zed", "Bo").map { name ->
            player(name).also {
                others += it
                it.together.join(ana.together.match.hostCode!!)
                play(400)
                it.together.center.toggleReady()
                play(300)
            }
        }
        assertTrue(players())
        tap("Start Game")
        val pilots = others.map { Bot(it.engine) }
        // Until she's out and the buttons work.
        var tries = 0
        while (ana.runState != RunState.DEAD && tries++ < 200) play(100) { pilots.forEach(Bot::steer) }
        play(1_500) { pilots.forEach(Bot::steer) }
        assertEquals(RunState.DEAD to MatchPhase.PLAYING, ana.runState to ana.together.match.phase)
        tap("Lobby")
        assertTrue(showing("Play with Friends") && showing("still playing") && showing("once the match is over"))
        assertFalse(showing("Your Team") || players())
        rule.onNode(hasContentDescription("Share game code")).assertDoesNotExist()
        shot("lobby-online-playing")
        tap("Watch Zed")
        assertTrue(ana.together.match.watching)
        play(25_000)
        assertEquals(MatchPhase.RESULTS, ana.together.match.phase)
        tap("Lobby")
        assertEquals(RunState.TITLE to Screen.ARCADE, ana.runState to ana.screen)
        assertTrue("more can be added", showing("Recently Played") && ana.together.match.isInOnlineTeam)
        rule.onNode(hasContentDescription("Share game code")).assertExists()
        assertTrue(showing("to tap Ready."))
        assertFalse(ana.together.match.canStart)
        zed.together.center.requestRematch()
        play(300)
        assertTrue(showing("Waiting for Bo to tap Ready."))
        bo.together.center.requestRematch()
        play(300)
        assertTrue(ana.together.match.canStart)
        shot("lobby-online-ready")

        tap("Leave Game")
        assertTrue(showing("Leave this game?"))
        tap("Stay")
        assertTrue(ana.together.match.isInOnlineTeam)
        tap("Leave Game")
        tap("Leave")
        assertEquals(RunState.TITLE to Screen.ARCADE, ana.runState to ana.screen)
        assertTrue(players())
        assertTrue(zed.together.match.captainLeft)
    }

    /** The team stays together on every screen, and its game starts over whatever is there. */
    @Test
    fun aTeamPlayerElsewhereIsRemindedAndPlays() {
        shadowOf(rule.activity.application).grantPermissions(Manifest.permission.RECORD_AUDIO)
        val zed = player("Zed").also { others += it }
        zed.together.center.createGame()
        play(200)
        // With every mark Home can have, and large counts.
        val ana = friendly {
            earn(rings = 128_450, gems = 1_240)
            recordPlay(PlayDelta(seconds = 60.0))
        }
        ana.together.join(zed.together.match.hostCode!!)
        play(400)
        rule.activity.onBackPressedDispatcher.onBackPressed()
        play(300)
        assertEquals(Screen.HOME, ana.screen)
        assertNull("nothing is asked", ana.together.sheet)
        assertEquals(2, zed.together.match.members.size)
        for (key in listOf("Play with Friends, 2 in your team", "Missions, 1 to claim", "Inventory, Hot forge ready")) rule.onNode(hasContentDescription(key)).assertExists()
        shot("home-in-team")

        ana.open(Screen.SHOP)
        play(300)
        zed.together.center.remindToReady(ana.together.match.myId)
        play(600)
        assertTrue(showing("Zed is waiting for you"))
        shot("get-ready")
        tap("I’m Ready")
        assertTrue(zed.together.match.canStart)

        // In a run alone, which the team's game ends.
        ana.startArcade()
        play(5_000)
        assertEquals(RunState.PLAY, ana.runState)
        val rounds = ana.progress
        zed.together.center.startGame()
        play(400)
        assertEquals(RunState.COUNTDOWN, ana.runState)
        assertEquals(MatchPhase.PLAYING, ana.together.match.phase)
        assertTrue("the run alone is kept", ana.progress != rounds)
        play(17_000)
        assertEquals(MatchPhase.RESULTS, ana.together.match.phase)
    }

    /** The captain's side: Notify by whoever isn't Ready. */
    @Test
    fun theCaptainNotifies() {
        shadowOf(rule.activity.application).grantPermissions(Manifest.permission.RECORD_AUDIO)
        val ana = friendly()
        ana.together.center.createGame()
        play(200)
        val zed = player("Zed").also { others += it }
        zed.together.join(ana.together.match.hostCode!!)
        play(400)
        shot("team-notify")
        tap("Notify Zed to get ready")
        assertTrue(zed.together.match.nudge != null)
        assertTrue(showing("Notified"))
        zed.together.center.answerNudge(ready = true)
        play(300)
        assertTrue(ana.together.match.canStart)
        assertFalse(showing("Notif"))
    }

    @Test
    fun tagTeamRescue() {
        val ana = team("Bo")
        tap("Change the game", part = true)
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
        play(300)
        // Without a profile the page asks for one at once; Not Now is fine too.
        assertTrue(ana.together.sheet is Sheet.MakeProfile)
        tap("Not Now")
        assertNull(ana.together.sheet)
        tap("Share Game Code")
        assertTrue(ana.together.sheet is Sheet.MakeProfile)
        shot("make-profile")
        tap("Make It")
        wait("a profile") { ana.together.player.me != null && ana.together.match.roomOpen }
        play(300)
        val code = ana.together.match.hostCode!!
        assertTrue(showing(InviteCode.formatted(code)))
        shot("team-online")
        assertEquals("alone is no team yet", 0, ana.together.match.teamSize)
        val sent = shadowOf(rule.activity.application).nextStartedActivity
        val text = sent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)!!.getStringExtra(Intent.EXTRA_TEXT)!!
        assertTrue(text, text.contains("https://staylow.io/join/?code=${InviteCode.formatted(code)}&from=Ana"))

        // Bo opens the link.
        val bo = player("Bo").also { others += it }
        assertTrue(bo.together.openLink(text.substringAfter("game: ").substringBefore("\n")))
        assertEquals("Ana", bo.together.center.state.value.linkInvite?.from)
        bo.together.center.joinLinkedGame()
        play(600)
        assertEquals(2, ana.together.match.members.size)
        assertEquals(2, ana.together.match.teamSize)
        wait("the microphone question") { ana.together.sheet is Sheet.Mic }
        play(300)
        shot("mic-reason")
        tap("Not Now")
        wait("voice") { ana.together.talk.status == VoiceState.Status.ON }
        assertTrue(ana.together.talk.micDenied)
        play(200)
        shot("team-voice")
        ana.profile.changeSettings { copy(menuTheme = MenuTheme.DARK) }
        play(300)
        shot("night-team")
        ana.profile.changeSettings { copy(menuTheme = MenuTheme.LIGHT) }
        play(300)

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
        wait("Bo told") { bo.together.match.problem != null }
        assertEquals(MatchProblem.HostLeft, bo.together.match.problem)
    }

    private fun friendly(setUp: Profile.() -> Unit = {}): GameModel {
        val ana = start { changeTogether { copy(profile = """{"id":"7KQ4M2XP","name":"Ana","findable":true,"avatar":"cat"}""") }; setUp() }
        ana.open(Screen.ARCADE)
        wait("friends") { ana.together.player.friendsLoaded && ana.together.player.recent.isNotEmpty() }
        play(200)
        return ana
    }

    @Test
    fun thePlayerIdIsOnTop() {
        val ana = friendly()
        assertTrue(rule.onAllNodes(hasContentDescription("Player ID 7 K Q 4 M 2 X P")).fetchSemanticsNodes().isNotEmpty())
        assertNull("someone with a profile isn't asked for one", ana.together.sheet)
        shot("arcade-player-id")
        ana.profile.changeSettings { copy(menuTheme = MenuTheme.DARK) }
        play(300)
        shot("night-arcade-player-id")
    }

    private fun called(call: String) = synchronized(relay.calls) { relay.calls.any { it.startsWith(call) } }

    @Test
    fun theGroupAsksToJoinAFriendsTeam() {
        relay.game = "\"full\""
        val ana = friendly()
        assertTrue(rule.onAllNodes(hasContentDescription("Bo’s team is full")).fetchSemanticsNodes().isNotEmpty())
        shot("arcade-join-full")
        relay.game = "\"open\""
        ana.together.scope.launch { ana.together.profile.refresh() }
        wait("a place") { rule.onAllNodes(hasContentDescription("Ask to join Bo’s team")).fetchSemanticsNodes().isNotEmpty() }
        play(100)
        shot("arcade-join")
        tap("Ask to join Bo’s team")
        wait("the ask") { called("POST /v1/asks/BBBBBBB2") }
        val asked = { status: String -> relay.waiting = """{"invites":[],"requests":[],"asked":[{"id":"BBBBBBB2","status":"$status"}]}""" }
        asked("asked")
        wait("listed") { ana.together.player.asking?.isListed == true }
        play(100)
        shot("arcade-join-asked")
        relay.game = "\"full\""
        asked("full")
        wait("full") { showing("Their team is full now.") }
        wait("the lock") { rule.onAllNodes(hasContentDescription("Bo’s team is full")).fetchSemanticsNodes().isNotEmpty() }
        wait("taken back") { called("DELETE /v1/asks/BBBBBBB2/sent") }
        play(400)
        shot("arcade-join-filled")

        val bo = player("Bo").also { others += it }
        bo.together.center.createGame()
        play(500)
        val code = bo.together.match.hostCode!!
        // A place again. The yes is an invite, taken without a question.
        relay.waiting = """{"invites":[],"requests":[]}"""
        relay.game = "\"open\""
        ana.together.scope.launch { ana.together.profile.refresh() }
        wait("a place again") { rule.onAllNodes(hasContentDescription("Ask to join Bo’s team")).fetchSemanticsNodes().isNotEmpty() }
        tap("Ask to join Bo’s team")
        wait("sent") { ana.together.player.asking?.isSending == false }
        relay.waiting = """{"invites":[{"id":"BBBBBBB2","name":"Bo","code":"$code","friend":true}],"requests":[]}"""
        wait("joining") { bo.together.match.members.size == 2 }
        assertFalse(showing("Bo invites you to play"))
        assertNull(ana.together.player.asking)
    }

    @Test
    fun aFriendAsksToJoinOurTeam() {
        val ana = friendly()
        ana.together.createGame()
        wait("friends told") { called("""POST /v1/game {"game":"open"}""") }
        relay.waiting = """{"invites":[],"requests":[],"asks":[{"id":"DDDDDDD2","name":"Dee","publicName":"Dee","friend":true}]}"""
        wait("the question") { showing("Dee wants to join your team") }
        play(300)
        shot("ask-join")
        tap("Let Them In")
        wait("the yes") { called("DELETE /v1/asks/DDDDDDD2?answer=yes") }
        wait("the invite") { called("POST /v1/invites/DDDDDDD2") }
        assertEquals(listOf("Dee"), ana.together.match.waiting.map { it.name })
    }

    @Test
    fun plusOnAFriendMakesTheTeam() {
        val ana = friendly()
        assertTrue(showing("Friends") && showing("Recently Played"))
        // Few players: the code is offered too.
        assertEquals(2 to 2, ana.together.player.let { it.friends.size to it.recentStrangers.size })
        assertFalse(showing("Share Game Code"))
        shot("arcade-friends")
        tap("Add Bo to the game")
        wait("the invite") { called("POST /v1/invites/BBBBBBB2") }
        play(300)
        val code = ana.together.match.hostCode!!
        assertTrue(called("""POST /v1/invites/BBBBBBB2 {"code":"$code"}"""))
        assertTrue(showing(InviteCode.formatted(code)) && showing("Invited"))
        assertNull("no share sheet", shadowOf(rule.activity.application).nextStartedActivity)
        shot("arcade-invited")
        // How they stand, as the server hears it.
        for ((status, label) in listOf("playing" to "In a game", "offline" to "Offline", "invited" to "Invited")) {
            relay.waiting = """{"invites":[],"requests":[],"sent":[{"id":"BBBBBBB2","code":"$code","status":"$status"}]}"""
            wait(label) { showing(label) }
            play(100)
            shot("arcade-invited-$status")
        }
        relay.waiting = """{"invites":[],"requests":[],"sent":[{"id":"BBBBBBB2","code":"$code","status":"team"}]}"""
        wait("busy") { rule.onAllNodes(hasContentDescription("In another team")).fetchSemanticsNodes().isNotEmpty() }
        play(100)
        shot("arcade-invited-team")
        // The tick takes it back.
        tap("Bo is in the game")
        wait("taking it back") { called("DELETE /v1/invites/BBBBBBB2/sent") }
        assertTrue(ana.together.match.waiting.isEmpty())

        tap("Recently Played", part = true)
        shot("arcade-recent")
        tap("Add Farid to the game")
        wait("the second invite") { called("POST /v1/invites/FFFFFFF2") }
        val guest = player("Zed").also { others += it }
        guest.together.center.joinCode(code)
        play(500)
        assertTrue(showing("Notify"))
        assertFalse(ana.together.match.canStart)
        assertEquals(listOf("Farid"), guest.together.match.waiting.map { it.name })
        tap("Change the game", part = true)
        shot("arcade-pick-a-game")
        tap("2 v 2")
        assertEquals(MatchMode.TAG_TEAM, guest.together.match.mode)
        assertTrue(showing("needs 4 players (2/4)"))
        shot("arcade-team")
        tap("Change the game", part = true)
        tap("Classic")
        guest.together.center.toggleReady()
        play(200)
        assertTrue(ana.together.match.canStart)

        // Going back keeps the team; leaving it asks.
        rule.activity.onBackPressedDispatcher.onBackPressed()
        play(200)
        assertEquals(Screen.HOME, ana.screen)
        ana.open(Screen.ARCADE)
        play(200)
        tap("Leave Game")
        assertTrue(showing("the game ends for everyone"))
        shot("leave-this-game")
        tap("Stay")
        assertEquals(2, ana.together.match.members.size)
        tap("Remove Zed from the game")
        assertEquals(1, ana.together.match.members.size)
        assertEquals(MatchProblem.Refused("Ana removed you from the team."), guest.together.match.problem)
        tap("Leave Game")
        tap("Leave")
        assertEquals(Screen.ARCADE, ana.screen)
        assertEquals(MatchPhase.IDLE, ana.together.match.phase)
        wait("Farid's invite taken back") { called("DELETE /v1/invites/FFFFFFF2/sent") }
    }

    @Test
    fun joiningWithACodeAndPlaying() {
        val zed = player("Zed").also { others += it }
        zed.together.center.createGame()
        play(200)
        val code = zed.together.match.hostCode!!
        val ana = friendly()
        tap("More", part = true)
        tap("Join with Code")
        val field = rule.onAllNodes(hasSetTextAction()).onFirst()
        for (key in code.lowercase()) {
            field.performTextInput("$key")
            play(50)
        }
        rule.onAllNodes(hasSetTextAction() and hasText(InviteCode.formatted(code))).onFirst().assertExists()
        shot("join-with-code")
        tap("Join")
        play(400)
        assertEquals(Screen.ARCADE to MatchPhase.GUEST_LOBBY, ana.screen to ana.together.match.phase)
        assertTrue(showing("Zed picks the game."))
        assertTrue(rule.onAllNodes(hasContentDescription("Remove", substring = true)).fetchSemanticsNodes().isEmpty())
        // Anyone in the team can add players.
        tap("Add Bo to the game")
        wait("Zed's list") { zed.together.match.waiting.any { it.id == "BBBBBBB2" } }
        assertEquals("their own name, not our nickname", "Bo Lindqvist", zed.together.match.waiting.single().name)
        tap("Ready")
        shot("arcade-guest")
        assertTrue(zed.together.match.canStart)
        zed.together.center.startGame()
        play(400)
        assertEquals(RunState.COUNTDOWN, ana.runState)
        play(3_300)
        ana.engine.armDoubleSpeed()
        assertEquals(com.mujassir.staylow.engine.DoubleSpeedMode.OFF, ana.engine.doubleSpeed)
        // Only a note in a run, and the question never.
        relay.waiting = """{"invites":[{"id":"DDDDDDD2","name":"Dee","code":"ABC234"}],"requests":[]}"""
        wait("the invite") { ana.together.player.gameInvites.isNotEmpty() }
        play(400)
        assertTrue(showing("Dee invites you to play"))
        assertFalse(showing("Not Now"))
        wait("Dee told") { called("""POST /v1/invites {"status":"playing"}""") }
        shot("match-note")
        play(4_500)
        assertFalse(showing("Dee invites you to play"))
    }

    @Test
    fun aFriendAsksInTheMiddleOfAnyMenu() {
        val ana = friendly()
        ana.open(Screen.SHOP)
        relay.waiting = """{"invites":[{"id":"DDDDDDD2","name":"Dee","code":"ABC234","friend":true}],"requests":[{"id":"CCCCCCC2","name":"Chidi","avatar":"dog"}]}"""
        wait("the question") { showing("Dee invites you to play") }
        play(300)
        shot("ask-game")
        wait("Dee told") { called("""POST /v1/invites {"status":"free"}""") }
        tap("Not Now")
        wait("an answer") { called("DELETE /v1/invites/DDDDDDD2?declined=1") }
        play(300)
        assertTrue(showing("Chidi wants to be friends"))
        shot("ask-friend")
        tap("Accept")
        wait("friends") { called("POST /v1/friends/CCCCCCC2") }

        relay.waiting = """{"invites":[{"id":"DDDDDDD2","name":"Dee","code":"XYZ234","friend":false}],"requests":[]}"""
        wait("the next one") { showing("From your recent games") }
        play(300)
        tap("Join")
        play(400)
        assertEquals(Screen.ARCADE, ana.screen)
        assertTrue("nobody has that game", showing("No game with code XYZ-234 is waiting"))
    }

    @Test
    fun voiceInPlay() {
        shadowOf(rule.activity.application).grantPermissions(Manifest.permission.RECORD_AUDIO)
        val ana = start { changeTogether { copy(profile = """{"id":"7KQ4M2XP","name":"Ana","findable":true}""") } }
        ana.open(Screen.ARCADE)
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
    fun theMicrophoneCanBeAllowedLater() {
        val phone = shadowOf(rule.activity.application)
        phone.denyPermissions(Manifest.permission.RECORD_AUDIO)
        val ana = start { changeTogether { copy(profile = """{"id":"7KQ4M2XP","name":"Ana","findable":true}""", micAsked = true) } }
        ana.open(Screen.ARCADE)
        ana.together.shareCode()
        wait("a room") { ana.together.match.roomOpen }
        val bo = other("Bo")
        bo.together.center.joinCode(ana.together.match.hostCode!!)
        play(600)
        wait("voice, listening only") { ana.together.talk.status == VoiceState.Status.ON }
        assertTrue(ana.together.talk.micDenied)
        touch("Turn on microphone")
        assertEquals(Sheet.MicOff, ana.together.sheet)
        shot("mic-off")
        while (phone.nextStartedActivity != null) continue
        touch("Open Settings")
        assertEquals(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, phone.nextStartedActivity.action)
        assertNull(ana.together.sheet)

        phone.grantPermissions(Manifest.permission.RECORD_AUDIO)
        ana.enterForeground()
        wait("voice with the microphone") { ana.together.talk.status == VoiceState.Status.ON && !ana.together.talk.micDenied }
        assertFalse(ana.together.talk.isMuted)
    }

    @Test
    fun aLinkComesBeforeTheFirstLesson() {
        val new = GameModel(rule.activity, MemoryStorage(), TestClock(), sounds = null, parts = testParts(air, relay.url))
        game = new
        show(new)
        assertTrue(new.together.openLink("staylow://join?code=ABC-234&from=Zo%C3%AB"))
        assertFalse(new.together.openLink("https://example.com/staylow/join/?code=ABC-234"))
        play(400)
        assertNull(new.hud.lesson)
        assertEquals(RunState.TITLE to Screen.ARCADE, new.runState to new.screen)
        assertTrue(showing("Zoë invited you to race"))
        assertTrue(new.together.sheet is Sheet.MakeProfile)
        tap("Not Now")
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
        assertTrue(showing("Bo invites you to play"))
        shot("invite-prompt")
        tap("Not Now")
        assertNull(ana.together.match.pendingInvite)
        ana.startArcade()
        play(300)
        assertTrue(bo.together.match.nearby.isEmpty())
    }

    @Test
    fun friendsPages() {
        val ana = start { changeTogether { copy(profile = """{"id":"7KQ4M2XP","name":"Ana","findable":true,"avatar":"cat"}""") } }
        ana.open(Screen.SETTINGS)
        play(200)
        assertFalse("the player isn't in Settings", showing("7KQ4-M2XP") || showing("Share ID"))
        shot("settings-player")
        ana.open(Screen.FRIENDS)
        wait("friends") { ana.together.player.friendsLoaded }
        play(300)
        tap("More, 1 friend request")
        tap("Share My Player ID")
        assertTrue(shadowOf(rule.activity.application).nextStartedActivity.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)!!.getStringExtra(Intent.EXTRA_TEXT)!!.contains("7KQ4-M2XP"))
        ana.together.sheet = Sheet.EditPlayer
        play(300)
        assertTrue(showing("7KQ4-M2XP"))
        shot("edit-player")
        tap("Change avatar")
        play(500)
        shot("edit-player-avatars")
        tap("Skull boss", part = true)
        tap("Done")
        assertTrue("back on the page, not saved yet", showing("7KQ4-M2XP"))
        tap("Find me by name")
        val hidden = { synchronized(relay.calls) { relay.calls.any { it.startsWith("POST /v1/profile") && "\"findable\":false" in it && "\"avatar\":\"toyskull\"" in it } } }
        assertFalse("nothing before Save", hidden())
        tap("Delete Profile")
        shot("delete-profile")
        rule.onAllNodes(hasText("Cancel", ignoreCase = true)).onLast().performClick()
        play(300)
        assertTrue(ana.together.sheet is Sheet.EditPlayer)
        tap("Save")
        wait("the card saved") { ana.together.sheet == null }
        assertTrue(hidden())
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
        rule.activity.onBackPressedDispatcher.onBackPressed()
        play(100)
        tap("More for Bo")
        tap("Play Together")
        assertEquals(Screen.ARCADE, ana.screen)
        wait("the invite") { called("POST /v1/invites/BBBBBBB2") }
    }

    /** A tap on a friend or a recent player opens their profile, on both pages that list them. */
    @Test
    fun playersHaveAProfile() {
        val ana = friendly()
        tap("Recently Played")
        tap("Chidi")
        shot("player-asked-us")
        tap("Accept Friend Request")
        wait("friends") { called("POST /v1/friends/CCCCCCC2") && ana.together.sheet is Sheet.Added }
        tap("OK")
        tap("Farid")
        assertTrue(ana.together.sheet is Sheet.Player)
        assertTrue(showing("FFFF-FFF2") && showing("Last played together") && showing("2 hr ago") && showing("Online"))
        shot("player-recent")
        tap("Add Friend")
        wait("the request") { called("POST /v1/friends/FFFFFFF2") && ana.together.sheet is Sheet.Added }
        tap("OK")

        ana.open(Screen.FRIENDS)
        play(200)
        tap("Bo")
        assertTrue(showing("Bo Lindqvist") && showing("BBBB-BBB2") && showing("Play Together"))
        assertFalse("never met online in the last 30 days", showing("Last played together"))
        shot("player-friend")
        tap("Unpin")
        wait("unpinned") { called("PATCH /v1/friends/BBBBBBB2") }
        assertTrue("still open", ana.together.sheet is Sheet.Player)
        tap("Nickname")
        assertTrue(ana.together.sheet is Sheet.Nickname)
        tap("Cancel")

        // Also from the menu.
        tap("More for Dee")
        tap("View Profile")
        shot("player-friend-offline")
        tap("Block")
        assertTrue(ana.together.sheet is Sheet.Block)
        tap("Cancel")
        tap("Bo")
        tap("Play Together")
        assertEquals(Screen.ARCADE, ana.screen)
        assertNull(ana.together.sheet)
        wait("the invite") { called("POST /v1/invites/BBBBBBB2") }
    }

    @Test
    @Config(qualifiers = "w360dp-h640dp-xhdpi")
    fun aProfileFitsASmallPhone() {
        val ana = friendly()
        ana.profile.changeSettings { copy(menuTheme = MenuTheme.DARK) }
        tap("Bo")
        shot("night-player-friend-small")
    }

    @Test
    fun invitesAreLookedForOftenUntilTheServerHasEnough() {
        val ana = friendly()
        val looks = { synchronized(relay.calls) { relay.calls.count { it == "GET /v1/invites" } } }
        val before = looks()
        // At most 4.8 seconds.
        wait("a look every second") { looks() >= before + 3 }
        relay.waiting = """{"slow":true}"""
        val quick = looks()
        wait("told to slow down") { ana.together.profile.invitesSlow }
        play(4_000)
        assertTrue("${looks() - quick}", looks() - quick <= 2)
    }

    /** On the live line an invite shows without a look, also in a run; the line is gone in the background. */
    @Test
    fun invitesComeAtOnceOnTheLiveLine() {
        relay.hasLine = true
        val ana = friendly()
        val looks = { synchronized(relay.calls) { relay.calls.count { it == "GET /v1/invites" } } }
        wait("live") { ana.together.profile.invitesLive.value && relay.line != null }
        play(600)
        val before = looks()
        ana.open(Screen.SHOP)
        play(5_000)
        assertEquals("nothing to look for", before, looks())
        relay.line!!.send("""{"invites":[{"id":"DDDDDDD2","name":"Dee","code":"ABC234","friend":true}],"requests":[]}""")
        wait("the question") { showing("Dee invites you to play") }
        assertEquals(before, looks())
        ana.together.enterBackground()
        wait("closed") { relay.line == null }
        assertFalse(ana.together.profile.invitesLive.value)
        ana.together.enterForeground()
        wait("live again") { ana.together.profile.invitesLive.value && relay.line != null }
    }

    /** Nearby players have profiles too: friends can be made, but there's nobody to report to. */
    @Test
    fun addAFriendOverWifiAndAfterAMatch() {
        val ana = start { changeTogether { copy(profile = profileOf("7KQ4M2XP", "Ana")) } }
        ana.open(Screen.MULTIPLAYER)
        val bo = player("Bo") { changeTogether { copy(profile = profileOf("HHHHHHH2", "Bo")) } }.also { others += it }
        bo.open(Screen.MULTIPLAYER)
        val cy = other("Chidi")
        play(400)
        for (guest in others) {
            tap("Add ${guest.together.playerName}")
            guest.acceptInvite()
            play(400)
        }
        shot("team-nearby-profiles")
        tap("More for Bo")
        assertTrue(showing("Add Friend") && !showing("Report") && !showing("Block"))
        shot("menu-nearby")
        tap("Cancel")
        tap("Remove Chidi from the team")
        assertEquals(listOf("Ana", "Bo"), ana.together.match.members.map { it.name })
        assertEquals(MatchPhase.DISCOVERING, cy.together.match.phase)
        others -= cy
        go(ana)
        play(16_000)
        wait("a result") { ana.together.match.outcome != null }
        play(4_500)
        shot("match-menu")
        tap("More for Bo")
        tap("Add Friend")
        wait("the request") { called("POST /v1/friends/HHHHHHH2") }
    }

    /** A friend has no menu in the team or after a match; the others keep theirs, until they're friends (#107). */
    @Test
    fun aFriendHasNoMenuInTheTeamOrAfterAMatch() {
        val ana = start { changeTogether { copy(profile = profileOf("7KQ4M2XP", "Ana")) } }
        ana.open(Screen.MULTIPLAYER)
        for ((name, id) in listOf("Bo" to "BBBBBBB2", "Chidi" to "CCCCCCC2")) {
            player(name) { changeTogether { copy(profile = profileOf(id, name)) } }.also { others += it }.open(Screen.MULTIPLAYER)
        }
        play(400)
        for (guest in others) {
            tap("Add ${guest.together.playerName}")
            guest.acceptInvite()
            play(400)
        }
        fun hasMenu(name: String) = rule.onAllNodes(hasContentDescription("More for $name")).fetchSemanticsNodes().isNotEmpty()
        wait("the friends") { ana.together.player.friendsLoaded }
        play(200)
        shot("team-friend-no-menu")
        assertEquals(listOf(false, true), listOf(hasMenu("Bo"), hasMenu("Chidi")))
        go(ana)
        play(16_000)
        wait("a result") { ana.together.match.outcome != null }
        play(4_500)
        shot("match-friend-no-menu")
        assertEquals(listOf(false, true), listOf(hasMenu("Bo"), hasMenu("Chidi")))
        tap("More for Chidi")
        tap("Accept Friend Request")
        wait("friends with Chidi") { !hasMenu("Chidi") }
        play(200)
        shot("match-friends-no-menu")
    }

    @Test
    fun blockingTheHostAfterAMatchLeavesIt() {
        shadowOf(rule.activity.application).grantPermissions(Manifest.permission.RECORD_AUDIO)
        val bo = other("Bo")
        bo.together.center.createGame()
        play(300)
        val ana = start { changeTogether { copy(profile = profileOf("7KQ4M2XP", "Ana")) } }
        ana.open(Screen.ARCADE)
        ana.together.join(bo.together.match.hostCode!!)
        play(600)
        ana.together.center.toggleReady()
        play(300)
        bo.together.center.startGame()
        play(16_000)
        wait("a result") { ana.together.match.outcome != null }
        play(4_500)
        tap("More for Bo")
        tap("Block")
        assertTrue(showing("You’ll leave this team."))
        tap("Block")
        wait("home") { ana.runState == RunState.TITLE }
        assertEquals(Screen.HOME to MatchPhase.IDLE, ana.screen to ana.together.match.phase)
    }

    private fun profileOf(id: String, name: String) = """{"id":"$id","name":"$name","findable":true,"avatar":"cat"}"""

    private companion object {
        const val STEP = 16L
    }
}
