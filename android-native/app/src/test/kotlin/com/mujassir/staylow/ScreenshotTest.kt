package com.mujassir.staylow

import androidx.activity.ComponentActivity
import androidx.compose.runtime.snapshots.Snapshot
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performScrollTo
import com.github.takahirom.roborazzi.RoborazziOptions
import com.github.takahirom.roborazzi.captureRoboImage
import com.mujassir.staylow.engine.ArcadeRoom
import com.mujassir.staylow.engine.MatchMode
import com.mujassir.staylow.engine.RunState
import com.mujassir.staylow.progression.ControlStyle
import com.mujassir.staylow.ui.GameRoot
import com.mujassir.staylow.ui.LocalGame
import com.mujassir.staylow.ui.PowerUp
import com.mujassir.staylow.ui.PowerUpDemo
import com.mujassir.staylow.ui.SafeArea
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

private const val PHONE = "w393dp-h852dp-xhdpi"

/** Draws every screen into build/outputs/roborazzi. It fails when a screen can't be drawn; the pictures are for people to look at. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = PHONE)
abstract class Shots {
    @get:Rule
    val rule = createAndroidComposeRule<ComponentActivity>()

    @Before
    fun holdTime() {
        rule.mainClock.autoAdvance = false
    }

    protected fun show(game: GameModel, after: Long = 1_200) {
        rule.setContent { GameRoot(game) }
        pass(after)
    }

    protected fun pass(millis: Long) {
        // With time held, changes made by the test wait here until told to go.
        Snapshot.sendApplyNotifications()
        rule.waitForIdle()
        rule.mainClock.advanceTimeBy(millis)
    }

    protected fun shot(name: String) =
        rule.onRoot().captureRoboImage("build/outputs/roborazzi/$name.png", RoborazziOptions(recordOptions = RoborazziOptions.RecordOptions(resizeScale = 0.6)))

    protected fun screen(screen: Screen, name: String = screen.name.lowercase()) {
        val game = testGame { experienced() }
        game.screen = screen
        show(game)
        shot(name)
    }

    protected fun run(name: String, seconds: Double, setUp: GameModel.() -> Unit): GameModel {
        val game = testGame { experienced() }
        show(game, 100)
        game.setUp()
        pass(700)
        game.autoplay(seconds)
        pass(50)
        shot(name)
        return game
    }

    /** Every room behind a match (#99): the seed picks it. */
    protected fun rooms(prefix: String) {
        val game = testGame { experienced() }
        show(game, 100)
        for (room in ArcadeRoom.entries) {
            game.startMatch(room.ordinal.toULong(), MatchMode.SURVIVE, 0.1)
            assertEquals(room, game.hud.room)
            pass(700)
            game.autoplay(6.0)
            pass(50)
            shot("$prefix-${room.name.lowercase()}")
        }
    }
}

class MenuShots : Shots() {
    @Test fun home() = screen(Screen.HOME)
    @Test fun arcade() = screen(Screen.ARCADE)
    @Test fun practice() = screen(Screen.PRACTICE)
    @Test fun missions() = screen(Screen.MISSIONS)
    @Test fun inventory() = screen(Screen.INVENTORY)
    @Test fun shop() = screen(Screen.SHOP)
    @Test fun leaderboard() = screen(Screen.LEADERBOARD)

    @Test
    fun settings() {
        val game = testGame { experienced(); changeSettings { copy(controls = ControlStyle.ONE_THUMB) } }
        game.screen = Screen.SETTINGS
        show(game)
        shot("settings")
        rule.mainClock.autoAdvance = true
        rule.onNode(hasText("Licences")).performScrollTo()
        rule.mainClock.autoAdvance = false
        shot("settings-end")
    }

    @Test
    fun firstHome() {
        show(testGame())
        shot("home-new")
    }

    @Test
    fun forge() {
        val game = testGame { experienced() }
        game.screen = Screen.FORGE
        show(game)
        shot("forge")
        rule.press("Forge")
        for (at in listOf(500L, 900, 900, 1_600)) {
            pass(at)
            shot("forge-${rule.mainClock.currentTime}")
        }
    }

    @Test
    fun gift() {
        show(testGame(giftReady = true) { experienced() })
        shot("gift")
        rule.press("Claim")
        pass(600)
        shot("gift-claimed")
    }
}

class MapShots : Shots() {
    @Test fun map() = screen(Screen.MAP)

