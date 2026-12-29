package com.mujassir.staylow.net

import com.mujassir.staylow.engine.Bot
import com.mujassir.staylow.engine.Effect
import com.mujassir.staylow.engine.FieldSize
import com.mujassir.staylow.engine.GameEngine
import com.mujassir.staylow.engine.MatchAssist
import com.mujassir.staylow.engine.MatchBars
import com.mujassir.staylow.engine.MatchMode
import com.mujassir.staylow.engine.MatchRunResult
import com.mujassir.staylow.engine.RunHost
import com.mujassir.staylow.engine.RunMode
import com.mujassir.staylow.engine.RunState
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.currentTime

/** Phones on one Wi‑Fi and one relay, with a delay on every message, all in the test's own time. */
class World(val test: TestScope) {
    val scope: CoroutineScope = test.backgroundScope
    val clock: () -> Double = { test.currentTime / 1000.0 }
    var latencyMs = 40L

    /** How long each message takes, when not always [latencyMs]. They still arrive in order. */
    var travelMs: (() -> Long)? = null
    private val arrivals = HashMap<Any, Long>()

    private suspend fun travel(way: Any) {
        val arrival = maxOf(test.currentTime + (travelMs?.invoke() ?: latencyMs), arrivals[way] ?: 0)
        arrivals[way] = arrival
        delay(arrival - test.currentTime)
    }

    /** Everyone gets this course instead of the captain's. */
    var courseSeed: ULong? = null

    /** Phones whose messages go nowhere. */
    val cut = HashSet<String>()
    val phones = ArrayList<Phone>()

    fun phone(name: String, id: String, field: FieldSize = FieldSize(393.0, 852.0)) = Phone(this, name, id, field).also { phones += it }

    // MARK: Wi‑Fi

    private class Shown(var service: NearbyService, val accept: (Wire) -> Unit)

    private val shown = LinkedHashMap<String, Shown>()
    private val watchers = LinkedHashMap<String, (List<NearbyService>) -> Unit>()

    private fun announce() {
        val all = shown.values.map { it.service }
        scope.launch { watchers.values.toList().forEach { it(all) } }
    }

    inner class Wifi(private val id: String) : NearbyNetwork {
        override fun listen(service: NearbyService, accept: (Wire) -> Unit) {
            shown[id] = Shown(service.copy(endpoint = id), accept)
            announce()
        }

        override fun update(service: NearbyService) {
            shown[id]?.service = service.copy(endpoint = id)
            announce()
        }

        override fun stopListening() {
            shown -= id
            announce()
        }

        override fun browse(found: (List<NearbyService>) -> Unit) {
            watchers[id] = found
            announce()
        }

        override fun stopBrowsing() {
            watchers -= id
        }

        override fun connect(service: NearbyService): Wire {
            val there = service.endpoint as String
            val mine = PairedWire(id)
            val theirs = PairedWire(there)
            mine.other = theirs
            theirs.other = mine
            mine.onOpen = {
                scope.launch {
                    delay(latencyMs)
                    val accept = shown[there]?.accept ?: return@launch mine.lost()
                    accept(theirs)
                    mine.ready()
                }
            }
            return mine
        }
    }

    inner class PairedWire(private val owner: String) : Wire {
        lateinit var other: PairedWire
        var onOpen: () -> Unit = { ready() }
        private var listener: WireListener? = null
        private var closed = false
        override fun open(listener: WireListener) {
            this.listener = listener
            onOpen()
        }

        fun ready() = listener?.onReady()
        fun lost() {
            if (!closed) listener?.onClosed()
            closed = true
        }

        override fun send(line: String) {
            if (closed) return
            scope.launch {
                travel(this@PairedWire)
                if (owner !in cut && other.owner !in cut && !other.closed) other.listener?.onLine(line)
            }
        }

        override fun close() {
            if (closed) return
            closed = true
            scope.launch {
                delay(latencyMs)
                if (owner !in cut) other.lost()
            }
        }
    }

    // MARK: Relay, with the rules of Server/relay/src/room.ts

    class Seat(val room: FakeRoom, val peer: String)

