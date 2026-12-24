package io.github.theexd.zerolink

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.os.Build
import android.os.PersistableBundle
import android.os.SystemClock
import android.view.InputDevice
import android.view.InputEvent
import android.view.KeyCharacterMap
import android.view.KeyEvent
import android.view.MotionEvent

/** Real fingers and keys, which [Shell] hands to Android. */
class ShellHands(private val context: Context, private val shell: IShell) : Hands {
    /** Some phones refuse it until their owner allows it to the shell, too. */
    override var works = true
        private set

    /** Where the mouse would be, in pixels of the screen. */
    private var x = 0f
    private var y = 0f
    private var pressed = false
    private val modifiers = mutableSetOf<Int>()

    /** The keys that are down, and how often each was told so. */
    private val keys = mutableMapOf<Int, Int>()

    /** The fingers that are down, in the order of their numbers for Android. */
    private val fingers = linkedMapOf<Int, Finger>()
    private var downTime = 0L
    private var pasted = false

    private class Finger(val slot: Int, var x: Float, var y: Float)

    override fun moveBy(dx: Float, dy: Float) = place(x + dx, y + dy)

    override fun moveTo(across: Float, down: Float) {
        val screen = screenMetrics(context)
        place(across * screen.widthPixels, down * screen.heightPixels)
    }

    private fun place(newX: Float, newY: Float) {
        val screen = screenMetrics(context)
        x = newX.coerceIn(0f, screen.widthPixels - 1f)
        y = newY.coerceIn(0f, screen.heightPixels - 1f)
        if (pressed) set(mapOf(MOUSE to (x to y)))
    }

    /** In the order of `core_input::Button`. */
    override fun button(button: Int, down: Boolean) {
        when (button) {
            0 -> if (down != pressed) {
                pressed = down
                set(if (down) mapOf(MOUSE to (x to y)) else emptyMap())
            }
            1, 3 -> if (down) press(KeyEvent.KEYCODE_BACK)
            2 -> if (down) press(KeyEvent.KEYCODE_HOME)
        }
    }

    override fun scroll(dx: Float, dy: Float) {
        val now = SystemClock.uptimeMillis()
        val at = MotionEvent.PointerCoords().apply {
            x = this@ShellHands.x
            y = this@ShellHands.y
            setAxisValue(MotionEvent.AXIS_HSCROLL, dx)
            setAxisValue(MotionEvent.AXIS_VSCROLL, -dy)
        }
        val mouse = MotionEvent.PointerProperties().apply {
            // Android refuses the one it has at first.
            id = 0
            toolType = MotionEvent.TOOL_TYPE_MOUSE
        }
        send(
            MotionEvent.obtain(
                now, now, MotionEvent.ACTION_SCROLL, 1, arrayOf(mouse), arrayOf(at),
                metaState(modifiers), 0, 1f, 1f, 0, 0, InputDevice.SOURCE_MOUSE, 0,
            )
        )
    }

    override fun touch(fingers: FloatArray) {
        val screen = screenMetrics(context)
        set(fingers.toList().chunked(3).associate { (id, across, down) ->
            id.toInt() to Pair(
                (across * screen.widthPixels).coerceIn(0f, screen.widthPixels - 1f),
                (down * screen.heightPixels).coerceIn(0f, screen.heightPixels - 1f),
            )
        })
    }

    /** Every finger there is from now on. Android wants to hear of each that comes or goes by itself. */
    private fun set(wanted: Map<Int, Pair<Float, Float>>) {
        for (id in fingers.keys - wanted.keys) {
            tell(MotionEvent.ACTION_POINTER_UP, id)
            fingers -= id
        }
        var moved = false
        for ((id, finger) in fingers) {
            val (toX, toY) = wanted.getValue(id)
            if (finger.x == toX && finger.y == toY) continue
            finger.x = toX
            finger.y = toY
            moved = true
        }
        if (moved) tell(MotionEvent.ACTION_MOVE)
        for ((id, place) in wanted - fingers.keys) {
            if (fingers.isEmpty()) downTime = SystemClock.uptimeMillis()
            val used = fingers.values.map { it.slot }
            fingers[id] = Finger((0..used.size).first { it !in used }, place.first, place.second)
            tell(MotionEvent.ACTION_POINTER_DOWN, id)
        }
    }

