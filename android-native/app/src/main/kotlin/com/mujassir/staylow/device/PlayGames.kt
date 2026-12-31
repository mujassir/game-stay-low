package com.mujassir.staylow.device

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.google.android.gms.games.PlayGames
import com.google.android.gms.games.PlayGamesSdk
import com.google.android.gms.games.SnapshotsClient
import com.google.android.gms.games.leaderboard.LeaderboardVariant
import com.google.android.gms.games.snapshot.Snapshot
import com.google.android.gms.games.snapshot.SnapshotMetadataChange
import com.google.android.gms.tasks.Task
import com.google.android.gms.tasks.Tasks
import com.mujassir.staylow.R
import com.mujassir.staylow.engine.Board
import com.mujassir.staylow.net.RelayFailure
import com.mujassir.staylow.progression.Achievement
import com.mujassir.staylow.progression.Profile
import kotlin.coroutines.resume
import kotlinx.coroutines.suspendCancellableCoroutine

/** Play Games as an account to link: a one-time code for the relay, or null when the player didn't sign in. */
fun interface PlayGamesAccount {
    suspend fun code(activity: Activity): String?
}

/** The relay trades the code for who the player is, with the secret of the same web client. */
object PlayGamesCode : PlayGamesAccount {
    /** Not before the IDs are in `play_games.xml`. */
    fun isReady(context: Context) = context.getString(R.string.play_games_app_id).isNotEmpty() && context.getString(R.string.play_games_server_client).isNotEmpty()

    override suspend fun code(activity: Activity): String? {
        val client = PlayGames.getGamesSignInClient(activity)
        val isIn = client.isAuthenticated.answer()?.isAuthenticated == true || client.signIn().answer()?.isAuthenticated == true
        if (!isIn) return null
        return client.requestServerSideAccess(activity.getString(R.string.play_games_server_client), false).answer()
            ?: throw RelayFailure.Refused("Play Games sign-in didn’t work. Try again.")
    }

    /** Null after a failure. */
    private suspend fun <T> Task<T>.answer(): T? = suspendCancellableCoroutine { waiting ->
        addOnCompleteListener { waiting.resume(if (it.isSuccessful) it.result else null) }
    }
}

/**
 * Boards, achievements and the cloud save. Signing in is automatic; every failure stays silent and is tried again
 * later, because scores and progress are kept on the phone first. Without IDs in `play_games.xml`, it does nothing.
 */
class PlayGamesLink(context: Context, private val profile: Profile, isUsed: Boolean = true) {
    sealed interface Status {
        /** This build has no Play Games IDs. */
        data object Unavailable : Status
        data object SignedOut : Status
        data class SignedIn(val name: String?) : Status
    }

    private val app = context.applicationContext
    private val boards = Board.entries.associateWith { app.getString(boardId(it)) }.filterValues { it.isNotEmpty() }
    private val achievements = Achievement.entries.associateWith { app.getString(achievementId(it)) }.filterValues { it.isNotEmpty() }
    private val handler = Handler(Looper.getMainLooper())
    private var activity: Activity? = null

    var status: Status by mutableStateOf(if (!isUsed || app.getString(R.string.play_games_app_id).isEmpty()) Status.Unavailable else Status.SignedOut)
        private set
    val isAvailable: Boolean get() = status != Status.Unavailable
    val isSignedIn: Boolean get() = status is Status.SignedIn

    private var cloudBusy = false
    private var cloudWaiting = false
    private var sending = false

    private val saveSoon = Runnable { syncCloud() }

    init {
        if (isAvailable) PlayGamesSdk.initialize(app)
    }

    /** Call when the app comes to the front. */
    fun attach(activity: Activity) {
        this.activity = activity
        if (!isAvailable) return
        PlayGames.getGamesSignInClient(activity).isAuthenticated.onDone { if (it?.isAuthenticated == true) signedIn() else signedOut() }
    }

    fun detach(activity: Activity) {
        if (this.activity === activity) this.activity = null
    }

    fun close() {
        handler.removeCallbacks(saveSoon)
        activity = null
        status = Status.Unavailable
    }

