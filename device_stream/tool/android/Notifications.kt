package com.example.device_stream

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.os.Build
import android.net.Uri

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

    fun pairing(context: Context, id: Int, token: String, name: String, code: String, description: String) {
        if (id !in 71..72 || !token.matches(Regex("[A-Za-z0-9_-]{32}")) ||
            !code.matches(Regex("[0-9]{6}"))) return
        val title = "Connection request · " + name.take(80)
        val text = "Code: $code · Compare both screens before allowing."
        val builder = builder(context, "pairing", "Connection requests", NotificationManager.IMPORTANCE_HIGH)
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText("$description\n$text"))
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setPublicVersion(builder(context, "pairing", "Connection requests", NotificationManager.IMPORTANCE_HIGH)
                .setContentTitle("DeviceStream connection request")
                .setContentText("Unlock to verify the device and code.")
                .build())
            .setAutoCancel(false)
            .setOnlyAlertOnce(true)
        if (Build.VERSION.SDK_INT >= 26) builder.setTimeoutAfter(30_000L)
        for (allow in listOf(false, true)) {
            val intent = Intent(context, PairingActionReceiver::class.java)
                .setAction(PairingActionReceiver.ACTION)
                .setData(Uri.parse("devicestream://pairing/$token/${if (allow) "allow" else "deny"}"))
                .putExtra("token", token)
                .putExtra("allow", allow)
            val pending = PendingIntent.getBroadcast(context, id, intent,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            val action = Notification.Action.Builder(
                if (allow) android.R.drawable.ic_menu_save else android.R.drawable.ic_menu_close_clear_cancel,
                if (allow) "Allow" else "Deny", pending)
            if (Build.VERSION.SDK_INT >= 31) action.setAuthenticationRequired(true)
            builder.addAction(action.build())
        }
        try { context.getSystemService(NotificationManager::class.java).notify(id, builder.build()) }
        catch (_: SecurityException) { /* Notification permission not granted. */ }
    }

    fun cancel(context: Context, id: Int) {
        context.getSystemService(NotificationManager::class.java).cancel(id)
    }
}
