package io.github.theexd.zerolink

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.SurfaceTexture
import android.hardware.camera2.CameraCaptureSession
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraDevice
import android.hardware.camera2.CameraManager
import android.hardware.camera2.CameraMetadata
import android.hardware.camera2.CaptureRequest
import android.hardware.display.DisplayManager
import android.opengl.Matrix
import android.os.Handler
import android.os.Looper
import android.view.Display
import android.view.OrientationEventListener
import android.view.Surface
import androidx.annotation.Keep
import kotlin.math.abs

/** `lib/camera/camera_page.dart` knows this sentence, and the one of `onPermission`. */
private const val TAKEN = "another app uses the camera"

/** How long the service may keep the camera between two uses of it, as when the lens changes. */
private const val CHANGE_MILLIS = 2_000L

/**
 * This phone as the camera and the microphone of a computer. `rust/src/android.rs` calls it from any
 * thread, the rest is on the main one. It starts only while this app can be seen, and goes on behind
 * others only with the service that Android wants for that, whose notification ends it.
 */
@Keep
object PhoneCamera {
    private val main = Handler(Looper.getMainLooper())
    private lateinit var context: Context
    private val manager get() = context.getSystemService(CameraManager::class.java)

    private class Start(val wish: Wish, val view: View)

    private var next: Start? = null
    private var id = 0L
    private var recorder: Recorder? = null
    private var orientation: OrientationEventListener? = null

    /** Who waits for the microphone, or 0. */
    private var listener = 0L
    private var listening = false

    /** What the owner is asked for right now. */
    private var asked = emptyList<String>()

    private external fun register()

    /** Ends every use of the camera and the microphone, as its owner wants. */
    external fun stopAll()

    fun attach(context: Context) {
        this.context = context.applicationContext
        register()
    }

    /** 1 is a front camera, 2 one at the back, 4 a lamp beside that. */
    fun lenses(): Int {
        val (front, back) = listOf(true, false).map(::find)
        val lamp = back?.let { manager.getCameraCharacteristics(it)[CameraCharacteristics.FLASH_INFO_AVAILABLE] }
        return (if (front != null) 1 else 0) or (if (back != null) 2 else 0) or (if (lamp == true) 4 else 0)
    }

    private fun find(front: Boolean) = manager.cameraIdList.firstOrNull {
        val side = if (front) CameraMetadata.LENS_FACING_FRONT else CameraMetadata.LENS_FACING_BACK
        manager.getCameraCharacteristics(it)[CameraCharacteristics.LENS_FACING] == side
    }

    /** Android gives neither to an app that starts them from behind others. */
    fun mayStart() = ScreenShare.visible != null || LinkService.isCamera

    fun start(id: Long, maxSize: Int, fps: Int, bits: Int, front: Boolean, torch: Boolean, turns: Int) = onMain {
        val camera = checkNotNull(find(front)) { "no such camera" }
        next = Start(Wish(id, maxSize, fps, bits, false), View(manager, camera, maxSize, front, torch, turns))
        proceed()
    }

    fun keyframe(id: Long) = onMain { if (this.id == id) recorder?.keyframe() }

    fun bitrate(id: Long, bits: Int) = onMain { if (this.id == id) recorder?.bitrate(bits) }

    fun stop(id: Long) = onMain {
        if (next?.wish?.id == id) next = null
        if (this.id != id) return@onMain
        close()
        later()
    }

    fun listen(id: Long) = onMain {
        listener = id
        proceed()
    }

    /** `Sound` ends by itself, and may do so for one before the current one. */
    fun unlisten(id: Long) = onMain {
        if (listener != id) return@onMain
        listener = 0
        listening = false
        later()
    }

    private fun close() {
        orientation?.disable()
        orientation = null
        recorder?.close()
        recorder = null
        id = 0
    }

    private fun later() {
        main.postDelayed({ onMain { LinkService.useCamera(context, id != 0L, listening) } }, CHANGE_MILLIS)
    }

    private fun proceed() {
        if (asked.isNotEmpty()) return
        val needed = listOfNotNull(
            Manifest.permission.CAMERA.takeIf { next != null },
            Manifest.permission.RECORD_AUDIO.takeIf { listener != 0L },
        )
        val missing = missing(needed)
        if (missing.isNotEmpty()) {
            val activity = ScreenShare.visible ?: return stopAll()
            asked = missing
            return activity.requestPermissions(missing.toTypedArray(), 0)
        }
        // Before they start, so that they never run without its notification.
        LinkService.useCamera(context, next != null || id != 0L, listener != 0L)
        next?.let(::open)
        next = null
        if (listener != 0L && !listening) {
            listening = true
            Sound.hear(listener)
        }
    }

    private fun missing(permissions: List<String>) =
        permissions.filter { context.checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }

    fun onPermission() {
        if (asked.isEmpty()) return
        val refused = missing(asked)
        asked = emptyList()
        val camera = next?.wish?.id
        if (camera != null && Manifest.permission.CAMERA in refused) {
            next = null
            fail(camera, "the app may not use the camera")
        } else if (refused.isNotEmpty()) stopAll() else onMain(::proceed)
    }

