package io.github.theexd.zerolink

import android.content.Context
import android.graphics.SurfaceTexture
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaCodecInfo.CodecCapabilities
import android.media.MediaCodecInfo.EncoderCapabilities
import android.media.MediaCodecList
import android.media.MediaFormat
import android.media.projection.MediaProjection
import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.EGLExt
import android.opengl.EGLSurface
import android.opengl.GLES11Ext
import android.opengl.GLES20
import android.opengl.Matrix
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.HandlerThread
import android.os.Process
import android.view.Surface
import java.nio.ByteBuffer
import java.nio.ByteOrder

private const val AVC = MediaFormat.MIMETYPE_VIDEO_AVC
private const val HEVC = MediaFormat.MIMETYPE_VIDEO_HEVC

/** What a [Recorder] takes pictures of. It is used on the recorder's thread. */
interface Source {
    /** The width and height that viewers see. */
    fun size(): Pair<Int, Int>

    /** Draws on the [surface] of [texture] from now on. What is encoded has this size. Called again when that changes. */
    fun draw(texture: SurfaceTexture, surface: Surface, width: Int, height: Int)

    /** From a place that viewers see to the same one in what is drawn, both from 0 to 1. Null is no change. */
    fun turn(): FloatArray? = null

    fun close()
}

/** The screen, as large as it is encoded. */
class ScreenSource(private val context: Context, private val projection: MediaProjection) : Source {
    private var mirror: VirtualDisplay? = null

    override fun size() = screenMetrics(context).run { widthPixels to heightPixels }

    override fun draw(texture: SurfaceTexture, surface: Surface, width: Int, height: Int) {
        val density = screenMetrics(context).densityDpi
        texture.setDefaultBufferSize(width, height)
        mirror?.resize(width, height, density)
        mirror = mirror ?: projection.createVirtualDisplay(
            "Zero Link", width, height, density,
            DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR, surface, null, null,
        )
    }

    override fun close() {
        mirror?.release()
    }
}

/** The encoder in hardware for HEVC, or null. Set to null when it does not work after all. */
private var hevcEncoder: String? = MediaCodecList(MediaCodecList.REGULAR_CODECS).codecInfos.firstOrNull {
    it.isEncoder && isHardware(it) && it.supportedTypes.any { type -> type.equals(HEVC, true) }
}?.name

private fun isHardware(codec: MediaCodecInfo) =
    if (Build.VERSION.SDK_INT >= 29) codec.isHardwareAccelerated
    else !codec.name.startsWith("OMX.google.") && !codec.name.startsWith("c2.android.")

/** Records it as H.264 or HEVC, on threads of its own. The first failure is the last thing it tells. */
class Recorder(private val source: Source, private val onFailure: (String) -> Unit) {
    private val thread = HandlerThread("capture", Process.THREAD_PRIORITY_DISPLAY).apply { start() }
    private val handler = Handler(thread.looper)

    /** The encoder may hold up `paint` until its output is taken, so another thread does that. */
    private val outputs = HandlerThread("encoded", Process.THREAD_PRIORITY_DISPLAY).apply { start() }
    private var painter: Painter? = null
    @Volatile
    private var codec: MediaCodec? = null
    private var input: Surface? = null

    @Volatile
    private var type = AVC
    private var wish: Wish? = null
    private var seen = 0 to 0
    private var width = 0
    private var height = 0

    /** There is a picture of the current size, and it has not been encoded yet. */
    private var painted = false
    private var waiting = false

    /** Nanoseconds. */
    private var next = 0L

    /** Capture times, in microseconds, of what the encoder still has. */
    private val pending = ArrayDeque<Long>()
    private val tick = Runnable { guard(::encodeNewest) }

    /** When the source may have another size. */
    fun resize() = post { if (seen != source.size()) open() }

    /** When it is turned, too. */
    fun reopen() = post(::open)

    fun record(wish: Wish) = post {
        this.wish = wish
        open()
    }

    fun keyframe() = post {
        codec?.setParameters(Bundle().apply { putInt(MediaCodec.PARAMETER_KEY_REQUEST_SYNC_FRAME, 0) })
        waiting = painted
        encodeNewest()
    }

    fun bitrate(bits: Int) = post {
        codec?.setParameters(Bundle().apply { putInt(MediaCodec.PARAMETER_KEY_VIDEO_BITRATE, enough(bits)) })
    }

    /** [bits] are what H.264 would get, and HEVC needs about a third less for the same picture. */
    private fun enough(bits: Int) = if (type == HEVC) bits / 3 * 2 else bits

    /** HEVC gets whole blocks, whose rest is black: Android viewers count on 16 pixels. */
    private fun coded(side: Int) = if (type == HEVC) (side + 15) / 16 * 16 else side

