package com.example.device_stream

import android.app.Activity
import android.content.ClipData
import android.content.Intent
import android.net.Uri
import android.content.ContentUris
import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import android.os.Build
import android.os.Environment
import android.os.ParcelFileDescriptor
import android.provider.MediaStore
import android.util.Size
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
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
                "shareVideo", "deleteVideo" -> videoAction(call, result)
                "shareVideos", "deleteVideos" -> videosAction(call, result)
                "list" -> run(result) { list(call.argument<Boolean>("force") == true) }
                "picture" -> run(result) {
                    picture(
                        (call.argument<Number>("id") ?: 0).toLong(),
                        (call.argument<Number>("modified") ?: 0).toLong(),
                        (call.argument<Number>("duration") ?: 0).toLong(),
                        call.argument<String>("path") ?: "",
                    )
                }
                "openFd" -> run(result) { openFd(call.argument<String>("path") ?: "") }
                else -> result.notImplemented()
            }
        }
    }

    private var pendingDelete: MethodChannel.Result? = null
    private var retryDelete: MethodCall? = null

    /** Checks that a cached row still points at the same video and returns its MediaStore uri (if any) and file. */
    private fun verify(id: Long, path: String, size: Long, modified: Long): Pair<Uri?, File> {
        val file = File(path)
        require(file.isFile && file.canonicalPath == path && roots().any {
            path.startsWith(it.canonicalPath + File.separator)
        })
        val resolver = activity.contentResolver
        val uri = if (id > 0) ContentUris.withAppendedId(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, id) else null
        // A cached row can refer to a video that has been moved or replaced.
        if (uri != null) {
            val columns = arrayOf(MediaStore.Video.Media.DATA, MediaStore.Video.Media.SIZE,
                MediaStore.Video.Media.DATE_MODIFIED)
            require(resolver.query(uri, columns, null, null, null)?.use {
                it.moveToFirst() && it.getString(0) == path && it.getLong(1) == size &&
                    it.getLong(2) == modified
            } == true)
        } else {
            require(file.extension.lowercase() in videoTypes && file.length() == size &&
                file.lastModified() / 1000 == modified)
        }
        return Pair(uri, file)
    }

    /** Shares or deletes several videos with one chooser or one Android permission dialog. */
    private fun videosAction(call: MethodCall, result: MethodChannel.Result) {
        try {
            val rows = requireNotNull(call.argument<List<Map<String, Any>>>("items"))
            require(rows.isNotEmpty())
            val checked = rows.map {
                verify((it["id"] as Number).toLong(), it["path"] as String,
                    (it["size"] as Number).toLong(), (it["modified"] as Number).toLong())
            }
            val resolver = activity.contentResolver
            if (call.method == "shareVideos") {
                val targets = ArrayList<Uri>(checked.map { (uri, file) ->
                    uri ?: DownloadsProvider.videoUri(activity.packageName, file)
                })
                val send = Intent(Intent.ACTION_SEND_MULTIPLE).apply {
                    type = "video/*"
                    putParcelableArrayListExtra(Intent.EXTRA_STREAM, targets)
                    val items = ClipData.newRawUri("Videos", targets.first())
                    targets.drop(1).forEach { items.addItem(ClipData.Item(it)) }
                    clipData = items
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
                activity.startActivity(Intent.createChooser(send, null))
                result.success(null)
                return
            }
            check(pendingDelete == null)
            val media = checked.mapNotNull { it.first }
            checked.filter { it.first == null }.forEach { check(it.second.delete()) }
            if (media.isEmpty()) {
                result.success(true)
            } else if (Build.VERSION.SDK_INT >= 30) {
                val request = MediaStore.createDeleteRequest(resolver, media)
                activity.startIntentSenderForResult(request.intentSender, 744, null, 0, 0, 0)
                pendingDelete = result
            } else {
                media.forEach { check(resolver.delete(it, null, null) == 1) }
                result.success(true)
            }
        } catch (e: Exception) {
            result.error("video_action", e.message, null)
        }
    }

    @Suppress("DEPRECATION")
    private fun videoAction(call: MethodCall, result: MethodChannel.Result, retry: Boolean = false) {
        try {
            val id = requireNotNull(call.argument<Number>("id")).toLong()
            val path = requireNotNull(call.argument<String>("path"))
            val size = requireNotNull(call.argument<Number>("size")).toLong()
            val modified = requireNotNull(call.argument<Number>("modified")).toLong()
            val (uri, file) = verify(id, path, size, modified)
            val resolver = activity.contentResolver
            if (call.method == "shareVideo") {
                val target = uri ?: DownloadsProvider.videoUri(activity.packageName, file)
                val send = Intent(Intent.ACTION_SEND).apply {
                    type = resolver.getType(target) ?: "video/*"
                    putExtra(Intent.EXTRA_STREAM, target)
                    clipData = ClipData.newRawUri(file.name, target)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
                activity.startActivity(Intent.createChooser(send, null))
                result.success(null)
                return
            }
            check(pendingDelete == null)
            if (uri == null) {
                check(file.delete())
            } else if (Build.VERSION.SDK_INT >= 30) {
                val request = MediaStore.createDeleteRequest(resolver, listOf(uri))
                activity.startIntentSenderForResult(request.intentSender, 744, null, 0, 0, 0)
                pendingDelete = result
                return
            } else {
                try {
                    check(resolver.delete(uri, null, null) == 1)
                } catch (e: SecurityException) {
                    if (retry || Build.VERSION.SDK_INT != 29 || e !is android.app.RecoverableSecurityException) throw e
                    activity.startIntentSenderForResult(e.userAction.actionIntent.intentSender, 744, null, 0, 0, 0)
                    pendingDelete = result
                    retryDelete = call
                    return
                }
            }
            result.success(true)
        } catch (e: Exception) {
            result.error("video_action", e.message, null)
        }
    }

    fun onActivityResult(code: Int, status: Int): Boolean {
        if (code != 744) return false
        val result = pendingDelete ?: return false
        val retry = retryDelete
        pendingDelete = null
        retryDelete = null
        if (status == Activity.RESULT_OK && retry != null) {
            videoAction(retry, result, retry = true)
        } else {
            result.success(status == Activity.RESULT_OK)
        }
        return true
    }

    fun close() {
        pendingDelete?.success(false)
        pendingDelete = null
        retryDelete = null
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
    private fun list(force: Boolean): List<Map<String, Any>> {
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
        // Folders marked "no media" are skipped by Android, so look on the storage too.
        val known = rows.map { it["path"] as String }.toHashSet()
        rows.addAll(unindexed(known, force))
        return rows
    }

    private val videoTypes = setOf(
        "mp4", "mkv", "webm", "avi", "mov", "m4v", "3gp", "flv", "ts",
        "mpg", "mpeg", "wmv", "mts", "m2ts", "ogv",
    )
    private var walked: List<Map<String, Any>> = emptyList()
    private var walkedAt = 0L

    private fun roots(): List<File> {
        val result = linkedSetOf<File>()
        result.add(Environment.getExternalStorageDirectory())
        // Memory cards are found through the app folders Android gives this app.
        for (dir in activity.getExternalFilesDirs(null)) {
            val path = dir?.absolutePath ?: continue
            val at = path.indexOf("/Android/")
            if (at > 0) result.add(File(path.substring(0, at)))
        }
        return result.toList()
    }

    /** Videos on the storage that Android's own list does not hold. */
    private fun unindexed(known: Set<String>, force: Boolean): List<Map<String, Any>> {
        val now = System.currentTimeMillis()
        if (!force && now - walkedAt < 120_000) {
            return walked.filter { (it["path"] as String) !in known && File(it["path"] as String).exists() }
        }
        val found = ArrayList<Map<String, Any>>()
        val deadline = now + 8_000
        var measured = 0
        for (root in roots()) {
            val stack = ArrayDeque<File>()
            stack.add(root)
            var visited = 0
            while (stack.isNotEmpty() && visited < 30_000 && System.currentTimeMillis() < deadline) {
                val dir = stack.removeLast()
                visited++
                val children = try { dir.listFiles() } catch (_: Exception) { null } ?: continue
                for (child in children) {
                    val name = child.name
                    if (name.startsWith(".")) continue
                    if (child.isDirectory) {
                        val path = child.absolutePath
                        // Other apps' private folders cannot be opened.
                        if (path == root.absolutePath + "/Android/data" ||
                            path == root.absolutePath + "/Android/obb") continue
                        stack.add(child)
                    } else if (name.substringAfterLast('.', "").lowercase() in videoTypes &&
                        child.path !in known && child.length() > 0) {
                        var duration = 0L
                        if (measured < 60) {
                            measured++
                            duration = measure(child.path)
                        }
                        found.add(mapOf(
                            // Negative, so it can never clash with a media id.
                            "id" to -(Math.abs(child.path.hashCode().toLong()) + 1),
                            "name" to name,
                            "path" to child.path,
                            "duration" to duration,
                            "size" to child.length(),
                            "modified" to child.lastModified() / 1000,
                        ))
                    }
                }
            }
        }
        walked = found
        walkedAt = System.currentTimeMillis()
        return found
    }

    private fun measure(path: String): Long {
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(path)
            retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0L
        } catch (_: Exception) {
            0L
        } finally {
            try { retriever.release() } catch (_: Exception) { }
        }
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
            if (cursor.moveToFirst()) {
                val uri = ContentUris.withAppendedId(base, cursor.getLong(0))
                return activity.contentResolver.openFileDescriptor(uri, "r")?.detachFd()
            }
        }
        // Not in Android's list: open the file itself.
        return try {
            ParcelFileDescriptor.open(File(path), ParcelFileDescriptor.MODE_READ_ONLY).detachFd()
        } catch (_: Exception) {
            null
        }
    }

    /** The path of a small picture of the video, or null when none can be made. */
    private fun picture(id: Long, modified: Long, duration: Long, path: String): String? {
        pictures.mkdirs()
        val file = File(pictures, "$id-$modified.jpg")
        if (file.exists() && file.length() > 0) return file.path
        val uri = if (id >= 0) ContentUris.withAppendedId(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, id) else null
        var bitmap: Bitmap? = null
        if (uri != null && Build.VERSION.SDK_INT >= 29) {
            try { bitmap = activity.contentResolver.loadThumbnail(uri, Size(480, 270), null) }
            catch (_: Exception) { /* Try the next way. */ }
        }
        if (bitmap == null) {
            val retriever = MediaMetadataRetriever()
            try {
                if (uri != null) retriever.setDataSource(activity, uri) else retriever.setDataSource(path)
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
