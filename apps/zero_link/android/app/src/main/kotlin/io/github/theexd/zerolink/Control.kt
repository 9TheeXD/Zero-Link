package io.github.theexd.zerolink

import android.view.KeyEvent
import androidx.annotation.Keep

/** Plays the input of linked devices. */
interface Hands {
    /** Whether Android took the last of it. */
    val works get() = true

    fun moveBy(dx: Float, dy: Float)

    /** From 0 to 1 across and down. */
    fun moveTo(across: Float, down: Float)
    fun scroll(dx: Float, dy: Float)
    fun button(button: Int, down: Boolean)
    fun key(usage: Int, down: Boolean)
    fun type(text: String)

    /** The id and the place, from 0 to 1, of every finger there is. */
    fun touch(fingers: FloatArray)
    fun release()
}

/** What `rust/src/android.rs` calls, from one thread at a time. False while the owner has not allowed it. */
@Keep
object Control {
    /** Only the APK that is installed with adb has one. */
    @Volatile
    var service: Hands? = null

    private external fun register()

    fun attach() = register()

    fun ready() = service != null || ShellAccess.state() == "ready"

    fun begin() {
        if (service == null) ShellAccess.begin()
    }

    fun end() = ShellAccess.end()

    private inline fun with(work: Hands.() -> Unit): Boolean {
        val hands = service ?: ShellAccess.hands() ?: return false
        hands.work()
        return hands.works
    }

    fun moveBy(dx: Float, dy: Float) = with { moveBy(dx, dy) }

    fun moveTo(x: Float, y: Float) = with { moveTo(x, y) }

    fun scroll(dx: Float, dy: Float) = with { scroll(dx, dy) }

    fun button(button: Int, down: Boolean) = with { button(button, down) }

    fun key(usage: Int, down: Boolean) = with { key(usage, down) }

    fun text(text: String) = with { type(text) }

    fun touch(fingers: FloatArray) = with { touch(fingers) }

    /** Never starts anything, as it may be the end. */
    fun release(): Boolean {
        service?.release()
        ShellAccess.current()?.release()
        return true
    }
}

/** Of the modifiers that are down, by USB HID usage. */
fun metaState(modifiers: Set<Int>) = modifiers.fold(0) { meta, modifier ->
    meta or when (modifier) {
        0xe0, 0xe4 -> KeyEvent.META_CTRL_ON or KeyEvent.META_CTRL_LEFT_ON
        0xe1, 0xe5 -> KeyEvent.META_SHIFT_ON or KeyEvent.META_SHIFT_LEFT_ON
        0xe2, 0xe6 -> KeyEvent.META_ALT_ON or KeyEvent.META_ALT_LEFT_ON
        else -> 0
    }
}

/** By USB HID usage. */
fun keyCode(usage: Int): Int? = when (usage) {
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
    0xe0 -> KeyEvent.KEYCODE_CTRL_LEFT
    0xe1 -> KeyEvent.KEYCODE_SHIFT_LEFT
    0xe2 -> KeyEvent.KEYCODE_ALT_LEFT
    0xe4 -> KeyEvent.KEYCODE_CTRL_RIGHT
    0xe5 -> KeyEvent.KEYCODE_SHIFT_RIGHT
    0xe6 -> KeyEvent.KEYCODE_ALT_RIGHT
    else -> null
}
