package com.lankavision.lanka_tv

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/// Opens the app when the projector powers on, if the viewer turned on
/// "Open when projector turns on" in Settings. The switch is read from the
/// file Flutter's shared_preferences writes ("flutter." + its key).
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action !in BOOT_ACTIONS) return
        val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        if (!prefs.getBoolean("flutter.start_on_boot", false)) return
        val launch = Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            context.startActivity(launch)
        } catch (_: Exception) {
            // Blocked (Android 10+ without "Display over other apps"): nothing to do.
        }
    }

    private companion object {
        val BOOT_ACTIONS = setOf(
            Intent.ACTION_BOOT_COMPLETED,
            "android.intent.action.QUICKBOOT_POWERON", // some vendor builds
            "com.htc.intent.action.QUICKBOOT_POWERON",
        )
    }
}
