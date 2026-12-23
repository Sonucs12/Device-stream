package com.example.device_stream

import android.app.Activity
import android.content.ContentUris
import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import android.os.Build
import android.provider.MediaStore
import android.util.Size
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.Executors

/** Lists the videos on this phone and makes small pictures of them. */
class LocalVideos(private val activity: Activity, messenger: BinaryMessenger) {
    private val pool = Executors.newFixedThreadPool(2)
    private val channel = MethodChannel(messenger, "devicestream/local_videos")
    private val pictures = File(activity.cacheDir, "local_video_pictures")

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "list" -> run(result) { list() }
                "picture" -> run(result) {
                    picture(
                        (call.argument<Number>("id") ?: 0).toLong(),
                        (call.argument<Number>("modified") ?: 0).toLong(),
                        (call.argument<Number>("duration") ?: 0).toLong(),
                    )
                }
                "openFd" -> run(result) { openFd(call.argument<String>("path") ?: "") }
                else -> result.notImplemented()
            }
        }
    }

    fun close() {
        channel.setMethodCallHandler(null)
        pool.shutdownNow()
    }

    private fun run(result: MethodChannel.Result, work: () -> Any?) {
        try {
            pool.execute {
                try {
                    val value = work()
                    activity.runOnUiThread { result.success(value) }
                } catch (e: Exception) {
                    activity.runOnUiThread { result.error("local_videos", e.message, null) }
                }
            }
        } catch (_: Exception) { /* Closing. */ }
    }

    @Suppress("DEPRECATION")
    private fun list(): List<Map<String, Any>> {
        val rows = ArrayList<Map<String, Any>>()
        val projection = arrayOf(
            MediaStore.Video.Media._ID,
            MediaStore.Video.Media.DISPLAY_NAME,
            MediaStore.Video.Media.DURATION,
            MediaStore.Video.Media.SIZE,
            MediaStore.Video.Media.DATA,
            MediaStore.Video.Media.DATE_MODIFIED,
        )
        activity.contentResolver.query(
            MediaStore.Video.Media.EXTERNAL_CONTENT_URI, projection, null, null,
            MediaStore.Video.Media.DATE_MODIFIED + " DESC",
        )?.use { cursor ->
            val id = cursor.getColumnIndexOrThrow(MediaStore.Video.Media._ID)
            val name = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.DISPLAY_NAME)
            val duration = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.DURATION)
            val size = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.SIZE)
            val data = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.DATA)
            val modified = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.DATE_MODIFIED)
            while (cursor.moveToNext()) {
                val path = cursor.getString(data) ?: continue
                // Skip the recycle bin and hidden folders.
                if (path.contains("/.")) continue
                // The media list can still name files that were deleted or renamed.
                if (!File(path).exists()) continue
                rows.add(mapOf(
                    "id" to cursor.getLong(id),
                    "name" to (cursor.getString(name) ?: File(path).name),
                    "path" to path,
                    "duration" to cursor.getLong(duration),
                    "size" to cursor.getLong(size),
                    "modified" to cursor.getLong(modified),
                ))
            }
        }
        return rows
    }

    /**
     * A file handle for the player when it cannot open the path itself.
     * The player takes over the handle and closes it.
     */
    @Suppress("DEPRECATION")
    private fun openFd(path: String): Int? {
        val base = MediaStore.Video.Media.EXTERNAL_CONTENT_URI
        activity.contentResolver.query(
            base, arrayOf(MediaStore.Video.Media._ID),
            MediaStore.Video.Media.DATA + " = ?", arrayOf(path), null,
        )?.use { cursor ->
            if (!cursor.moveToFirst()) return null
            val uri = ContentUris.withAppendedId(base, cursor.getLong(0))
            return activity.contentResolver.openFileDescriptor(uri, "r")?.detachFd()
        }
        return null
    }

    /** The path of a small picture of the video, or null when none can be made. */
    private fun picture(id: Long, modified: Long, duration: Long): String? {
        pictures.mkdirs()
        val file = File(pictures, "$id-$modified.jpg")
        if (file.exists() && file.length() > 0) return file.path
        val uri = ContentUris.withAppendedId(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, id)
        var bitmap: Bitmap? = null
        if (Build.VERSION.SDK_INT >= 29) {
            try { bitmap = activity.contentResolver.loadThumbnail(uri, Size(480, 270), null) }
            catch (_: Exception) { /* Try the next way. */ }
        }
        if (bitmap == null) {
            val retriever = MediaMetadataRetriever()
            try {
                retriever.setDataSource(activity, uri)
                // A frame a little way in is rarely black.
                val at = if (duration > 20_000) duration * 100 else 1_000_000L
                val frame = retriever.getFrameAtTime(at, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                if (frame != null) {
                    val height = (480f * frame.height / frame.width).toInt().coerceAtLeast(1)
                    bitmap = Bitmap.createScaledBitmap(frame, 480, height, true)
                }
            } catch (_: Exception) {
                return null
            } finally {
                try { retriever.release() } catch (_: Exception) { }
            }
        }
        if (bitmap == null) return null
        val part = File(pictures, "$id-$modified.part")
        FileOutputStream(part).use { bitmap.compress(Bitmap.CompressFormat.JPEG, 80, it) }
        part.renameTo(file)
        trim()
        return file.path
    }

    // Keeps the picture folder from growing forever.
    private fun trim() {
        val files = pictures.listFiles() ?: return
        if (files.size < 800) return
        files.sortedBy { it.lastModified() }.take(300).forEach { it.delete() }
    }
}