    /** Stops encoding. The screen stays connected, because Android would ask again otherwise. */
    fun pause() = post {
        wish = null
        closeCodec()
    }

    fun close() {
        handler.post {
            wish = null
            for (step in listOf({ closeCodec() }, { source.close() }, { painter?.close() })) {
                try {
                    step()
                } catch (_: Exception) {
                    // It may be closing because this is broken.
                }
            }
            painter = null
            thread.quitSafely()
            outputs.quitSafely()
        }
    }

    private fun post(work: () -> Unit) {
        handler.post { guard(work) }
    }

    private fun guard(work: () -> Unit) {
        try {
            work()
        } catch (e: Exception) {
            onFailure(e.toString())
        }
    }

    private fun open() {
        val wish = wish ?: return
        val hevc = hevcEncoder
        if (wish.hevc && hevc != null) {
            try {
                return open(wish, HEVC) { MediaCodec.createByCodecName(hevc) }
            } catch (_: Exception) {
                hevcEncoder = null
            }
        }
        open(wish, AVC) { MediaCodec.createEncoderByType(AVC) }
    }

    /** With H.264 the view goes on. */
    private fun onCodecFailure(e: Exception) {
        if (type == AVC) return onFailure(e.toString())
        post {
            // Another one may have come meanwhile.
            if (type == HEVC) {
                hevcEncoder = null
                open()
            }
        }
    }

    private fun open(wish: Wish, type: String, create: () -> MediaCodec) {
        val painter = painter ?: Painter().also {
            painter = it
            it.source.setOnFrameAvailableListener({ guard(::onPicture) }, handler)
        }
        closeCodec()
        seen = source.size()
        painter.turn = source.turn()
        this.type = type
        val codec = create()
        this.codec = codec
        val abilities = codec.codecInfo.getCapabilitiesForType(type)
        val (width, height) = fit(abilities, wish.maxSize)
        val output = Output(wish.id, type == HEVC, width, height)
        codec.setCallback(output, Handler(outputs.looper))
        try {
            codec.configure(format(wish, width, height, abilities), null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
        } catch (_: Exception) {
            // Some encoders refuse a wish that they should ignore.
            codec.reset()
            codec.setCallback(output, Handler(outputs.looper))
            codec.configure(format(wish, width, height, null), null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
        }
        val input = codec.createInputSurface()
        this.input = input
        painter.aimAt(input)
        codec.start()
        if (width != this.width || height != this.height) {
            // What it shows until the screen is drawn again has the wrong shape.
            painted = false
            this.width = width
            this.height = height
            source.draw(painter.source, painter.surface, width, height)
        }
        next = 0
        waiting = painted
        encodeNewest()
    }

    private fun closeCodec() {
        handler.removeCallbacks(tick)
        painter?.aimAt(null)
        input?.release()
        input = null
        val old = codec
        // First, or what the thread of `outputs` still asks of the released one counts as a failure.
        codec = null
        old?.release()
        pending.clear()
    }

    /** The largest size of the source's shape that the encoder takes. */
    private fun fit(abilities: CodecCapabilities, max: Int): Pair<Int, Int> {
        val video = abilities.videoCapabilities
        val (wide, high) = seen
        val long = maxOf(wide, high)
        var limit = minOf(long, max)
        while (true) {
            fun scaled(side: Int, step: Int) = maxOf(side.toLong() * limit / long / step * step, step.toLong()).toInt()
            val width = scaled(wide, maxOf(video.widthAlignment, 2))
            val height = scaled(high, maxOf(video.heightAlignment, 2))
            if (video.isSizeSupported(coded(width), coded(height)) || limit < 480) return width to height
            limit = limit * 7 / 8
        }
    }

    private fun format(wish: Wish, width: Int, height: Int, abilities: CodecCapabilities?) =
        MediaFormat.createVideoFormat(type, coded(width), coded(height)).apply {
            setInteger(MediaFormat.KEY_COLOR_FORMAT, CodecCapabilities.COLOR_FormatSurface)
            setInteger(MediaFormat.KEY_BIT_RATE, enough(wish.bits))
            setInteger(MediaFormat.KEY_FRAME_RATE, wish.fps)
            // Only when asked for, as they are large.
            setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 3600)
            // Every viewer takes the stream for this.
            setInteger(MediaFormat.KEY_COLOR_STANDARD, MediaFormat.COLOR_STANDARD_BT709)
            setInteger(MediaFormat.KEY_COLOR_RANGE, MediaFormat.COLOR_RANGE_LIMITED)
            setInteger(MediaFormat.KEY_COLOR_TRANSFER, MediaFormat.COLOR_TRANSFER_SDR_VIDEO)
            if (abilities == null) return@apply
            setInteger(MediaFormat.KEY_PRIORITY, 0)
            if (Build.VERSION.SDK_INT >= 26) setInteger(MediaFormat.KEY_LATENCY, 1)
            if (Build.VERSION.SDK_INT >= 29) setInteger(MediaFormat.KEY_MAX_B_FRAMES, 0)
            val constant = EncoderCapabilities.BITRATE_MODE_CBR
            if (abilities.encoderCapabilities.isBitrateModeSupported(constant)) {
                setInteger(MediaFormat.KEY_BITRATE_MODE, constant)
            }
        }

    private fun onPicture() {
        val painter = painter ?: return
        painter.take()
        painted = true
        waiting = wish != null
        encodeNewest()
    }

    /** Here frames are skipped: what comes while the viewer is behind replaces what waits. */
    private fun encodeNewest() {
        handler.removeCallbacks(tick)
        val wish = wish ?: return
        val painter = painter ?: return
        if (!waiting || codec == null) return
        val now = System.nanoTime()
        // One that never comes out must not hold up the rest.
        if (pending.size >= 2 && now / 1000 - pending.first() > 1_000_000) pending.removeFirst()
        val interval = 1_000_000_000L / wish.fps
        if (pending.size >= 2 || now < next - interval / 2 || !ScreenShare.ready(wish.id)) {
            handler.postDelayed(tick, 2)
            return
        }
        next = maxOf(next, now - interval / 2) + interval
        waiting = false
        pending += now / 1000
        painter.paint(width, height, coded(height), now)
    }

    private inner class Output(val id: Long, val hevc: Boolean, val width: Int, val height: Int) : MediaCodec.Callback() {
        override fun onInputBufferAvailable(codec: MediaCodec, index: Int) {}
        override fun onOutputFormatChanged(codec: MediaCodec, format: MediaFormat) {}

        override fun onError(codec: MediaCodec, e: MediaCodec.CodecException) {
            if (codec === this@Recorder.codec) onCodecFailure(e)
        }

        override fun onOutputBufferAvailable(codec: MediaCodec, index: Int, info: MediaCodec.BufferInfo) {
            try {
                val buffer = codec.getOutputBuffer(index)
                if (buffer != null && info.size > 0) {
                    ScreenShare.encoded(id, hevc, buffer, info.offset, info.size, width, height, info.presentationTimeUs)
                }
                codec.releaseOutputBuffer(index, false)
            } catch (e: Exception) {
                // Released meanwhile, unless it is the current one.
                if (codec === this@Recorder.codec) onCodecFailure(e)
                return
            }
            if (info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG == 0) {
                val time = info.presentationTimeUs
                post {
                    if (codec !== this@Recorder.codec) return@post
                    while (pending.isNotEmpty() && pending.first() <= time) pending.removeFirst()
                    encodeNewest()
                }
            }
        }
    }
}

/**
 * Copies the newest picture to the encoder. Directly connected, the encoder would get
 * every picture, and none again for a keyframe while nothing moves.
 */
private class Painter {
    private val display = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
    private val config: EGLConfig
    private val context: android.opengl.EGLContext

