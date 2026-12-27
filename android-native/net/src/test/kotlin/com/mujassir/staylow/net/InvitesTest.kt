package com.mujassir.staylow.net

import com.mujassir.staylow.engine.MatchMode
import com.mujassir.staylow.engine.MatchPlayer
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Asking players into an online game with +, from the captain's phone and from the team's. */
@OptIn(ExperimentalCoroutinesApi::class)
class InvitesTest {
    @Test
    fun howOftenInvitesAreLookedFor() {
        fun wait(place: InvitePlace, answered: Boolean = true, slow: Boolean = false, live: Boolean = false) =
            inviteWait(place, answered, slow, live)
        assertEquals(listOf(1, 2, 5), InvitePlace.entries.map { wait(it) })
        for (place in InvitePlace.entries) {
            assertEquals("past the day's limit", 5, wait(place, slow = true))
            assertEquals("offline or a busy server", 5, wait(place, answered = false))
            assertEquals("told on the live line", 30, wait(place, live = true))
            assertEquals(30, wait(place, slow = true, live = true))
            assertEquals(5, wait(place, answered = false, live = true))
        }
    }

    @Test
    fun theInviteLineComesBack() {
        fun wait(end: InviteLine.End, misses: Int = 1) =
            InviteLine.retryWait(end, misses, 0.0)..InviteLine.retryWait(end, misses, 1.0)
        assertEquals("soon, but not every phone at once", 0.5..4.5, wait(InviteLine.End.Dropped, 0))
        assertEquals(1.0..2.0, wait(InviteLine.End.Refused(null)))
        assertEquals("never longer", 15.0..30.0, wait(InviteLine.End.Refused(500), 20))
        assertEquals("with a new token", 1.0..2.0, wait(InviteLine.End.Refused(401)))
        assertEquals("an older relay", 60.0..90.0, wait(InviteLine.End.Refused(404)))
    }

    private val cy = WaitingFriend(CY, "Cyril", publicName = "Cy", avatar = "dog")
    private val di = WaitingFriend(DI, "Di")

    private fun world(body: suspend TestScope.(World) -> Unit) = runTest {
        body(World(this).also { it.playerIds += mapOf("A0000000" to ANA, "B0000000" to BO, "C0000000" to CY, "D0000000" to DI) })
    }

    private fun TestScope.seconds(s: Double) = advanceTimeBy((s * 1000).toLong())
    private fun names(phone: Phone) = phone.state.waiting.map { it.name }

    /** Ana's game, with Bo in it. */
    private fun TestScope.anaAndBo(world: World): Pair<Phone, Phone> {
        val ana = world.phone("Ana", "A0000000")
        ana.center.createGame()
        seconds(1.0)
        return ana to join(world, "Bo", "B0000000", ana.state.hostCode!!)
    }

    private fun TestScope.join(world: World, name: String, id: String, code: String) = world.phone(name, id).also {
        it.center.joinCode(code)
        seconds(1.0)
        assertEquals(MatchPhase.GUEST_LOBBY, it.state.phase)
    }

    @Test
    fun plusOnArcadeMakesAGameAndAsksThem() = world { world ->
        val ana = world.phone("Ana", "A0000000")
        // Both tapped before the room is open.
        ana.center.invite(cy)
        ana.center.invite(di)
        assertEquals(MatchPhase.HOST_LOBBY, ana.state.phase)
        assertEquals(listOf("Cyril", "Di"), names(ana))
        assertTrue(world.invites.isEmpty())
        seconds(1.0)
        val code = ana.state.hostCode!!
        assertEquals(mapOf((ana.id to CY) to code, (ana.id to DI) to code), world.invites)
        // No share sheet, and no note when all went out.
        assertTrue(ana.shared.isEmpty())
        assertNull(ana.state.friendsNote)
        assertEquals(1, ana.state.openSeats)

        val guest = join(world, "Cy", "C0000000", code)
        assertEquals(listOf("Di"), names(ana))
        // Our nickname for them stays here.
        assertEquals(listOf("Di"), names(guest))
        assertTrue(ana.state.isMember(CY) && guest.state.isMember(ANA))
        assertEquals("cat", ana.state.members.last().avatar)
        assertFalse(ana.state.isReady || CY in ana.state.readyIds || ana.state.canStart)

        ana.center.stopWaiting(DI)
        seconds(0.5)
        assertTrue(names(guest).isEmpty())
        assertFalse(ana.id to DI in world.invites)
    }

