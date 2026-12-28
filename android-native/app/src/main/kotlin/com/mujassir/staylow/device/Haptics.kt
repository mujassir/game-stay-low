package com.mujassir.staylow.device

import android.content.Context
import android.media.AudioAttributes
import android.os.Build
import android.os.SystemClock
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.VibrationEffect.Composition
import android.os.Vibrator
import android.os.VibratorManager
import androidx.annotation.RequiresApi
import com.mujassir.staylow.engine.HapticCue

/** Short taps under the thumb. Phones without fine haptics get plain short buzzes. */
class Haptics(context: Context) {
    var enabled = true

    private val vibrator: Vibrator = if (Build.VERSION.SDK_INT >= 31) {
        context.getSystemService(VibratorManager::class.java).defaultVibrator
    } else {
        context.getSystemService(Vibrator::class.java)
    }
    private val effects: Map<HapticCue, VibrationEffect> = if (vibrator.hasVibrator()) HapticCue.entries.associateWith(::make) else emptyMap()
    private var lastRing = 0L

    fun play(cue: HapticCue) {
        if (!enabled) return
        if (cue == HapticCue.RING) {
            // Cheap motors blur ticks closer than this into a buzz.
            val now = SystemClock.uptimeMillis()
            if (now - lastRing < 60) return
            lastRing = now
        }
        val effect = effects[cue] ?: return
        if (Build.VERSION.SDK_INT >= 33) {
            vibrator.vibrate(effect, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_MEDIA))
        } else {
            @Suppress("DEPRECATION")
            vibrator.vibrate(effect, AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_GAME).build())
        }
    }

    private fun make(cue: HapticCue): VibrationEffect =
        (if (Build.VERSION.SDK_INT >= 31) composed(cue) else null) ?: plain(cue)

    private class Tap(val primitive: Int, val strength: Float, val delay: Int = 0)

    @RequiresApi(31)
    private fun composed(cue: HapticCue): VibrationEffect? {
        val taps = when (cue) {
            HapticCue.LAND -> listOf(Tap(Composition.PRIMITIVE_TICK, 0.7f))
            HapticCue.RING -> listOf(Tap(Composition.PRIMITIVE_TICK, 0.55f))
            HapticCue.LEAVE_BAR -> listOf(Tap(Composition.PRIMITIVE_LOW_TICK, 0.35f))
            HapticCue.UI -> listOf(Tap(Composition.PRIMITIVE_TICK, 0.45f))
            HapticCue.START -> listOf(Tap(Composition.PRIMITIVE_CLICK, 0.5f))
            HapticCue.BURST -> listOf(Tap(Composition.PRIMITIVE_THUD, 1f), Tap(Composition.PRIMITIVE_CLICK, 0.8f, 60))
            HapticCue.DEATH ->
                listOf(Tap(Composition.PRIMITIVE_THUD, 1f), Tap(Composition.PRIMITIVE_CLICK, 0.8f, 60), Tap(Composition.PRIMITIVE_CLICK, 0.8f, 80))
            HapticCue.CELEBRATE -> listOf(Tap(Composition.PRIMITIVE_CLICK, 0.8f), Tap(Composition.PRIMITIVE_CLICK, 0.8f, 180))
            // A passed level's stars: each lands harder.
            HapticCue.STAR_1 -> listOf(Tap(Composition.PRIMITIVE_TICK, 0.8f))
            HapticCue.STAR_2 -> listOf(Tap(Composition.PRIMITIVE_CLICK, 0.8f))
            HapticCue.STAR_3 -> listOf(Tap(Composition.PRIMITIVE_THUD, 1f))
        }
        if (!vibrator.areAllPrimitivesSupported(*taps.map { it.primitive }.toIntArray())) return null
        val effect = VibrationEffect.startComposition()
        for (tap in taps) effect.addPrimitive(tap.primitive, tap.strength, tap.delay)
        return effect.compose()
    }

    private fun plain(cue: HapticCue): VibrationEffect {
        fun once(ms: Long, strength: Int) =
            VibrationEffect.createOneShot(ms, if (vibrator.hasAmplitudeControl()) strength else VibrationEffect.DEFAULT_AMPLITUDE)
        fun pattern(vararg ms: Long) = VibrationEffect.createWaveform(ms, -1)
        return when (cue) {
            HapticCue.LEAVE_BAR -> once(5, 60)
            HapticCue.UI -> once(8, 80)
            HapticCue.RING -> once(8, 100)
            HapticCue.LAND -> once(10, 130)
            HapticCue.START -> once(14, 140)
            HapticCue.BURST -> pattern(0, 40, 50, 20)
            HapticCue.DEATH -> pattern(0, 45, 60, 25, 60, 25)
            HapticCue.CELEBRATE -> pattern(0, 25, 155, 25)
            HapticCue.STAR_1 -> once(12, 130)
            HapticCue.STAR_2 -> once(18, 180)
            HapticCue.STAR_3 -> once(35, 255)
        }
    }
}
