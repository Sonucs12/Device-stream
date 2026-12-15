package com.example.device_stream

import android.Manifest
import android.app.Activity
import android.content.ClipboardManager
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.database.ContentObserver
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.provider.MediaStore
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.Locale

/** Explicitly enabled screenshot observer. Only new screenshots are read. */
class EcosystemBridge(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "devicestream/ecosystem")
    private val main = Handler(Looper.getMainLooper())
    private val resolver = activity.contentResolver
    private val images = MediaStore.Images.Media.EXTERNAL_CONTENT_URI
    private var thread: HandlerThread? = null
    private var observer: ContentObserver? = null
    @Volatile private var generation = 0
    private var pendingText: String? = null
    private var clipboardEnabled = false
    private val clipboard = activity.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
    private val listener = ClipboardManager.OnPrimaryClipChangedListener {
        if (clipboardEnabled && activity.hasWindowFocus()) {
            try {
                val description = clipboard.primaryClipDescription
                val sensitive = if (Build.VERSION.SDK_INT >= 24)
                    description?.extras?.getBoolean("android.content.extra.IS_SENSITIVE", false) == true
                else false
                if (!sensitive) {
                    val text = clipboard.primaryClip?.getItemAt(0)?.text?.toString()
                    if (!text.isNullOrBlank() && text.length <= 16000) channel.invokeMethod("clipboard", text)
                }
            } catch (_: Exception) {}
        }
    }

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "startScreenshots" -> result.success(startScreenshots())
                "stopScreenshots" -> { stopScreenshots(); result.success(null) }
                "clipboardEnabled" -> {
                    val enabled = call.arguments == true
                    if (enabled != clipboardEnabled) {
                        clipboardEnabled = enabled
                        if (enabled) clipboard.addPrimaryClipChangedListener(listener)
                        else clipboard.removePrimaryClipChangedListener(listener)
                    }
                    result.success(null)
                }
                "takeShare" -> { result.success(pendingText); pendingText = null }
                "openLink" -> {
                    val uri = Uri.parse(call.arguments as? String ?: "")
                    try {
                        if (uri.scheme !in listOf("https", "http") || uri.host.isNullOrBlank()) result.success(false)
                        else {
                            activity.startActivity(Intent(Intent.ACTION_VIEW, uri))
                            result.success(true)
                        }
                    } catch (_: Exception) { result.success(false) }
                }
                else -> result.notImplemented()
            }
        }
    }

    fun acceptShare(intent: Intent?) {
        if (intent?.action != Intent.ACTION_SEND || intent.type != "text/plain") return
        val text = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString() ?: return
        if (text.isBlank() || text.length > 16000) return
        intent.removeExtra(Intent.EXTRA_TEXT)
        pendingText = text
        channel.invokeMethod("sharedText", null)
    }

    private fun allowed(): Boolean {
        if (Build.VERSION.SDK_INT >= 30 && Environment.isExternalStorageManager()) return true
        val permission = if (Build.VERSION.SDK_INT >= 33) Manifest.permission.READ_MEDIA_IMAGES
            else Manifest.permission.READ_EXTERNAL_STORAGE
        return activity.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED
    }

    private fun startScreenshots(): Boolean {
        if (observer != null) return true
        if (!allowed()) return false
        val current = ++generation
        val since = System.currentTimeMillis() / 1000L
        val worker = HandlerThread("ecosystem-screenshots").apply { start() }
        thread = worker
        val handler = Handler(worker.looper)
        val seen = HashSet<Long>()
        val pathColumn = if (Build.VERSION.SDK_INT >= 29) MediaStore.Images.Media.RELATIVE_PATH
            else MediaStore.Images.Media.DATA
        val projection = arrayOf(MediaStore.Images.Media._ID, MediaStore.Images.Media.DISPLAY_NAME,
            pathColumn, MediaStore.Images.Media.SIZE, MediaStore.Images.Media.DATE_ADDED)
        fun scan(baseline: Boolean) {
            if (current != generation || !allowed()) return
            try {
                val pending = if (Build.VERSION.SDK_INT >= 29) " AND is_pending=0" else ""
                resolver.query(images, projection, "date_added>=?$pending",
                    arrayOf(since.toString()), "date_added DESC")?.use { cursor ->
                    var count = 0
                    while (cursor.moveToNext() && count++ < 100 && current == generation) {
                        val id = cursor.getLong(0)
                        val name = cursor.getString(1) ?: continue
                        val path = (cursor.getString(2) ?: "").lowercase(Locale.ROOT)
                        val lower = name.lowercase(Locale.ROOT)
                        if (!path.contains("screenshot") && !lower.startsWith("screenshot")) continue
                        if (seen.contains(id)) continue
                        if (baseline) { seen.add(id); continue }
                        val size = cursor.getLong(3)
                        if (size <= 0 || size > 8L * 1024 * 1024) continue
                        val uri = ContentUris.withAppendedId(images, id)
                        val bytes = resolver.openInputStream(uri)?.use readImage@ { input ->
                            val out = ByteArrayOutputStream()
                            val chunk = ByteArray(65536)
                            while (true) {
                                val n = input.read(chunk)
                                if (n < 0) break
                                if (out.size() + n > 8 * 1024 * 1024) return@readImage null
                                out.write(chunk, 0, n)
                            }
                            out.toByteArray()
                        } ?: continue
                        seen.add(id)
                        main.post {
                            if (current == generation) channel.invokeMethod("screenshot", mapOf("name" to name, "bytes" to bytes))
                        }
                    }
                }
            } catch (_: Exception) {}
        }
        val next = object : ContentObserver(handler) {
            override fun onChange(selfChange: Boolean) {
                handler.removeCallbacksAndMessages(null)
                handler.postDelayed({ scan(false) }, 500L)
            }
        }
        observer = next
        handler.post { scan(true) }
        try {
            resolver.registerContentObserver(images, true, next)
        } catch (_: Exception) {
            stopScreenshots()
            return false
        }
        return true
    }

    private fun stopScreenshots() {
        generation++
        observer?.let { try { resolver.unregisterContentObserver(it) } catch (_: Exception) {} }
        observer = null
        thread?.quitSafely()
        thread = null
    }

    fun close() {
        stopScreenshots()
        if (clipboardEnabled) clipboard.removePrimaryClipChangedListener(listener)
        clipboardEnabled = false
        channel.setMethodCallHandler(null)
    }
}