    private fun open(start: Start) {
        close()
        id = start.wish.id
        val view = start.view
        val display = context.getSystemService(DisplayManager::class.java).getDisplay(Display.DEFAULT_DISPLAY)
        view.held = (4 - display.rotation) % 4 * 90
        val recorder = Recorder(view) { why -> onMain { fail(start.wish.id, why) } }
        view.onFailure = { why -> onMain { fail(start.wish.id, why) } }
        this.recorder = recorder
        orientation = object : OrientationEventListener(context) {
            override fun onOrientationChanged(degrees: Int) {
                // It lies flat, or is only a little askew.
                if (degrees == ORIENTATION_UNKNOWN) return
                val away = abs(degrees - view.held)
                if (minOf(away, 360 - away) < 60) return
                view.held = (degrees + 45) / 90 % 4 * 90
                recorder.reopen()
            }
        }.apply { enable() }
        recorder.record(start.wish)
    }

    private fun fail(id: Long, why: String) {
        ScreenShare.ended(id, FAILED, why)
        if (this.id != id) return
        close()
        later()
    }

    private fun onMain(work: () -> Unit) {
        main.post {
            try {
                work()
            } catch (e: Exception) {
                val id = next?.wish?.id ?: id
                next = null
                if (id == 0L) stopAll() else fail(id, e.toString())
            }
        }
    }
}

/** What the camera [id] sees, upright however the phone is held. */
private class View(
    private val manager: CameraManager,
    private val id: String,
    maxSize: Int,
    private val front: Boolean,
    private val torch: Boolean,
    private val turns: Int,
) : Source {
    private val main = Handler(Looper.getMainLooper())
    private val about = manager.getCameraCharacteristics(id)

    /** Of the sensor. */
    private val size = checkNotNull(about[CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP])
        .getOutputSizes(SurfaceTexture::class.java)
        .minBy { abs(it.width - maxSize) * 10_000L + abs(it.height - it.width * 9 / 16) }

    /** Clockwise from how it is usually held, in degrees. */
    @Volatile
    var held = 0

    @Volatile
    var onFailure: (String) -> Unit = {}

    private var opening = false
    private var closed = false
    private var device: CameraDevice? = null

    override fun size(): Pair<Int, Int> {
        val angle = checkNotNull(about[CameraCharacteristics.SENSOR_ORIENTATION]) + held + turns * 90
        return if (angle % 180 == 0) size.width to size.height else size.height to size.width
    }

    /**
     * Android turns the picture for a phone that is held as usual, and mirrors the one of a front
     * camera, which others do not want.
     */
    override fun turn() = FloatArray(16).also {
        Matrix.setIdentityM(it, 0)
        Matrix.translateM(it, 0, 0.5f, 0.5f, 0f)
        Matrix.rotateM(it, 0, held.toFloat(), 0f, 0f, 1f)
        if (front) Matrix.scaleM(it, 0, -1f, 1f, 1f)
        Matrix.rotateM(it, 0, turns * 90f, 0f, 0f, 1f)
        Matrix.translateM(it, 0, -0.5f, -0.5f, 0f)
    }

    @SuppressLint("MissingPermission") // `PhoneCamera` looks first.
    override fun draw(texture: SurfaceTexture, surface: Surface, width: Int, height: Int) {
        texture.setDefaultBufferSize(size.width, size.height)
        if (opening) return
        opening = true
        // On the main thread, because the recorder's may be gone before the camera is there.
        manager.openCamera(id, object : CameraDevice.StateCallback() {
            override fun onOpened(camera: CameraDevice) = guard {
                synchronized(this@View) {
                    if (closed) return@guard camera.close()
                    device = camera
                }
                show(camera, surface)
            }

            override fun onDisconnected(camera: CameraDevice) = lost(camera, TAKEN)

            override fun onError(camera: CameraDevice, error: Int) =
                lost(camera, if (error == CameraDevice.StateCallback.ERROR_CAMERA_IN_USE) TAKEN else "camera error $error")
        }, main)
    }

    private fun show(camera: CameraDevice, surface: Surface) {
        val request = camera.createCaptureRequest(CameraDevice.TEMPLATE_RECORD).apply {
            addTarget(surface)
            if (torch) set(CaptureRequest.FLASH_MODE, CameraMetadata.FLASH_MODE_TORCH)
        }.build()
        val sessions = object : CameraCaptureSession.StateCallback() {
            override fun onConfigured(session: CameraCaptureSession) = guard {
                session.setRepeatingRequest(request, null, main)
            }

            override fun onConfigureFailed(session: CameraCaptureSession) = lost(camera, "the camera refuses")
        }
        // The one that replaces it does not exist before Android 9.
        @Suppress("DEPRECATION")
        camera.createCaptureSession(listOf(surface), sessions, main)
    }

    private fun lost(camera: CameraDevice, why: String) {
        camera.close()
        onFailure(why)
    }

    private fun guard(work: () -> Unit) {
        try {
            work()
        } catch (e: Exception) {
            // It may have been closed meanwhile.
            if (!synchronized(this) { closed }) onFailure(e.toString())
        }
    }

    override fun close() = synchronized(this) {
        closed = true
        device?.close()
        device = null
    }
}