    private fun tell(what: Int, id: Int? = null) {
        val action = when {
            id == null -> what
            fingers.size > 1 -> what or (fingers.keys.indexOf(id) shl MotionEvent.ACTION_POINTER_INDEX_SHIFT)
            what == MotionEvent.ACTION_POINTER_DOWN -> MotionEvent.ACTION_DOWN
            else -> MotionEvent.ACTION_UP
        }
        val properties = fingers.values.map {
            MotionEvent.PointerProperties().apply {
                this.id = it.slot
                toolType = MotionEvent.TOOL_TYPE_FINGER
            }
        }
        val places = fingers.values.map {
            MotionEvent.PointerCoords().apply {
                x = it.x
                y = it.y
                pressure = 1f
                size = 1f
            }
        }
        send(
            MotionEvent.obtain(
                downTime, SystemClock.uptimeMillis(), action, places.size, properties.toTypedArray(),
                places.toTypedArray(), 0, 0, 1f, 1f, 0, 0, InputDevice.SOURCE_TOUCHSCREEN, 0,
            )
        )
    }

    /** By USB HID usage. The Windows key is Home, Alt+Tab is Recents and Escape is Back, as in `ControlService`. */
    override fun key(usage: Int, down: Boolean) {
        val alt = 0xe2 in modifiers || 0xe6 in modifiers
        when {
            usage == 0xe3 || usage == 0xe7 -> if (down) press(KeyEvent.KEYCODE_HOME)
            usage == 0x29 -> if (down) press(KeyEvent.KEYCODE_BACK)
            usage == 0x2b && alt -> if (down) press(KeyEvent.KEYCODE_APP_SWITCH)
            else -> {
                if (usage in 0xe0..0xe7) if (down) modifiers += usage else modifiers -= usage
                hold(keyCode(usage) ?: return, down)
            }
        }
    }

    private fun hold(code: Int, down: Boolean) {
        val times = keys[code] ?: 0
        if (down) keys[code] = times + 1 else keys.remove(code) ?: return
        val action = if (down) KeyEvent.ACTION_DOWN else KeyEvent.ACTION_UP
        sendKey(action, code, if (down) times else 0)
    }

    private fun press(code: Int) {
        sendKey(KeyEvent.ACTION_DOWN, code)
        sendKey(KeyEvent.ACTION_UP, code)
    }

    private fun sendKey(
        action: Int,
        code: Int,
        repeat: Int = 0,
        meta: Int = metaState(modifiers),
        wait: Boolean = false,
    ) {
        val now = SystemClock.uptimeMillis()
        val keyboard = KeyCharacterMap.VIRTUAL_KEYBOARD
        send(KeyEvent(now, now, action, code, repeat, meta, keyboard, 0, 0, InputDevice.SOURCE_KEYBOARD), wait)
    }

    // shortcut: what no key types, such as Thai, goes through the clipboard and takes the place of what was
    // copied there; ship a keyboard of our own when that is in someone's way.
    override fun type(text: String) {
        val typed = KeyCharacterMap.load(KeyCharacterMap.VIRTUAL_KEYBOARD).getEvents(text.toCharArray())
        if (typed != null) return typed.forEach { send(it) }
        val clip = ClipData.newPlainText("", text)
        // It may be a password.
        clip.description.extras = PersistableBundle().apply { putBoolean("android.content.extra.IS_SENSITIVE", true) }
        clipboard.setPrimaryClip(clip)
        pasted = true
        // More apps know this than the key for pasting. The next text must not be there before this one was
        // read, so it waits.
        val ctrl = KeyEvent.META_CTRL_ON or KeyEvent.META_CTRL_LEFT_ON
        sendKey(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_CTRL_LEFT, meta = ctrl)
        sendKey(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_V, meta = ctrl, wait = true)
        sendKey(KeyEvent.ACTION_UP, KeyEvent.KEYCODE_V, meta = ctrl)
        sendKey(KeyEvent.ACTION_UP, KeyEvent.KEYCODE_CTRL_LEFT, meta = 0)
    }

    private val clipboard get() = context.getSystemService(ClipboardManager::class.java)

    override fun release() {
        set(emptyMap())
        pressed = false
        modifiers.clear()
        keys.keys.toList().forEach { hold(it, false) }
        if (pasted && Build.VERSION.SDK_INT >= 28) clipboard.clearPrimaryClip()
        pasted = false
    }

    private fun send(event: InputEvent, wait: Boolean = false) {
        works = runCatching { shell.inject(event, wait) }.getOrDefault(false)
    }

    private companion object {
        /** A finger that no viewer can have: theirs are bytes. */
        const val MOUSE = -1
    }
}