    @Test
    fun newMap() {
        val game = testGame()
        game.screen = Screen.MAP
        show(game)
        shot("map-new")
        rule.press("Level 1", part = true)
        pass(600)
        shot("level-card")
    }

    @Test
    fun outOfHearts() {
        val game = testGame { passLevels(22); repeat(5) { spendHeart() } }
        game.startLevel(23)
        show(game)
        shot("out-of-hearts")
    }
}

class RunShots : Shots() {
    @Test
    fun arcadeRun() {
        val game = run("run-arcade", 12.0) { startArcade() }
        game.pause()
        pass(500)
        shot("pause")
    }

    @Test
    fun arcadeOver() {
        val game = testGame { experienced() }
        show(game, 100)
        game.startArcade()
        game.advanceUntilDead()
        pass(100)
        shot("death")
        pass(2_500)
        shot("game-over")
    }

    @Test fun matchRooms() = rooms("room")
    @Test fun mapRun() { run("run-map", 8.0) { startLevel(3) } }
    @Test fun mapRunIce() { run("run-map-17", 6.0) { startLevel(17) } }

    @Test
    fun levelComplete() {
        val game = testGame()
        show(game, 100)
        for (attempt in 1..20) {
            game.startLevel(1)
            game.autoplay(200.0) { runState == RunState.DEAD || runState == RunState.CLEARED }
            if (game.runState == RunState.CLEARED) break
        }
        assertTrue(game.runState == RunState.CLEARED)
        pass(4_500)
        shot("level-complete")
        game.showPassOnMap(opensNext = true)
        pass(1_500)
        shot("map-pass")
    }

    @Test
    fun levelDeath() {
        val game = testGame { passLevels(22) }
        show(game, 100)
        game.startLevel(23)
        pass(700)
        game.advanceUntilDead()
        pass(3_000)
        shot("level-death")
    }

    private fun GameModel.advanceUntilDead() {
        repeat(60 * 60) { if (runState != RunState.DEAD) advance(1.0 / 60) }
    }

    @Test
    fun practiceRun() {
        val game = run("run-practice", 10.0) { startPractice(device.practice.copy(manyRings = true, gemsOften = true, magnetOften = true, burstAlwaysFull = true)) }
        game.engine.burst()
        game.autoplay(0.15)
        pass(20)
        shot("burst")
    }

    @Test
    fun thumbStrip() {
        val game = testGame { experienced(); changeSettings { copy(controls = ControlStyle.ONE_THUMB) } }
        show(game, 100)
        game.startArcade()
        pass(700)
        game.autoplay(7.0)
        pass(50)
        shot("run-strip")
    }
}

class TutorialShots : Shots() {
    @Test
    fun tutorial() {
        val game = GameModel(androidx.test.core.app.ApplicationProvider.getApplicationContext(), MemoryStorage(), TestClock(), sounds = null)
        show(game)
        shot("tutorial-1")
        for (page in 2..5) {
            rule.press("Next")
            pass(1_100)
            shot("tutorial-$page")
        }
    }

    private fun demo(power: PowerUp, vararg at: Long) {
        val game = testGame()
        rule.setContent { androidx.compose.runtime.CompositionLocalProvider(LocalGame provides game) { PowerUpDemo(power, SafeArea(0f, 0f)) {} } }
        var now = 0L
        for (time in at) {
            pass(time - now)
            now = time
            shot("demo-${power.name.lowercase()}-$time")
        }
    }

    @Test fun burstDemo() = demo(PowerUp.BURST, 1_000, 5_200, 10_300, 10_750, 18_000)
    @Test fun doubleSpeedDemo() = demo(PowerUp.DOUBLE_SPEED, 2_700, 4_800)
    @Test fun magnetDemo() = demo(PowerUp.MAGNET, 1_000, 4_800)
    @Test fun slowdownDemo() = demo(PowerUp.SLOWDOWN, 1_500, 4_500)
}

@Config(qualifiers = "w800dp-h1280dp-xhdpi")
class TabletShots : Shots() {
    @Test fun home() = screen(Screen.HOME, "tablet-home")
    @Test fun map() = screen(Screen.MAP, "tablet-map")
    @Test fun matchRooms() = rooms("tablet-room")
    @Test fun arcadeRun() { run("tablet-run-arcade", 8.0) { startArcade() } }
}

@Config(qualifiers = "w360dp-h640dp-xhdpi")
class SmallShots : Shots() {
    @Test fun home() = screen(Screen.HOME, "small-home")
    @Test fun shop() = screen(Screen.SHOP, "small-shop")
}
