package com.mujassir.staylow.net

import com.mujassir.staylow.engine.FieldSize
import com.mujassir.staylow.engine.MatchBars
import com.mujassir.staylow.engine.MatchMode
import com.mujassir.staylow.engine.MatchOutcome
import com.mujassir.staylow.engine.MatchPlayer
import com.mujassir.staylow.engine.RunState
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

@OptIn(ExperimentalCoroutinesApi::class)
class MatchCenterTest {
    private fun world(body: suspend TestScope.(World) -> Unit) = runTest { body(World(this)) }

    private fun TestScope.seconds(s: Double) = advanceTimeBy((s * 1000).toLong())

    /** Until something is so, for at most [limit] seconds. */
    private fun TestScope.until(limit: Double = 300.0, what: String = "", done: () -> Boolean) {
        var left = limit
        while (!done()) {
            assertTrue("never happened: $what", left > 0)
            seconds(0.1)
            left -= 0.1
        }
    }

    /** A team over the internet: the first phone is captain. */
    private fun TestScope.team(world: World, count: Int, mode: MatchMode = MatchMode.SURVIVE): List<Phone> {
        val sizes = listOf(FieldSize(393.0, 852.0), FieldSize(480.0, 1000.0), FieldSize(360.0, 640.0), FieldSize(412.0, 915.0))
        val phones = (0 until count).map { world.phone(listOf("Ana", "Bo", "Cy", "Di")[it], "PHONE00$it", sizes[it]) }
        val captain = phones[0]
        captain.center.openPage()
        captain.center.shareCode()
        seconds(1.0)
        for (guest in phones.drop(1)) {
            guest.center.openPage()
            guest.center.joinCode(captain.state.hostCode!!)
            seconds(1.0)
        }
        captain.center.setMode(mode)
        seconds(0.5)
        phones.forEach { p -> assertEquals(count, p.state.members.size) }
        // Came with a code: ready only when they say so.
        assertFalse(captain.state.canStart)
        phones.drop(1).forEach {
            assertEquals(MatchPhase.GUEST_LOBBY, it.state.phase)
            it.center.toggleReady()
        }
        seconds(0.5)
        return phones
    }

    private fun Phone.outcome() = state.outcome

    @Test
    fun theMatchsBarsComeFromEveryonesCareerAndSeason() = world { world ->
        val phones = listOf(world.phone("Ana", "PHONE000"), world.phone("Bo", "PHONE001"))
        phones[0].ladder = MatchBars.Player(career = 2, season = 2) // Striker in Gold
        phones[1].ladder = MatchBars.Player(career = 3, season = 1) // Veteran in Silver
        phones[0].center.openPage()
        phones[0].center.shareCode()
        seconds(1.0)
        phones[1].center.openPage()
        phones[1].center.joinCode(phones[0].state.hostCode!!)
        seconds(1.0)
        assertEquals("Moving, Crumbling", phones[0].state.barsNote)
        assertEquals("the guest sees the same line", "Moving, Crumbling", phones[1].state.barsNote)
        phones[1].center.toggleReady()
        seconds(0.5)
        phones[0].center.startGame()
        until(what = "both started") { phones.all { it.starts == 1 } }
        assertEquals(listOf(2, 2), phones.map { it.startBars })
    }

    @Test
    fun anOlderVersionKeepsTheMatchPlain() = world { world ->
        val phones = listOf(world.phone("Ana", "PHONE000"), world.phone("Bo", "PHONE001"))
        phones[0].ladder = MatchBars.Player(career = 5, season = 5)
        phones[1].ladder = null
        phones[0].center.openPage()
        phones[0].center.shareCode()
        seconds(1.0)
        phones[1].center.openPage()
        phones[1].center.joinCode(phones[0].state.hostCode!!)
        seconds(1.0)
        assertNull(phones[0].state.barsNote)
        phones[1].center.toggleReady()
        seconds(0.5)
        phones[0].center.startGame()
        until(what = "both started") { phones.all { it.starts == 1 } }
        assertEquals(listOf(0, 0), phones.map { it.startBars })
    }

