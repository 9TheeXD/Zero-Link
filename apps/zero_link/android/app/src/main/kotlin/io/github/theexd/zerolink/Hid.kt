package io.github.theexd.zerolink

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothHidDevice
import android.bluetooth.BluetoothHidDeviceAppQosSettings
import android.bluetooth.BluetoothHidDeviceAppSdpSettings
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.annotation.Keep
import androidx.annotation.RequiresApi

/** `tell` in `rust/src/android.rs` knows these numbers. */
private const val WAITING = 0
private const val CONNECTED = 1
private const val OFF = 2
private const val REFUSED = 3
private const val UNSUPPORTED = 4
private const val OTHER = 5

/** How long a device that was here before gets to come back until new ones are looked for. */
private const val RETURN_MILLIS = 5_000L

/** In seconds, for a new device to find this one. */
private const val FINDABLE = 300

/** The bytes of the reports, by their numbers from 1. */
private val SIZES = intArrayOf(31, 2, 8, 2, 7)

/**
 * This device as a Bluetooth mouse, keyboard and touch screen. `rust/src/android.rs` calls it from
 * any thread, the rest is on the main one.
 */
@Keep
@SuppressLint("MissingPermission") // `begin` looks first.
object Hid {
    private val main = Handler(Looper.getMainLooper())
    private lateinit var context: Context
    private val adapter: BluetoothAdapter? get() = context.getSystemService(BluetoothManager::class.java)?.adapter
    private val remembered get() = context.getSharedPreferences("hid", Context.MODE_PRIVATE)

    /** What this device says it is, while it is wanted. */
    private var map: ByteArray? = null
    private var asking = false

    @Volatile
    private var hid: BluetoothHidDevice? = null

    @Volatile
    private var guest: BluetoothDevice? = null
    private val seek = Runnable { beFound() }

    private external fun register()

    private external fun tell(state: Int, text: String)

    fun attach(context: Context) {
        this.context = context
        register()
    }

    fun start(map: ByteArray) = onMain {
        this.map = map
        begin(mayAsk = true)
    }

    fun stop() = onMain { end() }

    /** On the thread of the sender, which waits while Android is busy: a lost report could leave a key down. */
    fun send(id: Int, data: ByteArray) {
        for (attempt in 0 until 20) {
            val guest = guest ?: return
            if (Build.VERSION.SDK_INT < 28 || hid?.sendReport(guest, id, data) != false) return
            Thread.sleep(5)
        }
    }

    fun onPermission() {
        if (asking) onMain { begin(mayAsk = false) }
    }

    private fun onMain(work: () -> Unit) {
        main.post {
            try {
                work()
            } catch (e: Exception) {
                fail(OTHER, e.toString())
            }
        }
    }

    private fun begin(mayAsk: Boolean) {
        asking = false
        val map = map ?: return
        val adapter = adapter
        if (Build.VERSION.SDK_INT < 28 || adapter == null) return fail(UNSUPPORTED)
        if (Build.VERSION.SDK_INT >= 31) {
            val needed = arrayOf(Manifest.permission.BLUETOOTH_CONNECT, Manifest.permission.BLUETOOTH_ADVERTISE)
            if (needed.any { context.checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }) {
                val activity = ScreenShare.visible
                if (!mayAsk || activity == null) return fail(REFUSED)
                asking = true
                return activity.requestPermissions(needed, 0)
            }
        }
        if (!adapter.isEnabled) return fail(OFF)
        // Some makers leave it out.
        if (!adapter.getProfileProxy(context, listener(map), BluetoothProfile.HID_DEVICE)) fail(UNSUPPORTED)
    }

    @RequiresApi(28)
    private fun listener(map: ByteArray) = object : BluetoothProfile.ServiceListener {
        override fun onServiceConnected(profile: Int, proxy: BluetoothProfile) {
            val hid = proxy as BluetoothHidDevice
            // No longer wanted, or by a newer one.
            if (this@Hid.map !== map) return adapter!!.closeProfileProxy(profile, proxy)
            this@Hid.hid = hid
            val about = BluetoothHidDeviceAppSdpSettings(
                "Zero Link", "Mouse, keyboard and touch", "Zero Link", BluetoothHidDevice.SUBCLASS1_COMBO, map,
            )
            // Without it, some phones drop reports.
            val speed = BluetoothHidDeviceAppQosSettings(
                BluetoothHidDeviceAppQosSettings.SERVICE_BEST_EFFORT, 6_000, 1_024, 10_000, 11_250, 11_250,
            )
            if (!hid.registerApp(about, null, speed, context.mainExecutor, Events(map))) fail(UNSUPPORTED)
        }

        override fun onServiceDisconnected(profile: Int) {
            if (this@Hid.map === map) fail(OFF)
        }
    }

    @RequiresApi(28)
    private class Events(private val map: ByteArray) : BluetoothHidDevice.Callback() {
        override fun onAppStatusChanged(plugged: BluetoothDevice?, registered: Boolean) {
            if (Hid.map !== map) return
            // Android ends it when another app does the same.
            if (registered) invite() else fail(OTHER, "Android ended it")
        }

        override fun onConnectionStateChanged(device: BluetoothDevice, state: Int) {
            if (Hid.map !== map) return
            if (state == BluetoothProfile.STATE_CONNECTED && guest == null) {
                main.removeCallbacks(seek)
                guest = device
                remembered.edit().putString("device", device.address).apply()
                tell(CONNECTED, device.name ?: "")
            } else if (state == BluetoothProfile.STATE_DISCONNECTED && device == guest) {
                guest = null
                invite()
            }
        }

        override fun onGetReport(device: BluetoothDevice, type: Byte, id: Byte, bufferSize: Int) {
            val size = SIZES.getOrNull(id - 1)
            if (size == null) {
                hid?.reportError(device, BluetoothHidDevice.ERROR_RSP_INVALID_RPT_ID)
            } else {
                hid?.replyReport(device, type, id, ByteArray(size))
            }
        }

        override fun onSetReport(device: BluetoothDevice, type: Byte, id: Byte, data: ByteArray) {
            hid?.reportError(device, BluetoothHidDevice.ERROR_RSP_SUCCESS)
        }
    }

    @RequiresApi(28)
    private fun invite() {
        val adapter = adapter ?: return
        tell(WAITING, adapter.name ?: "")
        val address = remembered.getString("device", null)
        val known = adapter.bondedDevices.find { it.address == address }
        if (known != null) hid?.connect(known)
        main.postDelayed(seek, if (known != null) RETURN_MILLIS else 0)
    }

    /** Android asks its owner. */
    private fun beFound() {
        val ask = Intent(BluetoothAdapter.ACTION_REQUEST_DISCOVERABLE)
        ScreenShare.visible?.startActivity(ask.putExtra(BluetoothAdapter.EXTRA_DISCOVERABLE_DURATION, FINDABLE))
    }

    private fun fail(why: Int, detail: String = "") {
        end()
        tell(why, detail)
    }

    private fun end() {
        main.removeCallbacks(seek)
        map = null
        asking = false
        guest = null
        val old = hid ?: return
        hid = null
        if (Build.VERSION.SDK_INT >= 28) old.unregisterApp()
        adapter?.closeProfileProxy(BluetoothProfile.HID_DEVICE, old)
    }
}
