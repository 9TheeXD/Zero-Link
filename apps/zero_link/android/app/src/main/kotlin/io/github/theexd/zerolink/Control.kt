package io.github.theexd.zerolink

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.accessibilityservice.GestureDescription.StrokeDescription
import android.graphics.Path
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.KeyEvent
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.view.accessibility.AccessibilityNodeInfo.AccessibilityAction
import androidx.annotation.Keep
import java.lang.Character.offsetByCodePoints
import kotlin.math.floor

/** What `rust/src/android.rs` calls, from one thread at a time. False while the owner keeps the service off. */
@Keep
object Control {
    @Volatile
    var service: ControlService? = null

    private external fun register()

    fun attach() = register()

    private inline fun with(work: ControlService.() -> Unit): Boolean {
        val service = service ?: return false
        service.work()
        return true
    }

    fun moveBy(dx: Float, dy: Float) = with { moveBy(dx, dy) }

    /** From 0 to 1 across and down. */
    fun moveTo(x: Float, y: Float) = with { moveTo(x, y) }

    fun scroll(dx: Float, dy: Float) = with { scroll(dx, dy) }

    fun button(button: Int, down: Boolean) = with { button(button, down) }

    fun key(usage: Int, down: Boolean) = with { key(usage, down) }

    fun text(text: String) = with { type(text) }

    /** The id and the place, from 0 to 1, of every finger there is. */
    fun touch(fingers: FloatArray) = with { touch(fingers) }

    fun release() = with { release() }
}

/** Plays input of linked devices. Reads nothing but the text field that it types into. */
class ControlService : AccessibilityService() {
    private val main = Handler(Looper.getMainLooper())
    private val finger = Finger(this)
    private val hand = if (Build.VERSION.SDK_INT >= 26) Hand(this) else null
    private val lift = Runnable { endScroll() }

    /** Where the mouse would be, in pixels of the screen. */
    private var x = 0f
    private var y = 0f
    private var pressed = false
    private var scrolling: Pair<Float, Float>? = null
    private val modifiers = mutableSetOf<Int>()

    override fun onServiceConnected() {
        Control.service = this
    }

