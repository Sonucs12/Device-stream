package com.example.device_stream

import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.IBinder
import android.os.PowerManager

/** Keeps sharing and downloads alive in the background, with a notification. */
class SharingService : Service() {
    private var wakeLock: PowerManager.WakeLock? = null
    private var wifiLock: WifiManager.WifiLock? = null
    private var multicastLock: WifiManager.MulticastLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            onStopRequested?.invoke()
            stopSelf()
            return START_NOT_STICKY
        }
        val notification = buildNotification(
            intent?.getStringExtra("title") ?: "DeviceStream",
            intent?.getStringExtra("text") ?: "",
            intent?.getBooleanExtra("stoppable", false) ?: false,
        )
        if (Build.VERSION.SDK_INT >= 29) {
            startForeground(1, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE)
        } else {
            startForeground(1, notification)
        }
        running = true
        holdLocks()
        return START_NOT_STICKY
    }

    private fun buildNotification(title: String, text: String, stoppable: Boolean): Notification {
        val builder = Notifications.builder(this, "sharing", "Sharing", NotificationManager.IMPORTANCE_LOW)
            .setContentTitle(title)
            .setContentText(text)
            .setOngoing(true)
        if (stoppable) {
            val stop = PendingIntent.getService(
                this, 1,
                Intent(this, SharingService::class.java).setAction(ACTION_STOP),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            @Suppress("DEPRECATION")
            builder.addAction(android.R.drawable.ic_menu_close_clear_cancel, "Stop sharing", stop)
        }
        return builder.build()
    }

    private fun holdLocks() {
        if (wakeLock != null) return
        val power = getSystemService(Context.POWER_SERVICE) as PowerManager
        wakeLock = power.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "devicestream:share")
            .apply { acquire() }
        val wifi = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
        @Suppress("DEPRECATION")
        wifiLock = wifi.createWifiLock(WifiManager.WIFI_MODE_FULL_HIGH_PERF, "devicestream:share")
            .apply { acquire() }
        multicastLock = wifi.createMulticastLock("devicestream:discovery")
            .apply { acquire() }
    }

    // Swiping the app away ends the server, so the service ends with it.
    override fun onTaskRemoved(rootIntent: Intent?) {
        stopSelf()
    }

    override fun onDestroy() {
        running = false
        wakeLock?.let { if (it.isHeld) it.release() }
        wifiLock?.let { if (it.isHeld) it.release() }
        multicastLock?.let { if (it.isHeld) it.release() }
        wakeLock = null
        super.onDestroy()
    }

    companion object {
        private const val ACTION_STOP = "devicestream.STOP"

        @Volatile
        var running = false

        var onStopRequested: (() -> Unit)? = null
    }
}