    /** A context needs some surface while there is no encoder. */
    private val idle: EGLSurface
    private var target: EGLSurface? = null
    private val matrix = FloatArray(16)
    var turn: FloatArray? = null
    private val place: Int
    val source: SurfaceTexture
    val surface: Surface

    init {
        val version = IntArray(2)
        check(EGL14.eglInitialize(display, version, 0, version, 1), "eglInitialize")
        val wanted = intArrayOf(
            EGL14.EGL_RED_SIZE, 8, EGL14.EGL_GREEN_SIZE, 8, EGL14.EGL_BLUE_SIZE, 8,
            EGL14.EGL_RENDERABLE_TYPE, EGL14.EGL_OPENGL_ES2_BIT,
            EGL14.EGL_SURFACE_TYPE, EGL14.EGL_WINDOW_BIT or EGL14.EGL_PBUFFER_BIT,
            EGLExt.EGL_RECORDABLE_ANDROID, 1, EGL14.EGL_NONE,
        )
        val configs = arrayOfNulls<EGLConfig>(1)
        val count = IntArray(1)
        EGL14.eglChooseConfig(display, wanted, 0, configs, 0, 1, count, 0)
        config = checkNotNull(configs[0]) { "no EGL config" }
        val es2 = intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 2, EGL14.EGL_NONE)
        context = EGL14.eglCreateContext(display, config, EGL14.EGL_NO_CONTEXT, es2, 0)
        val tiny = intArrayOf(EGL14.EGL_WIDTH, 1, EGL14.EGL_HEIGHT, 1, EGL14.EGL_NONE)
        idle = EGL14.eglCreatePbufferSurface(display, config, tiny, 0)
        aimAt(null)