    private val open = HashMap<String, FakeRoom>()
    private val seats = HashMap<String, MutableList<Seat>>()
    private var peers = 0
    val taken = HashSet<String>()

    /** Versions from before the relay copied balls to the other guests. */
    val older = HashSet<String>()

    /** The next code asked for is someone else's. */
    var takesNext = false
    val noProfile = HashSet<String>()

    /** Public player IDs by phone. */
    val playerIds = HashMap<String, String>()

    /** Invites the relay holds: who asked whom, with the code. */
    val invites = LinkedHashMap<Pair<String, String>, String>()

    /** What the relay answers to an invite; null when all is well. */
    var inviteProblem: RelayFailure? = null

    inner class FakeRoom(override val code: String, val role: RoomRole, val member: String, val onEvent: (RoomEvent) -> Unit) : Room {
        var gone = false
        val lines = ArrayList<String>()
        val got = ArrayList<String>()

        fun hear(event: RoomEvent) {
            scope.launch {
                travel(this@FakeRoom)
                if (gone || member in cut) return@launch
                if (event is RoomEvent.Line) got += event.text
                onEvent(event)
            }
        }

        override fun send(line: String, peer: String?) {
            if (gone || member in cut) return
            lines += line
            val guests = seats[code].orEmpty()
            if (role == RoomRole.HOST) guests.filter { peer == null || it.peer == peer }.forEach { it.room.hear(RoomEvent.Line(null, line)) }
            else guests.firstOrNull { it.room === this }?.let { me ->
                val host = open[code] ?: return
                host.hear(RoomEvent.Line(me.peer, line))
                if (host.member !in older && (NetMsg.decode(line) as? NetMsg.Ball)?.from == member) {
                    guests.filter { it !== me && it.room.member !in older }.forEach { it.room.hear(RoomEvent.Line(null, line)) }
                }
            }
        }

        override fun kick(peer: String) {
            seats[code]?.firstOrNull { it.peer == peer }?.let {
                it.room.hear(RoomEvent.HostLeft)
                seats[code]?.remove(it)
            }
        }

        override fun close() {
            if (gone) return
            gone = true
            leaveRelay(this)
        }

        /** The connection breaks. */
        fun breaks() {
            leaveRelay(this)
            hear(RoomEvent.Closed(null))
        }
    }

    private fun leaveRelay(room: FakeRoom) {
        if (room.role == RoomRole.HOST) {
            if (open[room.code] !== room) return
            open -= room.code
            seats.remove(room.code).orEmpty().forEach { it.room.hear(RoomEvent.HostLeft) }
        } else {
            val seat = seats[room.code]?.firstOrNull { it.room === room } ?: return
            seats[room.code]?.remove(seat)
            open[room.code]?.hear(RoomEvent.Left(seat.peer))
        }
    }

    fun hostRoom(code: String) = open.getValue(code)
    fun everyRoom() = open.values + seats.values.flatten().map { it.room }

    val relay = Rooms { code, role, member, onEvent ->
        val room = FakeRoom(code, role, member, onEvent)
        when {
            member in noProfile -> room.hear(RoomEvent.Refused("noProfile"))
            role == RoomRole.HOST && (takesNext || code in taken) -> {
                takesNext = false
                room.hear(RoomEvent.Refused("taken"))
            }
            role == RoomRole.HOST -> {
                open[code] = room
                seats[code] = ArrayList()
                room.hear(RoomEvent.Hosting)
            }
            open[code] == null -> room.hear(RoomEvent.Refused("notFound"))
            seats.getValue(code).size >= 3 -> room.hear(RoomEvent.Refused("full"))
            else -> {
                val seat = Seat(room, "g${++peers}")
                seats.getValue(code) += seat
                room.hear(RoomEvent.Welcome)
                open.getValue(code).hear(RoomEvent.Join(seat.peer, copies = open.getValue(code).member !in older && member !in older))
                val ids = (seats.getValue(code).map { it.room } + open.getValue(code)).associate { it.member to (playerIds[it.member] ?: "ID${it.member.takeLast(6)}") }
                (seats.getValue(code).map { it.room } + open.getValue(code)).forEach { it.hear(RoomEvent.Players(ids)) }
            }
        }
        room
    }
}