    @Test
    fun twoPhonesPlayOnlineFromCodeToRematch() = world { world ->
        val (ana, bo) = team(world, 2)
        val code = ana.state.hostCode!!
        assertTrue(InviteCode.isValid(code))
        assertTrue(ana.shared.single().contains(InviteCode.formatted(code)))
        // Voice started for both.
        assertTrue(ana.state.canStart)
        assertEquals(listOf(code), ana.voiceRooms)
        assertEquals(listOf(code), bo.voiceRooms)
        assertEquals("IDONE000", bo.state.playerIds["PHONE000"])

        ana.plays = true
        ana.center.startGame()
        seconds(0.2)
        assertEquals(MatchPhase.PLAYING, bo.state.phase)
        assertEquals(MatchMode.SURVIVE, bo.engine.match)
        // GO at the same moment on both, though one heard of it later.
        until(5.0) { ana.engine.state == RunState.PLAY }
        seconds(0.05)
        assertEquals(RunState.PLAY, bo.engine.state)
        assertEquals(ana.engine.elapsed, bo.engine.elapsed, 0.08)

        seconds(1.0)
        assertTrue(bo.engine.ghosts.single().id == "PHONE000" && bo.state.opponents.single().score >= 0)
        until(what = "results") { ana.state.phase == MatchPhase.RESULTS && bo.state.phase == MatchPhase.RESULTS }
        // Bo never moved, so Ana is the last one standing the moment Bo is out.
        assertTrue(ana.state.myResult!!.finished)
        assertEquals(setOf(ana.outcome(), bo.outcome()), if (ana.state.myResult!!.score == 0) setOf(MatchOutcome.DRAW) else setOf(MatchOutcome.WIN, MatchOutcome.LOSE))

        bo.center.requestRematch()
        seconds(0.5)
        assertEquals(1, ana.starts)
        assertTrue(ana.state.everyoneWantsRematch)
        ana.center.requestRematch()
        seconds(0.5)
        assertEquals(2, ana.starts)
        assertEquals(2, bo.starts)
        assertNull(bo.state.outcome)
        assertFalse(bo.state.meWantsRematch)
    }

    @Test
    fun everyModeEndsWithTheSameResultOnEveryPhone() = world { world ->
        for (mode in MatchMode.entries.filter { !it.isTeam }) {
            val phones = team(World(this), 3, mode)
            phones.forEach { it.plays = true }
            phones[0].center.startGame()
            until(900.0, "$mode") { phones.all { it.state.phase == MatchPhase.RESULTS } }
            val wins = phones.count { it.outcome() == MatchOutcome.WIN }
            val draws = phones.count { it.outcome() == MatchOutcome.DRAW }
            assertTrue("$mode: $wins wins, $draws draws", wins == 1 && draws == 0 || wins == 0 && draws >= 2)
            for (phone in phones) for (other in phone.state.opponents) {
                assertEquals("$mode", phones.first { it.id == other.id }.state.myResult, other.result)
            }
        }
    }

    /** Every mix of old and new versions: each ball reaches each phone, and only once. */
    @Test
    fun ballsReachEveryoneOnceWithOldAndNewVersions() = world { _ ->
        for (mix in 0 until 16) {
            val world = World(this)
            (0 until 4).filter { mix and (1 shl it) != 0 }.forEach { world.older += "PHONE00$it" }
            val phones = team(world, 4)
            phones[0].center.startGame()
            until(6.0, "the start") { phones.all { it.engine.state == RunState.PLAY } }
            val rooms = world.everyRoom()
            rooms.forEach { it.lines.clear(); it.got.clear() }
            seconds(1.0)
            for (room in rooms) {
                val balls = room.got.mapNotNull { NetMsg.decode(it) as? NetMsg.Ball }
                assertEquals("mix $mix", phones.map { it.id }.toSet() - room.member, balls.map { it.from }.toSet())
                assertEquals("mix $mix, twice", balls.size, balls.map { it.from to it.t }.toSet().size)
            }
            if (mix == 0) for (room in rooms) assertTrue("${room.lines.size}", room.lines.count { NetMsg.decode(it) is NetMsg.Ball } <= 16)
            phones.forEach { it.center.leave() }
            seconds(1.0)
        }
    }

