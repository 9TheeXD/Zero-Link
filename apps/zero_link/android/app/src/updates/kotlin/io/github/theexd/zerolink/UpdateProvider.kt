package io.github.theexd.zerolink

import android.app.Activity
import android.content.Intent
import androidx.core.content.FileProvider
import java.io.File

class UpdateProvider : FileProvider() {
    /** Android calls it before anything else of this app. */
    override fun onCreate(): Boolean {
        installUpdate = ::install
        return super.onCreate()
    }
}

private fun install(activity: Activity, file: File) {
    val apk = FileProvider.getUriForFile(activity, "${activity.packageName}.updates", file)
    activity.startActivity(
        Intent(Intent.ACTION_VIEW)
            .setDataAndType(apk, "application/vnd.android.package-archive")
            // Android ends this app while it is replaced, and what sits in its task may go with it.
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
    )
}
