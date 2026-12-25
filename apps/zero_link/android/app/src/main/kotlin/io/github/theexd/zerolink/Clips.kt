package io.github.theexd.zerolink

import android.content.ClipboardManager
import android.content.Context
import android.os.Build
import android.os.ParcelFileDescriptor
import androidx.annotation.Keep
import java.io.InputStream
import java.util.concurrent.Executors

/**
 * Hands what is copied here to Rust, while a linked device gets it by itself. From Android 10 on only the app
 * in front may read the clipboard, so in the background [Shell] does it, where Shizuku runs.
 */
@Keep
object Clips : IClips.Stub(), ClipboardManager.OnPrimaryClipChangedListener {
    private lateinit var context: Context
    private val clipboard get() = context.getSystemService(ClipboardManager::class.java)

    /** One after the other, or a text would overtake the picture before it. The rest belongs to it. */
    private val worker = Executors.newSingleThreadExecutor()
    private var on = false

    /** By the clock of Android: what was copied before this is nobody's business, and what was told last. */
    private var since = 0L
    private var told = 0L

    private external fun tell(text: String?, png: ByteArray?)

    fun attach(context: Context) {
        this.context = context
    }

    /** Whether it hears of copies in every app, and not only once this one is opened. */
    fun always() = Build.VERSION.SDK_INT < 29 || ShellAccess.mayReadClipboard()

    fun watch(on: Boolean) = work {
        if (on != this.on) {
            this.on = on
            if (on) {
                since = System.currentTimeMillis()
                clipboard.addPrimaryClipChangedListener(this)
            } else {
                clipboard.removePrimaryClipChangedListener(this)
            }
            if (Build.VERSION.SDK_INT >= 29) ShellAccess.watch(if (on) this else null)
        }
    }

    override fun onPrimaryClipChanged() = work { if (!ShellAccess.listens) look() }

    /** This app may read the clipboard again, which may have changed in the meantime. */
    fun onFocus() = work {
        if (on && Build.VERSION.SDK_INT >= 29) {
            val time = clipboard.primaryClipDescription?.timestamp ?: 0
            if (time > since && time != told) look()
            ShellAccess.watch(this)
        }
    }

    private fun look() = clipboard.look { time, text, picture ->
        give(time, text) { picture?.let(context.contentResolver::openInputStream) }
    }

    /** From [Shell]. */
    override fun copied(time: Long, text: String?, picture: ParcelFileDescriptor?) = work {
        give(time, text) { picture?.let { ParcelFileDescriptor.AutoCloseInputStream(it) } }
    }

    private fun give(time: Long, text: String?, picture: () -> InputStream?) {
        told = time
        tell(text, runCatching { picture()?.use(::readPicture) }.getOrNull())
    }

    private fun work(job: () -> Unit) = worker.execute { runCatching(job) }
}