    /** The others' balls keep coming without the captain: that isn't the captain being there. */
    @Test
    fun aSilentCaptainIsNoticedWhileTheOthersPlayOn() = world { world ->
        val phones = team(world, 3)
        phones.forEach { it.plays = true }
        phones[0].center.startGame()
        until(6.0, "the start") { phones.all { it.engine.state == RunState.PLAY } }
        world.cut += "PHONE000"
        seconds(3.0)
        phones.drop(1).forEach { assertTrue(it.state.reconnecting && !it.state.cancelled) }
        seconds(3.0)
        // Called off, as when the captain leaves.
        phones.drop(1).forEach { assertTrue(it.state.cancelled) }
    }

    @Test
    fun tagTeamRescuesAPartner() = world { world ->
        val (ana, bo) = team(world, 2, MatchMode.TAG_DUO)
        bo.plays = true
        ana.center.startGame()
        until(60.0, "Ana down") { ana.state.myRescue != null }
        seconds(0.2)
        assertEquals(10, bo.state.opponents.single().rescue!!.need)
        assertTrue("Partner down! Get rings!" in bo.popups)
        assertFalse(bo.engine.teamBonus)
        // A ring taken just now may still be on its way.
        until(1.0, "the same count") { ana.state.myRescue?.got == bo.state.opponents.single().rescue?.got }
        until(200.0, "rescue or both down") { ana.state.teamRescues == 1 || ana.state.phase == MatchPhase.RESULTS }
        if (ana.state.teamRescues == 1) {
            seconds(0.2)
            assertEquals(1, bo.gems)
            assertEquals(1, bo.state.teamRescues)
            assertTrue(bo.engine.teamBonus)
            assertTrue(ana.engine.state == RunState.COUNTDOWN || ana.engine.state == RunState.PLAY)
        }
        until(600.0, "end") { ana.state.phase == MatchPhase.RESULTS && bo.state.phase == MatchPhase.RESULTS }
        assertEquals(MatchOutcome.DRAW, ana.outcome())
        assertEquals(ana.state.teamGemsWon, bo.state.teamGemsWon)
        assertEquals(bo.gems, bo.state.gemsWon)
    }

    @Test
    fun twoAgainstTwo() = world { world ->
        val phones = team(world, 4, MatchMode.TAG_TEAM)
        assertEquals(listOf(0, 1, 0, 1), phones.map { it.state.myTeam })
        phones[0].plays = true
        phones[2].plays = true
        phones[0].center.startGame()
        until(900.0, "2v2") { phones.all { it.state.phase == MatchPhase.RESULTS } }
        assertEquals(phones[0].outcome(), phones[2].outcome())
        assertEquals(phones[1].outcome(), phones[3].outcome())
        assertEquals(MatchOutcome.WIN, phones[0].outcome())
        assertEquals(MatchOutcome.LOSE, phones[1].outcome())
    }

    @Test
    fun aGuestWhoLeavesLosesAndTheRestPlayOn() = world { world ->
        val (ana, bo, cy) = team(world, 3)
        listOf(ana, bo, cy).forEach { it.plays = true }
        ana.center.startGame()
        seconds(4.0)
        bo.center.exitToHome()
        assertEquals(1, bo.leaves)
        assertEquals(MatchPhase.IDLE, bo.state.phase)
        seconds(0.5)
        for (phone in listOf(ana, cy)) {
            val left = phone.state.opponents.first { it.id == bo.id }
            assertTrue(left.gone && left.result!!.forfeit)
        }
        until(900.0) { ana.state.phase == MatchPhase.RESULTS && cy.state.phase == MatchPhase.RESULTS }
        ana.center.requestRematch()
        cy.center.requestRematch()
        seconds(0.5)
        assertEquals(listOf(ana.id, cy.id), cy.state.members.map { it.id })
        assertEquals(2, cy.starts)
        assertEquals(1, bo.starts)
    }