    override fun onDestroy() {
        if (Control.service == this) Control.service = null
        super.onDestroy()
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {}

    override fun onInterrupt() {}

    fun moveBy(dx: Float, dy: Float) = place(x + dx, y + dy)

    fun moveTo(across: Float, down: Float) {
        val screen = screenMetrics(this)
        place(across * screen.widthPixels, down * screen.heightPixels)
    }

    private fun place(newX: Float, newY: Float) {
        val screen = screenMetrics(this)
        x = newX.coerceIn(0f, screen.widthPixels - 1f)
        y = newY.coerceIn(0f, screen.heightPixels - 1f)
        if (pressed) finger.move(x, y)
    }

    /** In the order of `core_input::Button`. */
    fun button(button: Int, down: Boolean) {
        when (button) {
            0 -> if (down != pressed) {
                pressed = down
                endScroll()
                if (down) finger.down(x, y) else finger.up()
            }
            1, 3 -> if (down) performGlobalAction(GLOBAL_ACTION_BACK)
            2 -> if (down) performGlobalAction(GLOBAL_ACTION_HOME)
        }
    }

    /** By a finger that stays down until the scrolling pauses. */
    @Synchronized
    fun scroll(dx: Float, dy: Float) {
        if (pressed) return
        val screen = screenMetrics(this)
        val notch = 64 * screen.density
        fun Float.inside(side: Int) = this > 0 && this < side - 1
        var (atX, atY) = scrolling ?: (-1f to -1f)
        if (!atX.inside(screen.widthPixels) || !atY.inside(screen.heightPixels)) {
            endScroll()
            // Near an edge there would be no way to go.
            atX = x.coerceIn(screen.widthPixels * .25f, screen.widthPixels * .75f)
            atY = y.coerceIn(screen.heightPixels * .25f, screen.heightPixels * .75f)
            finger.down(atX, atY)
        }
        atX = (atX - dx * notch).coerceIn(0f, screen.widthPixels - 1f)
        atY = (atY - dy * notch).coerceIn(0f, screen.heightPixels - 1f)
        finger.move(atX, atY)
        scrolling = atX to atY
        main.removeCallbacks(lift)
        main.postDelayed(lift, 150)
    }

    @Synchronized
    private fun endScroll() {
        if (scrolling == null) return
        scrolling = null
        finger.up()
    }

    // shortcut: before Android 8 only the first finger counts, because no gesture goes on after its
    // first piece there; nothing to do until Android 7 is dropped.
    fun touch(fingers: FloatArray) {
        endScroll()
        val screen = screenMetrics(this)
        val places = fingers.toList().chunked(3).associate { (id, across, down) ->
            id.toInt() to Pair(
                floor((across * screen.widthPixels).coerceIn(0f, screen.widthPixels - 1f)),
                floor((down * screen.heightPixels).coerceIn(0f, screen.heightPixels - 1f)),
            )
        }
        if (Build.VERSION.SDK_INT >= 26) return hand!!.set(places)
        val (x, y) = places.values.firstOrNull() ?: return button(0, false)
        place(x, y)
        button(0, true)
    }

    fun release() {
        if (Build.VERSION.SDK_INT >= 26) hand?.set(emptyMap())
        endScroll()
        if (pressed) finger.up()
        pressed = false
        modifiers.clear()
    }

    /** By USB HID usage. The Windows key is Home, Alt+Tab is Recents and Escape is Back. */
    fun key(usage: Int, down: Boolean) {
        if (usage in 0xe0..0xe7) {
            if (down) modifiers += usage else modifiers -= usage
            if (down && (usage == 0xe3 || usage == 0xe7)) performGlobalAction(GLOBAL_ACTION_HOME)
            return
        }
        val alt = 0xe2 in modifiers || 0xe6 in modifiers
        when {
            usage == 0x29 -> if (down) performGlobalAction(GLOBAL_ACTION_BACK)
            usage == 0x2b && alt -> if (down) performGlobalAction(GLOBAL_ACTION_RECENTS)
            Build.VERSION.SDK_INT >= 33 -> press(usage, down)
            down -> editKey(usage)
        }
    }

    private fun press(usage: Int, down: Boolean) {
        val code = keyCode(usage) ?: return
        var meta = 0
        for (modifier in modifiers) {
            meta = meta or when (modifier) {
                0xe0, 0xe4 -> KeyEvent.META_CTRL_ON or KeyEvent.META_CTRL_LEFT_ON
                0xe1, 0xe5 -> KeyEvent.META_SHIFT_ON or KeyEvent.META_SHIFT_LEFT_ON
                0xe2, 0xe6 -> KeyEvent.META_ALT_ON or KeyEvent.META_ALT_LEFT_ON
                else -> 0
            }
        }
        val now = SystemClock.uptimeMillis()
        val action = if (down) KeyEvent.ACTION_DOWN else KeyEvent.ACTION_UP
        if (Build.VERSION.SDK_INT >= 33) {
            inputMethod?.currentInputConnection?.sendKeyEvent(KeyEvent(now, now, action, code, 0, meta))
        }
    }

    fun type(text: String) {
        if (Build.VERSION.SDK_INT >= 33) {
            inputMethod?.currentInputConnection?.commitText(text, 1, null)
        } else {
            edit { old, from, to -> old.replaceRange(from, to, text) to from + text.length }
        }
    }

    // shortcut: before Android 13 only these keys work, and passwords have to be tapped on the
    // phone's own keyboard; ship a keyboard of our own when someone needs more on such a phone.
    private fun editKey(usage: Int) {
        when (usage) {
            0x28 -> {
                val field = findFocus(AccessibilityNodeInfo.FOCUS_INPUT) ?: return
                if (Build.VERSION.SDK_INT >= 30 && !field.isMultiLine) {
                    field.performAction(AccessibilityAction.ACTION_IME_ENTER.id)
                } else if (field.isMultiLine) {
                    type("\n")
                }
            }
            0x2a -> edit { old, from, to ->
                val start = if (from == to && from > 0) offsetByCodePoints(old, from, -1) else from
                old.removeRange(start, to) to start
            }
            0x4c -> edit { old, from, to ->
                val end = if (from == to && to < old.length) offsetByCodePoints(old, to, 1) else to
                old.removeRange(from, end) to from
            }
        }
    }

    /** `change` gets the text and what is selected, and returns the new text and where the cursor goes. */
    private fun edit(change: (String, Int, Int) -> Pair<CharSequence, Int>) {
        val field = findFocus(AccessibilityNodeInfo.FOCUS_INPUT) ?: return
        // A password reads as dots, which would be written back.
        if (!field.isEditable || field.isPassword) return
        val isHint = Build.VERSION.SDK_INT >= 26 && field.isShowingHintText
        val old = if (isHint) "" else field.text?.toString().orEmpty()
        val ends = listOf(field.textSelectionStart, field.textSelectionEnd)
            .map { if (it in 0..old.length) it else old.length }
        val (text, cursor) = change(old, ends.min(), ends.max())
        val written = Bundle()
        written.putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, text)
        field.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, written)
        val placed = Bundle()
        placed.putInt(AccessibilityNodeInfo.ACTION_ARGUMENT_SELECTION_START_INT, cursor)
        placed.putInt(AccessibilityNodeInfo.ACTION_ARGUMENT_SELECTION_END_INT, cursor)
        field.performAction(AccessibilityNodeInfo.ACTION_SET_SELECTION, placed)
    }
}

