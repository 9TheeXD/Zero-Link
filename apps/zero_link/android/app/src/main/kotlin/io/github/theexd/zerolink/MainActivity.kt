package io.github.theexd.zerolink

import android.Manifest
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

class UpdateProvider : FileProvider()

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        ScreenShare.attach(this)
        handleBackground(flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "zero_link/screen")
            .setMethodCallHandler { call, result ->
                if (call.arguments == true) {
                    window.addFlags(FLAG_KEEP_SCREEN_ON)
                } else {
                    window.clearFlags(FLAG_KEEP_SCREEN_ON)
                }
                result.success(null)
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "zero_link/keystore")
            .setMethodCallHandler { _, result ->
                try {
                    result.success(vaultKey(this))
                } catch (e: Exception) {
                    result.error("keystore", e.toString(), null)
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "zero_link/update")
            .setMethodCallHandler { call, result ->
                val apk = FileProvider.getUriForFile(this, "$packageName.updates", File(call.arguments as String))
                startActivity(
                    Intent(Intent.ACTION_VIEW)
                        .setDataAndType(apk, "application/vnd.android.package-archive")
                        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                )
                result.success(null)
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "zero_link/sharing")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "canControl" -> return@setMethodCallHandler result.success(Control.service != null)
                    // From Android 13, apps from outside a store have to be unlocked first.
                    "isRestricted" -> return@setMethodCallHandler result.success(Build.VERSION.SDK_INT >= 33)
                    "openControlSettings" -> startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                    "openAppInfo" -> {
                        val app = Uri.fromParts("package", packageName, null)
                        startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, app))
                    }
                    else -> return@setMethodCallHandler result.notImplemented()
                }
                result.success(null)
            }
    }

    private fun handleBackground(messenger: BinaryMessenger) {
        val channel = MethodChannel(messenger, "zero_link/background")
        LinkService.onDisconnect = { channel.invokeMethod("disconnect", null) }
        channel.setMethodCallHandler { call, result ->
            if (call.method == "ask") {
                if (Build.VERSION.SDK_INT >= 33) {
                    requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 0)
                }
            } else {
                fun say(what: String) = call.argument<String>(what)!!
                val notice = Notice(
                    call.argument<Boolean>("stay")!!,
                    say("title"), say("text"), say("stopSharing"), say("disconnect"), say("channel"),
                )
                LinkService.tell(applicationContext, notice)
            }
            result.success(null)
        }
    }

    /** Back from the first page leaves the app as Home does, or the links would end with it. */
    override fun popSystemNavigator() = moveTaskToBack(true)

    /** Nothing looks after the links from here on. */
    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        LinkService.tell(applicationContext, Notice())
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onStart() {
        super.onStart()
        ScreenShare.onStart(this)
    }

    override fun onStop() {
        ScreenShare.onStop(this)
        super.onStop()
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        ScreenShare.onPermission()
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        ScreenShare.onAnswer(requestCode, resultCode, data)
    }
}