    /** From a button; [failed] runs if the player isn't signed in after it. */
    fun signIn(failed: () -> Unit) {
        val activity = activity ?: return failed()
        if (!isAvailable) return failed()
        PlayGames.getGamesSignInClient(activity).signIn().onDone {
            if (it?.isAuthenticated == true) signedIn() else {
                signedOut()
                failed()
            }
        }
    }

    private fun signedOut() {
        status = Status.SignedOut
    }

    private fun signedIn() {
        val activity = activity ?: return
        val first = !isSignedIn
        if (first) status = Status.SignedIn(null)
        PlayGames.getPlayersClient(activity).currentPlayer.onDone { player ->
            if (player != null) status = Status.SignedIn(player.displayName)
        }
        if (first) readBests() else sendScores()
        syncCloud()
    }

    // MARK: - Boards and achievements

    /** The player's bests carry Games Played on after a reinstall, and earn what they already deserve. */
    private fun readBests() {
        val client = activity?.let(PlayGames::getLeaderboardsClient) ?: return
        val tasks = boards.map { (board, id) ->
            board to client.loadCurrentPlayerLeaderboardScore(id, LeaderboardVariant.TIME_SPAN_ALL_TIME, LeaderboardVariant.COLLECTION_PUBLIC)
        }
        Tasks.whenAllComplete(tasks.map { it.second }).onDone {
            val bests = tasks.mapNotNull { (board, task) ->
                val score = task.takeIf { it.isSuccessful }?.result?.get() ?: return@mapNotNull null
                board to score.rawScore.coerceIn(0, Int.MAX_VALUE.toLong()).toInt()
            }
            profile.raiseBests(bests.toMap())
            sendScores()
        }
    }

    /** Sends what is waiting. A value that doesn't arrive stays queued. */
    fun sendScores() {
        val activity = activity ?: return
        if (!isSignedIn) return
        unlockAchievements(activity)
        if (sending) return
        val pending = profile.device.pendingScores
        // Boards without an ID have nowhere to go.
        profile.scoresSent(pending.filterKeys { it !in boards })
        val values = pending.filterKeys { it in boards }
        if (values.isEmpty()) return
        sending = true
        val client = PlayGames.getLeaderboardsClient(activity)
        val tasks = values.map { (board, value) -> board to client.submitScoreImmediate(boards.getValue(board), value.toLong()) }
        Tasks.whenAllComplete(tasks.map { it.second }).onDone {
            sending = false
            profile.scoresSent(tasks.filter { it.second.isSuccessful }.associate { (board, _) -> board to values.getValue(board) })
        }
    }

    private fun unlockAchievements(activity: Activity) {
        if (achievements.isEmpty()) return
        val client = PlayGames.getAchievementsClient(activity)
        val bests = profile.progress.boardBests
        for ((achievement, id) in achievements) {
            val value = bests[achievement.board] ?: 0
            if (achievement.incremental) {
                if (value > 0) client.setSteps(id, minOf(value, achievement.target))
            } else if (achievement.isEarned(bests)) {
                client.unlock(id)
            }
        }
    }

    /** Opens the Play Games boards or achievements. */
    fun showBoards(failed: () -> Unit) = show(failed) { PlayGames.getLeaderboardsClient(it).allLeaderboardsIntent }
    fun showAchievements(failed: () -> Unit) = show(failed) { PlayGames.getAchievementsClient(it).achievementsIntent }

    private fun show(failed: () -> Unit, intent: (Activity) -> Task<Intent>) {
        val activity = activity ?: return failed()
        if (!isSignedIn) return signIn(failed)
        intent(activity).onDone {
            // Play Games wants to know who asked, so it needs a result request.
            @Suppress("DEPRECATION")
            if (it != null) runCatching { activity.startActivityForResult(it, 0) }.onFailure { failed() } else failed()
        }
    }

    // MARK: - Cloud save

    /** After a change: waits for the player to pause for breath, so a run doesn't save again and again. */
    fun saveLater() {
        if (!isSignedIn) return
        handler.removeCallbacks(saveSoon)
        handler.postDelayed(saveSoon, SAVE_DELAY)
    }

    fun saveNow() {
        handler.removeCallbacks(saveSoon)
        syncCloud()
    }

