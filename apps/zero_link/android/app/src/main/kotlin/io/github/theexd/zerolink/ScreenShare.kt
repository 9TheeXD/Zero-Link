package io.github.theexd.zerolink

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.hardware.display.DisplayManager
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionConfig
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.DisplayMetrics
import android.view.Display
import androidx.annotation.Keep
import java.nio.ByteBuffer

/** `ended` in `rust/src/android.rs` knows these numbers. */
const val STOPPED = 0
const val NOT_IN_FRONT = 1
const val FAILED = 2

/** Agreed once, a viewer that comes back this soon does not make Android ask again. */
private const val STAY_MILLIS = 60_000L

class Wish(val id: Long, val maxSize: Int, val fps: Int, var bits: Int, val hevc: Boolean)

fun screenMetrics(context: Context): DisplayMetrics {
    val display = context.getSystemService(DisplayManager::class.java).getDisplay(Display.DEFAULT_DISPLAY)
    // The replacement needs a window, and there is none while another app is in front.
    @Suppress("DEPRECATION")
    return DisplayMetrics().also(display::getRealMetrics)
}

/** Shares this screen. `rust/src/android.rs` calls it from any thread, the rest is on the main one. */
@Keep
object ScreenShare {
    private val main = Handler(Looper.getMainLooper())
    private lateinit var context: Context
    private val manager get() = context.getSystemService(MediaProjectionManager::class.java)

    /** While it can be seen: Android lets no app ask from behind others. */
    @Volatile
    var visible: Activity? = null
        private set

    /** What the viewer waits for or watches. */
    private var wish: Wish? = null

    /** The request code of the question that is on the screen, or 0. */
    private var question = 0
    private var questions = 0

    /** What the owner answered, on its way to the service. */
    private var consent: Intent? = null
    private var projection: MediaProjection? = null
    private var recorder: Recorder? = null

    /** Who waits for the sound until Android allows it, or 0. */
    private var listener = 0L
    private val idle = Runnable { finish() }

    private val turned = object : DisplayManager.DisplayListener {
        override fun onDisplayAdded(id: Int) {}
        override fun onDisplayRemoved(id: Int) {}

        /** Rotated, folded or unfolded. */
        override fun onDisplayChanged(id: Int) = onMain { recorder?.resize() }
    }

    private external fun register()

    /** Ends every link, and lets no new one in. */
    external fun unlink()

    external fun ready(id: Long): Boolean

    external fun encoded(
        id: Long, hevc: Boolean, buffer: ByteBuffer, offset: Int, size: Int, width: Int, height: Int, time: Long,
    )

    external fun ended(id: Long, why: Int, detail: String)

    fun attach(context: Context) {
        if (::context.isInitialized) return
        this.context = context.applicationContext
        System.loadLibrary("rust_lib_zero_link")
        register()
        ShellAccess.attach(this.context)
        Control.attach()
        Downloads.attach(this.context)
        Sound.register()
        Notices.attach(this.context)
        Clips.attach(this.context)
        PhoneCamera.attach(this.context)
        this.context.getSystemService(DisplayManager::class.java).registerDisplayListener(turned, main)
        Hid.attach(this.context)
    }

    fun onStart(activity: Activity) {
        visible = activity
    }

    fun onStop(activity: Activity) {
        if (visible == activity) visible = null
    }

    fun size(): Long = screenMetrics(context).run { widthPixels.toLong() shl 32 or heightPixels.toLong() }

    fun start(id: Long, maxSize: Int, fps: Int, bits: Int, hevc: Boolean) = onMain {
        val wish = Wish(id, maxSize, fps, bits, hevc)
        this.wish = wish
        main.removeCallbacks(idle)
        recorder?.let { return@onMain it.record(wish) }
        // Agreed already, only the service is not up yet.
        if (consent != null) return@onMain
        ask()
    }

    fun keyframe(id: Long) = onMain { if (wish?.id == id) recorder?.keyframe() }

    fun bitrate(id: Long, bits: Int) = onMain {
        wish?.takeIf { it.id == id }?.let {
            it.bits = bits
            recorder?.bitrate(bits)
        }
    }

    /** Sends the sound to the listener with this id. It hears nothing before Android 10 or without permission. */
    fun listen(id: Long) = onMain {
        listener = id
        if (Build.VERSION.SDK_INT >= 29 && !mayRecord()) {
            visible?.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), 0)
        } else {
            onPermission()
        }
    }

    private fun mayRecord() =
        context.checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED

    fun onPermission() {
        val projection = projection ?: return
        if (Build.VERSION.SDK_INT < 29 || listener == 0L || !mayRecord()) return
        Sound.record(projection, listener)
        listener = 0
    }

    fun stop(id: Long) = onMain {
        if (wish?.id != id) return@onMain
        wish = null
        recorder?.pause()
        if (question != 0) visible?.finishActivity(question)
        question = 0
        main.postDelayed(idle, STAY_MILLIS)
    }

    private fun onMain(work: () -> Unit) {
        main.post {
            try {
                work()
            } catch (e: Exception) {
                end(FAILED, e.toString())
            }
        }
    }

    private fun ask() {
        val activity = visible ?: return end(NOT_IN_FRONT)
        // Only the whole screen, because taps are placed on that.
        val intent = if (Build.VERSION.SDK_INT >= 34) {
            manager.createScreenCaptureIntent(MediaProjectionConfig.createConfigForDefaultDisplay())
        } else {
            manager.createScreenCaptureIntent()
        }
        // Apart from those of the plugins.
        questions = questions % 1000 + 1
        question = 20_000 + questions
        activity.startActivityForResult(intent, question)
    }

    fun onAnswer(request: Int, result: Int, data: Intent?) {
        // The viewer it was about may have left.
        if (request != question) return
        question = 0
        if (result != Activity.RESULT_OK || data == null) return end(STOPPED)
        consent = data
        onMain { LinkService.share(context, true) }
    }

    /** Android wants the service in the foreground first. */
    fun onForeground() = onMain {
        val consent = consent ?: return@onMain
        this.consent = null
        val projection = manager.getMediaProjection(Activity.RESULT_OK, consent) ?: return@onMain end(STOPPED)
        this.projection = projection
        projection.registerCallback(object : MediaProjection.Callback() {
            override fun onStop() {
                // By its owner, by Android when the screen is locked, or by `finish`.
                if (ScreenShare.projection == projection) end(STOPPED)
            }
        }, main)
        val recorder = Recorder(ScreenSource(context, projection)) {
            onMain { if (projection == ScreenShare.projection) end(FAILED, it) }
        }
        this.recorder = recorder
        wish?.let(recorder::record)
    }

    fun end(why: Int, detail: String = "") {
        wish?.let { ended(it.id, why, detail) }
        wish = null
        finish()
    }

    private fun finish() {
        main.removeCallbacks(idle)
        consent = null
        recorder?.close()
        recorder = null
        val projection = projection
        this.projection = null
        projection?.stop()
        LinkService.share(context, false)
    }
}