private fun keyCode(usage: Int): Int? = when (usage) {
    in 0x04..0x1d -> KeyEvent.KEYCODE_A + usage - 0x04
    in 0x1e..0x26 -> KeyEvent.KEYCODE_1 + usage - 0x1e
    0x27 -> KeyEvent.KEYCODE_0
    0x28 -> KeyEvent.KEYCODE_ENTER
    0x2a -> KeyEvent.KEYCODE_DEL
    0x2b -> KeyEvent.KEYCODE_TAB
    0x2c -> KeyEvent.KEYCODE_SPACE
    0x2d -> KeyEvent.KEYCODE_MINUS
    0x2e -> KeyEvent.KEYCODE_EQUALS
    0x2f -> KeyEvent.KEYCODE_LEFT_BRACKET
    0x30 -> KeyEvent.KEYCODE_RIGHT_BRACKET
    0x31, 0x32 -> KeyEvent.KEYCODE_BACKSLASH
    0x33 -> KeyEvent.KEYCODE_SEMICOLON
    0x34 -> KeyEvent.KEYCODE_APOSTROPHE
    0x35 -> KeyEvent.KEYCODE_GRAVE
    0x36 -> KeyEvent.KEYCODE_COMMA
    0x37 -> KeyEvent.KEYCODE_PERIOD
    0x38 -> KeyEvent.KEYCODE_SLASH
    in 0x3a..0x45 -> KeyEvent.KEYCODE_F1 + usage - 0x3a
    0x4a -> KeyEvent.KEYCODE_MOVE_HOME
    0x4b -> KeyEvent.KEYCODE_PAGE_UP
    0x4c -> KeyEvent.KEYCODE_FORWARD_DEL
    0x4d -> KeyEvent.KEYCODE_MOVE_END
    0x4e -> KeyEvent.KEYCODE_PAGE_DOWN
    0x4f -> KeyEvent.KEYCODE_DPAD_RIGHT
    0x50 -> KeyEvent.KEYCODE_DPAD_LEFT
    0x51 -> KeyEvent.KEYCODE_DPAD_DOWN
    0x52 -> KeyEvent.KEYCODE_DPAD_UP
    0x58 -> KeyEvent.KEYCODE_ENTER
    else -> null
}