    @Test
    fun theCaptainLeavingEndsTheMatch() = world { world ->
        val (ana, bo) = team(world, 2)
        bo.plays = true
        ana.center.startGame()
        seconds(6.0)
        ana.center.leave()
        until(60.0) { bo.state.phase == MatchPhase.RESULTS }
        // Nobody else is left: Bo wins, by forfeit.
        if (bo.state.myResult!!.score > 0) assertEquals(MatchOutcome.WIN, bo.outcome())
        assertFalse(bo.state.canRematch)

        val (di, _, em) = team(World(this), 3)
        di.center.startGame()
        seconds(3.5)
        di.center.leave()
        seconds(0.5)
        assertTrue(em.state.cancelled)
        assertNull(em.outcome())
        assertTrue(em.state.captainLeft)
        em.center.openLobby()
        assertEquals(MatchPhase.DISCOVERING, em.state.phase)
        assertEquals(listOf(true), em.teamShown)
    }

    @Test
    fun aSilentPhoneIsDroppedAfterFiveSeconds() = world { world ->
        val (ana, bo) = team(world, 2)
        ana.plays = true
        ana.center.startGame()
        seconds(3.2)
        world.cut += bo.id
        seconds(3.0)
        assertTrue(ana.state.reconnecting)
        assertFalse(ana.state.opponents.single().gone)
        seconds(3.0)
        assertTrue(ana.state.opponents.single().gone)
        until(30.0) { ana.state.phase == MatchPhase.RESULTS }
    }

    @Test
    fun awayForTooLongForfeits() = world { world ->
        val (ana, bo) = team(world, 2)
        ana.plays = true
        ana.center.startGame()
        seconds(4.0)
        bo.goAway()
        seconds(3.0)
        bo.center.enterForeground()
        seconds(4.0)
        assertNull(bo.ended)
        bo.goAway()
        seconds(5.5)
        assertTrue(bo.ended!!.forfeit)
        assertEquals(MatchOutcome.LOSE, bo.outcome())
    }

    @Test
    fun codesThatDontWork() = world { world ->
        val bo = world.phone("Bo", "B0000000")
        bo.center.openPage()
        bo.center.joinCode("uyu-234")
        assertEquals("game UYU-234", bo.state.joiningName)
        seconds(1.0)
        assertEquals(MatchPhase.DISCOVERING, bo.state.phase)
        assertTrue((bo.state.problem as MatchProblem.Refused).reason.startsWith("No game with code UYU-234 is waiting."))
        bo.center.joinCode("nope")
        assertEquals(MatchPhase.DISCOVERING, bo.state.phase)

        world.noProfile += bo.id
        bo.center.shareCode()
        seconds(1.0)
        assertNull(bo.state.hostCode)
        assertTrue((bo.state.problem as MatchProblem.Refused).reason.startsWith("You need a player profile"))
        assertTrue(bo.shared.isEmpty())
    }

    @Test
    fun aTakenCodeIsSwappedForAnother() = world { world ->
        val ana = world.phone("Ana", "A0000000")
        ana.center.openPage()
        ana.center.shareCode()
        val first = ana.state.hostCode!!
        world.taken += first
        // It was already asked for: the answer is on its way. Ask again with it taken.
        ana.center.leave()
        ana.center.joinCode(first)
        seconds(1.0)
        // Our own link, held by someone else now: say so.
        assertTrue((ana.state.problem as MatchProblem.Refused).reason.startsWith("That code is in use"))
        assertNotEquals(first, ana.state.hostCode)
    }

