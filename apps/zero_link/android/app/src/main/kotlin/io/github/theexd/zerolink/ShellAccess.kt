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

    /** Of Android's shell, `Process.SHELL_UID`. */
    private const val SHELL_UID = 2000

    private lateinit var context: Context
    private val lock = Object()
    private var asked = false
    private var shell: IShell? = null
    private var hands: ShellHands? = null

    /** Who needs [Shell]: the input of a device that controls this one, and what is copied here. */
    private var controlled = false
    private var clips: IClips? = null

    /** [Shell] tells of every copy. */
    @Volatile
    var listens = false
        private set
    private val service by lazy {
        Shizuku.UserServiceArgs(ComponentName(context, Shell::class.java))
            .daemon(false)
            .tag("control")
            .processNameSuffix("control")
    }

    fun attach(context: Context) {
        this.context = context
        // Its owner may start Shizuku long after the link.
        Shizuku.addBinderReceivedListener { watch() }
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

    /** Not with the rights of root, to which Android's clipboard answers nothing. */
    fun mayReadClipboard() =
        state() == "ready" && runCatching { Shizuku.getUid() }.getOrNull() == SHELL_UID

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
    fun begin(): Unit = synchronized(lock) {
        controlled = true
        bind()
    }

    /** Nobody controls this device any more. */
    fun end(): Unit = synchronized(lock) {
        controlled = false
        leave()
    }

    /** [clips] hears of every copy until this is called with null. */
    fun watch(clips: IClips?): Unit = synchronized(lock) {
        this.clips = clips
        watch()
        leave()
    }

    /** Again whenever something may have changed that kept [Shell] from it. */
    private fun watch() {
        synchronized(lock) {
            if (clips != null && mayReadClipboard()) bind()
            listens = runCatching { shell?.watch(clips) }.getOrNull() == true
        }
    }

    private fun bind() {
        if (asked || state() != "ready") return
        asked = true
        runCatching { Shizuku.bindUserService(service, this) }.onFailure { asked = false }
    }

    /** Nothing keeps those rights once nobody needs them. */
    private fun leave() {
        if (asked && !controlled && clips == null) drop()
    }

    private fun drop() {
        forget()
        runCatching { Shizuku.unbindUserService(service, this, true) }
    }

    private fun forget() {
        asked = false
        shell = null
        hands = null
        listens = false
    }

    fun current(): ShellHands? = synchronized(lock) { hands }

    /** Waits for [Shell] to start. Null while its owner has not allowed it. */
    fun hands(): ShellHands? = synchronized(lock) {
        begin()
        val patience = SystemClock.uptimeMillis() + PATIENCE
        while (asked && hands == null && SystemClock.uptimeMillis() < patience) lock.wait(100)
        // The next input tries again.
        if (asked && hands == null) drop()
        hands
    }

    override fun onServiceConnected(name: ComponentName?, binder: IBinder?): Unit = synchronized(lock) {
        if (asked && binder != null) {
            val shell = IShell.Stub.asInterface(binder)
            this.shell = shell
            hands = ShellHands(context, shell)
            watch()
        }
        lock.notifyAll()
    }

    override fun onServiceDisconnected(name: ComponentName?): Unit = synchronized(lock) { forget() }
}
