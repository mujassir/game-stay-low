package com.mujassir.staylow

import android.app.Application
import com.mujassir.staylow.device.FirebasePush
import com.mujassir.staylow.device.NotifyChannel

class StayLowApp : Application() {
    /** Kept here, so a run survives Android rebuilding the activity. */
    val game by lazy { GameModel(this) }

    override fun onCreate() {
        super.onCreate()
        NotifyChannel.create(this)
        FirebasePush.start(this)
    }
}
