package io.github.theexd.zerolink

import android.content.ClipboardManager
import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns.DISPLAY_NAME
import androidx.core.content.IntentCompat
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileNotFoundException
import kotlin.concurrent.thread

/** Files that another app shares to this one, until `lib/main.dart` asks for them. */
object Shared {
    private var files = emptyList<Uri>()
    private var waiting = false

    /** Whether [intent] brings something new. */
    fun take(context: Context, intent: Intent): Boolean {
        // From the list of recent apps the same comes again.
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return false
        val uris = when (intent.action) {
            Intent.ACTION_SEND ->
                listOfNotNull(IntentCompat.getParcelableExtra(intent, Intent.EXTRA_STREAM, Uri::class.java))
            Intent.ACTION_SEND_MULTIPLE ->
                IntentCompat.getParcelableArrayListExtra(intent, Intent.EXTRA_STREAM, Uri::class.java).orEmpty()
            else -> return false
        }
        // Any app can send this, and must not make this one hand out its own files.
        files = uris.filter {
            it.scheme == ContentResolver.SCHEME_CONTENT && context.packageName !in it.authority.orEmpty()
        }
        waiting = true
        return true
    }

    /** Null after it was asked once. */
    fun kind(): String? = when {
        !waiting -> null
        files.isEmpty() -> "other"
        else -> "files"
    }.also { waiting = false }

    /** Rust reads files only by path. */
    fun copy(context: Context, result: MethodChannel.Result) {
        val uris = files
        files = emptyList()
        val main = Handler(Looper.getMainLooper())
        thread {
            val folder = File(context.cacheDir, "shared/${System.nanoTime()}")
            try {
                val copies = uris.mapIndexed { i, uri -> copy(context, uri, File(folder, "$i")).path }
                main.post { result.success(copies) }
            } catch (e: Exception) {
                folder.deleteRecursively()
                main.post { result.error("shared", e.toString(), null) }
            }
        }
    }

    private fun copy(context: Context, uri: Uri, folder: File): File {
        val files = context.contentResolver
        val name = files.query(uri, arrayOf(DISPLAY_NAME), null, null, null)?.use {
            if (it.moveToFirst()) it.getString(0) else null
        }
        folder.mkdirs()
        // The other app says the name, so only its last part counts.
        val file = File(folder, File(name ?: uri.lastPathSegment.orEmpty()).name.ifEmpty { "file" })
        val from = files.openInputStream(uri) ?: throw FileNotFoundException("$uri")
        from.use { file.outputStream().use(it::copyTo) }
        return file
    }
}

/** Throws for what a password manager marks. */
fun readClipboard(context: Context): String? {
    val clip = context.getSystemService(ClipboardManager::class.java).primaryClip ?: return null
    // ClipDescription.EXTRA_IS_SENSITIVE, which apps on older systems set too.
    if (clip.description.extras?.getBoolean("android.content.extra.IS_SENSITIVE") == true) throw SecurityException()
    return if (clip.itemCount > 0) clip.getItemAt(0).text?.toString() else null
}
