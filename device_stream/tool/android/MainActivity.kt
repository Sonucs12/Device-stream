package com.example.device_stream

import android.app.ActivityManager
import android.app.DownloadManager
import android.content.ClipData
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.math.roundToInt

class DeviceStreamUpdateProvider : FileProvider()

class MainActivity : FlutterActivity() {
    private val PICK_FILES = 41
    private val INSTALL_PERMISSION = 42
    private val CONNECTION_SETTINGS = 43
    private var connectionSettingsResult: MethodChannel.Result? = null
    private var pendingInstallPath: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        pendingInstallPath = savedInstanceState?.getString("pendingUpdatePath")
        super.onCreate(savedInstanceState)
        clearPickedCopies()
        ecosystemBridge?.acceptShare(intent)
        acceptFiles(intent)
    }

    /** Copies made for earlier shares. Nothing is shared on a fresh start. */
    private fun clearPickedCopies() {
        val old = File(cacheDir, "picked").listFiles() ?: return
        Thread { old.forEach { it.deleteRecursively() } }.start()
    }

    override fun onSaveInstanceState(outState: Bundle) {
        outState.putString("pendingUpdatePath", pendingInstallPath)
        super.onSaveInstanceState(outState)
    }
    private var installerChannel: MethodChannel? = null
    private var ecosystemBridge: EcosystemBridge? = null
    private var localVideos: LocalVideos? = null

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) ecosystemBridge?.onWindowFocused()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        ecosystemBridge?.acceptShare(intent)
        acceptFiles(intent)
    }

    private var wifiCallback: ConnectivityManager.NetworkCallback? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        ecosystemBridge = EcosystemBridge(this, flutterEngine.dartExecutor.binaryMessenger)
        sharedFilesChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "devicestream/shared_files").also {
            it.setMethodCallHandler { call, result ->
                if (call.method == "take") result.success(pendingSharedFiles.removeFirstOrNull())
                else result.notImplemented()
            }
        }
        localVideos?.close()
        localVideos = LocalVideos(this, flutterEngine.dartExecutor.binaryMessenger)
        installerChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "devicestream/install_status")
        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "devicestream/android",
        )
        val pairingChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "devicestream/pairing_notifications")
        PairingActionReceiver.onDecision = { token, allow ->
            pairingChannel.invokeMethod("decision", mapOf("token" to token, "allow" to allow))
        }
        SharingService.onStopRequested = { channel.invokeMethod("stopRequested", null) }
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "startService" -> {
                    val intent = Intent(this, SharingService::class.java)
                        .putExtra("title", call.argument<String>("title"))
                        .putExtra("text", call.argument<String>("text"))
                        .putExtra("stoppable", call.argument<Boolean>("stoppable") ?: false)
                    try {
                        if (Build.VERSION.SDK_INT >= 26) {
                            startForegroundService(intent)
                        } else {
                            startService(intent)
                        }
                        result.success(null)
                    } catch (e: Exception) {
                        // Android does not allow this from the background.
                        result.error("service", e.message, null)
                    }
                }
                "stopService" -> {
                    stopService(Intent(this, SharingService::class.java))
                    result.success(null)
                }
                "preferWifi" -> {
                    preferWifi(call.arguments as? Boolean ?: true)
                    result.success(null)
                }
                "openProjectLink" -> result.success(openProjectLink(call.arguments as String))
                "shareText" -> result.success(shareText(call.arguments as String))
                "openConnectionSettings" -> openConnectionSettings(call.arguments as String, result)
                "openSettings" -> {
                    openSettings(call.arguments as String)
                    result.success(null)
                }
                "pairingNotification" -> {
                    Notifications.pairing(this,
                        call.argument<Int>("id") ?: 0,
                        call.argument<String>("token") ?: "",
                        call.argument<String>("name") ?: "Nearby device",
                        call.argument<String>("code") ?: "",
                        call.argument<String>("description") ?: "")
                    result.success(null)
                }
                "notify" -> {
                    Notifications.show(
                        this,
                        call.argument<Int>("id") ?: 0,
                        call.argument<String>("title") ?: "",
                        call.argument<String>("text") ?: "",
                        call.argument<Int>("progress"),
                    )
                    result.success(null)
                }
                "cancelNotification" -> {
                    Notifications.cancel(this, call.arguments as Int)
                    result.success(null)
                }
                "openFile" -> result.success(openFile(call.arguments as String))
                "shareFile" -> result.success(shareFile(call.arguments as String))
                "showInFolder" -> result.success(showInFolder(call.arguments as String))
                "onMobileData" -> result.success(onMobileData())
                "playbackCacheCap" -> result.success(playbackCacheCap())
                "setOrientation" -> {
                    requestedOrientation = when (call.arguments as? String) {
                        "auto" -> android.content.pm.ActivityInfo.SCREEN_ORIENTATION_FULL_SENSOR
                        "landscape" -> android.content.pm.ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
                        "portrait" -> android.content.pm.ActivityInfo.SCREEN_ORIENTATION_SENSOR_PORTRAIT
                        "locked" -> android.content.pm.ActivityInfo.SCREEN_ORIENTATION_LOCKED
                        else -> android.content.pm.ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED
                    }
                    result.success(null)
                }
                "getBrightness" -> result.success(brightness())
                "setBrightness" -> {
                    val value = (call.arguments as Double).toFloat()
                    window.attributes = window.attributes.apply {
                        screenBrightness =
                            if (value < 0) -1f else value.coerceIn(0.01f, 1f)
                    }
                    result.success(null)
                }
                "getVolume" -> {
                    val max = audio().getStreamMaxVolume(AudioManager.STREAM_MUSIC)
                    val now = audio().getStreamVolume(AudioManager.STREAM_MUSIC)
                    result.success(now.toDouble() / max)
                }
                "setVolume" -> {
                    val max = audio().getStreamMaxVolume(AudioManager.STREAM_MUSIC)
                    val index = ((call.arguments as Double) * max).roundToInt()
                    audio().setStreamVolume(AudioManager.STREAM_MUSIC, index, 0)
                    result.success(null)
                }
                "startUpdateDownload" -> result.success(
                    startUpdateDownload(
                        call.argument<String>("url")!!,
                        call.argument<String>("name")!!,
                    ),
                )
                "updateDownload" ->
                    result.success(updateDownload((call.arguments as Number).toLong()))
                "cancelUpdateDownload" -> {
                    downloads().remove((call.arguments as Number).toLong())
                    result.success(null)
                }
                "pickFiles" -> pickFiles(call.arguments as String, result)
                "installApk" -> installApk(call.arguments as String, result)
                else -> result.notImplemented()
            }
        }
    }

    private var pickResult: MethodChannel.Result? = null

    // ---- Files shared into the app from other apps (the person then chooses Stream or Transfer) ----
    private var sharedFilesChannel: MethodChannel? = null
    private val pendingSharedFiles = ArrayDeque<List<String>>()

    private fun acceptFiles(intent: Intent?) {
        if (intent == null) return
        val multiple = intent.action == Intent.ACTION_SEND_MULTIPLE
        if (!multiple && intent.action != Intent.ACTION_SEND) return
        val type = intent.type ?: return
        // Text and a single picture belong to Ecosystem.
        if (type == "text/plain" || type.startsWith("image/")) return
        @Suppress("DEPRECATION")
        val uris: List<Uri> = if (multiple) {
            intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM).orEmpty()
        } else {
            listOfNotNull(intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM))
        }.filter { it.scheme == "content" }.take(100)
        // Do not read the same share again after the activity is recreated.
        intent.action = Intent.ACTION_MAIN
        intent.removeExtra(Intent.EXTRA_STREAM)
        if (uris.isEmpty()) return
        Thread {
            val copies = File(File(cacheDir, "picked"), java.util.UUID.randomUUID().toString())
            val paths = uris.mapIndexedNotNull { index, uri ->
                try { realPath(uri) ?: copy(uri, File(copies, "$index")) } catch (e: Exception) { null }
            }
            runOnUiThread {
                if (paths.isNotEmpty()) pendingSharedFiles.addLast(paths)
                sharedFilesChannel?.invokeMethod("available", null)
            }
        }.start()
    }

    private fun pickFiles(type: String, result: MethodChannel.Result) {
        pickResult?.success(emptyList<String>())
        pickResult = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType(type)
            .putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
        startActivityForResult(intent, PICK_FILES)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (localVideos?.onActivityResult(requestCode, resultCode) == true) return
        if (ecosystemBridge?.onActivityResult(requestCode, resultCode, data) == true) return
        if (requestCode == CONNECTION_SETTINGS) {
            super.onActivityResult(requestCode, resultCode, data)
            connectionSettingsResult?.success(true)
            connectionSettingsResult = null
            return
        }
        if (requestCode == INSTALL_PERMISSION) {
            super.onActivityResult(requestCode, resultCode, data)
            val path = pendingInstallPath
            pendingInstallPath = null
            if (path != null && Build.VERSION.SDK_INT >= 26 &&
                packageManager.canRequestPackageInstalls()) {
                try {
                    openUpdateInstaller(verifiedUpdateFile(path))
                    installerChannel?.invokeMethod("status", "pending")
                } catch (e: Exception) {
                    installerChannel?.invokeMethod("status", "failed")
                }
            } else {
                installerChannel?.invokeMethod("status", "permissionDenied")
            }
            return
        }
        if (requestCode != PICK_FILES) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = pickResult ?: return
        pickResult = null
        val clip = data?.clipData
        val uris = if (clip != null) {
            (0 until clip.itemCount).map { clip.getItemAt(it).uri }
        } else {
            listOfNotNull(data?.data)
        }
        // A copy can take a while, so this runs off the UI thread.
        Thread {
            // Other connected devices may still be using earlier selections.
            val copies = File(File(cacheDir, "picked"), java.util.UUID.randomUUID().toString())
            val paths = uris.mapIndexedNotNull { index, uri ->
                try {
                    realPath(uri) ?: copy(uri, File(copies, "$index"))
                } catch (e: Exception) {
                    null
                }
            }
            runOnUiThread { result.success(paths) }
        }.start()
    }

    /** Where the chosen file is, if the app may read it there. */
    private fun realPath(uri: Uri): String? {
        if (!DocumentsContract.isDocumentUri(this, uri)) return null
        val id = DocumentsContract.getDocumentId(uri)
        val path = when (uri.authority) {
            "com.android.externalstorage.documents" -> {
                val volume = id.substringBefore(':')
                val root = if (volume == "primary") {
                    Environment.getExternalStorageDirectory().path
                } else {
                    "/storage/$volume"
                }
                "$root/${id.substringAfter(':')}"
            }
            "com.android.providers.media.documents" -> mediaPath(id.substringAfter(':'))
            "com.android.providers.downloads.documents" -> when {
                id.startsWith("raw:") -> id.removePrefix("raw:")
                id.startsWith("msf:") -> mediaPath(id.removePrefix("msf:"))
                else -> null
            }
            else -> null
        }
        return path?.takeIf { File(it).isFile && File(it).canRead() }
    }

    private fun mediaPath(id: String): String? {
        val columns = arrayOf(MediaStore.MediaColumns.DATA)
        val files = MediaStore.Files.getContentUri("external")
        contentResolver.query(files, columns, "_id=?", arrayOf(id), null)?.use {
            if (it.moveToFirst()) return it.getString(0)
        }
        return null
    }

    /** For files that are not on this phone's storage, such as cloud files. */
    private fun copy(uri: Uri, folder: File): String? {
        var name = "file"
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
            if (it.moveToFirst()) name = File(it.getString(0)).name
        }
        folder.mkdirs()
        val target = File(folder, name)
        contentResolver.openInputStream(uri)?.use { input ->
            target.outputStream().use { input.copyTo(it) }
        } ?: return null
        return target.path
    }

    private fun audio() = getSystemService(Context.AUDIO_SERVICE) as AudioManager

    private fun brightness(): Double {
        val own = window.attributes.screenBrightness
        if (own >= 0) return own.toDouble()
        val system = Settings.System.getInt(contentResolver, Settings.System.SCREEN_BRIGHTNESS, 128)
        return (system / 255.0).coerceIn(0.0, 1.0)
    }

    private fun showInFolder(path: String): Boolean {
        return try {
            val root = Environment.getExternalStorageDirectory().canonicalFile
            val directory = File(path).canonicalFile.parentFile ?: return false
            if (!directory.isDirectory || !directory.path.startsWith(root.path + File.separator)) {
                return false
            }
            val relative = directory.path.removePrefix(root.path + File.separator)
            val uri = DocumentsContract.buildDocumentUri(
                "com.android.externalstorage.documents", "primary:$relative"
            )
            val intent = Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, DocumentsContract.Document.MIME_TYPE_DIR)
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            startActivity(intent)
            true
        } catch (e: Exception) {
            false
        }
    }

    private fun shareFile(path: String): Boolean {
        val uri = Uri.parse("content://$packageName.files/" + Uri.encode(File(path).name))
        val send = Intent(Intent.ACTION_SEND)
            .setType(contentResolver.getType(uri) ?: "*/*")
            .putExtra(Intent.EXTRA_STREAM, uri)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        // Lets the chooser pass the permission on to the picked app.
        send.clipData = ClipData.newRawUri("", uri)
        return try {
            startActivity(Intent.createChooser(send, null))
            true
        } catch (e: Exception) {
            false
        }
    }

    private fun openFile(path: String): Boolean {
        val uri = Uri.parse("content://$packageName.files/" + Uri.encode(File(path).name))
        val intent = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, contentResolver.getType(uri) ?: "*/*")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        // PDFs open in Google Drive's viewer, which almost every phone has.
        if (intent.type == "application/pdf") {
            try {
                startActivity(Intent(intent).setPackage("com.google.android.apps.docs"))
                return true
            } catch (e: ActivityNotFoundException) {
                // No Drive: fall through to any other PDF app.
            }
        }
        return try {
            startActivity(intent)
            true
        } catch (e: ActivityNotFoundException) {
            false
        }
    }

    private fun downloads() = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager

    private fun startUpdateDownload(url: String, name: String): Long {
        // Reuse the current update download; remove stale ones.
        var existing = -1L
        downloads().query(DownloadManager.Query()).use { cursor ->
            fun text(column: String) = cursor.getString(cursor.getColumnIndexOrThrow(column))
            fun number(column: String) = cursor.getLong(cursor.getColumnIndexOrThrow(column))
            while (cursor.moveToNext()) {
                val id = number(DownloadManager.COLUMN_ID)
                val status = number(DownloadManager.COLUMN_STATUS).toInt()
                val usable = status != DownloadManager.STATUS_FAILED &&
                    (status != DownloadManager.STATUS_SUCCESSFUL ||
                        File(getExternalFilesDir(null), name).exists())
                if (existing < 0 && usable && text(DownloadManager.COLUMN_URI) == url) {
                    existing = id
                } else {
                    downloads().remove(id)
                }
            }
        }
        if (existing >= 0) return existing
        File(getExternalFilesDir(null), name).delete()
        val request = DownloadManager.Request(Uri.parse(url))
            .setTitle("MyStream update")
            .setDescription("Downloading the new version")
            // Progress while it runs, and a notice when it is done.
            .setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
            .setDestinationInExternalFilesDir(this, null, name)
        return downloads().enqueue(request)
    }

    private fun updateDownload(id: Long): Map<String, Any?> {
        downloads().query(DownloadManager.Query().setFilterById(id)).use { cursor ->
            if (!cursor.moveToFirst()) return mapOf("state" to "failed")
            fun number(column: String) = cursor.getLong(cursor.getColumnIndexOrThrow(column))
            val state = when (number(DownloadManager.COLUMN_STATUS).toInt()) {
                DownloadManager.STATUS_SUCCESSFUL -> "done"
                DownloadManager.STATUS_FAILED -> "failed"
                DownloadManager.STATUS_PAUSED -> "paused"
                else -> "running"
            }
            val saved = cursor.getString(
                cursor.getColumnIndexOrThrow(DownloadManager.COLUMN_LOCAL_URI),
            )
            return mapOf(
                "state" to state,
                "received" to number(DownloadManager.COLUMN_BYTES_DOWNLOADED_SO_FAR),
                "total" to number(DownloadManager.COLUMN_TOTAL_SIZE_BYTES),
                "path" to saved?.let { Uri.parse(it).path },
            )
        }
    }

    private fun playbackCacheCap(): Int {
        val manager = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val memory = ActivityManager.MemoryInfo()
        manager.getMemoryInfo(memory)
        val mib = 1024L * 1024L
        return when {
            manager.isLowRamDevice || memory.lowMemory || memory.availMem < 256L * mib -> 16
            memory.totalMem >= 3072L * mib && memory.availMem >= 768L * mib -> 64
            else -> 32
        }
    }

    private fun onMobileData(): Boolean {
        val manager = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        val active = manager.getNetworkCapabilities(manager.activeNetwork)
        return active?.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) == true
    }



    private fun shareText(text: String): Boolean {
        return try {
            val intent = Intent(Intent.ACTION_SEND).apply {
                type = "text/plain"
                putExtra(Intent.EXTRA_TEXT, text)
            }
            startActivity(Intent.createChooser(intent, "Share app"))
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun openProjectLink(page: String): Boolean {
        val url = when (page) {
            "profile" -> "https://github.com/Sonucs12"
            "repository" -> "https://github.com/Sonucs12/Device-stream"
            "issues" -> "https://github.com/Sonucs12/Device-stream/issues"
            "releases" -> "https://github.com/Sonucs12/Device-stream/releases/latest"
            "tailscale" -> "https://tailscale.com/download"
            else -> return false
        }
        return try {
            startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
            true
        } catch (e: Exception) {
            false
        }
    }

    private fun openConnectionSettings(page: String, result: MethodChannel.Result) {
        if (connectionSettingsResult != null) {
            result.success(false)
            return
        }
        val action = when (page) {
            "wifi" -> Settings.ACTION_WIFI_SETTINGS
            "tether" -> "android.settings.TETHER_SETTINGS"
            "bluetooth" -> Settings.ACTION_BLUETOOTH_SETTINGS
            else -> Settings.ACTION_WIRELESS_SETTINGS
        }
        val actions = mutableListOf<String>()
        if (page == "wifi" && Build.VERSION.SDK_INT >= 29) {
            actions.add(Settings.Panel.ACTION_WIFI)
        }
        actions.add(action)
        actions.add(Settings.ACTION_WIRELESS_SETTINGS)
        connectionSettingsResult = result
        for (candidate in actions.distinct()) {
            try {
                startActivityForResult(Intent(candidate), CONNECTION_SETTINGS)
                return
            } catch (_: Exception) {
                // Fall back if the manufacturer's settings panel is unavailable.
            }
        }
        connectionSettingsResult = null
        result.success(false)
    }

    private fun openSettings(page: String) {
        val action = when (page) {
            "tether" -> "android.settings.TETHER_SETTINGS"
            "wifi" -> Settings.ACTION_WIFI_SETTINGS
            else -> Settings.ACTION_BLUETOOTH_SETTINGS
        }
        try {
            startActivity(Intent(action))
        } catch (e: Exception) {
            // Not every phone has a direct tethering page.
            startActivity(Intent(Settings.ACTION_WIRELESS_SETTINGS))
        }
    }

    // Restrict the URI grant to this app's two downloaded APK variants.
    private fun verifiedUpdateFile(path: String): File {
        val root = getExternalFilesDir(null)?.canonicalFile ?: error("Update storage unavailable")
        val file = File(path).canonicalFile
        require(file.parentFile == root &&
            file.name in setOf("MyStream.apk", "MyStream-armv7.apk", "DeviceStream.apk", "DeviceStream-armv7.apk") &&
            file.isFile && file.length() > 0) { "Update file missing" }
        @Suppress("DEPRECATION")
        val archive = packageManager.getPackageArchiveInfo(file.path, 0)
        require(archive?.packageName == packageName) { "APK is not a MyStream update" }
        return file
    }

    // Use Android's system installer and security checks.
    private fun openUpdateInstaller(file: File) {
        val uri = FileProvider.getUriForFile(this, "$packageName.updates", file)
        val intent = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, "application/vnd.android.package-archive")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        startActivity(intent)
    }

    private fun installApk(path: String, result: MethodChannel.Result) {
        try {
            val file = verifiedUpdateFile(path)
            if (Build.VERSION.SDK_INT >= 26 && !packageManager.canRequestPackageInstalls()) {
                pendingInstallPath = file.path
                startActivityForResult(
                    Intent(
                        Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                        Uri.parse("package:$packageName"),
                    ),
                    INSTALL_PERMISSION,
                )
                result.success(false)
                return
            }
            openUpdateInstaller(file)
            result.success(true)
        } catch (e: Exception) {
            pendingInstallPath = null
            result.error("install", e.message, null)
        }
    }

    // Route local traffic over Wi-Fi even without internet.
    private fun preferWifi(enabled: Boolean) {
        val manager = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        wifiCallback?.let { manager.unregisterNetworkCallback(it) }
        wifiCallback = null
        manager.bindProcessToNetwork(null)
        if (!enabled) return

        val callback = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) {
                manager.bindProcessToNetwork(network)
            }

            override fun onLost(network: Network) {
                manager.bindProcessToNetwork(null)
            }
        }
        val request = NetworkRequest.Builder()
            .addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
            .removeCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
            .build()
        manager.registerNetworkCallback(request, callback)
        wifiCallback = callback
    }

    // While sharing, Back hides the app instead of closing it.
    override fun popSystemNavigator(): Boolean {
        if (!SharingService.running) return false
        moveTaskToBack(true)
        return true
    }

    override fun onDestroy() {
        preferWifi(false)
        // The server lives in this activity, so the notification must go too.
        stopService(Intent(this, SharingService::class.java))
        connectionSettingsResult?.success(false)
        connectionSettingsResult = null
        installerChannel = null
        ecosystemBridge?.close()
        ecosystemBridge = null
        localVideos?.close()
        localVideos = null
        PairingActionReceiver.onDecision = null
        Notifications.cancel(this, 71)
        Notifications.cancel(this, 72)
        SharingService.onStopRequested = null
        super.onDestroy()
    }

}