/** One phone: its engine, and what the app around it would do. */
class Phone(private val world: World, name: String, val id: String, private val field: FieldSize) : MatchStage, RunHost, MatchVoice, GameInvites {
    override val engine = GameEngine(this)
    override var playerName = name
    var gems = 0
    var starts = 0
    var leaves = 0
    val teamShown = ArrayList<Boolean>()
    val shared = ArrayList<String>()
    val popups = ArrayList<String>()
    val voiceRooms = ArrayList<String>()
    val silenced = HashSet<String>()
    var ended: MatchRunResult? = null
    private var codes = emptyList<String>()

    /** Plays by itself; otherwise the ball rides its bar up and out. */
    var plays = false

    /** Plays for it instead, once a frame. */
    var pilot: (() -> Unit)? = null
    private var loop: Job? = null

    val center = MatchCenter(
        world.scope, world.Wifi(id), world.relay, this, this,
        object : OwnCodes {
            override fun load() = codes
            override fun save(codes: List<String>) { this@Phone.codes = codes }
        },
        "1.0.0", world.clock, id,
    ).also { it.stage = this }
    val state get() = center.state.value

    /** Career title and season tier this phone joins with; null is an older version. */
    override var ladder: MatchBars.Player? = MatchBars.Player(0, 0)
    /** The bar level the last match started with. */
    var startBars = -1

    override fun startMatch(seed: ULong, mode: MatchMode, countdown: Double, bars: Int) {
        starts++
        ended = null
        startBars = bars
        engine.start(RunMode.Match(world.courseSeed ?: seed, mode, countdown, bars), field)
        loop?.cancel()
        val bot = Bot(engine)
        loop = world.scope.launch {
            // 60 frames a second, to the nearest millisecond.
            val began = world.test.currentTime
            var frames = 0L
            while (true) {
                delay(began + ++frames * 1000 / 60 - world.test.currentTime)
                if (plays && engine.state == RunState.PLAY) bot.steer()
                if (engine.state == RunState.PLAY) pilot?.invoke()
                engine.step(1.0 / 60)
                // As the app does each frame.
                engine.updateGhosts(world.clock())
            }
        }
    }

    override fun leaveMatch() {
        leaves++
        loop?.cancel()
        engine.returnToTitle()
    }

    /** Stops its screen, as Android does in the background. */
    fun goAway() {
        loop?.cancel()
        center.enterBackground()
    }

    override fun earnGems(count: Int) { gems += count }
    override fun buzz() {}
    override fun shareInvite(text: String) { shared += text }
    override val profileId get() = world.playerIds[id]
    override val avatar get() = "cat"
    override suspend fun send(playerId: String, code: String) {
        delay(world.latencyMs)
        world.inviteProblem?.let { throw it }
        world.invites[id to playerId] = code
    }
    override fun takeBack(playerId: String) { world.invites -= id to playerId }
    override fun showTeam(online: Boolean) {
        teamShown += online
        center.openPage()
    }

    override fun useAutoBurst(): String? = null
    override fun effect(effect: Effect) { if (effect is Effect.Popup) popups += effect.text }
    override fun onMatchStep() = center.localStep()
    override fun onMatchDown(result: MatchRunResult) = center.localDown()
    override fun onMatchRunEnded(result: MatchRunResult, bars: Int) {
        ended = result
        center.localRunEnded(result, bars)
    }
    override fun onMatchBurst() = center.localBurst()
    override fun onMatchAssist(assist: MatchAssist, seconds: Double) = center.localAssist(assist, seconds)

    private val voicePlan = VoicePlan()
    override fun start(code: String, member: String) {
        if (voicePlan.join(VoicePlan.Room(code, member))) voiceRooms += code
    }
    override fun roomClosed() = voicePlan.leave()
    override fun peersChanged(peers: List<VoicePeer>) {}
    override fun setSilenced(member: String, silenced: Boolean) { this.silenced += member }
}
