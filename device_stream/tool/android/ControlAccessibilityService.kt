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
import android.os.Bundle
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo

/**
 * Plays touches, buttons and typing that the paired device sends, only while
 * the user has allowed control in the app. The only content it touches is the
 * focused text box, to type into it; nothing is read out or sent.
 */
class ControlAccessibilityService : AccessibilityService() {
    companion object {
        @Volatile private var instance: ControlAccessibilityService? = null

        fun enabled() = instance != null

        fun openSettings(context: Context) {
            context.startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }

        fun key(name: String): Boolean = instance?.pressKey(name) ?: false

        fun type(text: String): Boolean = instance?.typeText(text) ?: false

        /** Positions are fractions of the display from 0 to 1. */
        fun gesture(xs: List<Double>, ys: List<Double>, duration: Long, done: (Boolean) -> Unit) {
            val service = instance
            if (service == null) done(false) else service.play(xs, ys, duration, done)
        }
    }

    override fun onServiceConnected() { instance = this }
    override fun onAccessibilityEvent(event: AccessibilityEvent?) {}
    override fun onInterrupt() {}
    override fun onUnbind(intent: Intent?): Boolean { instance = null; return super.onUnbind(intent) }
    override fun onDestroy() { instance = null; super.onDestroy() }

    private fun pressKey(name: String): Boolean = when (name) {
        "nav-back", "escape" -> performGlobalAction(GLOBAL_ACTION_BACK)
        "nav-home" -> performGlobalAction(GLOBAL_ACTION_HOME)
        "nav-recents" -> performGlobalAction(GLOBAL_ACTION_RECENTS)
        "enter" -> edit { node, text, start, end ->
            if (node.isMultiLine) replace(node, text, start, end, "\n")
            else if (Build.VERSION.SDK_INT >= 30) node.performAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_IME_ENTER.id)
            else false
        }
        "backspace" -> edit { node, text, start, end ->
            if (start != end) replace(node, text, start, end, "")
            else if (start > 0) replace(node, text, start - 1, end, "")
            else false
        }
        "delete" -> edit { node, text, start, end ->
            if (start != end) replace(node, text, start, end, "")
            else if (end < text.length) replace(node, text, start, end + 1, "")
            else false
        }
        "left" -> edit { node, _, start, end -> select(node, if (start != end) start else maxOf(0, start - 1)) }
        "right" -> edit { node, text, start, end -> select(node, if (start != end) end else minOf(text.length, end + 1)) }
        "line-start" -> edit { node, _, _, _ -> select(node, 0) }
        "line-end" -> edit { node, text, _, _ -> select(node, text.length) }
        else -> false
    }

    private fun typeText(text: String): Boolean =
        edit { node, current, start, end -> replace(node, current, start, end, text) }

    /** Runs [change] on the focused text box. Password boxes are never edited. */
    private fun edit(change: (AccessibilityNodeInfo, String, Int, Int) -> Boolean): Boolean {
        val node = rootInActiveWindow?.findFocus(AccessibilityNodeInfo.FOCUS_INPUT) ?: return false
        if (node.isPassword) return false
        val text = if (Build.VERSION.SDK_INT >= 26 && node.isShowingHintText) "" else node.text?.toString() ?: ""
        val start = node.textSelectionStart.let { if (it < 0 || it > text.length) text.length else it }
        val end = node.textSelectionEnd.let { if (it < start || it > text.length) start else it }
        return change(node, text, start, end)
    }

    private fun replace(node: AccessibilityNodeInfo, text: String, start: Int, end: Int, insert: String): Boolean {
        val args = Bundle()
        args.putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE,
            text.substring(0, start) + insert + text.substring(end))
        if (!node.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, args)) return false
        return select(node, start + insert.length)
    }

    private fun select(node: AccessibilityNodeInfo, position: Int): Boolean {
        val args = Bundle()
        args.putInt(AccessibilityNodeInfo.ACTION_ARGUMENT_SELECTION_START_INT, position)
        args.putInt(AccessibilityNodeInfo.ACTION_ARGUMENT_SELECTION_END_INT, position)
        return node.performAction(AccessibilityNodeInfo.ACTION_SET_SELECTION, args)
    }

    private fun play(xs: List<Double>, ys: List<Double>, duration: Long, done: (Boolean) -> Unit) {
        if (xs.isEmpty() || xs.size != ys.size) { done(false); return }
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
        // Another gesture cancels one that is still running, so callers wait for [done].
        val callback = object : GestureResultCallback() {
            override fun onCompleted(gesture: GestureDescription?) { done(true) }
            override fun onCancelled(gesture: GestureDescription?) { done(false) }
        }
        if (!dispatchGesture(GestureDescription.Builder().addStroke(stroke).build(), callback, null)) done(false)
    }
}