    /** Merges the cloud's save into this phone's, then saves the result. A save that can't be read is never overwritten. */
    private fun syncCloud() {
        val activity = activity ?: return
        if (!isSignedIn) return
        if (cloudBusy) {
            cloudWaiting = true
            return
        }
        cloudBusy = true
        val client = PlayGames.getSnapshotsClient(activity)
        client.open(SAVE_NAME, true, SnapshotsClient.RESOLUTION_POLICY_MANUAL).onDone { settle(client, it, tries = 0) }
    }

    private fun settle(client: SnapshotsClient, opened: SnapshotsClient.DataOrConflict<Snapshot>?, tries: Int) {
        if (opened == null || tries > 3) return cloudDone()
        if (opened.isConflict) {
            val conflict = opened.conflict ?: return cloudDone()
            // Both sides are merged, so nothing is lost whichever one is kept.
            if (!mergeIn(conflict.snapshot.read()) || !mergeIn(conflict.conflictingSnapshot.read())) return cloudDone()
            val snapshot = conflict.snapshot
            snapshot.snapshotContents.writeBytes(profile.encoded().toByteArray())
            client.resolveConflict(conflict.conflictId, snapshot).onDone { settle(client, it, tries + 1) }
            return
        }
        val snapshot = opened.data ?: return cloudDone()
        val text = snapshot.read()
        if (!mergeIn(text)) {
            client.discardAndClose(snapshot)
            return cloudDone()
        }
        val mine = profile.encoded()
        if (mine == text) {
            client.discardAndClose(snapshot)
            return cloudDone()
        }
        snapshot.snapshotContents.writeBytes(mine.toByteArray())
        val change = SnapshotMetadataChange.Builder()
            .setDescription("Level ${profile.progress.map.currentLevel}, ${profile.progress.map.totalStars} stars")
            .build()
        client.commitAndClose(snapshot, change).onDone { cloudDone() }
    }

    /** Null when the save couldn't be read from disk. */
    private fun Snapshot.read(): String? =
        runCatching { String(snapshotContents.readFully()) }.getOrNull()

    private fun mergeIn(text: String?): Boolean = text != null && (text.isEmpty() || profile.merge(text))

    private fun cloudDone() {
        cloudBusy = false
        if (cloudWaiting) {
            cloudWaiting = false
            saveLater()
        }
    }

    /** Runs on the main thread with the result, or null after a failure. */
    private fun <T> Task<T>.onDone(action: (T?) -> Unit) {
        addOnCompleteListener { action(if (it.isSuccessful) it.result else null) }
    }

    private companion object {
        const val SAVE_NAME = "progress"
        const val SAVE_DELAY = 8_000L
    }
}

private fun boardId(board: Board): Int = when (board) {
    Board.SURVIVAL -> R.string.board_survival
    Board.HIGH_SCORE -> R.string.board_high_score
    Board.RINGS_RUN -> R.string.board_rings_run
    Board.GAMES_PLAYED -> R.string.board_games_played
    Board.SPRINT_60 -> R.string.board_sprint_60
    Board.CHAIN_LEAP -> R.string.board_chain_leap
    Board.ONE_LIFE -> R.string.board_one_life
    Board.BIGGEST_DROP -> R.string.board_biggest_drop
}

private fun achievementId(achievement: Achievement): Int = when (achievement) {
    Achievement.SURVIVE_30 -> R.string.achievement_survive_30
    Achievement.SURVIVE_60 -> R.string.achievement_survive_60
    Achievement.SURVIVE_120 -> R.string.achievement_survive_120
    Achievement.GAMES_10 -> R.string.achievement_games_10
    Achievement.GAMES_100 -> R.string.achievement_games_100
    Achievement.GAMES_1000 -> R.string.achievement_games_1000
    Achievement.SCORE_100K -> R.string.achievement_score_100k
    Achievement.SCORE_1M -> R.string.achievement_score_1m
    Achievement.RINGS_500 -> R.string.achievement_rings_500
    Achievement.RINGS_1000 -> R.string.achievement_rings_1000
    Achievement.SPRINT_25K -> R.string.achievement_sprint_25k
    Achievement.CHAIN_5 -> R.string.achievement_chain_5
    Achievement.CHAIN_10 -> R.string.achievement_chain_10
    Achievement.ONELIFE_250K -> R.string.achievement_onelife_250k
    Achievement.DROP_3000 -> R.string.achievement_drop_3000
    Achievement.DROP_10000 -> R.string.achievement_drop_10000
}
