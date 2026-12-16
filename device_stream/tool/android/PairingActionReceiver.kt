package com.example.device_stream

import android.app.KeyguardManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Only immutable, explicit notification actions can reach this non-exported receiver. */
class PairingActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != ACTION) return
        val token = intent.getStringExtra("token") ?: return
        if (!token.matches(Regex("[A-Za-z0-9_-]{32}"))) return
        val keyguard = context.getSystemService(KeyguardManager::class.java)
        // Don't grant access without an unlocked device, even on older Android.
        if (keyguard.isDeviceLocked) return
        onDecision?.invoke(token, intent.getBooleanExtra("allow", false))
    }

    companion object {
        const val ACTION = "devicestream.PAIRING_DECISION"
        var onDecision: ((String, Boolean) -> Unit)? = null
    }
}
