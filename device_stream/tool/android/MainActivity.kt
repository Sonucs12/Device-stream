package com.example.device_stream

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private var wifiCallback: ConnectivityManager.NetworkCallback? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "devicestream/android",
        )
        SharingService.onStopRequested = { channel.invokeMethod("stopRequested", null) }
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "startSharing" -> {
                    val intent = Intent(this, SharingService::class.java)
                        .putExtra("text", call.arguments as? String)
                    if (Build.VERSION.SDK_INT >= 26) {
                        startForegroundService(intent)
                    } else {
                        startService(intent)
                    }
                    result.success(null)
                }
                "stopSharing" -> {
                    stopService(Intent(this, SharingService::class.java))
                    result.success(null)
                }
                "preferWifi" -> {
                    preferWifi(call.arguments as? Boolean ?: true)
                    result.success(null)
                }
                "installApk" -> installApk(call.arguments as String, result)
                else -> result.notImplemented()
            }
        }
    }

    private fun installApk(path: String, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT >= 26 && !packageManager.canRequestPackageInstalls()) {
            startActivity(
                Intent(
                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.parse("package:$packageName"),
                ),
            )
            result.success(false)
            return
        }
        // Copying the APK takes a moment, so it runs off the UI thread.
        Thread {
            try {
                val installer = packageManager.packageInstaller
                val id = installer.createSession(
                    PackageInstaller.SessionParams(
                        PackageInstaller.SessionParams.MODE_FULL_INSTALL,
                    ),
                )
                installer.openSession(id).use { session ->
                    val file = File(path)
                    session.openWrite("app", 0, file.length()).use { output ->
                        file.inputStream().use { it.copyTo(output) }
                        session.fsync(output)
                    }
                    val flags = PendingIntent.FLAG_UPDATE_CURRENT or
                        if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0
                    val status = PendingIntent.getActivity(
                        this,
                        id,
                        Intent(this, MainActivity::class.java).setAction(INSTALL_STATUS),
                        flags,
                    )
                    session.commit(status.intentSender)
                }
                runOnUiThread { result.success(true) }
            } catch (e: Exception) {
                runOnUiThread { result.error("install", e.message, null) }
            }
        }.start()
    }

    // Android answers the install request here and asks the user to confirm.
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.action != INSTALL_STATUS) return
        val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, -1)
        if (status == PackageInstaller.STATUS_PENDING_USER_ACTION) {
            @Suppress("DEPRECATION")
            val confirm = intent.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)
            if (confirm != null) startActivity(confirm)
        }
    }

    // Without this, Android sends local traffic over mobile data when the
    // Wi-Fi network has no internet.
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
        if (isFinishing) {
            stopService(Intent(this, SharingService::class.java))
        }
        SharingService.onStopRequested = null
        super.onDestroy()
    }

    private companion object {
        const val INSTALL_STATUS = "devicestream.INSTALL_STATUS"
    }
}
