package io.github.theexd.zl_video

import android.media.MediaCodecInfo
import android.media.MediaCodecList
import android.media.MediaFormat
import android.os.Build
import android.view.Surface
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry

/** The registry in `crates/core-media/src/android.rs`. */
internal object Surfaces {
    init {
        System.loadLibrary("rust_lib_zero_link")
        val all = MediaCodecList(MediaCodecList.REGULAR_CODECS).codecInfos.filter { codec ->
            !codec.isEncoder && codec.supportedTypes.any { it.equals(MediaFormat.MIMETYPE_VIDEO_HEVC, true) }
        }
        hevc(all.isNotEmpty(), all.any(::isHardware))
    }

    private fun isHardware(codec: MediaCodecInfo) =
        if (Build.VERSION.SDK_INT >= 29) codec.isHardwareAccelerated
        else !codec.name.startsWith("OMX.google.") && !codec.name.startsWith("c2.android.")

    /** What this device has for HEVC. */
    private external fun hevc(any: Boolean, hardware: Boolean)

    /** Null while there is nothing to draw to. When it returns, the surface before is not in use. */
    external fun set(texture: Long, surface: Surface?)

    external fun remove(texture: Long)
}

class ZlVideoPlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    private lateinit var registry: TextureRegistry
    private lateinit var channel: MethodChannel
    private val producers = mutableMapOf<Long, TextureRegistry.SurfaceProducer>()

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        registry = binding.textureRegistry
        channel = MethodChannel(binding.binaryMessenger, "zl_video")
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        producers.keys.toList().forEach(::dispose)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method == "create") {
            val producer = registry.createSurfaceProducer()
            producers[producer.id()] = producer
            Surfaces.set(producer.id(), producer.surface)
            result.success(producer.id())
            return
        }
        val texture = (call.arguments as Number).toLong()
        when (call.method) {
            // May arrive after `dispose`.
            "show" -> producers[texture]?.let { Surfaces.set(texture, it.forcedNewSurface) }
            "hide" -> if (texture in producers) Surfaces.set(texture, null)
            "dispose" -> dispose(texture)
            else -> return result.notImplemented()
        }
        result.success(null)
    }

    private fun dispose(texture: Long) {
        val producer = producers.remove(texture) ?: return
        Surfaces.remove(texture)
        producer.release()
    }
}
