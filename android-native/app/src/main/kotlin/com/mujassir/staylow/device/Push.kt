package com.mujassir.staylow.device

import android.content.Context
import com.google.firebase.FirebaseApp
import com.google.firebase.FirebaseOptions
import com.google.firebase.messaging.FirebaseMessaging
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import com.mujassir.staylow.R
import kotlinx.coroutines.channels.BufferOverflow
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableSharedFlow

/** Where Google can reach this phone with a notification. */
interface PushAddress {
    /** Null when there is none now. */
    suspend fun token(): String?

    /** Google gave the phone another one. */
    val changes: Flow<Unit>
}

object FirebasePush : PushAddress {
    override val changes = MutableSharedFlow<Unit>(extraBufferCapacity = 1, onBufferOverflow = BufferOverflow.DROP_OLDEST)

    /** Before any message can arrive. False while `res/values/firebase.xml` is empty. */
    fun start(context: Context): Boolean {
        if (FirebaseApp.getApps(context).isNotEmpty()) return true
        val (project, sender, app, key) = listOf(R.string.firebase_project, R.string.firebase_sender, R.string.firebase_app, R.string.firebase_key).map(context::getString)
        if (listOf(project, sender, app, key).any { it.isBlank() }) return false
        FirebaseApp.initializeApp(context, FirebaseOptions.Builder().setProjectId(project).setGcmSenderId(sender).setApplicationId(app).setApiKey(key).build())
        return true
    }

    // Google now prefers installation IDs, but the relay sends to tokens, which stay supported.
    @Suppress("DEPRECATION")
    override suspend fun token(): String? = FirebaseMessaging.getInstance().token.result()
}

/** With the game closed Android shows the notification itself. An open game asks in its own way. */
class PushService : FirebaseMessagingService() {
    @Suppress("DEPRECATION", "OVERRIDE_DEPRECATION")
    override fun onNewToken(token: String) {
        FirebasePush.changes.tryEmit(Unit)
    }

    override fun onMessageReceived(message: RemoteMessage) = Unit
}