    @Test
    fun aDroppedRoomOpensAgainWithTheSameCode() = world { world ->
        val ana = world.phone("Ana", "A0000000")
        ana.center.openPage()
        ana.center.shareCode()
        seconds(1.0)
        val code = ana.state.hostCode!!
        world.hostRoom(code).breaks()
        seconds(0.5)
        assertFalse(ana.state.roomOpen)
        seconds(1.0)
        assertTrue(ana.state.roomOpen)
        assertEquals(code, ana.state.hostCode)
        assertEquals(1, ana.shared.size)
    }

    @Test
    fun aLinkShowsACardAndOurOwnMakesUsCaptainAgain() = world { world ->
        val ana = world.phone("Ana", "A0000000")
        val bo = world.phone("Bo", "B0000000")
        ana.center.openPage()
        ana.center.shareCode()
        seconds(1.0)
        val link = InviteCode.link(ana.state.hostCode!!, "Ana")
        assertFalse(bo.center.openLink("https://example.com/staylow/join/?code=UYU-234"))
        assertTrue(bo.center.openLink(link))
        assertEquals("Ana", bo.state.linkInvite!!.from)
        assertEquals(listOf(true), bo.teamShown)
        bo.center.joinLinkedGame()
        seconds(1.0)
        assertEquals(MatchPhase.GUEST_LOBBY, bo.state.phase)
        val code = ana.state.hostCode
        ana.center.leave()
        seconds(1.0)
        assertEquals(MatchProblem.HostLeft, bo.state.problem)
        assertTrue(ana.center.openLink(link))
        seconds(1.0)
        assertTrue(ana.state.isHost && ana.state.roomOpen)
        assertEquals(code, ana.state.hostCode)
    }

    @Test
    fun nearbyJoinReadyAndStart() = world { world ->
        val ana = world.phone("Ana", "A0000000")
        val bo = world.phone("fuck", "B0000000")
        ana.center.openPage()
        bo.center.openPage()
        seconds(0.5)
        assertEquals("Player", ana.state.nearby.single().name)
        ana.center.beginSetup()
        ana.center.setMode(MatchMode.SPRINT_60)
        seconds(0.5)
        assertEquals(NearbyPlayer.Status.SettingUp, bo.state.nearby.single().status)
        ana.center.openGame()
        seconds(0.5)
        val game = bo.state.games.single()
        assertEquals(MatchMode.SPRINT_60, game.mode)
        bo.center.join(game)
        seconds(0.5)
        assertEquals(MatchPhase.GUEST_LOBBY, bo.state.phase)
        // Came by the list: ready only when they say so.
        assertFalse(ana.state.canStart)
        assertTrue(ana.state.hasNearbyMembers)
        assertFalse(ana.center.canInviteOnline)
        bo.center.toggleReady()
        seconds(0.5)
        assertTrue(ana.state.canStart)
        ana.center.startGame()
        seconds(0.5)
        assertEquals(MatchPhase.PLAYING, bo.state.phase)
        assertTrue(bo.voiceRooms.isEmpty())
    }

    @Test
    fun askToJoin() = world { world ->
        val ana = world.phone("Ana", "A0000000")
        val bo = world.phone("Bo", "B0000000")
        val cy = world.phone("Cy", "C0000000")
        ana.center.openPage()
        bo.center.openPage()
        // On the menus, not on Multiplayer.
        cy.center.setPresence(true)
        seconds(0.5)
        fun seen(phone: Phone, id: String) = phone.state.nearby.first { it.id == id }
        assertEquals(NearbyPlayer.Status.Away, seen(ana, cy.id).status)
        ana.center.add(seen(ana, bo.id))
        seconds(0.5)
        assertTrue(ana.state.isHost)
        assertEquals("Ana", bo.state.pendingInvite!!.hostName)
        bo.center.acceptInvite()
        seconds(0.5)
        // Asked by the captain: ready at once.
        assertTrue(ana.state.canStart)
        assertTrue(ana.state.invites.isEmpty())

        // A guest asks the captain to add someone.
        bo.center.add(seen(bo, cy.id))
        seconds(0.5)
        assertTrue(cy.id in bo.state.askedCaptain)
        assertEquals(InviteAnswer.ASKED, ana.state.invites[cy.id])
        cy.center.declineInvite()
        seconds(0.5)
        assertEquals(InviteAnswer.DECLINED, ana.state.invites[cy.id])
        ana.center.add(seen(ana, cy.id))
        seconds(31.0)
        assertEquals(InviteAnswer.NO_ANSWER, ana.state.invites[cy.id])
        assertNull(cy.state.pendingInvite)
    }

