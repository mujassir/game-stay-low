package com.mujassir.staylow

import android.graphics.Color
import android.os.Bundle
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.LaunchedEffect
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import com.mujassir.staylow.engine.RunState
import com.mujassir.staylow.ui.GameRoot

class MainActivity : ComponentActivity() {
    private val game by lazy { (application as StayLowApp).game }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.light(Color.TRANSPARENT, Color.TRANSPARENT),
            navigationBarStyle = SystemBarStyle.light(Color.TRANSPARENT, Color.TRANSPARENT),
        )
        hideSystemBars()
        setContent {
            GameRoot(game)
            // Two thumbs held still, or a long ride without a touch, must not let the screen sleep.
            val running = game.runState == RunState.PLAY || game.runState == RunState.COUNTDOWN
            LaunchedEffect(running) {
                if (running) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            }
        }
    }

    override fun onStart() {
        super.onStart()
        game.playGames.attach(this)
        game.enterForeground()
    }

    override fun onStop() {
        game.enterBackground()
        game.playGames.detach(this)
        super.onStop()
    }

    /** The shade, a dialog or a split-screen neighbour took over: a run can't go on without the player. */
    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) hideSystemBars() else game.pause()
    }

    private fun hideSystemBars() = WindowCompat.getInsetsController(window, window.decorView).run {
        systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
        hide(WindowInsetsCompat.Type.systemBars())
    }
}
