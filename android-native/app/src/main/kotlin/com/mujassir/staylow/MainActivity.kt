package com.mujassir.staylow

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Color
import android.os.Bundle
import android.os.PowerManager
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.key
import androidx.core.content.ContextCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import com.mujassir.staylow.engine.RunState
import com.mujassir.staylow.net.MatchPhase
import com.mujassir.staylow.ui.GameRoot

class MainActivity : ComponentActivity() {
    private val players by lazy { (application as StayLowApp).players }
    private val game get() = players.game

    private val powerSaverChanges = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) = game.readPowerSaver()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.light(Color.TRANSPARENT, Color.TRANSPARENT),
            navigationBarStyle = SystemBarStyle.light(Color.TRANSPARENT, Color.TRANSPARENT),
        )
        hideSystemBars()
        if (savedInstanceState == null) openLink(intent)
        setContent {
            val game = players.game
            // Nothing on screen carries over to another player.
            key(game) { GameRoot(game) }
            // Two thumbs held still, or a long ride without a touch, must not let the screen sleep.
            // Nor may it in a team: the captain could start any moment.
            val phase = game.together.match.phase
            val running = game.runState == RunState.PLAY || game.runState == RunState.COUNTDOWN ||
                phase != MatchPhase.IDLE && phase != MatchPhase.DISCOVERING
            LaunchedEffect(running) {
                if (running) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            }
            val frames = game.graphics.runFrames
            LaunchedEffect(frames) { askForScreenRate(frames) }
        }
    }

    /** An invite link or a notification, with the game already open. */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        openLink(intent)
    }

    private fun openLink(intent: Intent) {
        if (intent.action == Intent.ACTION_VIEW) intent.dataString?.let(game.together::openLink)
        // Checks in an emulator: `adb shell am start -n …/.MainActivity --es ladderDemo striker`.
        if (BuildConfig.DEBUG) intent.getStringExtra("ladderDemo")?.let(game::applyLadderDemo)
        // And `--es lessonDemo burst` for a new player's lesson from that goal.
        if (BuildConfig.DEBUG) intent.getStringExtra("lessonDemo")?.let(game::applyLessonDemo)
        // A notification's, but not again from the list of recent apps.
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0) {
            game.together.notifications.open(intent.getStringExtra("kind"), intent.getStringExtra("player"), intent.getStringExtra("name"))
        }
    }

    override fun onStart() {
        super.onStart()
        game.playGames.attach(this)
        players.onSwitch = { _, new -> new.playGames.attach(this) }
        game.enterForeground()
        ContextCompat.registerReceiver(
            this, powerSaverChanges, IntentFilter(PowerManager.ACTION_POWER_SAVE_MODE_CHANGED), ContextCompat.RECEIVER_NOT_EXPORTED,
        )
    }

    override fun onStop() {
        unregisterReceiver(powerSaverChanges)
        game.enterBackground()
        game.playGames.detach(this)
        players.onSwitch = { _, _ -> }
        super.onStop()
    }

    /** The shade, a dialog or a split-screen neighbour took over: a run can't go on without the player. */
    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) hideSystemBars() else game.pause()
    }

    /**
     * The screen's own fastest rate up to [frames]. Phones may not follow it, such as with their own battery
     * saver on, so `FramePace` leaves out frames too.
     */
    private fun askForScreenRate(frames: Int) {
        val rates = ContextCompat.getDisplayOrDefault(this).supportedModes.map { it.refreshRate }
        val rate = rates.filter { it < frames + 1 }.maxOrNull() ?: return
        window.attributes = window.attributes.apply { preferredRefreshRate = rate }
    }

    private fun hideSystemBars() = WindowCompat.getInsetsController(window, window.decorView).run {
        systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
        hide(WindowInsetsCompat.Type.systemBars())
    }
}
