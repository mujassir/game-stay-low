package com.mujassir.staylow

import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshots.Snapshot
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color as ComposeColor
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onLast
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.github.takahirom.roborazzi.RoborazziOptions
import com.github.takahirom.roborazzi.captureRoboImage
import com.mujassir.staylow.engine.BarKind
import com.mujassir.staylow.engine.Bot
import com.mujassir.staylow.engine.ArcadeRoom
import com.mujassir.staylow.engine.LessonPhase
import com.mujassir.staylow.engine.LessonStep
import com.mujassir.staylow.engine.LevelMap
import com.mujassir.staylow.engine.LevelResult
import com.mujassir.staylow.engine.LevelReward
import com.mujassir.staylow.engine.MatchMode
import com.mujassir.staylow.engine.MatchOutcome
import com.mujassir.staylow.engine.MatchPlayer
import com.mujassir.staylow.engine.MatchRules
import com.mujassir.staylow.engine.MatchRunResult
import com.mujassir.staylow.engine.MoveInput
import com.mujassir.staylow.engine.PlayDelta
import com.mujassir.staylow.engine.RunState
import com.mujassir.staylow.net.MatchPhase
import com.mujassir.staylow.net.MatchState
import com.mujassir.staylow.net.Opponent
import com.mujassir.staylow.progression.ControlStyle
import com.mujassir.staylow.progression.MapProgress
import com.mujassir.staylow.ui.GameRoot
import com.mujassir.staylow.ui.HowToChapter
import com.mujassir.staylow.ui.HowToPage
import com.mujassir.staylow.ui.LevelCard
import com.mujassir.staylow.ui.LevelComplete
import com.mujassir.staylow.ui.LevelDeath
import com.mujassir.staylow.ui.LocalGame
import com.mujassir.staylow.ui.LocalInk
import com.mujassir.staylow.ui.MenuDay
import com.mujassir.staylow.ui.Panel
import com.mujassir.staylow.ui.PowerUp
import com.mujassir.staylow.ui.PowerUpDemo
import com.mujassir.staylow.ui.Results
import com.mujassir.staylow.engine.CareerTitle
import com.mujassir.staylow.ui.RanksTab
import com.mujassir.staylow.progression.CareerRank
import com.mujassir.staylow.progression.Notice
import com.mujassir.staylow.progression.SeasonMedal
import com.mujassir.staylow.progression.SeasonTier
import com.mujassir.staylow.ui.SafeArea
import com.mujassir.staylow.ui.WhatsNew
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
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

    protected fun homeOf(name: String, avatar: String?, picture: String) {
        val game = testGame { experienced(); madeProfile(name, avatar) }
        show(game, 3_000)
        shot(picture)
    }

    /** Play with Friends, once its question for a profile is put off. */
    protected fun friendsPage(name: String) {
        val game = testGame { experienced() }
        game.screen = Screen.ARCADE
        show(game)
        rule.press("Not Now")
        pass(600)
        shot(name)
    }

    protected fun whatsNew(name: String) {
        val game = testGame { experienced() }
        game.whatsNew = WhatsNew.current("1.0.0")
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

    /** Saw bars: in a run, on a Boss Rush level's card, and as what ended a run. */
    protected fun sawBarRun(name: String) { run(name, 9.0) { startSkillPractice(BarKind.SAW, null) } }

    protected fun sawBarCard(name: String) {
        val game = testGame { passLevels(100) }
        game.screen = Screen.MAP
        show(game)
        rule.press("Boss, level 101", part = true)
        pass(600)
        shot(name)
    }

    protected fun sawBarDeath(name: String) {
        val game = testGame { passLevels(115) }
        show(game, 100)
        game.startLevel(110)
        pass(700)
        val engine = game.engine
        fun sawUnderBall() = engine.bars.filter { it.y > engine.ballY + 20 }.minByOrNull { it.y }?.takeIf { it.kind == BarKind.SAW }
        for (attempt in 1..40) {
            game.autoplay(60.0) { runState != RunState.PLAY || sawUnderBall() != null }
            // Off the shut side of the bar above, onto the blades.
            sawUnderBall()?.let { engine.setMove(if (it.x == 0.0) MoveInput.LEFT else MoveInput.RIGHT) }
            repeat(120) { if (game.runState == RunState.PLAY) game.advance(1.0 / 60) }
            if (game.runState != RunState.DEAD || engine.deathBar == BarKind.SAW) break
            engine.resumeAfterDeath()
        }
        assertEquals(RunState.DEAD, game.runState)
        assertEquals(BarKind.SAW, engine.deathBar)
        pass(3_000)
        shot(name)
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

    // How to Play

    private fun newPlayer() = GameModel(androidx.test.core.app.ApplicationProvider.getApplicationContext(), MemoryStorage(), TestClock(), sounds = null)

    protected fun howToPages(name: String, chapters: List<HowToChapter>) {
        val game = testGame { experienced(); markHowToSeen(listOf("ROLL", "DROP", "STAY_LOW", "COMBO")); passLevels(56) }
        show(game, 100)
        game.replayTutorial()
        pass(1_600)
        shot("$name-chapters")
        for (chapter in chapters) {
            game.howToPage = HowToPage.Chapter(chapter)
            pass(2_600)
            shot("$name-${chapter.name.lowercase()}")
        }
        game.howToPage = HowToPage.Bars
        pass(1_600)
        shot("$name-bars")
    }

    /** Passes time, playing the way the lesson shows, until [until]. */
    private fun GameModel.learn(until: GameModel.() -> Boolean) {
        val bot = Bot(engine)
        repeat(1_500) {
            if (until()) return
            if (hud.lesson?.phase == LessonPhase.CONTROLS) pickLessonControls(progress.settings.controls)
            bot.steer()
            advance(1.0 / 60)
        }
        error("Stuck at ${hud.lesson}")
    }

    protected fun lesson(name: String, controls: ControlStyle) {
        val game = newPlayer()
        game.profile.changeSettings { copy(controls = controls) }
        show(game, 300)
        // Long enough for the pale ball to show the move.
        pass(1_700)
        shot("$name-1-drop")
        game.learn { hud.lesson?.phase == LessonPhase.PRAISE }
        pass(200)
        shot("$name-2-praise")
        game.learnToControls()
        pass(700)
        shot("$name-3-controls")
        game.pickLessonControls(controls)
        pass(1_500)
        shot("$name-4-stay-low")
        repeat(200) { if (game.hud.lesson?.phase != LessonPhase.TOO_HIGH) pass(100) }
        pass(700)
        shot("$name-5-fall")
        for ((i, step) in listOf(LessonStep.LAND_LOW, LessonStep.COMBO, LessonStep.BURST).withIndex()) {
            game.startLesson(LessonStep.entries, LessonOrigin.LEVEL, at = step.ordinal)
            pass(1_500)
            shot("$name-${6 + i}-${step.name.lowercase().replace('_', '-')}")
        }
        game.engine.burst()
        game.learn { hud.lesson?.step == LessonStep.FREE_PLAY && hud.lesson?.secondsLeft == 12 }
        pass(50)
        shot("$name-9-free-play")
        game.learn { hud.lesson?.phase == LessonPhase.FINISHED }
        pass(1_200)
        shot("$name-10-end")
    }

    private fun GameModel.learnToControls() {
        repeat(300) {
            if (hud.lesson?.phase == LessonPhase.CONTROLS) return
            pass(20)
        }
        error("Not asked: ${hud.lesson}")
    }

    /** After the third quick death: Game Over with one thing to do. */
    protected fun quickDeath(name: String) {
        val game = testGame { playedABit() }
        show(game, 100)
        game.dieQuickly()
        pass(4_000)
        shot(name)
    }

    /** The same on a level. */
    protected fun quickLevelDeath(name: String) {
        val game = testGame { playedABit() }
        show(game, 100)
        repeat(3) {
            game.startLevel(1)
            game.standStillUntilDead()
        }
        pass(4_000)
        shot(name)
    }
}

class MenuShots : Shots() {
    @Test fun home() = screen(Screen.HOME)

    /** Two new notices: the bell's count on Home, then the list with its dots, and Home again with the count gone. */
    @Test
    fun notifications() {
        val game = testGame {
            experienced()
            note(Notice.seasonEnded(SeasonMedal("2026-11", SeasonTier.GOLD, 700, 0, 0, 0), nowMs - 3 * 86_400_000L))
            note(Notice.rankUp(CareerRank(CareerTitle.ROOKIE, 1), nowMs - 26 * 3_600_000L))
            note(Notice.missedInvite("BBBBBBB2", "Bo", null, nowMs - 2 * 3_600_000L))
            note(Notice.friends("CCCCCCC2", "Chidi", null, nowMs - 5 * 60_000L))
        }
        show(game, 3_000)
        assertEquals(2, game.device.notices.unread)
        shot("home-bell")
        rule.press("Notifications, 2 new")
        pass(600)
        assertEquals(Screen.NOTIFICATIONS, game.screen)
        assertEquals(0, game.device.notices.unread)
        shot("notifications")
        game.open(Screen.HOME)
        pass(600)
        shot("home-bell-read")
    }

    @Test fun notificationsEmpty() = screen(Screen.NOTIFICATIONS, "notifications-empty")
    @Test fun homePlayer() = homeOf("SkyJumper", "cat", "home-player")
    @Test fun homeLongName() = homeOf("Captain Bounce The Third", "toyastronaut", "home-player-long")
    @Test fun homeLetter() = homeOf("Ana", null, "home-player-letter")
    @Test @Config(qualifiers = "+night") fun homeNight() = homeOf("SkyJumper", "toyking", "home-player-night")
    @Test @Config(qualifiers = "w360dp-h640dp-xhdpi") fun homeShort() = homeOf("SkyJumper", "cat", "home-player-short")
    @Test @Config(qualifiers = "w320dp-h533dp-xhdpi") fun homeSmall() = homeOf("SkyJumper", "cat", "home-player-small")
    @Test @Config(qualifiers = "w800dp-h1280dp-xhdpi") fun homeTablet() = homeOf("SkyJumper", "cat", "home-player-tablet")
    @Test fun arcade() = friendsPage("arcade")

    /** [at] is how long after the page opens. */
    private fun ranks(demo: String, name: String, at: Long = 4_000, tab: RanksTab? = RanksTab.RANK) {
        val game = testGame { experienced(); madeProfile("SkyJumper", "cat") }
        game.applyLadderDemo(demo)
        if (tab != null) {
            game.profile.closeSeasonRankPopup()
            game.profile.closeTitlePopup()
            game.openRanks(tab)
        }
        show(game, at)
        shot(name)
    }

    @Test fun ranksNew() = ranks("fresh", "ranks-new")
    @Test fun ranksPlatinum() {
        ranks("striker", "ranks-platinum")
        // Each text is under the card to see.
        for ((text, name) in listOf("Grows with everything" to "medals", "Abilities to level" to "end")) {
            rule.mainClock.autoAdvance = true
            rule.onAllNodesWithText(text, substring = true).onLast().performScrollTo()
            rule.mainClock.autoAdvance = false
            pass(300)
            shot("ranks-platinum-$name")
        }
    }
    @Test fun ranksLegendShine() = ranks("legend", "ranks-legend-shine", at = 2_000)
    @Test @Config(qualifiers = "+night") fun ranksNight() = ranks("striker", "ranks-night")
    @Test @Config(qualifiers = "w320dp-h533dp-xhdpi") fun ranksSmall() = ranks("striker", "ranks-small")
    @Test fun ranksAbilities() = ranks("striker", "ranks-abilities", tab = RanksTab.SKILLS)
    @Test fun newRankSparkle() = ranks("newRank", "ranks-popup", at = 3_000, tab = null)
    @Test fun monthEnd() = ranks("monthEnd", "ranks-month-end", tab = null)
    @Test fun ranksHome() = ranks("legend", "ranks-home", tab = null)
    @Test fun nearby() = screen(Screen.MULTIPLAYER, "nearby")
    @Test fun whatsNew() = whatsNew("whats-new")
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
        rule.onNode(hasText("Rate Stay Low")).assertDoesNotExist()
    }

    /** After 3 days of play, above What's New. It opens the game's page on Google Play. */
    @Test
    fun settingsRating() {
        val clock = TestClock()
        val game = testGame(clock) {
            repeat(3) {
                recordPlay(PlayDelta(seconds = 60.0, rounds = 1))
                clock.now = clock.now.plusSeconds(86_400)
            }
        }
        game.screen = Screen.SETTINGS
        show(game)
        // The day's gift is over it.
        rule.press("Decide later")
        pass(1_200)
        rule.mainClock.autoAdvance = true
        rule.onNode(hasText("Licences")).performScrollTo()
        rule.mainClock.autoAdvance = false
        shot("settings-rating")
        val top = { text: String -> rule.onNode(hasText(text)).fetchSemanticsNode().positionInRoot.y }
        assertTrue(top("Rate Stay Low") < top("What’s New"))
        rule.press("Rate Stay Low")
        assertEquals("market://details?id=com.mujassir.staylow", shadowOf(rule.activity).nextStartedActivity.dataString)
    }

    /** What a tap on the stall opens. */
    @Test
    fun shopPrices() {
        val game = testGame { experienced() }
        game.screen = Screen.SHOP
        show(game)
        for (ware in listOf("Auto Burst", "Burst effect")) {
            rule.press("$ware, from", part = true)
            pass(600)
            shot("shop-${ware.lowercase().replace(' ', '-')}")
            rule.press("Close")
            pass(600)
        }
    }

    @Test
    fun missionsGlobal() {
        val game = testGame { experienced() }
        game.screen = Screen.MISSIONS
        show(game)
        rule.press("Global", part = true)
        pass(400)
        shot("missions-global")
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

/** The menus while the phone is dark, as Theme in Settings follows it. */
@Config(qualifiers = "+night")
class NightShots : Shots() {
    @Test fun howTo() = howToPages("night-howto", listOf(HowToChapter.LEVELS, HowToChapter.RINGS))
    @Test fun home() = screen(Screen.HOME, "home-night")
    @Test fun arcade() = friendsPage("night-arcade")
    @Test fun practice() = screen(Screen.PRACTICE, "night-practice")
    @Test fun missions() = screen(Screen.MISSIONS, "night-missions")
    @Test fun inventory() = screen(Screen.INVENTORY, "night-inventory")
    @Test fun shop() = screen(Screen.SHOP, "night-shop")
    @Test fun forge() = screen(Screen.FORGE, "night-forge")
    @Test fun leaderboard() = screen(Screen.LEADERBOARD, "night-leaderboard")
    @Test fun settings() = screen(Screen.SETTINGS, "night-settings")
    @Test fun nearby() = screen(Screen.MULTIPLAYER, "night-nearby")

    @Test
    fun gift() {
        show(testGame(giftReady = true) { experienced() })
        shot("night-gift")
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

    /** The third ball is out, then back on a wide bar in its bubble; later a Life and a Shield wait on bars. */
    @Test
    fun arcadeLives() {
        val game = testGame { experienced() }
        show(game, 100)
        game.startArcade()
        repeat(60 * 60) { if (!game.engine.isAway) game.advance(1.0 / 60) }
        pass(50)
        assertEquals(2, game.hud.lives)
        shot("life-lost")
        repeat(60 * 5) { if (game.engine.isAway) game.advance(1.0 / 60) }
        pass(50)
        assertEquals(2, game.hud.shieldSeconds)
        shot("life-back")
        for (life in listOf(true, false)) {
            fun waits() = game.engine.bars.any { (if (life) it.hasLife else it.hasShield) && it.y in 100.0..game.engine.field.playHeight * 0.8 }
            for (run in 1..40) {
                if (waits()) break
                game.startArcade()
                game.autoplay(150.0) { waits() || runState == RunState.DEAD }
            }
            assertTrue(waits())
            pass(50)
            shot(if (life) "pickup-life" else "pickup-shield")
        }
    }

    @Test
    fun practiceShield() {
        val game = testGame { experienced() }
        show(game, 100)
        game.startPractice(game.device.practice.copy(shieldOften = true))
        game.autoplay(120.0) { engine.shieldRemaining in 1.0..14.0 }
        pass(50)
        assertTrue(game.hud.shieldSeconds > 0)
        shot("shield-on")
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

    /** How each kind of match ends: the winner's reason, and only the number the game is about. */
    @Test
    fun matchResults() {
        fun run(score: Int, elapsed: Double, progress: Int = 0, finished: Boolean = false, left: Boolean = false) =
            MatchRunResult(score, elapsed, atBottom = false, forfeit = left, progress = progress, finished = finished)
        val ends = listOf(
            Triple("survive", MatchMode.SURVIVE, listOf(run(1_240, 84.2, finished = true), run(9_310, 62.0))),
            Triple("rings", MatchMode.RINGS_100, listOf(run(5_000, 70.0, 100, finished = true), run(9_000, 70.0, 87), run(4_000, 31.0, 40), run(400, 12.0, 9))),
            Triple("third", MatchMode.RINGS_100, listOf(run(4_000, 31.0, 40), run(5_000, 70.0, 100, finished = true), run(9_000, 70.0, 87), run(400, 12.0, 9))),
            Triple("bars-last-in", MatchMode.BARS_100, listOf(run(9_000, 39.0, 62), run(500, 40.0, 31, finished = true))),
            Triple("sprint", MatchMode.SPRINT_60, listOf(run(12_480, 60.0), run(12_310, 60.0), run(3_000, 21.0))),
            Triple("teams", MatchMode.TAG_TEAM, listOf(run(100, 130.0), run(9_000, 100.0), run(100, 90.0), run(9_000, 115.0))),
            Triple("duo", MatchMode.TAG_DUO, listOf(run(6_000, 134.0), run(5_200, 120.0))),
            Triple("tie-break", MatchMode.SURVIVE, listOf(run(980, 30.2), run(1_240, 30.0))),
        )
        val game = testGame { experienced() }
        val names = listOf("Ana", "Bo", "Chidi", "Dana")
        var shown by mutableStateOf(ends[0])
        rule.setContent {
            CompositionLocalProvider(LocalGame provides game, LocalInk provides MenuDay) {
                Box(Modifier.fillMaxSize().background(ComposeColor(.87f, .89f, .91f)), contentAlignment = Alignment.Center) {
                    val (_, mode, runs) = shown
                    val outcome = if (mode.isTeam) MatchRules.teamOutcome(runs.filterIndexed { i, _ -> i % 2 == 0 }, runs.filterIndexed { i, _ -> i % 2 == 1 })
                    else MatchRules.outcome(mode, runs[0], runs.drop(1))
                    val match = MatchState(
                        "0", MatchPhase.RESULTS, mode = mode, members = runs.indices.map { MatchPlayer("$it", names[it]) }, myResult = runs[0],
                        opponents = runs.indices.drop(1).map { Opponent("$it", names[it], it, MatchRules.team(it, mode), runs[it].score, result = runs[it]) },
                        outcome = if (mode == MatchMode.TAG_DUO) MatchOutcome.DRAW else outcome,
                        place = MatchRules.place(mode, runs[0], runs.drop(1)), teamRescues = if (mode.isTeam) 3 else 0,
                    )
                    Panel(Modifier.width(361.dp), padding = PaddingValues(horizontal = 18.dp, vertical = 28.dp), scrolls = true) { Results(game, match, mode, match.outcome!!) }
                }
            }
        }
        for (end in ends) {
            shown = end
            pass(400)
            shot("results-${end.first}")
            val won = end.first in listOf("survive", "rings", "sprint", "teams")
            assertEquals(end.first, if (won) 1 else 0, rule.onAllNodes(hasText("Share Win")).fetchSemanticsNodes().size)
        }
    }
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

    @Test fun sawBars() = sawBarRun("run-saw-bars")
    @Test fun sawBarCard() = sawBarCard("level-card-saw-bars")
    @Test fun sawBarDeath() = sawBarDeath("level-death-saw-bar")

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
    @Test fun chapters() = howToPages("howto", HowToChapter.entries)
    @Test fun lesson() = lesson("lesson", ControlStyle.TWO_THUMBS)
    @Test fun quickDeath() = quickDeath("quick-death")
    @Test fun quickLevelDeath() = quickLevelDeath("quick-death-level")
    @Test fun lessonOneThumb() = lesson("lesson-strip", ControlStyle.ONE_THUMB)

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
    @Test fun howTo() = howToPages("tablet-howto", listOf(HowToChapter.LEVELS, HowToChapter.RINGS))
    @Test fun lesson() = lesson("tablet-lesson", ControlStyle.TWO_THUMBS)
    @Test fun home() = screen(Screen.HOME, "tablet-home")
    @Test fun map() = screen(Screen.MAP, "tablet-map")
    @Test fun shop() = screen(Screen.SHOP, "tablet-shop")
    @Test fun missions() = screen(Screen.MISSIONS, "tablet-missions")
    @Test fun matchRooms() = rooms("tablet-room")
    @Test fun whatsNew() = whatsNew("tablet-whats-new")
    @Test fun arcadeRun() { run("tablet-run-arcade", 8.0) { startArcade() } }
    @Test fun sawBars() = sawBarRun("tablet-run-saw-bars")
    @Test fun sawBarCard() = sawBarCard("tablet-level-card-saw-bars")
    @Test fun sawBarDeath() = sawBarDeath("tablet-level-death-saw-bar")
}

@Config(qualifiers = "w360dp-h640dp-xhdpi")
class SmallShots : Shots() {
    @Test fun howTo() = howToPages("small-howto", listOf(HowToChapter.LEVELS, HowToChapter.RINGS))
    @Test fun lesson() = lesson("small-lesson", ControlStyle.TWO_THUMBS)
    @Test fun quickDeath() = quickDeath("small-quick-death")
    @Test fun quickLevelDeath() = quickLevelDeath("small-quick-death-level")
    @Test fun lessonOneThumb() = lesson("small-lesson-strip", ControlStyle.ONE_THUMB)
    @Test fun home() = screen(Screen.HOME, "small-home")
    @Test fun shop() = screen(Screen.SHOP, "small-shop")
    @Test fun missions() = screen(Screen.MISSIONS, "small-missions")
    @Test fun inventory() = screen(Screen.INVENTORY, "small-inventory")
    @Test fun forge() = screen(Screen.FORGE, "small-forge")
    @Test fun leaderboard() = screen(Screen.LEADERBOARD, "small-leaderboard")
    @Test fun practice() = screen(Screen.PRACTICE, "small-practice")
    @Test fun arcade() = friendsPage("small-arcade")
    @Test fun sawBarCard() = sawBarCard("small-level-card-saw-bars")

    @Test
    fun gift() {
        show(testGame(giftReady = true) { experienced() })
        shot("small-gift")
    }
}

/** The level journey: card, run, passed, failed and a new zone. */
class LevelJourneyShots : JourneyShots("journey", 1f)

/** The same on the smallest phone, with large text. */
@Config(qualifiers = "w320dp-h533dp-xhdpi")
class SmallLevelJourneyShots : JourneyShots("journey-small", 1.25f)

abstract class JourneyShots(private val prefix: String, private val textScale: Float) : Shots() {
    private fun large(game: GameModel, after: Long, content: @Composable () -> Unit) {
        rule.setContent {
            CompositionLocalProvider(LocalGame provides game, LocalInk provides MenuDay, LocalDensity provides Density(LocalDensity.current.density, textScale)) {
                Box(Modifier.fillMaxSize().background(ComposeColor(0xFFBFE3F5)), contentAlignment = Alignment.Center) { content() }
            }
        }
        pass(after)
    }

    private fun card(number: Int, map: MapProgress, name: String) {
        large(testGame(), 600) { Box(Modifier.padding(16.dp)) { LevelCard(LevelMap.level(number), map, {}, {}) } }
        shot("$prefix-card-$name")
    }

    private val upTo24 = (1..24).fold(MapProgress()) { map, n -> map.withPass(n, 3, 1.0, false) }

    @Test fun cardFirst() = card(1, MapProgress(), "first")
    @Test fun cardGoal() = card(24, upTo24, "goal")
    @Test fun cardBoss() = card(25, upTo24, "boss")
    @Test fun cardLocked() = card(41, upTo24, "locked")

    private fun passed(result: LevelResult, name: String) {
        val game = testGame { earn(rings = 12_480, gems = 1_140) }
        game.session.javaClass.getDeclaredField("levelResult").apply { isAccessible = true }.set(game.session, result)
        large(game, 1_100) { LevelComplete(game, Modifier.padding(horizontal = 24.dp).widthIn(max = 420.dp)) }
        shot("$prefix-passed-$name-landing")
        pass(4_000)
        shot("$prefix-passed-$name")
    }

    @Test
    fun passedTwoStars() = passed(LevelResult(18, 2, 0, true, 0.58, 40, 0, false, reward = LevelReward(newStarRings = 20)), "two")

    @Test
    fun passedBoss() = passed(
        LevelResult(100, 3, 0, true, 0.86, 1_480, 126, false, reward = LevelReward(extraRings = 1_480, extraGems = 126, bonusGems = 50, newStarRings = 30)), "boss",
    )

    @Test
    fun failed() {
        val game = testGame { passLevels(22) }
        game.startLevel(23)
        repeat(60 * 60) { if (game.runState != RunState.DEAD) game.advance(1.0 / 60) }
        large(game, 2_500) { LevelDeath(game, Modifier.padding(horizontal = 24.dp).widthIn(max = 420.dp)) }
        shot("$prefix-failed")
    }

    @Test
    fun newZone() {
        val game = testGame { experienced(); passLevels(40) }
        game.mapPass = MapPass(LevelResult(40, 3, 0, true, 1.0, 20, 0, false, unlockedZone = 3), null, opensNext = false)
        game.screen = Screen.MAP
        show(game, 300)
        // The level's stamp, then the lock, then the new sky.
        for (i in 1..60) {
            pass(100)
            if (i % 5 == 0) shot("$prefix-zone-${i / 5}")
        }
    }

    @Test
    fun bossRun() {
        val game = testGame { passLevels(24) }
        show(game, 100)
        game.startLevel(25)
        pass(700)
        game.autoplay(6.0)
        pass(500)
        shot("$prefix-run-boss")
    }

    @Test
    fun goalRun() {
        val game = testGame { passLevels(23) }
        show(game, 100)
        game.startLevel(24)
        pass(700)
        game.autoplay(6.0)
        pass(500)
        shot("$prefix-run-goal")
        game.pause()
        pass(600)
        shot("$prefix-pause")
    }
}
