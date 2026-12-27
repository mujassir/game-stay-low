package com.mujassir.staylow.device

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import androidx.core.net.toUri
import com.google.android.play.core.appupdate.AppUpdateInfo
import com.google.android.play.core.appupdate.AppUpdateManagerFactory
import com.google.android.play.core.appupdate.AppUpdateOptions
import com.google.android.play.core.install.model.AppUpdateType
import com.google.android.play.core.install.model.UpdateAvailability
import com.google.android.play.core.review.ReviewManagerFactory

/** Google Play's rating prompt and update check. */
class PlayStore(context: Context) {
    sealed interface Update {
        data object Checking : Update
        data object UpToDate : Update
        class Available(internal val info: AppUpdateInfo) : Update

        /** Offline, or the game wasn't installed from Google Play. */
        data object Failed : Update
    }

    private val app = context.applicationContext
    private val updates by lazy { AppUpdateManagerFactory.create(app) }

    fun check(result: (Update) -> Unit) {
        updates.appUpdateInfo.addOnCompleteListener {
            val info = if (it.isSuccessful) it.result else null
            result(
                when (info?.updateAvailability()) {
                    UpdateAvailability.UPDATE_AVAILABLE, UpdateAvailability.DEVELOPER_TRIGGERED_UPDATE_IN_PROGRESS -> Update.Available(info)
                    UpdateAvailability.UPDATE_NOT_AVAILABLE -> Update.UpToDate
                    else -> Update.Failed
                },
            )
        }
    }

    fun install(activity: Activity, update: Update.Available) {
        val options = AppUpdateOptions.newBuilder(AppUpdateType.IMMEDIATE).build()
        val started = update.info.isUpdateTypeAllowed(options) &&
            runCatching { updates.startUpdateFlow(update.info, activity, options) }.isSuccess
        if (!started) openPage(activity)
    }

    fun openPage(activity: Activity) {
        val id = app.packageName
        if (!open(activity, "market://details?id=$id")) open(activity, "https://play.google.com/store/apps/details?id=$id")
    }

    /** Google Play decides whether anything shows, and never says. */
    fun askForReview(activity: Activity) {
        val manager = ReviewManagerFactory.create(app)
        manager.requestReviewFlow().addOnCompleteListener {
            if (it.isSuccessful && !activity.isFinishing) manager.launchReviewFlow(activity, it.result)
        }
    }

    companion object {
        /** False when nothing on the phone can open it. */
        fun open(activity: Activity, link: String): Boolean = try {
            activity.startActivity(Intent(Intent.ACTION_VIEW, link.toUri()))
            true
        } catch (_: ActivityNotFoundException) {
            false
        }
    }
}
