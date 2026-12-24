package io.github.theexd.zerolink

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.PowerManager

/** What `lib/background.dart` wants the notification to say. Without `stay` no link needs it. */
class Notice(
    val stay: Boolean = false,
    val title: String = "Zero Link",
    val text: String = "",
    val stopSharing: String = "",
    val disconnect: String = "",
    val channel: String = "Zero Link",
)

/** Files wait for an answer in the app, or no longer when `title` is null. */
fun tellOffer(context: Context, title: String?, text: String?, channelName: String) {
    val manager = context.getSystemService(NotificationManager::class.java)
    if (title == null) return manager.cancel(2)
    val builder = if (Build.VERSION.SDK_INT >= 26) {
        val channel = NotificationChannel("offers", channelName, NotificationManager.IMPORTANCE_HIGH)
        manager.createNotificationChannel(channel)
        Notification.Builder(context, channel.id)
    } else {
        // Without both it does not show above other apps.
        @Suppress("DEPRECATION")
        Notification.Builder(context)
            .setPriority(Notification.PRIORITY_HIGH)
            .setDefaults(Notification.DEFAULT_ALL)
    }
    val open = Intent(context, MainActivity::class.java)
    val notification = builder
        .setSmallIcon(R.drawable.ic_mark)
        .setContentTitle(title)
        .setContentText(text)
        .setContentIntent(PendingIntent.getActivity(context, 0, open, PendingIntent.FLAG_IMMUTABLE))
        .setAutoCancel(true)
        .build()
    manager.notify(2, notification)
}

/** Keeps the app awake while it is linked or this screen is shared. Used on the main thread only. */
class LinkService : Service() {
    private var types = -1
    private lateinit var wake: PowerManager.WakeLock
    private lateinit var wifi: WifiManager.WifiLock

    override fun onBind(intent: Intent?) = null

    // It lasts as long as the service, which ends by itself when the links are gone.
    @SuppressLint("WakelockTimeout")
    override fun onCreate() {
        super.onCreate()
        val power = getSystemService(PowerManager::class.java)
        wake = power.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "ZeroLink:link").apply { acquire() }
        val manager = applicationContext.getSystemService(WifiManager::class.java)
        // The one that replaces it does nothing while the screen is off.
        @Suppress("DEPRECATION")
        wifi = manager.createWifiLock(WifiManager.WIFI_MODE_FULL_HIGH_PERF, "ZeroLink:link").apply { acquire() }
        running = this
        starting = false
        show()
        // Android ends an app that stops a service before it got this far, so that had to wait.
        refresh(this)
    }

    override fun onDestroy() {
        running = null
        wake.release()
        wifi.release()
        super.onDestroy()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action != null) {
            ScreenShare.end(STOPPED)
            PhoneCamera.stopAll()
        }
        if (intent?.action == DISCONNECT) onDisconnect()
        return START_NOT_STICKY
    }

    /** Swiped away in the list of apps: its owner is done with it. */
    override fun onTaskRemoved(rootIntent: Intent?) {
        ScreenShare.end(STOPPED)
        PhoneCamera.stopAll()
        ScreenShare.unlink()
        tell(this, Notice())
    }

    private fun show() {
        val notification = notification()
        if (Build.VERSION.SDK_INT < 29) return startForeground(1, notification)
        val link = if (notice.stay) ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE else 0
        val share = if (sharing) ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION else 0
        // Before Android 11 any of them may use the camera.
        val camera = if (Build.VERSION.SDK_INT >= 30) cameraTypes else 0
        // Android checks again whether it is allowed when the types are told again.
        if (types == link or share or camera) {
            getSystemService(NotificationManager::class.java).notify(1, notification)
        } else {
            types = link or share or camera
            startForeground(1, notification, types)
        }
    }

    private fun notification(): Notification {
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            val channel = NotificationChannel("links", notice.channel, NotificationManager.IMPORTANCE_LOW)
            getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
            Notification.Builder(this, channel.id)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this).setPriority(Notification.PRIORITY_LOW)
        }
        if (Build.VERSION.SDK_INT >= 31) {
            builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        }
        val open = Intent(this, MainActivity::class.java)
        builder
            .setSmallIcon(R.drawable.ic_mark)
            .setContentTitle(notice.title)
            .setContentText(notice.text)
            .setContentIntent(PendingIntent.getActivity(this, 0, open, PendingIntent.FLAG_IMMUTABLE))
            .setOngoing(true)
        if (sharing || isCamera) button(builder, notice.stopSharing, STOP_SHARING)
        if (notice.stay) button(builder, notice.disconnect, DISCONNECT)
        return builder.build()
    }

    private fun button(builder: Notification.Builder, label: String, action: String) {
        val intent = Intent(this, LinkService::class.java).setAction(action)
        val pending = PendingIntent.getService(this, 0, intent, PendingIntent.FLAG_IMMUTABLE)
        @Suppress("DEPRECATION")
        builder.addAction(0, label, pending)
    }

    companion object {
        private const val STOP_SHARING = "stopSharing"
        private const val DISCONNECT = "disconnect"

        @SuppressLint("StaticFieldLeak") // Null again when it ends.
        private var running: LinkService? = null
        private var starting = false
        private var notice = Notice()
        private var sharing = false
        private var cameraTypes = 0

        /** The camera or the microphone runs. */
        val isCamera get() = cameraTypes != 0
        var onDisconnect = {}

        fun tell(context: Context, notice: Notice) {
            this.notice = notice
            try {
                refresh(context)
            } catch (_: IllegalStateException) {
                // From behind other apps Android starts none; there is no link to keep there then.
                starting = false
            }
        }

        /** Android wants a service that says so before the screen is recorded. */
        fun share(context: Context, on: Boolean) {
            sharing = on
            refresh(context)
        }

        /** Android lets both go on behind other apps only with a service that says so. */
        fun useCamera(context: Context, camera: Boolean, microphone: Boolean) {
            val before = cameraTypes
            cameraTypes = (if (camera) ServiceInfo.FOREGROUND_SERVICE_TYPE_CAMERA else 0) or
                (if (microphone) ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE else 0)
            if (cameraTypes == before) return
            try {
                refresh(context)
            } catch (e: Exception) {
                // Not allowed any more from behind other apps.
                cameraTypes = 0
                refresh(context)
                throw e
            }
        }

        private fun refresh(context: Context) {
            val service = running
            val intent = Intent(context, LinkService::class.java)
            when {
                starting -> return
                !notice.stay && !sharing && !isCamera -> {
                    if (service != null) context.stopService(intent)
                    return
                }
                service != null -> service.show()
                else -> {
                    starting = true
                    if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(intent) else context.startService(intent)
                    return
                }
            }
            if (sharing) ScreenShare.onForeground()
        }
    }
}
