package com.example.device_stream

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.content.Context
import android.content.Intent
import android.graphics.Path
import android.os.Build
import android.provider.Settings
import android.util.DisplayMetrics
import android.view.WindowManager
import android.view.accessibility.AccessibilityEvent

/**
 * Plays touches that the paired device sends, only while the user has allowed
 * control in the app. It reads no screen content and ignores all events.
 */
class ControlAccessibilityService : AccessibilityService() {
    companion object {
        @Volatile private var instance: ControlAccessibilityService? = null

        fun enabled() = instance != null

        fun openSettings(context: Context) {
            context.startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }

        /** Positions are fractions of the display from 0 to 1. */
        fun gesture(xs: List<Double>, ys: List<Double>, duration: Long): Boolean {
            val service = instance ?: return false
            return service.play(xs, ys, duration)
        }
    }

    override fun onServiceConnected() { instance = this }
    override fun onAccessibilityEvent(event: AccessibilityEvent?) {}
    override fun onInterrupt() {}
    override fun onUnbind(intent: Intent?): Boolean { instance = null; return super.onUnbind(intent) }
    override fun onDestroy() { instance = null; super.onDestroy() }

    private fun play(xs: List<Double>, ys: List<Double>, duration: Long): Boolean {
        if (xs.isEmpty() || xs.size != ys.size) return false
        val wm = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        val width: Int
        val height: Int
        if (Build.VERSION.SDK_INT >= 30) {
            val bounds = wm.maximumWindowMetrics.bounds
            width = bounds.width(); height = bounds.height()
        } else {
            val metrics = DisplayMetrics()
            @Suppress("DEPRECATION") wm.defaultDisplay.getRealMetrics(metrics)
            width = metrics.widthPixels; height = metrics.heightPixels
        }
        val path = Path()
        for (i in xs.indices) {
            val x = (xs[i].coerceIn(0.0, 1.0) * (width - 1)).toFloat()
            val y = (ys[i].coerceIn(0.0, 1.0) * (height - 1)).toFloat()
            if (i == 0) path.moveTo(x, y) else path.lineTo(x, y)
        }
        val stroke = GestureDescription.StrokeDescription(path, 0, duration.coerceIn(40L, 4000L))
        return dispatchGesture(GestureDescription.Builder().addStroke(stroke).build(), null, null)
    }
}
