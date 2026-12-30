package com.mujassir.staylow.device

import android.content.Context
import android.media.SoundPool
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import androidx.annotation.OptIn
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.RawResourceDataSource
import androidx.media3.exoplayer.ExoPlayer
import com.mujassir.staylow.R
import com.mujassir.staylow.engine.SoundCue
import com.mujassir.staylow.progression.Settings
import kotlin.math.abs
import kotlin.math.min

/**
 * One looping track that speeds up in a run, and the game's short sounds. It never takes audio focus, so it plays
 * along with the player's own music or podcast.
 */
class Sounds(context: Context) {
    private val app = context.applicationContext
    private val handler = Handler(Looper.getMainLooper())

    private val pool = SoundPool.Builder()
        .setMaxStreams(6)
        .setAudioAttributes(
            android.media.AudioAttributes.Builder()
                .setUsage(android.media.AudioAttributes.USAGE_GAME)
                .setContentType(android.media.AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build(),
        )
        .build()
    private val effects = mapOf(
        SoundCue.PICKUP to pool.load(app, R.raw.sfx_pickup, 1),
        SoundCue.BURST to pool.load(app, R.raw.sfx_burst, 1),
        SoundCue.DEATH_TOP to pool.load(app, R.raw.sfx_death, 1),
        SoundCue.DEATH_BOTTOM to pool.load(app, R.raw.sfx_death_bottom, 1),
        SoundCue.STAR_1 to pool.load(app, R.raw.sfx_star1, 1),
        SoundCue.STAR_2 to pool.load(app, R.raw.sfx_star2, 1),
        SoundCue.STAR_3 to pool.load(app, R.raw.sfx_star3, 1),
        SoundCue.WIN to pool.load(app, R.raw.sfx_win, 1),
    )
    private var lastPickup = 0L

    private var player: ExoPlayer? = null
    private var settings = Settings()
    private var inForeground = false

    /** Music is held back for a while after a death. */
    private var held = false
    private var speed = 1f
    private var volume = 0f
    private var target = 0f

    /** Volume change per millisecond of the current fade. */
    private var fadeRate = 0f

    private val again = Runnable { update() }
    private val resumeAfterDeath = Runnable { held = false; update() }
    private val fade = object : Runnable {
        private var last = 0L
        override fun run() {
            val now = SystemClock.uptimeMillis()
            val step = fadeRate * min(now - last, 2 * TICK)
            last = now
            volume = if (abs(target - volume) <= step) target else if (target > volume) volume + step else volume - step
            player?.volume = volume
            if (volume != target) handler.postDelayed(this, TICK) else if (volume == 0f) player?.pause()
        }

        fun start() {
            handler.removeCallbacks(this)
            last = SystemClock.uptimeMillis()
            run()
        }
    }

    fun apply(settings: Settings) {
        val before = this.settings
        this.settings = settings
        if (before.music && !settings.music) {
            pool.autoPause()
            handler.removeCallbacks(resumeAfterDeath)
            held = false
        }
        if (before.music == settings.music && before.musicVolume != settings.musicVolume && !held) {
            // Under the slider: follow at once.
            target = musicVolume
            volume = target
            handler.removeCallbacks(fade)
            player?.volume = volume
        }
        update()
    }

    fun setForeground(value: Boolean) {
        inForeground = value
        if (value) {
            update()
        } else {
            handler.removeCallbacks(fade)
            player?.pause()
            volume = 0f
            target = 0f
        }
    }

    /** The music's normal speed, outside a run. */
    fun playMenu() = play(1f)

    /** 4% faster every two levels, up to 1.2 times from level 11. */
    fun playRun(level: Int) = play(min(1 + 0.04f * ((level - 1) / 2), 1.2f))

    private fun play(speed: Float) {
        this.speed = speed
        handler.removeCallbacks(resumeAfterDeath)
        held = false
        update()
    }

    fun play(cue: SoundCue) {
        if (!settings.music) return
        when (cue) {
            SoundCue.PICKUP -> {
                val now = SystemClock.uptimeMillis()
                if (now - lastPickup < 60) return
                lastPickup = now
                start(cue, settings.pickupVolume)
            }
            SoundCue.BURST -> start(cue, 1f)
            SoundCue.STAR_1, SoundCue.STAR_2, SoundCue.STAR_3, SoundCue.WIN -> start(cue, settings.pickupVolume)
            // The run goes on, and so does the music.
            SoundCue.LIFE_LOST -> start(SoundCue.DEATH_TOP, settings.musicVolume * 0.7f)
            SoundCue.DEATH_TOP, SoundCue.DEATH_BOTTOM -> {
                start(cue, settings.musicVolume)
                held = true
                speed = 1f
                fadeTo(0f, 150)
                handler.removeCallbacks(resumeAfterDeath)
                handler.postDelayed(resumeAfterDeath, DEATH_PAUSE)
            }
        }
    }

    private fun start(cue: SoundCue, volume: Float) {
        if (volume > 0) pool.play(effects.getValue(cue), volume, volume, 1, 0, 1f)
    }

    private val musicVolume get() = 0.9f * settings.musicVolume * if (ducked) DUCKED else 1f
    private var ducked = false

    /** Quieter music while someone talks in voice chat. */
    fun duck(value: Boolean) {
        if (ducked == value) return
        ducked = value
        if (player != null && inForeground && !held && settings.music) fadeTo(musicVolume, if (value) 250 else 800)
    }

    private fun fadeTo(volume: Float, ms: Long) {
        if (target == volume && this.volume == volume) return
        target = volume
        fadeRate = maxOf(abs(volume - this.volume), 0.01f) / ms
        fade.start()
    }

    private fun update() {
        if (!inForeground || held) return
        if (!settings.music || settings.musicVolume <= 0) {
            if (player != null) fadeTo(0f, 100)
            return
        }
        val player = player ?: makePlayer().also { this.player = it }
        if (player.playbackParameters.speed != speed) player.setPlaybackSpeed(speed)
        // The phone stopped it, such as for a call.
        if (player.playbackState == Player.STATE_IDLE) player.prepare()
        if (!player.playWhenReady) player.play()
        if (target != musicVolume) fadeTo(musicVolume, 600)
    }

    @OptIn(UnstableApi::class)
    private fun makePlayer() = ExoPlayer.Builder(app).build().apply {
        setAudioAttributes(
            AudioAttributes.Builder().setUsage(C.USAGE_GAME).setContentType(C.AUDIO_CONTENT_TYPE_MUSIC).build(),
            /* handleAudioFocus = */ false,
        )
        setMediaItem(MediaItem.fromUri(RawResourceDataSource.buildRawResourceUri(R.raw.bgm_menu)))
        repeatMode = Player.REPEAT_MODE_ONE
        volume = 0f
        addListener(object : Player.Listener {
            // A call or another app took the sound: again in a moment.
            override fun onPlayerError(error: PlaybackException) {
                handler.removeCallbacks(again)
                handler.postDelayed(again, RETRY)
            }
        })
        prepare()
    }

    private companion object {
        const val TICK = 30L
        const val DUCKED = 0.2f
        const val RETRY = 3_000L

        /** From a death to the music coming back. */
        const val DEATH_PAUSE = 5_000L
    }
}