    @Test
    fun aTakenCodeStillAsksWithTheNewOne() = world { world ->
        val ana = world.phone("Ana", "A0000000")
        world.takesNext = true
        ana.center.invite(cy)
        val first = ana.state.hostCode!!
        seconds(1.0)
        assertNotEquals(first, ana.state.hostCode)
        assertEquals(ana.state.hostCode, world.invites[ana.id to CY])
        assertEquals(listOf("Cyril"), names(ana))
    }

    @Test
    fun takenOffBeforeTheRoomOpensIsNotAsked() = world { world ->
        val ana = world.phone("Ana", "A0000000")
        ana.center.invite(cy)
        ana.center.stopWaiting(CY)
        seconds(1.0)
        assertTrue(world.invites.isEmpty())
        assertTrue(ana.state.roomOpen)
    }

    @Test
    fun anInviteThatDoesntSendIsSaid() = world { world ->
        val ana = world.phone("Ana", "A0000000")
        world.inviteProblem = RelayFailure.Refused("You're sending invites too fast.")
        ana.center.invite(cy)
        seconds(1.0)
        assertTrue(names(ana).isEmpty())
        assertEquals("Couldn't send the invite. You're sending invites too fast.", ana.state.friendsNote)
        world.inviteProblem = null
        ana.center.invite(cy)
        assertNull(ana.state.friendsNote)
        seconds(1.0)
        assertEquals(listOf("Cyril"), names(ana))
        // A relay without invites: the code goes out by hand.
        world.inviteProblem = RelayFailure.Refused("not found")
        ana.center.invite(di)
        seconds(1.0)
        assertEquals(1, ana.shared.size)
        assertNull(ana.state.friendsNote)
        assertEquals("Invited Ana and Bo. They'll see it when Stay Low is open. Some invites didn't send.", invitesNote(listOf("Ana", "Bo"), "x"))
    }

    @Test
    fun aGuestInvitesAndEveryoneSeesIt() = world { world ->
        val (ana, bo) = anaAndBo(world)
        bo.center.invite(cy)
        assertEquals(listOf("Cyril"), names(bo))
        seconds(0.5)
        assertEquals(ana.state.hostCode, world.invites[bo.id to CY])
        // The captain's list is everyone's, without Bo's nickname.
        assertEquals(listOf("Cy"), names(ana))
        assertEquals(listOf("Cy"), names(bo))
        assertEquals("dog", ana.state.waiting.single().avatar)
        // A guest can't take it back or remove anyone; the captain can.
        bo.center.stopWaiting(CY)
        bo.center.remove(ana.id)
        assertEquals(2, ana.state.members.size)
        assertEquals(1, names(ana).size)
        ana.center.stopWaiting(CY)
        seconds(0.5)
        assertTrue(names(bo).isEmpty())
        assertTrue(world.invites.isEmpty())
        // The code to share is the captain's.
        bo.center.shareCode()
        assertTrue(InviteCode.formatted(ana.state.hostCode!!) in bo.shared.single())
    }

    private fun TestScope.tell(phone: Phone, status: String, code: String? = null) {
        phone.center.heard(listOf(SentInvite(CY, code ?: phone.state.hostCode ?: phone.state.joinCode!!, status)))
        seconds(0.5)
    }

    private fun stands(vararg phones: Phone) = phones.map { phone -> phone.state.waiting.map { it.status } }

    @Test
    fun everyoneSeesHowAnInvitedPlayerStands() {
        for (byCaptain in listOf(true, false)) world { world ->
            val (ana, bo) = anaAndBo(world)
            val sender = if (byCaptain) ana else bo
            sender.center.invite(cy)
            seconds(0.5)
            for (status in listOf(InviteStatus.OFFLINE, InviteStatus.PLAYING, InviteStatus.TEAM, InviteStatus.INVITED)) {
                tell(sender, status.wire)
                assertEquals(listOf(listOf(status), listOf(status)), stands(ana, bo))
            }
            // About another game, or from a later version.
            tell(sender, "playing", code = "ZZZ999")
            tell(sender, "asleep")
            assertEquals(listOf(listOf(InviteStatus.INVITED), listOf(InviteStatus.INVITED)), stands(ana, bo))

            tell(sender, "declined")
            assertEquals(listOf(listOf(InviteStatus.DECLINED), listOf(InviteStatus.DECLINED)), stands(ana, bo))
            seconds(6.0)
            assertTrue(names(ana).isEmpty() && names(bo).isEmpty() && world.invites.isEmpty())
            // Asked again, the old no doesn't count.
            sender.center.invite(cy)
            seconds(7.0)
            assertEquals(listOf(listOf(InviteStatus.INVITED), listOf(InviteStatus.INVITED)), stands(ana, bo))
        }
    }

