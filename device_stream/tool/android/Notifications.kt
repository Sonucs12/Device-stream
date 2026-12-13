package com.example.device_stream

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.os.Build

/** Every notification of the app, with its own icon; tapping one opens it. */
object Notifications {
    fun builder(
        context: Context,
        channel: String,
        channelName: String,
        importance: Int,
    ): Notification.Builder {
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            context.getSystemService(NotificationManager::class.java)
                .createNotificationChannel(NotificationChannel(channel, channelName, importance))
            Notification.Builder(context, channel)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        val open = PendingIntent.getActivity(
            context, 0,
            Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        return builder
            .setSmallIcon(R.drawable.ic_stat_devicestream)
            .setLargeIcon(BitmapFactory.decodeResource(context.resources, R.drawable.logo_large))
            .setContentIntent(open)
    }

    /** With [progress] it updates silently; without, it announces something. */
    fun show(context: Context, id: Int, title: String, text: String, progress: Int?) {
        val builder = if (progress == null) {
            builder(context, "events", "Alerts", NotificationManager.IMPORTANCE_DEFAULT)
                .setAutoCancel(true)
        } else {
            builder(context, "downloads", "Downloads", NotificationManager.IMPORTANCE_LOW)
                .setProgress(100, progress, false)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
        }
        val manager = context.getSystemService(NotificationManager::class.java)
        // Does nothing if notifications are not allowed.
        manager.notify(id, builder.setContentTitle(title).setContentText(text).build())
    }

    fun cancel(context: Context, id: Int) {
        context.getSystemService(NotificationManager::class.java).cancel(id)
    }
}
