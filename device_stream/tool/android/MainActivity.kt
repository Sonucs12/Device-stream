package com.example.device_stream

import android.content.Context
import android.content.Intent
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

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
                else -> result.notImplemented()
            }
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
}
