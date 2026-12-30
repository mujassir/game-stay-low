package com.mujassir.staylow

import android.app.Application
import com.mujassir.staylow.device.FirebasePush
import com.mujassir.staylow.device.Haptics
import com.mujassir.staylow.device.NotifyChannel
import com.mujassir.staylow.device.PhonePlaces
import com.mujassir.staylow.device.Sounds

class StayLowApp : Application() {
    /** Kept here, so a run survives Android rebuilding the activity. */
    val players by lazy {
        val haptics = Haptics(this)
        val sounds = Sounds(this)
        PhonePlayers(PhonePlaces(this)) { players, isFirst, storage, parts ->
            GameModel(this, storage, haptics = haptics, sounds = sounds, parts = parts, players = players, usesPlayGames = isFirst)
        }
    }

    override fun onCreate() {
        super.onCreate()
        NotifyChannel.create(this)
        FirebasePush.start(this)
    }
}