/**
 * One finger on the screen. Android plays one piece of a gesture at a time and drops it when the next
 * comes too early, so what happens meanwhile waits here and is played as the next piece.
 */
private class Finger(private val service: AccessibilityService) : AccessibilityService.GestureResultCallback() {
    private enum class Step { DOWN, MOVE, UP }

    private class Event(val step: Step, x: Float, y: Float) {
        // Whole pixels: Android refuses a next piece that starts a rounding error away from the last.
        val place = floor(x) to floor(y)
        val time = SystemClock.uptimeMillis()
    }

    private val lock = Object()
    private val waiting = ArrayDeque<Event>()
    private var playing = false

    /** The last piece, while the finger is down after it. */
    private var stroke: StrokeDescription? = null
    private var at = 0f to 0f

    /** From Android 8 a gesture can go on after its first piece. */
    private val live = Build.VERSION.SDK_INT >= 26

    fun down(x: Float, y: Float) = synchronized(lock) {
        // Faster than Android plays them, the sender has to wait.
        val patience = SystemClock.uptimeMillis() + 2000
        while (waiting.size >= MOST && SystemClock.uptimeMillis() < patience) lock.wait(100)
        add(Event(Step.DOWN, x, y))
    }

    fun move(x: Float, y: Float) = synchronized(lock) {
        if (waiting.lastOrNull()?.step == Step.MOVE && (live || waiting.size >= MOST)) waiting.removeLast()
        add(Event(Step.MOVE, x, y))
    }

    fun up() = synchronized(lock) { add(Event(Step.UP, 0f, 0f)) }

    private fun add(event: Event) {
        waiting += event
        play()
    }

    private fun play() {
        if (playing) return
        // The finger was taken away: what belonged to its gesture is void.
        while (stroke == null && waiting.isNotEmpty() && waiting.first().step != Step.DOWN) waiting.removeFirst()
        val up = waiting.indexOfFirst { it.step == Step.UP }
        if (waiting.isEmpty() || (!live && up < 0)) return
        val piece = List(if (up < 0) waiting.size else up + 1) { waiting.removeFirst() }
        lock.notifyAll()
        val places = piece.filter { it.step != Step.UP }.map { it.place }
        val before = stroke
        val path = Path()
        val start = if (before == null) places.first() else at
        path.moveTo(start.first, start.second)
        val moves = places.filter { it != start }
        moves.forEach { path.lineTo(it.first, it.second) }
        at = moves.lastOrNull() ?: start
        val lifts = up >= 0
        val millis = when {
            !live -> (piece.last().time - piece.first().time).coerceIn(TAP_MILLIS, 59_000)
            before == null && lifts -> TAP_MILLIS
            moves.isNotEmpty() -> 16
            else -> 1
        }
        val next = when {
            Build.VERSION.SDK_INT < 26 -> StrokeDescription(path, 0, millis)
            before == null -> StrokeDescription(path, 0, millis, !lifts)
            else -> before.continueStroke(path, 0, millis, !lifts)
        }
        stroke = next.takeIf { !lifts }
        val gesture = GestureDescription.Builder().addStroke(next).build()
        playing = service.dispatchGesture(gesture, this, null)
        if (!playing) stroke = null
    }

    override fun onCompleted(gesture: GestureDescription?) = synchronized(lock) {
        playing = false
        play()
    }

    /** By the owner's own finger, for example. */
    override fun onCancelled(gesture: GestureDescription?) = synchronized(lock) {
        playing = false
        stroke = null
        play()
    }

    private companion object {
        const val MOST = 64
        const val TAP_MILLIS = 40L
    }
}
