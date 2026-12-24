package io.github.theexd.zerolink

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.accessibilityservice.GestureDescription.StrokeDescription
import android.graphics.Path
import android.os.SystemClock
import androidx.annotation.RequiresApi

/**
 * Several fingers on the screen, piece by piece like [Finger]. Android goes on with a gesture only when
 * the next piece begins with every finger that is down, where each was last and in the same order, and
 * nothing else: so a finger that is lifted ends in the first millisecond, and a new one comes after that.
 */
@RequiresApi(26)
class Hand(private val service: AccessibilityService) : AccessibilityService.GestureResultCallback() {
    private val lock = Object()

    /** Every finger there is, in whole pixels, as each piece ends. */
    private val waiting = ArrayDeque<Map<Int, Pair<Float, Float>>>()
    private var playing = false
    private var down = mapOf<Int, Pair<StrokeDescription, Pair<Float, Float>>>()

    /** Taken away by the owner's own finger. They count again once they were lifted. */
    private val void = mutableSetOf<Int>()

    fun set(fingers: Map<Int, Pair<Float, Float>>) = synchronized(lock) {
        // Faster than Android plays them, the sender has to wait.
        val patience = SystemClock.uptimeMillis() + 2000
        while (waiting.size >= 64 && SystemClock.uptimeMillis() < patience) lock.wait(100)
        // Only the last place counts, but a finger comes down where it did.
        val before = waiting.getOrNull(waiting.size - 2)?.keys ?: down.keys
        if (waiting.lastOrNull()?.keys == fingers.keys && before == fingers.keys) waiting.removeLast()
        waiting += fingers
        play()
    }

    private fun play() {
        while (!playing && waiting.isNotEmpty()) {
            val all = waiting.removeFirst()
            lock.notifyAll()
            void.retainAll(all.keys)
            val fingers = all - void
            val gesture = GestureDescription.Builder()
            val next = linkedMapOf<Int, Pair<StrokeDescription, Pair<Float, Float>>>()
            for ((id, last) in down) {
                val (stroke, from) = last
                val to = fingers[id]
                val piece = if (to == null) {
                    stroke.continueStroke(line(from, from), 0, 1, false)
                } else {
                    stroke.continueStroke(line(from, to), 0, MILLIS, true).also { next[id] = it to to }
                }
                gesture.addStroke(piece)
            }
            for ((id, at) in fingers - down.keys) {
                val piece = StrokeDescription(line(at, at), 2, MILLIS - 2, true)
                gesture.addStroke(piece)
                next[id] = piece to at
            }
            if (next.isEmpty() && down.isEmpty()) continue
            down = next
            playing = service.dispatchGesture(gesture.build(), this, null)
            if (!playing) lose()
        }
    }

    private fun line(from: Pair<Float, Float>, to: Pair<Float, Float>) = Path().apply {
        moveTo(from.first, from.second)
        if (to != from) lineTo(to.first, to.second)
    }

    private fun lose() {
        void += down.keys
        down = emptyMap()
    }

    override fun onCompleted(gesture: GestureDescription?) = synchronized(lock) {
        playing = false
        play()
    }

    /** By the owner's own finger, for example. */
    override fun onCancelled(gesture: GestureDescription?) = synchronized(lock) {
        playing = false
        lose()
        play()
    }

    private companion object {
        const val MILLIS = 16L
    }
}
