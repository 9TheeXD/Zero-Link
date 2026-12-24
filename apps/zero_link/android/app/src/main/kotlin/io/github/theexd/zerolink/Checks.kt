package io.github.theexd.zerolink

import android.Manifest
import android.app.Activity
import android.app.ActivityManager
import android.app.NotificationManager
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** What `lib/checks.dart` asks, each thing by its name there. */
fun handleChecks(activity: Activity, messenger: BinaryMessenger) =
    MethodChannel(messenger, "zero_link/checks").setMethodCallHandler { call, result ->
        val name = call.arguments as String
        when (call.method) {
            "has" -> result.success(has(activity, name))
            "fix" -> {
                activity.startActivity(page(activity, name))
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

private fun has(activity: Activity, name: String): Boolean? {
    fun allowed(permission: String) =
        activity.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED
    return when (name) {
        "notifications" -> activity.getSystemService(NotificationManager::class.java).areNotificationsEnabled()
        // Restricted, Android ends the service that keeps the links. It leaves alone what is only optimised.
        "battery" -> Build.VERSION.SDK_INT < 28 ||
            !activity.getSystemService(ActivityManager::class.java).isBackgroundRestricted
        "camera" -> allowed(Manifest.permission.CAMERA)
        "sound" -> allowed(Manifest.permission.RECORD_AUDIO)
        else -> null
    }
}

private fun page(activity: Activity, name: String) =
    if (name == "notifications" && Build.VERSION.SDK_INT >= 26) {
        Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
            .putExtra(Settings.EXTRA_APP_PACKAGE, activity.packageName)
    } else {
        // Its permissions and its battery use are both there.
        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", activity.packageName, null))
    }
