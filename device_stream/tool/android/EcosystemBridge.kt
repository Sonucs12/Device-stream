package com.example.device_stream

import android.Manifest
import android.app.Activity
import android.content.ClipData
import android.content.ClipboardManager
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.projection.MediaProjectionManager
import android.database.ContentObserver
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.provider.MediaStore
import android.provider.OpenableColumns
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import androidx.core.content.FileProvider
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.Locale

private const val MAX_IMAGE = 8 * 1024 * 1024
private const val REQUEST_SCREEN = 7204

/** Explicitly enabled screenshot observer. Only new screenshots are read. */
class EcosystemBridge(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "devicestream/ecosystem")
    private val main = Handler(Looper.getMainLooper())
    private val resolver = activity.contentResolver
    private val images = MediaStore.Images.Media.EXTERNAL_CONTENT_URI
    private var thread: HandlerThread? = null
    private var observer: ContentObserver? = null
    private var refreshScreenshots: (() -> Unit)? = null
    @Volatile private var generation = 0
    private var pendingText: String? = null
    private var pendingImage: Map<String, Any>? = null
    private var clipboardEnabled = false
    private val clipboard = activity.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
    private var lastReportedClipboard: String? = null
    private val listener = ClipboardManager.OnPrimaryClipChangedListener {
        checkClipboard()
    }

    // Android only permits clipboard reads while our window has focus.
    // On returning from another app, read its latest copy once, not its history.
    fun onWindowFocused() {
        if (!clipboardEnabled) return
        main.postDelayed({ checkClipboard() }, 180L)
    }

    private fun checkClipboard() {
        if (!clipboardEnabled || !activity.hasWindowFocus()) return
        try {
            val description = clipboard.primaryClipDescription
            if (Build.VERSION.SDK_INT >= 24 &&
                description?.extras?.getBoolean("android.content.extra.IS_SENSITIVE", false) == true) return
            val text = clipboard.primaryClip?.getItemAt(0)?.text?.toString() ?: return
            if (text.isBlank() || text.length > 16000 || text == lastReportedClipboard) return
            lastReportedClipboard = text
            channel.invokeMethod("clipboard", text)
        } catch (_: Exception) {}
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
                        lastReportedClipboard = null
                        if (enabled) {
                            clipboard.addPrimaryClipChangedListener(listener)
                            onWindowFocused()
                        } else clipboard.removePrimaryClipChangedListener(listener)
                    }
                    result.success(null)
                }
                "startRtcScreenService" -> {
                    val token = call.arguments as? String
                    if (token == null) result.success(false)
                    else RtcScreenService.start(activity, token, { ready -> result.success(ready) }) { session ->
                        main.post { channel.invokeMethod("rtcScreenStopped", session) }
                    }
                }
                "stopRtcScreenService" -> {
                    val token = call.arguments as? String
                    if (token != null) RtcScreenService.stop(activity, token)
                    result.success(null)
                }
                "startScreenCapture" -> requestScreenCapture(result)
                "stopScreenCapture" -> { ScreenCaptureService.stop(activity); result.success(null) }
                "tuneScreenCapture" -> {
                    ScreenCaptureService.tune(call.argument<Int>("quality") ?: 55, call.argument<Int>("interval") ?: 100)
                    result.success(null)
                }
                "takeShare" -> { result.success(pendingText); pendingText = null }
                "takeSharedImage" -> { result.success(pendingImage); pendingImage = null }
                "checkClipboard" -> { checkClipboard(); result.success(null) }
                "refreshScreenshots" -> { refreshScreenshots?.invoke(); result.success(null) }
                "copyText" -> result.success(copyText(call.arguments as? String ?: ""))
                "copyImage" -> result.success(copyImage(call.arguments as? String ?: ""))
                "openImage" -> result.success(openImage(call.arguments as? String ?: ""))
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

    private var screenResult: MethodChannel.Result? = null

    /** Always asks through Android's own capture prompt; nothing starts silently. */
    private fun requestScreenCapture(result: MethodChannel.Result) {
        screenResult?.success(false)
        val manager = activity.getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
        screenResult = result
        try {
            activity.startActivityForResult(manager.createScreenCaptureIntent(), REQUEST_SCREEN)
        } catch (_: Exception) {
            screenResult = null
            result.success(false)
        }
    }

    /** Returns true when the result belonged to the screen-capture prompt. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_SCREEN) return false
        val result = screenResult
        screenResult = null
        if (resultCode != Activity.RESULT_OK || data == null) {
            result?.success(false)
            return true
        }
        ScreenFrames.sink = { bytes, done ->
            main.post {
                channel.invokeMethod("screenFrame", bytes, object : MethodChannel.Result {
                    override fun success(value: Any?) { done() }
                    override fun error(code: String, message: String?, details: Any?) { done() }
                    override fun notImplemented() { done() }
                })
            }
        }
        ScreenFrames.onStopped = {
            main.post { channel.invokeMethod("screenStopped", null) }
        }
        ScreenCaptureService.start(activity, resultCode, data)
        result?.success(true)
        return true
    }

    fun acceptShare(intent: Intent?) {
        if (intent?.action != Intent.ACTION_SEND) return
        if (intent.type?.startsWith("image/") == true) {
            acceptImage(intent)
            return
        }
        if (intent.type != "text/plain") return
        val text = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString() ?: return
        if (text.isBlank() || text.length > 16000) return
        intent.removeExtra(Intent.EXTRA_TEXT)
        pendingText = text
        channel.invokeMethod("sharedText", null)
    }

    /** A picture from the share sheet. It is read off the main thread. */
    private fun acceptImage(intent: Intent) {
        @Suppress("DEPRECATION")
        val uri = intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM) ?: return
        intent.removeExtra(Intent.EXTRA_STREAM)
        Thread {
            val bytes = try { readCapped(uri, MAX_IMAGE) } catch (_: Exception) { null }
            val name = (try {
                resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                    ?.use { if (it.moveToFirst()) it.getString(0) else null }
            } catch (_: Exception) { null }) ?: "image"
            main.post {
                // No bytes means it was too large or could not be read.
                pendingImage = if (bytes == null) mapOf("name" to name) else mapOf("name" to name, "bytes" to bytes)
                channel.invokeMethod("sharedImage", null)
            }
        }.start()
    }

    private fun readCapped(uri: Uri, max: Int): ByteArray? {
        resolver.openInputStream(uri)?.use { input ->
            val out = ByteArrayOutputStream()
            val buffer = ByteArray(65536)
            while (true) {
                val count = input.read(buffer)
                if (count < 0) return out.toByteArray()
                out.write(buffer, 0, count)
                if (out.size() > max) return null
            }
        }
        return null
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
        val seen = LinkedHashSet<String>()
        val pathColumn = if (Build.VERSION.SDK_INT >= 29) MediaStore.Images.Media.RELATIVE_PATH
            else MediaStore.Images.Media.DATA
        val projection = arrayOf(MediaStore.Images.Media._ID, MediaStore.Images.Media.DISPLAY_NAME,
            pathColumn, MediaStore.Images.Media.SIZE, MediaStore.Images.Media.DATE_ADDED,
            MediaStore.Images.Media.DATE_TAKEN)
        val volumes = if (Build.VERSION.SDK_INT >= 29)
            MediaStore.getExternalVolumeNames(activity).map { MediaStore.Images.Media.getContentUri(it) }
            else listOf(images)
        val startedAt = System.currentTimeMillis()
        var lastProblem: String? = null
        fun report(problem: String?) {
            if (lastProblem == problem) return
            lastProblem = problem
            main.post {
                if (current == generation) channel.invokeMethod("screenshotStatus", problem)
            }
        }
        fun scan() {
            if (current != generation) return
            if (!allowed()) {
                report("Photo permission was removed. Re-enable screenshot sync.")
                return
            }
            var failure: String? = null
            for (collection in volumes) {
                try {
                    val pending = if (Build.VERSION.SDK_INT >= 29) " AND is_pending=0" else ""
                    // Date-added catches newly published screenshots even when
                    // a vendor leaves date-taken empty. Only inspect recent rows.
                    resolver.query(collection, projection, "date_added>=?$pending",
                        arrayOf(since.toString()), "date_added DESC")?.use { cursor ->
                        var count = 0
                        while (cursor.moveToNext() && count++ < 100 && current == generation) {
                            val id = cursor.getLong(0)
                            val name = cursor.getString(1) ?: continue
                            val path = (cursor.getString(2) ?: "").lowercase(Locale.ROOT)
                            val lower = name.lowercase(Locale.ROOT)
                            if (!path.contains("screenshot") && !lower.contains("screenshot") &&
                                !lower.startsWith("screen_capture") && !lower.startsWith("screen capture")) continue
                            val key = "${collection}/$id"
                            if (seen.contains(key)) continue
                            val taken = cursor.getLong(5)
                            val added = cursor.getLong(4)
                            // Never upload old screenshots from the user's gallery.
                            if ((taken > 0 && taken < startedAt) || (taken <= 0 && added <= since)) {
                                seen.add(key)
                                continue
                            }
                            val size = cursor.getLong(3)
                            if (size > 8L * 1024 * 1024) {
                                seen.add(key)
                                failure = "A screenshot exceeded the 8 MB sync limit."
                                continue
                            }
                            if (size <= 0) continue
                            val uri = ContentUris.withAppendedId(collection, id)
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
                            if (bytes.isEmpty()) continue
                            seen.add(key)
                            while (seen.size > 500) seen.remove(seen.first())
                            main.post {
                                if (current == generation) channel.invokeMethod("screenshot",
                                    mapOf("name" to name, "bytes" to bytes))
                            }
                        }
                    }
                } catch (_: Exception) {
                    failure = "Could not read new screenshots. Check photo permissions."
                }
            }
            report(failure)
        }
        val scanNow = Runnable { scan() }
        // Debounce media notifications, but keep a small local fallback scan:
        // some Android vendors do not emit a reliable image observer event.
        val fallback = object : Runnable {
            override fun run() {
                if (current != generation) return
                scan()
                handler.postDelayed(this, 5000L)
            }
        }
        val next = object : ContentObserver(handler) {
            override fun onChange(selfChange: Boolean) {
                handler.removeCallbacks(scanNow)
                handler.postDelayed(scanNow, 350L)
            }
        }
        observer = next
        refreshScreenshots = {
            handler.removeCallbacks(scanNow)
            handler.post(scanNow)
        }
        try {
            // Register each real volume and the merged external collection.
            for (collection in (volumes + images).distinct()) {
                resolver.registerContentObserver(collection, true, next)
            }
            handler.post(fallback)
        } catch (_: Exception) {
            stopScreenshots()
            return false
        }
        return true
    }

    private fun stopScreenshots() {
        generation++
        refreshScreenshots = null
        observer?.let { try { resolver.unregisterContentObserver(it) } catch (_: Exception) {} }
        observer = null
        thread?.quitSafely()
        thread = null
    }

    /** Writing is separate from Android's foreground-only clipboard reads. */
    private fun copyText(text: String): Boolean = try {
        if (text.isBlank() || text.length > 16000) {
            false
        } else {
            lastReportedClipboard = text
            clipboard.setPrimaryClip(ClipData.newPlainText("DeviceStream", text))
            true
        }
    } catch (_: Exception) {
        false
    }

    /** Only this feature's cached images may be passed to an installed viewer. */
    private fun openImage(path: String): Boolean = try {
        val file = File(path).canonicalFile
        val folder = file.parentFile
        val mime = when (file.extension.lowercase(Locale.ROOT)) {
            "png" -> "image/png"
            "jpg" -> "image/jpeg"
            "webp" -> "image/webp"
            else -> null
        }
        if (folder == null || folder.parentFile != activity.cacheDir.canonicalFile ||
            !folder.name.startsWith("ecosystem-") || !file.isFile || mime == null) {
            false
        } else {
            val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.updates", file)
            val intent = Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, mime)
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            activity.startActivity(intent)
            true
        }
    } catch (_: Exception) {
        false
    }

    /** Puts one received picture on the clipboard. Only files of this feature. */
    private fun copyImage(path: String): Boolean = try {
        val file = File(path).canonicalFile
        val folder = file.parentFile
        val ours = folder != null &&
            folder.parentFile == activity.cacheDir.canonicalFile &&
            folder.name.startsWith("ecosystem-") && file.isFile
        if (!ours) {
            false
        } else {
            val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.updates", file)
            clipboard.setPrimaryClip(ClipData.newUri(activity.contentResolver, "Image", uri))
            true
        }
    } catch (_: Exception) {
        false
    }

    fun close() {
        RtcScreenService.stop(activity)
        ScreenFrames.sink = null
        ScreenFrames.onStopped = null
        ScreenCaptureService.stop(activity)
        stopScreenshots()
        if (clipboardEnabled) clipboard.removePrimaryClipChangedListener(listener)
        clipboardEnabled = false
        channel.setMethodCallHandler(null)
    }
}