    @Test
    fun anInviteWaitsForAGameToEndButNotForever() {
        for (byCaptain in listOf(true, false)) world { world ->
            val (ana, bo) = anaAndBo(world)
            val sender = if (byCaptain) ana else bo
            sender.center.invite(cy)
            seconds(0.5)
            tell(sender, "playing")
            seconds(8 * 60.0)
            assertEquals(1, names(ana).size)
            tell(sender, "invited")
            seconds(4 * 60.0)
            assertEquals("the whole five minutes again", 1, names(ana).size)
            seconds(2 * 60.0)
            assertTrue(names(ana).isEmpty() && names(bo).isEmpty())

            sender.center.invite(cy)
            seconds(0.5)
            tell(sender, "team")
            seconds(29 * 60.0)
            assertEquals(1, names(ana).size)
            seconds(3 * 60.0)
            assertTrue(names(ana).isEmpty() && world.invites.isEmpty())
        }
    }

    @Test
    fun aGuestsInviteToAFullGameIsTakenBack() = world { world ->
        val (ana, bo) = anaAndBo(world)
        ana.center.invite(cy)
        seconds(0.5)
        // Both at once for the last place: the captain's comes first.
        bo.center.invite(WaitingFriend(EM, "Em"))
        ana.center.invite(di)
        seconds(1.0)
        assertEquals(listOf("Cyril", "Di"), names(ana))
        assertEquals(listOf("Cy", "Di"), names(bo))
        assertEquals(setOf(ana.id to CY, ana.id to DI), world.invites.keys)
        assertEquals(0, bo.state.openSeats)
    }

    @Test
    fun invitesGoWithTheGuestWhoSentThem() = world { world ->
        val (ana, bo) = anaAndBo(world)
        bo.center.invite(cy)
        seconds(0.5)
        ana.center.invite(di)
        seconds(0.5)
        bo.center.leave()
        seconds(0.5)
        assertEquals(listOf("Di"), names(ana))
        assertEquals(setOf(ana.id to DI), world.invites.keys)
        ana.center.leave()
        assertTrue(world.invites.isEmpty())
        assertTrue(names(ana).isEmpty())
    }

    @Test
    fun theCaptainRemovesAPlayer() = world { world ->
        val (ana, bo) = anaAndBo(world)
        bo.center.invite(cy)
        seconds(0.5)
        ana.center.remove(bo.id)
        seconds(0.5)
        assertEquals(1, ana.state.members.size)
        assertTrue(names(ana).isEmpty())
        assertEquals(MatchProblem.Refused("Ana removed you from the team."), bo.state.problem)
        assertEquals(MatchPhase.IDLE, bo.state.phase)
        assertNull(bo.state.joinCode)
        assertTrue(world.invites.isEmpty())
    }

    /** Everyone's ball rides out of the screen by itself. */
    private fun TestScope.toTheEnd(vararg team: Phone) {
        repeat(60) { if (team.any { it.state.phase == MatchPhase.PLAYING }) seconds(1.0) }
        assertEquals(team.map { MatchPhase.RESULTS }, team.map { it.state.phase })
    }

