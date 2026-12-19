package com.lankavision.lanka_tv

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/// Android features Flutter has no plugin for here: starting on boot and
/// installing app updates. Dart side: lib/data/system_channel.dart.
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lanka_tv/system")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "appVersion" -> result.success(appVersion())
                    "cacheDir" -> result.success(cacheDir.absolutePath)

                    // Android 10+ only lets an app open itself at boot when it may
                    // draw over other apps ("Display over other apps").
                    "canStartOnBoot" -> result.success(canStartOnBoot())
                    "openStartOnBootSettings" -> result.success(
                        openSettings(Settings.ACTION_MANAGE_OVERLAY_PERMISSION)
                    )

                    "canInstallUpdates" -> result.success(canInstallUpdates())
                    "openInstallSettings" -> result.success(
                        openSettings(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES)
                    )
                    "installApk" -> result.success(installApk(call.argument<String>("path")!!))
                    else -> result.notImplemented()
                }
            }
    }

    private fun appVersion(): String =
        packageManager.getPackageInfo(packageName, 0).versionName ?: ""

    private fun canStartOnBoot(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.Q || Settings.canDrawOverlays(this)

    private fun canInstallUpdates(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.O || packageManager.canRequestPackageInstalls()

    /// Opens this app's page of a system permission screen. Some TV builds
    /// leave these screens out: then the general one, then false.
    private fun openSettings(action: String): Boolean {
        val forApp = Intent(action, Uri.parse("package:$packageName"))
        for (intent in listOf(forApp, Intent(action))) {
            try {
                startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return true
            } catch (_: ActivityNotFoundException) {
            } catch (_: SecurityException) {
            }
        }
        return false
    }

    private fun installApk(path: String): Boolean {
        val uri = FileProvider.getUriForFile(this, "$packageName.updates", File(path))
        val intent = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, "application/vnd.android.package-archive")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        return try {
            startActivity(intent)
            true
        } catch (_: ActivityNotFoundException) {
            false
        }
    }
}
