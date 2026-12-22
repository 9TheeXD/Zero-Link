package io.github.theexd.zerolink

import android.content.Intent
import android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class UpdateProvider : FileProvider()

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "zero_link/screen")
            .setMethodCallHandler { call, result ->
                if (call.arguments == true) {
                    window.addFlags(FLAG_KEEP_SCREEN_ON)
                } else {
                    window.clearFlags(FLAG_KEEP_SCREEN_ON)
                }
                result.success(null)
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
    }
}