    @Test
    fun turnedAway() = world { world ->
        val phones = team(world, 4)
        val em = world.phone("Em", "E0000000")
        em.center.openPage()
        em.center.joinCode(phones[0].state.hostCode!!)
        seconds(1.0)
        assertTrue((em.state.problem as MatchProblem.Refused).reason.endsWith("is full."))
        // Another version of the game.
        val other = World(this)
        val ana = other.phone("Ana", "A0000000")
        ana.center.openPage()
        ana.center.shareCode()
        seconds(1.0)
        val heard = ArrayList<NetMsg?>()
        val old = other.relay.open(ana.state.hostCode!!, RoomRole.GUEST, "OLD") { if (it is RoomEvent.Line) heard += NetMsg.decode(it.text) }
        seconds(0.5)
        old.send(NetMsg.Hello("OLD", "Old", "0.9", 10).encoded(), null)
        old.send("not a message", null)
        old.send("""{"unknown":{}}""", null)
        seconds(0.5)
        assertEquals("That phone has a different version of Stay Low.", (heard.first { it is NetMsg.Refused } as NetMsg.Refused).reason)
        assertEquals(1, ana.state.members.size)
    }

    @Test
    fun blockingSomeoneParts() = world { world ->
        val (ana, bo, cy) = team(world, 3)
        ana.center.partWays(ana.state.playerIds.getValue(bo.id))
        seconds(0.5)
        assertEquals(listOf(ana.id, cy.id), cy.state.members.map { it.id })
        assertTrue(bo.id in ana.silenced)
        assertEquals(MatchPhase.DISCOVERING, bo.state.phase)
        cy.center.partWays(cy.state.playerIds.getValue(ana.id))
        assertEquals(MatchPhase.DISCOVERING, cy.state.phase)
    }

    @Test
    fun aStartWithoutUsOrWithTooManyIsNotTrusted() = world { world ->
        val bo = world.phone("Bo", "B0000000")
        val host = world.relay.open("UYU234", RoomRole.HOST, "EVIL") {}
        bo.center.openPage()
        bo.center.joinCode("UYU234")
        seconds(0.5)
        fun send(message: NetMsg) = host.send(message.encoded(), null)
        val me = MatchPlayer(bo.id, "Bo")
        send(NetMsg.Lobby(MatchMode.SURVIVE, listOf(MatchPlayer("EVIL", "whore")) + List(20) { MatchPlayer("x$it", "x") }, emptyList()))
        seconds(0.5)
        assertEquals(4, bo.state.members.size)
        assertEquals("Player", bo.state.hostName)
        send(NetMsg.Start(1uL, MatchMode.SURVIVE, 3000, listOf(MatchPlayer("EVIL", "E"))))
        seconds(0.5)
        assertEquals(0, bo.starts)
        send(NetMsg.Start(1uL, MatchMode.SURVIVE, 999_999_999, listOf(MatchPlayer("EVIL", "E"), me)))
        seconds(0.5)
        assertNotNull(bo.engine.match)
        assertTrue(bo.engine.countdownRemaining <= 10)
        send(NetMsg.Ball("EVIL", 1.0, 1e300, -1e300, 5, Int.MAX_VALUE, -5, -5))
        seconds(3.0)
        assertEquals(RunState.COUNTDOWN, bo.engine.state)
        // Then it goes quiet, and Bo is free again.
        seconds(3.0)
        assertTrue(bo.state.opponents.single().gone)
    }
}
