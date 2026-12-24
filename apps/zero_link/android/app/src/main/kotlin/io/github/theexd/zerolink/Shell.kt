package io.github.theexd.zerolink

import android.content.Context
import android.hardware.input.InputManager
import android.view.InputEvent
import androidx.annotation.Keep
import kotlin.system.exitProcess

/**
 * Runs with the rights of Android's shell, in a process of its own that Shizuku starts and ends. So it does
 * this one thing, and only for this app.
 */
@Keep
class Shell(private val context: Context) : IShell.Stub() {
    private val inputs = context.getSystemService(InputManager::class.java)
    private val inject = InputManager::class.java
        .getMethod("injectInputEvent", InputEvent::class.java, Int::class.javaPrimitiveType)

    override fun inject(event: InputEvent, wait: Boolean): Boolean {
        if (getCallingUid() != context.applicationInfo.uid) throw SecurityException()
        // At once, or when the app in front is done with it.
        return runCatching { inject.invoke(inputs, event, if (wait) 2 else 0) as Boolean }.getOrDefault(false)
    }

    override fun destroy() = exitProcess(0)
}
