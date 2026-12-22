package com.mujassir.staylow

import android.app.Application

class StayLowApp : Application() {
    /** Kept here, so a run survives Android rebuilding the activity. */
    val game by lazy { GameModel(this) }
}
