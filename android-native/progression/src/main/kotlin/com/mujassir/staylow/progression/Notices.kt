package com.mujassir.staylow.progression

import kotlinx.serialization.Serializable
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

enum class NoticeKind { FRIENDS, MISSED_INVITE, SEASON_ENDED, RANK_UP }

/**
 * Something that happened, kept for the notification list's Earlier part: a new friend, an invite
 * that ended unanswered, a season's medal, a new career title. What still waits for an answer isn't
 * here: that comes from the relay.
 */
@Serializable
data class Notice(
    /** One per kind and subject: the same thing again replaces the last. */
    val id: String,
    val kind: NoticeKind,
    /** The other player's public ID, for the two about people. */
    val player: String? = null,
    /** The other player's name, the medal's tier or the new title. */
    val name: String,
    val avatar: String? = null,
    val detail: String? = null,
    val at: Long,
    val read: Boolean = false,
) {
    val text: String
        get() = when (kind) {
            NoticeKind.FRIENDS -> "You and $name are friends"
            NoticeKind.MISSED_INVITE -> "Missed invite from $name"
            NoticeKind.SEASON_ENDED -> "Season ended: $name medal"
            NoticeKind.RANK_UP -> "New career title: $name"
        }

    companion object {
        fun friends(id: String, name: String, avatar: String?, at: Long, read: Boolean = false) =
            Notice("friends $id", NoticeKind.FRIENDS, id, name, avatar, at = at, read = read)

        fun missedInvite(id: String, name: String, avatar: String?, at: Long) = Notice("missed $id", NoticeKind.MISSED_INVITE, id, name, avatar, at = at)

        /** Read from the start: the recap has just shown it. */
        fun seasonEnded(medal: SeasonMedal, at: Long) = Notice(
            "season ${medal.month}", NoticeKind.SEASON_ENDED, name = medal.tier.title,
            detail = "+%,d career points".format(Locale.US, CareerPoints.seasonEnd(medal.tier)), at = at, read = true,
        )

        /** Read from the start, as a season's. */
        fun rankUp(rank: CareerRank, at: Long) = Notice("rank ${rank.title.title}", NoticeKind.RANK_UP, name = rank.title.title, at = at, read = true)
    }
}

/** A friend as the relay lists them. */
data class NoticePlayer(val id: String, val name: String, val avatar: String?)

/** The notices on this phone, newest first. They aren't synced. */
@Serializable
data class NoticeLog(
    val list: List<Notice> = emptyList(),
    /** The profile whose friends these are, and the friends this phone has seen for it. */
    val friendsOf: String? = null,
    val friends: Set<String> = emptySet(),
) {
    val unread: Int get() = list.count { !it.read }

    /** Newest first, one per id, the last 30 days, 50 at most. */
    fun adding(notice: Notice, now: Long): NoticeLog = copy(list = kept(list.filter { it.id != notice.id } + notice, now))

    fun settled(now: Long): NoticeLog = kept(list, now).let { if (it == list) this else copy(list = it) }

    /** The list was opened. */
    fun read(): NoticeLog = if (unread == 0) this else copy(list = list.map { it.copy(read = true) })

    /** A blocked player is in no list. */
    fun forgetting(player: String): NoticeLog = copy(list = list.filter { it.player != player }, friends = friends - player)

    /** The profile was deleted: what was about other players goes with it. */
    fun withoutPlayers(): NoticeLog = NoticeLog(list.filter { it.player == null })

    /**
     * The relay's list of our friends. Whoever is new since the last one accepted our request, here
     * or while the game was closed. The first list of a profile only says who they are.
     */
    fun heard(friends: List<NoticePlayer>, me: String, now: Long): NoticeLog {
        var next = this
        if (friendsOf == me) for (friend in friends) {
            if (friend.id !in this.friends) next = next.adding(Notice.friends(friend.id, friend.name, friend.avatar, now), now)
        }
        return next.copy(friendsOf = me, friends = friends.mapTo(HashSet()) { it.id })
    }

    /** We accepted their request ourselves: kept, but nothing new to us. */
    fun accepted(player: NoticePlayer, now: Long): NoticeLog =
        adding(Notice.friends(player.id, player.name, player.avatar, now, read = true), now).copy(friends = friends + player.id)

    companion object {
        const val MOST = 50
        const val KEPT_MS = 30L * 24 * 60 * 60 * 1000

        private fun kept(list: List<Notice>, now: Long) = list.filter { now - it.at < KEPT_MS }.sortedByDescending { it.at }.take(MOST)

        private val dayMonth = DateTimeFormatter.ofPattern("d MMM", Locale.US)

        /** "5 min ago", "Yesterday", "12 Dec". */
        fun age(at: Long, now: Long, zone: ZoneId = ZoneId.systemDefault()): String {
            val seconds = (now - at) / 1000
            if (seconds < 60) return "Just now"
            if (seconds < 3600) return "${seconds / 60} min ago"
            val day = Instant.ofEpochMilli(at).atZone(zone).toLocalDate()
            val today = Instant.ofEpochMilli(now).atZone(zone).toLocalDate()
            return when (day) {
                today -> (seconds / 3600).let { "$it hour${if (it == 1L) "" else "s"} ago" }
                today.minusDays(1) -> "Yesterday"
                else -> dayMonth.format(day)
            }
        }
    }
}