    @Test
    fun aFriendJoinsBetweenMatches() = world { world ->
        val (ana, bo) = anaAndBo(world)
        bo.center.toggleReady()
        seconds(0.5)
        ana.center.startGame()
        toTheEnd(ana, bo)

        // The captain adds one; Bo is still at the results.
        ana.center.openLobby()
        assertEquals(MatchPhase.HOST_LOBBY, ana.state.phase)
        assertEquals(listOf(true), ana.teamShown)
        ana.center.invite(cy)
        seconds(0.5)
        assertEquals(ana.state.hostCode, world.invites[ana.id to CY])
        val guest = join(world, "Cy", "C0000000", ana.state.hostCode!!)
        assertEquals(listOf("Ana", "Bo", "Cy"), ana.state.members.map { it.name })
        assertEquals(MatchPhase.RESULTS, bo.state.phase)
        assertEquals("the results stay", listOf("Ana"), bo.state.opponents.map { it.name })
        guest.center.toggleReady()
        bo.center.requestRematch()
        seconds(0.5)
        assertTrue(ana.state.canStart)
        ana.center.startGame()
        seconds(0.5)
        assertEquals(listOf("Ana", "Cy"), bo.state.opponents.map { it.name })
        assertFalse(ana.state.opponents.any { it.wantsRematch })
        toTheEnd(ana, bo, guest)

        // Bo is there first and adds one, with the captain still at the results.
        bo.center.openLobby()
        assertEquals(MatchPhase.GUEST_LOBBY, bo.state.phase)
        bo.center.invite(di)
        seconds(0.5)
        assertEquals(listOf("Di"), names(ana))
        val fourth = join(world, "Di", "D0000000", ana.state.hostCode!!)
        assertEquals(listOf("Ana", "Bo", "Cy", "Di"), bo.state.members.map { it.name })
        ana.center.requestRematch()
        guest.center.requestRematch()
        bo.center.toggleReady()
        seconds(0.5)
        assertEquals("Di isn't ready", MatchPhase.RESULTS, ana.state.phase)
        fourth.center.toggleReady()
        seconds(0.5)
        assertEquals(List(4) { MatchPhase.PLAYING }, listOf(ana, bo, guest, fourth).map { it.state.phase })
    }

    @Test
    fun aloneAfterAMatchTheCaptainAddsSomeoneNew() = world { world ->
        val (ana, bo) = anaAndBo(world)
        bo.center.toggleReady()
        seconds(0.5)
        ana.center.startGame()
        toTheEnd(ana, bo)
        bo.center.leave()
        seconds(0.5)
        assertFalse(ana.state.canRematch)
        ana.center.openLobby()
        assertEquals(listOf("Ana"), ana.state.members.map { it.name })
        join(world, "Cy", "C0000000", ana.state.hostCode!!)
        bo.center.joinCode(ana.state.hostCode!!)
        seconds(1.0)
        assertEquals(listOf("Ana", "Cy", "Bo"), ana.state.members.map { it.name })
    }

    @Test
    fun aPlayerTakenOffCanBeAddedStraightBack() = world { world ->
        val (ana, bo) = anaAndBo(world)
        repeat(2) {
            ana.center.remove(bo.id)
            seconds(1.5)
            assertEquals(MatchPhase.IDLE, bo.state.phase)
            ana.center.invite(WaitingFriend(BO, "Bo"))
            seconds(0.5)
            assertEquals(ana.state.hostCode, world.invites[ana.id to BO])
            bo.center.joinCode(ana.state.hostCode!!)
            seconds(1.0)
            assertEquals(listOf("Ana", "Bo"), ana.state.members.map { it.name })
            assertTrue(names(ana).isEmpty())
        }
    }

    @Test
    fun theCaptainRemindsWhoIsntReady() = world { world ->
        val (ana, bo) = anaAndBo(world)
        ana.center.remindToReady(bo.id)
        seconds(0.5)
        val first = bo.state.nudge!!
        assertEquals(setOf(bo.id), ana.state.nudged)
        bo.center.answerNudge(ready = false)
        ana.center.remindToReady(bo.id)
        seconds(0.5)
        assertNull("not again so soon", bo.state.nudge)
        seconds(10.0)
        ana.center.remindToReady(bo.id)
        seconds(0.5)
        assertNotEquals(first, bo.state.nudge!!)
        bo.center.answerNudge(ready = true)
        seconds(0.5)
        assertNull(bo.state.nudge)
        assertTrue(ana.state.canStart)
        ana.center.startGame()
        toTheEnd(ana, bo)
        ana.center.openLobby()
        ana.center.remindToReady(bo.id)
        seconds(0.5)
        assertTrue("at the results", bo.state.nudge != null)
        bo.center.answerNudge(ready = true)
        seconds(0.5)
        assertTrue(ana.state.canStart)
    }

    @Test
    fun theStartTakesInvitesBack() = world { world ->
        val (ana, bo) = anaAndBo(world)
        ana.center.invite(cy)
        bo.center.invite(di)
        seconds(0.5)
        assertEquals(2, world.invites.size)
        bo.center.toggleReady()
        seconds(0.5)
        ana.center.startGame()
        seconds(0.5)
        assertEquals(MatchPhase.PLAYING, bo.state.phase)
        assertTrue(world.invites.isEmpty())
        assertTrue(names(ana).isEmpty() && names(bo).isEmpty())
    }

