package com.mujassir.staylow.device

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import com.mujassir.staylow.MainActivity
import com.mujassir.staylow.R
import com.mujassir.staylow.progression.Hearts

/** Android's own list of what the game can notify about. The relay names the first two (Server/relay/src/push.ts). */
enum class NotifyChannel(val id: String, private val title: String, private val importance: Int) {
    INVITES("invites", "Game invites", NotificationManager.IMPORTANCE_HIGH),
    FRIENDS("friends", "Friend requests", NotificationManager.IMPORTANCE_DEFAULT),
    HEARTS("hearts", "Hearts full", NotificationManager.IMPORTANCE_DEFAULT);

    companion object {
        fun create(context: Context) = context.getSystemService(NotificationManager::class.java)
            .createNotificationChannels(entries.map { NotificationChannel(it.id, it.title, it.importance) })
    }
}

/** "Your hearts are full", set on the phone. A restart of the phone forgets it, until the game is next opened. */
class HeartsAlarm : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        // The game shows its hearts itself.
        if (isGameOpen) return
        if (Build.VERSION.SDK_INT >= 33 && context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return
        val open = PendingIntent.getActivity(
            context, 0, Intent(context, MainActivity::class.java).setAction(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER), PendingIntent.FLAG_IMMUTABLE,
        )
        NotificationManagerCompat.from(context).notify(
            ID,
            NotificationCompat.Builder(context, NotifyChannel.HEARTS.id)
                .setSmallIcon(R.drawable.ic_notifications)
                .setColor(context.getColor(R.color.notification))
                .setContentTitle("Your hearts are full")
                .setContentText("All ${Hearts.MAX} are back. Ready for the next level?")
                .setContentIntent(open)
                .setAutoCancel(true)
                .build(),
        )
    }

    companion object {
        private const val ID = 1

        @Volatile var isGameOpen = false

        /** For [at], in Unix milliseconds; null takes it back. Android may be some minutes late, which saves battery. */
        fun set(context: Context, at: Long?) {
            val alarms = context.getSystemService(AlarmManager::class.java)
            val full = PendingIntent.getBroadcast(context, 0, Intent(context, HeartsAlarm::class.java), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            if (at == null) alarms.cancel(full) else alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, full)
        }
    }
}
