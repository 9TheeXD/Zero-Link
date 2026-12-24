package io.github.theexd.zerolink

import android.app.Activity
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.content.pm.PackageManager
import android.net.Uri
import android.os.IBinder
import android.os.SystemClock
import rikka.shizuku.Shizuku

/** What the app Shizuku lends once its owner started it and allowed this app: the rights of Android's shell. */
object ShellAccess : ServiceConnection {
    private const val APP = "moe.shizuku.privileged.api"
    private const val PATIENCE = 5000L

    private lateinit var context: Context
    private val lock = Object()
    private var asked = false
    private var hands: ShellHands? = null
    private val service by lazy {
        Shizuku.UserServiceArgs(ComponentName(context, Shell::class.java))
            .daemon(false)
            .tag("control")
            .processNameSuffix("control")
    }

    fun attach(context: Context) {
        this.context = context
    }

    /** As `ShellState` in `lib/android.dart`. */
    fun state(): String = try {
        when {
            !Shizuku.pingBinder() -> if (installed()) "stopped" else "missing"
            // An older one gives [Shell] no context.
            Shizuku.getVersion() < 13 -> "missing"
            Shizuku.checkSelfPermission() != PackageManager.PERMISSION_GRANTED -> "unasked"
            else -> "ready"
        }
    } catch (_: RuntimeException) {
        // It ended in between.
        "stopped"
    }

    private fun installed() = try {
        context.packageManager.getPackageInfo(APP, 0)
        true
    } catch (_: PackageManager.NameNotFoundException) {
        false
    }

    /** What its owner has to do next: get it, start it or allow this app. */
    fun setUp(activity: Activity) {
        val state = state()
        // After "Deny and don't ask again" it no longer asks.
        if (state == "unasked" && !Shizuku.shouldShowRequestPermissionRationale()) {
            return Shizuku.requestPermission(0)
        }
        val open = if (state == "missing") null else activity.packageManager.getLaunchIntentForPackage(APP)
        val store = Uri.parse("https://play.google.com/store/apps/details?id=$APP")
        activity.startActivity(open ?: Intent(Intent.ACTION_VIEW, store))
    }

    /** Before the first input, as Android needs a moment to start [Shell]. */
    fun begin() {
        synchronized(lock) {
            if (asked || state() != "ready") return
            asked = true
            runCatching { Shizuku.bindUserService(service, this) }.onFailure { asked = false }
        }
    }

    /** Nothing keeps those rights once nobody controls this device. */
    fun end() {
        synchronized(lock) {
            if (!asked) return
            asked = false
            hands = null
            runCatching { Shizuku.unbindUserService(service, this, true) }
        }
    }

    fun current(): ShellHands? = synchronized(lock) { hands }

    /** Waits for [Shell] to start. Null while its owner has not allowed it. */
    fun hands(): ShellHands? = synchronized(lock) {
        begin()
        val patience = SystemClock.uptimeMillis() + PATIENCE
        while (asked && hands == null && SystemClock.uptimeMillis() < patience) lock.wait(100)
        if (hands == null) end()
        hands
    }

    override fun onServiceConnected(name: ComponentName?, binder: IBinder?): Unit = synchronized(lock) {
        if (asked && binder != null) hands = ShellHands(context, IShell.Stub.asInterface(binder))
        lock.notifyAll()
    }

    override fun onServiceDisconnected(name: ComponentName?): Unit = synchronized(lock) {
        asked = false
        hands = null
    }
}