        val program = GLES20.glCreateProgram()
        for ((kind, code) in listOf(GLES20.GL_VERTEX_SHADER to VERTEX, GLES20.GL_FRAGMENT_SHADER to FRAGMENT)) {
            val shader = GLES20.glCreateShader(kind)
            GLES20.glShaderSource(shader, code)
            GLES20.glCompileShader(shader)
            GLES20.glAttachShader(program, shader)
        }
        GLES20.glLinkProgram(program)
        val linked = IntArray(1)
        GLES20.glGetProgramiv(program, GLES20.GL_LINK_STATUS, linked, 0)
        check(linked[0] != 0, "shader: ${GLES20.glGetProgramInfoLog(program)}")
        GLES20.glUseProgram(program)
        place = GLES20.glGetUniformLocation(program, "turn")
        val corners = floatArrayOf(0f, 0f, 1f, 0f, 0f, 1f, 1f, 1f)
        val buffer = ByteBuffer.allocateDirect(corners.size * 4).order(ByteOrder.nativeOrder()).asFloatBuffer()
        buffer.put(corners).rewind()
        val at = GLES20.glGetAttribLocation(program, "at")
        GLES20.glEnableVertexAttribArray(at)
        GLES20.glVertexAttribPointer(at, 2, GLES20.GL_FLOAT, false, 0, buffer)

        val name = IntArray(1)
        GLES20.glGenTextures(1, name, 0)
        val external = GLES11Ext.GL_TEXTURE_EXTERNAL_OES
        GLES20.glBindTexture(external, name[0])
        GLES20.glTexParameteri(external, GLES20.GL_TEXTURE_MIN_FILTER, GLES20.GL_LINEAR)
        GLES20.glTexParameteri(external, GLES20.GL_TEXTURE_MAG_FILTER, GLES20.GL_LINEAR)
        GLES20.glTexParameteri(external, GLES20.GL_TEXTURE_WRAP_S, GLES20.GL_CLAMP_TO_EDGE)
        GLES20.glTexParameteri(external, GLES20.GL_TEXTURE_WRAP_T, GLES20.GL_CLAMP_TO_EDGE)
        source = SurfaceTexture(name[0])
        surface = Surface(source)
    }

    private fun check(ok: Boolean, what: String) = check(ok) { "$what failed (${EGL14.eglGetError()})" }

    fun aimAt(surface: Surface?) {
        val before = target
        target = surface?.let {
            EGL14.eglCreateWindowSurface(display, config, it, intArrayOf(EGL14.EGL_NONE), 0)
        }
        val now = target ?: idle
        check(EGL14.eglMakeCurrent(display, now, now, context), "eglMakeCurrent")
        before?.let { EGL14.eglDestroySurface(display, it) }
    }

    fun take() {
        source.updateTexImage()
        source.getTransformMatrix(matrix)
        turn?.let { Matrix.multiplyMM(matrix, 0, matrix.copyOf(), 0, it, 0) }
    }

    /** To the upper left of a surface with so many [lines]. */
    fun paint(width: Int, height: Int, lines: Int, nanos: Long) {
        val target = target ?: return
        GLES20.glClear(GLES20.GL_COLOR_BUFFER_BIT)
        GLES20.glViewport(0, lines - height, width, height)
        GLES20.glUniformMatrix4fv(place, 1, false, matrix, 0)
        GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4)
        EGLExt.eglPresentationTimeANDROID(display, target, nanos)
        check(EGL14.eglSwapBuffers(display, target), "eglSwapBuffers")
    }

    fun close() {
        surface.release()
        source.release()
        val none = EGL14.EGL_NO_SURFACE
        EGL14.eglMakeCurrent(display, none, none, EGL14.EGL_NO_CONTEXT)
        target?.let { EGL14.eglDestroySurface(display, it) }
        EGL14.eglDestroySurface(display, idle)
        EGL14.eglDestroyContext(display, context)
        // Not eglTerminate: Flutter uses the same display.
        EGL14.eglReleaseThread()
    }

    private companion object {
        const val VERTEX = """
            attribute vec2 at;
            uniform mat4 turn;
            varying vec2 place;
            void main() {
                place = (turn * vec4(at, 0.0, 1.0)).xy;
                gl_Position = vec4(at * 2.0 - 1.0, 0.0, 1.0);
            }
        """
        const val FRAGMENT = """
            #extension GL_OES_EGL_image_external : require
            precision mediump float;
            uniform samplerExternalOES picture;
            varying highp vec2 place;
            void main() { gl_FragColor = texture2D(picture, place); }
        """
    }
}
