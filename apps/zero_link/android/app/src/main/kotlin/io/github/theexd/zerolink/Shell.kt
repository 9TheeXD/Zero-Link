package io.github.theexd.zerolink

import android.content.ClipboardManager
import android.content.Context
import android.content.ContextWrapper
import android.hardware.input.InputManager
import android.net.Uri
import android.os.ParcelFileDescriptor
import android.view.InputEvent
import androidx.annotation.Keep
import kotlin.concurrent.thread
import kotlin.system.exitProcess

/**
 * Runs with the rights of Android's shell, in a process of its own that Shizuku starts and ends. So it does
 * these two things, input and telling of what is copied, and only for this app.
 */
@Keep
class Shell(private val context: Context) : IShell.Stub(), ClipboardManager.OnPrimaryClipChangedListener {
    private val inputs = context.getSystemService(InputManager::class.java)
    private val inject = InputManager::class.java
        .getMethod("injectInputEvent", InputEvent::class.java, Int::class.javaPrimitiveType)
    private val clipboard by lazy { ShellContext(context).getSystemService(ClipboardManager::class.java) }

    @Volatile
    private var clips: IClips? = null

    private fun checkCaller() {
        if (getCallingUid() != context.applicationInfo.uid) throw SecurityException()
    }

    override fun inject(event: InputEvent, wait: Boolean): Boolean {
        checkCaller()
        // At once, or when the app in front is done with it.
        return runCatching { inject.invoke(inputs, event, if (wait) 2 else 0) as Boolean }.getOrDefault(false)
    }

    override fun watch(clips: IClips?): Boolean {
        checkCaller()
        return runCatching {
            if (clips == null) {
                if (this.clips != null) clipboard.removePrimaryClipChangedListener(this)
            } else if (this.clips == null) {
                clipboard.addPrimaryClipChangedListener(this)
            }
            this.clips = clips
            clips != null
        }.getOrDefault(false)
    }

    override fun onPrimaryClipChanged() {
        val clips = clips ?: return
        runCatching {
            clipboard.look { time, text, picture ->
                picture?.let(this::read).use { clips.copied(time, text, it) }
            }
        }
    }

    /** Through Android's own tool, as other apps hand their files only to apps, and this process is none. */
    private fun read(picture: Uri): ParcelFileDescriptor {
        val (from, to) = ParcelFileDescriptor.createPipe()
        val user = context.applicationInfo.uid / 100_000
        thread {
            runCatching {
                ParcelFileDescriptor.AutoCloseOutputStream(to).use { pipe ->
                    val tool = ProcessBuilder("/system/bin/content", "read", "--user", "$user", "--uri", "$picture")
                    val running = tool.start()
                    // The app stops reading what is too large.
                    try {
                        running.inputStream.copyTo(pipe)
                    } finally {
                        running.destroy()
                    }
                }
            }
        }
        return from
    }

    override fun destroy() = exitProcess(0)
}

/** Android gives the clipboard to the shell only by the name of its package. */
private class ShellContext(context: Context) : ContextWrapper(context) {
    override fun getPackageName() = SHELL

    override fun getOpPackageName() = SHELL

    override fun getSystemService(name: String): Any? {
        val service = super.getSystemService(name) ?: return null
        // The second is one that Samsung's clipboard asks for.
        if (name == CLIPBOARD_SERVICE || name == "semclipboard") {
            val field = service.javaClass.getDeclaredField("mContext")
            field.isAccessible = true
            field.set(service, this)
        }
        return service
    }

    private companion object {
        const val SHELL = "com.android.shell"
    }
}
