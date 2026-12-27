package com.mujassir.staylow.net

/** When voice should connect: once per stay in a room, and again after a problem. */
class VoicePlan {
    data class Room(val code: String, val member: String)

    var room: Room? = null
        private set
    private var failures = 0

    /**
     * In a room with someone else. True: connect now. Joining the same room again after leaving it
     * counts as new.
     */
    fun join(room: Room): Boolean {
        if (this.room == room) return false
        this.room = room
        failures = 0
        return true
    }

    fun leave() {
        room = null
        failures = 0
    }

    fun connected() {
        failures = 0
    }

    /** Seconds until the next try (1, 2, 4… up to 15), null to give up. */
    fun failed(): Int? {
        if (room == null || ++failures > MAX_FAILURES) return null
        return minOf(15, 1 shl (failures - 1))
    }

    companion object {
        const val MAX_FAILURES = 8
    }
}
