package com.example.device_stream

import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

/**
 * WebRTC owns the actual MediaProjection. This service provides the foreground
 * lifetime required by Android 14+, after the plugin obtains local consent.
 * Each start/stop is tied to a single session token to reject stale callbacks.
 */
class RtcScreenService : Service() {
    private var session: String? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val token = intent?.getStringExtra("session")
        if (intent?.action == STOP) {
            if (token != null && token == session && token == activeToken) stopSelf()
            return START_NOT_STICKY
        }
        if (token == null || token != activeToken) {
            stopSelf(startId)
            return START_NOT_STICKY
        }
        session = token
        try {
            val stop = PendingIntent.getService(this, 31,
                Intent(this, RtcScreenService::class.java).setAction(STOP).putExtra("session", token),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            val builder = Notifications.builder(this, "screen-video", "Screen sharing", NotificationManager.IMPORTANCE_LOW)
                .setContentTitle("Sharing your screen")
                .setContentText("A paired device can see this screen.")
                .setOngoing(true)
            @Suppress("DEPRECATION")
            builder.addAction(android.R.drawable.ic_menu_close_clear_cancel, "Stop sharing", stop)
            if (Build.VERSION.SDK_INT >= 29) {
                startForeground(31, builder.build(), ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION)
            } else {
                startForeground(31, builder.build())
            }
            val callback = pending
            pending = null
            callback?.invoke(true)
        } catch (_: Exception) {
            finish(token, false)
            stopSelf()
        }
        return START_NOT_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) { stopSelf() }

    override fun onDestroy() {
        session?.let { finish(it, true) }
        super.onDestroy()
    }

    companion object {
        private const val STOP = "devicestream.STOP_RTC_SCREEN"
        private var activeToken: String? = null
        private var pending: ((Boolean) -> Unit)? = null
        private var stopped: ((String) -> Unit)? = null

        private fun finish(token: String, notify: Boolean) {
            if (activeToken != token) return
            val ready = pending
            val callback = stopped
            activeToken = null
            pending = null
            stopped = null
            ready?.invoke(false)
            if (notify) callback?.invoke(token)
        }

        // Called on the main thread only. The readiness callback is delivered
        // after startForeground, never before the OS allows projection.
        fun start(context: Context, token: String, ready: (Boolean) -> Unit, onStopped: (String) -> Unit) {
            if (token.length != 32 || activeToken != null) {
                ready(false)
                return
            }
            activeToken = token
            pending = ready
            stopped = onStopped
            try {
                val intent = Intent(context, RtcScreenService::class.java).putExtra("session", token)
                if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(intent)
                else context.startService(intent)
            } catch (_: Exception) {
                finish(token, false)
            }
        }

        fun stop(context: Context, token: String? = activeToken) {
            if (token == null || token != activeToken) return
            finish(token, false)
            context.stopService(Intent(context, RtcScreenService::class.java))
        }
    }
}
