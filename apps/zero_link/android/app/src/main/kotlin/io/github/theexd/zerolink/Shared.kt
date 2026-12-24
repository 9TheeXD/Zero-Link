package io.github.theexd.zerolink

import android.content.ClipData
import android.content.ClipboardManager
import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns.DISPLAY_NAME
import androidx.core.content.FileProvider
import androidx.core.content.IntentCompat
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileNotFoundException
import java.nio.ByteBuffer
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

/** As large as `core_input::clipboard` takes them. */
private const val MAX_PICTURE = 32 shl 20
private const val MAX_PIXELS = 40L shl 20

/** Gives a text, the bytes of a PNG, null for neither, or the errors `secret` and `large`. */
fun readClipboard(context: Context, result: MethodChannel.Result) {
    val clip = context.getSystemService(ClipboardManager::class.java).primaryClip ?: return result.success(null)
    // ClipDescription.EXTRA_IS_SENSITIVE, which apps on older systems set too.
    if (clip.description.extras?.getBoolean("android.content.extra.IS_SENSITIVE") == true) {
        return result.error("secret", null, null)
    }
    val item = if (clip.itemCount > 0) clip.getItemAt(0) else null
    val uri = item?.uri
    if (item?.text != null || uri == null || !clip.description.hasMimeType("image/*")) {
        return result.success(item?.text?.toString())
    }
    val main = Handler(Looper.getMainLooper())
    thread {
        try {
            val png = readPicture(context.contentResolver, uri)
            main.post { result.success(png) }
        } catch (_: IllegalArgumentException) {
            main.post { result.error("large", null, null) }
        } catch (_: OutOfMemoryError) {
            main.post { result.error("large", null, null) }
        } catch (_: Exception) {
            main.post { result.success(null) }
        }
    }
}

/** As a PNG. Throws IllegalArgumentException when it is too large. */
private fun readPicture(files: ContentResolver, uri: Uri): ByteArray {
    val copied = ByteArrayOutputStream()
    (files.openInputStream(uri) ?: throw FileNotFoundException("$uri")).use {
        val part = ByteArray(1 shl 16)
        while (true) {
            val size = it.read(part)
            if (size < 0) break
            copied.write(part, 0, size)
            require(copied.size() <= MAX_PICTURE)
        }
    }
    val bytes = copied.toByteArray()
    val about = BitmapFactory.Options().apply { inJustDecodeBounds = true }
    BitmapFactory.decodeByteArray(bytes, 0, bytes.size, about)
    require(about.outWidth.toLong() * about.outHeight <= MAX_PIXELS)
    if (about.outMimeType == "image/png") return bytes
    val picture = if (Build.VERSION.SDK_INT >= 28) {
        // Unlike the other it turns photos the right way up.
        ImageDecoder.decodeBitmap(ImageDecoder.createSource(ByteBuffer.wrap(bytes))) { decoder, _, _ ->
            decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
        }
    } else {
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size) ?: throw FileNotFoundException("no picture")
    }
    val png = ByteArrayOutputStream()
    picture.compress(Bitmap.CompressFormat.PNG, 100, png)
    require(png.size() <= MAX_PICTURE)
    return png.toByteArray()
}

/** Apps read it from a file, which stays until the next one. */
fun writePicture(context: Context, png: ByteArray) {
    val folder = File(context.cacheDir, "clipboard")
    folder.deleteRecursively()
    folder.mkdirs()
    val file = File(folder, "${System.nanoTime()}.png")
    file.writeBytes(png)
    val uri = FileProvider.getUriForFile(context, "${context.packageName}.clipboard", file)
    val clip = ClipData.newUri(context.contentResolver, "Zero Link", uri)
    context.getSystemService(ClipboardManager::class.java).setPrimaryClip(clip)
}
