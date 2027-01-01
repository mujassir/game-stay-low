package com.mujassir.staylow

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import com.mujassir.staylow.device.PhoneParts
import com.mujassir.staylow.engine.Bot
import com.mujassir.staylow.engine.LevelFeats
import com.mujassir.staylow.engine.LevelMap
import com.mujassir.staylow.engine.PlayDelta
import com.mujassir.staylow.engine.RunResult
import com.mujassir.staylow.engine.RunState
import com.mujassir.staylow.progression.AutoBurstPack
import com.mujassir.staylow.progression.AutoBurstPass
import com.mujassir.staylow.progression.Doubler
import com.mujassir.staylow.progression.HeadStart
import com.mujassir.staylow.progression.Look
import com.mujassir.staylow.progression.Profile
import com.mujassir.staylow.progression.Storage
import java.time.Clock
import java.time.Instant
import java.time.ZoneId
import java.time.ZoneOffset

class TestClock(var now: Instant = Instant.parse("2026-12-22T10:00:00Z")) : Clock() {
    override fun getZone(): ZoneId = ZoneOffset.UTC
    override fun withZone(zone: ZoneId?): Clock = this
    override fun instant(): Instant = now
}

class MemoryStorage : Storage {
    val files = mutableMapOf<String, String>()
    override fun read(name: String) = files[name]
    override fun write(name: String, text: String) {
        files[name] = text
    }

    val pictures = mutableMapOf<String, ByteArray>()
    override fun readBytes(name: String) = pictures[name]
    override fun writeBytes(name: String, bytes: ByteArray?) {
        if (bytes == null) pictures -= name else pictures[name] = bytes
    }
}

/** A player who has seen the tutorial, with whatever [setUp] adds. */
fun testGame(clock: TestClock = TestClock(), giftReady: Boolean = false, parts: PhoneParts = testParts(), setUp: Profile.() -> Unit = {}): GameModel {
    val storage = MemoryStorage()
    Profile(storage, clock).apply {
        finishTutorial(claimsBonus = true)
        markVersionSeen(BuildConfig.VERSION_NAME)
        setUp()
    }
    if (giftReady) clock.now = clock.now.plusSeconds(86_400)
    return GameModel(ApplicationProvider.getApplicationContext<Context>(), storage, clock, sounds = null, parts = parts)
}

/** [levels] passed, with 3 and 2 stars in turn. */
fun Profile.passLevels(levels: Int) {
    for (n in 1..levels) recordPass(LevelMap.level(n), if (n % 3 == 0) 0.8 else 1.0, 20, 0, usedResume = false, LevelFeats())
}

/** Someone who has played for a while. */
fun Profile.experienced() {
    earn(rings = 12_480, gems = 140)
    for ((i, score) in listOf(48_250, 31_400, 22_975, 12_300, 8_800, 4_150).withIndex()) {
        recordRun(RunResult(seconds = 90, score = score, rings = 60, biggestDrop = 4), level = 14 - i * 2)
    }
    passLevels(16)
    buy(AutoBurstPack.all[1])
    buy(AutoBurstPass.UNLIMITED)
    buy(Doubler.RINGS, Doubler.RINGS.packs[0])
    buy(HeadStart.entries[0])
    buyDoubleSpeed()
}

/** Has a player profile, as the server last answered. */
fun Profile.madeProfile(name: String, avatar: String?) = changeTogether {
    copy(name = name, profile = """{"id":"7KQ4M2XP","name":"$name","findable":true${if (avatar == null) "" else ",\"avatar\":\"$avatar\""}}""")
}

/** Plays with the bot until [until] or for [seconds]. */
fun GameModel.autoplay(seconds: Double, until: GameModel.() -> Boolean = { false }) {
    val bot = Bot(engine)
    repeat((seconds * 60).toInt()) {
        if (until()) return
        if (runState == RunState.PLAY) bot.steer()
        advance(1.0 / 60)
    }
}

/** Past the gentle first runs. */
fun Profile.playedABit() = recordPlay(PlayDelta(rounds = 3))

/** Dies at the red line, standing still. */
fun GameModel.standStillUntilDead() {
    repeat(40 * 60) {
        if (runState == RunState.DEAD) return
        advance(1.0 / 60)
    }
    error("Still going at ${hud.score}")
}

/** The third quick Arcade death in a row, which offers help. Not for a first run: gentle bars take longer than that. */
fun GameModel.dieQuickly() = repeat(3) {
    startArcade()
    standStillUntilDead()
}
