package io.github.theexd.zerolink

import android.annotation.SuppressLint
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioPlaybackCaptureConfiguration
import android.media.AudioRecord
import android.media.AudioTrack
import android.media.MediaRecorder
import android.media.projection.MediaProjection
import android.os.Build
import android.os.Process
import android.util.Log
import androidx.annotation.Keep
import androidx.annotation.RequiresApi
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.concurrent.thread

private const val RATE = 48_000

/** 10 ms. */
private const val FRAMES = RATE / 100

/** Records and plays sound, each on a thread that ends when `rust/src/android.rs` wants no more. */
@Keep
object Sound {
    external fun register()

    external fun heard(id: Long, buffer: ByteBuffer, bytes: Int): Boolean

    external fun fill(id: Long, buffer: ByteBuffer): Boolean

    /** What other apps play, as far as they allow it. */
    @RequiresApi(29)
    fun record(projection: MediaProjection, id: Long) = record(id, 2) {
        val sources = AudioPlaybackCaptureConfiguration.Builder(projection)
            .addMatchingUsage(AudioAttributes.USAGE_MEDIA)
            .addMatchingUsage(AudioAttributes.USAGE_GAME)
            .addMatchingUsage(AudioAttributes.USAGE_UNKNOWN)
            .build()
        setAudioPlaybackCaptureConfig(sources)
    }

    /** The microphone, in mono, which every device has. */
    fun hear(id: Long) = record(id, 1) { setAudioSource(MediaRecorder.AudioSource.MIC) }

    @SuppressLint("MissingPermission") // `ScreenShare` and `PhoneCamera` look first.
    private fun record(id: Long, channels: Int, from: AudioRecord.Builder.() -> Unit) = work {
        val mask = if (channels == 1) AudioFormat.CHANNEL_IN_MONO else AudioFormat.CHANNEL_IN_STEREO
        val format = format(AudioFormat.ENCODING_PCM_16BIT, mask)
        val record = AudioRecord.Builder().setAudioFormat(format).apply(from).build()
        try {
            val buffer = buffer(FRAMES * channels * Short.SIZE_BYTES)
            record.startRecording()
            do {
                val bytes = record.read(buffer, buffer.capacity())
            } while (heard(id, buffer, bytes) && bytes > 0)
        } finally {
            record.release()
        }
    }

    fun play(id: Long) {
        work {
            val format = format(AudioFormat.ENCODING_PCM_FLOAT, AudioFormat.CHANNEL_OUT_STEREO)
            val smallest = AudioTrack.getMinBufferSize(RATE, format.channelMask, format.encoding)
            val builder = AudioTrack.Builder()
                .setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).build())
                .setAudioFormat(format)
                .setBufferSizeInBytes(smallest)
            if (Build.VERSION.SDK_INT >= 26) builder.setPerformanceMode(AudioTrack.PERFORMANCE_MODE_LOW_LATENCY)
            val track = builder.build()
            try {
                val buffer = buffer(FRAMES * 2 * Float.SIZE_BYTES)
                track.setBufferSizeInFrames(3 * FRAMES)
                track.play()
                while (fill(id, buffer)) {
                    buffer.clear()
                    if (track.write(buffer, buffer.capacity(), AudioTrack.WRITE_BLOCKING) <= 0) break
                }
            } finally {
                track.release()
            }
        }
    }

    private fun format(encoding: Int, channels: Int) =
        AudioFormat.Builder().setSampleRate(RATE).setEncoding(encoding).setChannelMask(channels).build()

    private fun buffer(bytes: Int) = ByteBuffer.allocateDirect(bytes).order(ByteOrder.nativeOrder())

    private fun work(work: () -> Unit) {
        thread(name = "sound") {
            Process.setThreadPriority(Process.THREAD_PRIORITY_URGENT_AUDIO)
            try {
                work()
            } catch (e: Exception) {
                // The picture goes on without it.
                Log.w("ZeroLink", "sound: $e")
            }
        }
    }
}
