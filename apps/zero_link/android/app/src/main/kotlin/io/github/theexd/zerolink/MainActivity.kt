package io.github.theexd.zerolink

import android.Manifest
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.hardware.input.InputManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.provider.Settings
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
import android.widget.Toast
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import org.flame_engine.gamepads_android.GamepadsCompatibleActivity

/** Null in the app from Google Play, which has no `UpdateProvider`. */
var installUpdate: ((Activity, File) -> Unit)? = null

class ClipboardProvider : FileProvider()

class MainActivity : FlutterActivity(), GamepadsCompatibleActivity {
    private var sharing: MethodChannel? = null

    /** A controller is one only while a view is open. Elsewhere it walks through the app as always. */
    private var viewing = false
    /** The last thing said, which the next one takes the place of. */
    private var toast: Toast? = null
    private var onKey: (KeyEvent) -> Boolean = { false }
    private var onMotion: (MotionEvent) -> Boolean = { false }

    override fun dispatchKeyEvent(event: KeyEvent) = viewing && onKey(event) || super.dispatchKeyEvent(event)

    override fun dispatchGenericMotionEvent(event: MotionEvent) =
        viewing && onMotion(event) || super.dispatchGenericMotionEvent(event)

    override fun registerInputDeviceListener(listener: InputManager.InputDeviceListener, handler: Handler?) =
        getSystemService(InputManager::class.java).registerInputDeviceListener(listener, handler)

    override fun registerKeyEventHandler(handler: (KeyEvent) -> Boolean) {
        onKey = handler
    }

    override fun registerMotionEventHandler(handler: (MotionEvent) -> Boolean) {
        onMotion = handler
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Restored, it has the old one.
        if (savedInstanceState == null) Shared.take(this, intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (Shared.take(this, intent)) sharing?.invokeMethod("shared", null)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        ScreenShare.attach(this)
        handleBackground(flutterEngine.dartExecutor.binaryMessenger)
        handleChecks(this, flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "zero_link/screen")
            .setMethodCallHandler { call, result ->
                if (call.method == "say") {
                    toast?.cancel()
                    toast = Toast.makeText(this, call.arguments as String, Toast.LENGTH_SHORT).apply { show() }
                    return@setMethodCallHandler result.success(null)
                }
                viewing = call.arguments == true
                if (viewing) {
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
                installUpdate?.invoke(this, File(call.arguments as String))
                result.success(null)
            }
        sharing = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "zero_link/sharing").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "canControl" -> return@setMethodCallHandler result.success(Control.ready())
                    "shellState" -> return@setMethodCallHandler result.success(ShellAccess.state())
                    "setUpShell" -> ShellAccess.setUp(this@MainActivity)
                    // From Android 13, apps from outside a store have to be unlocked first.
                    "isRestricted" -> return@setMethodCallHandler result.success(Build.VERSION.SDK_INT >= 33)
                    "readClipboard" -> return@setMethodCallHandler readClipboard(this@MainActivity, result)
                    "watchClipboard" -> Clips.watch(call.arguments as Boolean)
                    "hearsClipboard" -> return@setMethodCallHandler result.success(Clips.always())
                    "writeText" -> writeText(this@MainActivity, call.arguments as String)
                    "writePicture" -> writePicture(this@MainActivity, call.arguments as ByteArray)
                    "shared" -> return@setMethodCallHandler result.success(Shared.kind())
                    "takeShared" -> return@setMethodCallHandler Shared.copy(applicationContext, result)
                    "openSettings" -> try {
                        startActivity(Intent(call.arguments as String))
                    } catch (_: ActivityNotFoundException) {
                        // The developer options are off, and this has the build number that turns them on.
                        startActivity(Intent(Settings.ACTION_DEVICE_INFO_SETTINGS))
                    }
                    "canReadNotices" -> return@setMethodCallHandler result.success(Notices.canRead())
                    "openNoticeSettings" -> Notices.openSettings(this@MainActivity)
                    "noticeApps" -> {
                        Notices.list(result)
                        return@setMethodCallHandler
                    }
                    "chooseNoticeApp" -> Notices.choose(call.argument("id")!!, call.argument("on")!!)
                    "openAppInfo" -> {
                        val app = Uri.fromParts("package", packageName, null)
                        startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, app))
                    }
                    else -> return@setMethodCallHandler result.notImplemented()
                }
                result.success(null)
            }
        }
    }

    private fun handleBackground(messenger: BinaryMessenger) {
        val channel = MethodChannel(messenger, "zero_link/background")
        LinkService.onDisconnect = { channel.invokeMethod("disconnect", null) }
        channel.setMethodCallHandler { call, result ->
            fun say(what: String) = call.argument<String>(what)!!
            if (call.method == "ask") {
                if (Build.VERSION.SDK_INT >= 33) {
                    requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 0)
                }
            } else if (call.method == "offer") {
                tellOffer(this, call.argument("title"), call.argument("text"), say("channel"))
            } else {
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
        Clips.watch(false)
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) Clips.onFocus()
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
        PhoneCamera.onPermission()
        Hid.onPermission()
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        ScreenShare.onAnswer(requestCode, resultCode, data)
    }
}