    @Test
    fun anInviteRunsOutAfterFiveMinutesUnlessAskedAgain() = world { world ->
        val ana = world.phone("Ana", "A0000000")
        ana.center.invite(cy)
        ana.center.invite(di)
        seconds(200.0)
        ana.center.invite(di)
        seconds(101.0)
        assertEquals(listOf("Di"), names(ana))
        seconds(200.0)
        assertTrue(names(ana).isEmpty())
    }

    @Test
    fun placesFollowTheGame() = world { world ->
        val ana = world.phone("Ana", "A0000000")
        ana.center.createGame()
        assertEquals(3, ana.state.openSeats)
        ana.center.setMode(MatchMode.TAG_DUO)
        assertEquals(1, ana.state.openSeats)
        ana.center.invite(cy)
        assertEquals(0, ana.state.openSeats)
    }

    @Test
    fun theCaptainHearsPlayersOnlyAboutThemselves() = world { world ->
        val (ana, bo) = anaAndBo(world)
        val evil = world.relay.open(ana.state.hostCode!!, RoomRole.GUEST, "EVIL") {}
        seconds(0.5)
        fun send(message: NetMsg) = evil.send(message.encoded(), null)
        // Before saying hello, and after.
        send(NetMsg.Ready(bo.id, true))
        send(NetMsg.Hello("EVIL", "Evil", "1", NetMsg.PROTOCOL_VERSION, avatar = "x"))
        send(NetMsg.Ready(bo.id, true))
        send(NetMsg.Left(bo.id))
        send(NetMsg.Invited(bo.id, WaitingPlayer(CY, "Cy")))
        send(NetMsg.Invited("EVIL", WaitingPlayer("not an id", "Cy")))
        seconds(0.5)
        assertEquals(listOf(ana.id, bo.id, "EVIL"), ana.state.members.map { it.id })
        assertTrue(ana.state.readyIds.isEmpty() && names(ana).isEmpty())
        send(NetMsg.Ready("EVIL", true))
        send(NetMsg.Invited("EVIL", WaitingPlayer(CY, "fuck")))
        seconds(0.5)
        assertEquals(setOf("EVIL"), ana.state.readyIds)
        assertEquals(listOf("Player"), names(ana))
    }

    @Test
    fun friendsSeeWhetherATeamHasAPlace() = world { world ->
        val (ana, bo) = anaAndBo(world)
        assertEquals(listOf(TeamState.OPEN, TeamState.OPEN), listOf(ana, bo).map { it.state.teamState })
        assertTrue(bo.state.hasPlace(CY))
        assertFalse("in it already", bo.state.hasPlace(ANA))
        // Let in by a member: places are kept, and the team is full for others.
        bo.center.invite(cy)
        bo.center.invite(di)
        seconds(0.5)
        assertEquals(listOf(TeamState.FULL, TeamState.FULL), listOf(ana, bo).map { it.state.teamState })
        assertTrue("theirs", ana.state.hasPlace(CY))
        assertFalse(ana.state.hasPlace(EM))
        // One is taken off: there is a place again.
        ana.center.stopWaiting(DI)
        seconds(0.5)
        assertEquals(listOf(TeamState.OPEN, TeamState.OPEN), listOf(ana, bo).map { it.state.teamState })
        assertTrue(ana.state.hasPlace(EM))
        ana.center.leave()
        assertNull(ana.state.teamState)
    }

    @Test
    fun anOlderCaptainsLobbyLeavesTheListAlone() = world { world ->
        val bo = world.phone("Bo", "B0000000")
        val host = world.relay.open("UYU234", RoomRole.HOST, "OLD") {}
        bo.center.joinCode("UYU234")
        seconds(0.5)
        host.send(NetMsg.Lobby(MatchMode.SURVIVE, listOf(MatchPlayer("OLD", "Old"), MatchPlayer(bo.id, "Bo")), emptyList()).encoded(), null)
        seconds(0.5)
        bo.center.invite(cy)
        seconds(0.5)
        assertEquals(listOf("Cyril"), names(bo))
        assertTrue(bo.id to CY in world.invites)
    }

    private companion object {
        const val ANA = "ANAA2345"
        const val BO = "BBBB2345"
        const val CY = "CYCY2345"
        const val DI = "DDDD2345"
        const val EM = "EMEM2345"
    }
}
