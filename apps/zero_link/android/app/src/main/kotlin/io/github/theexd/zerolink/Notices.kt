package io.github.theexd.zerolink

import android.app.Notification
import android.app.Notification.FLAG_FOREGROUND_SERVICE
import android.app.Notification.FLAG_GROUP_SUMMARY
import android.app.Notification.FLAG_ONLY_ALERT_ONCE
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.RemoteInput
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.provider.Telephony
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import androidx.annotation.Keep
import androidx.core.app.NotificationManagerCompat
import androidx.core.graphics.drawable.toBitmap
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import kotlin.concurrent.thread

private const val ICON_SIZE = 48
private const val MAX_TEXT = 4000

/** Only in the manifest of the builds that other devices can control, and off until its owner turns it on. */
class NoticeService : NotificationListenerService() {
    override fun onListenerConnected() = Notices.connected(this)

    override fun onListenerDisconnected() = Notices.connected(null)

    override fun onNotificationPosted(posted: StatusBarNotification) = Notices.onPosted(posted, true)

    override fun onNotificationRemoved(removed: StatusBarNotification) = Notices.onRemoved(removed)
}

/** Hands notifications to `rust/src/android.rs`, which calls it from any thread. The rest is on the main one. */
@Keep
object Notices {
    /** What its owner sees of an app. */
    private class App(val name: String, val icon: ByteArray)

    private val main = Handler(Looper.getMainLooper())
    private lateinit var context: Context

    @Volatile
    private var service: NoticeService? = null

    /** Whether a linked device reads them now. Otherwise nothing is handed out. */
    private var watched = false

    /** Keys of those that were handed out. */
    private val told = mutableSetOf<String>()
    private val apps = mutableMapOf<String, App>()

    /** Whether the owner lets linked devices see those of an app, by its package. */
    private val choices by lazy { context.getSharedPreferences("notices", Context.MODE_PRIVATE) }

    private external fun register()

    private external fun posted(
        key: String, app: String, title: String, text: String, time: Long, icon: ByteArray,
        canAnswer: Boolean, canDismiss: Boolean, alert: Boolean,
    )

    private external fun removed(key: String)

    fun attach(context: Context) {
        this.context = context
        register()
    }

    fun canRead() = context.packageName in NotificationManagerCompat.getEnabledListenerPackages(context)

    fun openSettings(from: Context) {
        val component = ComponentName(from, NoticeService::class.java).flattenToString()
        try {
            if (Build.VERSION.SDK_INT < 30) throw ActivityNotFoundException()
            from.startActivity(
                Intent(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS)
                    .putExtra(Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME, component)
            )
        } catch (_: ActivityNotFoundException) {
            from.startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
        }
    }

    /** Android redacts one-time codes for this app from version 15 on. Before, nothing tells them apart. */
    private fun codesApp() =
        if (Build.VERSION.SDK_INT < 35) Telephony.Sms.getDefaultSmsPackage(context) else null

    private fun isLetOut(name: String) = choices.getBoolean(name, name != codesApp())

    /** Every app that can be opened here, with its name and whether its notifications are let out. */
    fun list(result: MethodChannel.Result) = thread {
        val codes = codesApp()
        val packages = context.packageManager
        val opened = packages.queryIntentActivities(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER), 0)
            .map { it.activityInfo.applicationInfo }
            .distinctBy { it.packageName }
            .filter { it.packageName != context.packageName }
            .map {
                mapOf(
                    "id" to it.packageName,
                    "name" to it.loadLabel(packages).toString(),
                    "on" to isLetOut(it.packageName),
                    "codes" to (it.packageName == codes),
                )
            }
        main.post { result.success(opened) }
    }

    fun choose(name: String, on: Boolean) {
        choices.edit().putBoolean(name, on).apply()
        tellAll()
    }

    fun connected(service: NoticeService?) {
        this.service = service
        tellAll()
    }

    /** From Rust. It is told all that is there, then every change, until false. */
    fun watch(on: Boolean) {
        main.post {
            watched = on
            if (on && service == null && canRead()) {
                // Android leaves it out at times, for example after an update of this app.
                NotificationListenerService.requestRebind(ComponentName(context, NoticeService::class.java))
            }
            tellAll()
        }
    }

    private fun tellAll() {
        val there = try {
            service?.activeNotifications.takeIf { watched }.orEmpty()
        } catch (_: SecurityException) {
            // Turned off just now.
            emptyArray()
        }
        val keys = there.map { it.key }
        told.filter { it !in keys }.forEach(::forget)
        there.forEach { onPosted(it, false) }
    }

    private fun forget(key: String) {
        if (told.remove(key)) removed(key)
    }

    fun onRemoved(notification: StatusBarNotification) = forget(notification.key)

    fun onPosted(shown: StatusBarNotification, new: Boolean) {
        if (!watched) return
        val key = shown.key
        val ranking = NotificationListenerService.Ranking()
        val ranked = service?.currentRanking?.getRanking(key, ranking) == true
        val app = if (isPrivate(shown, ranking.takeIf { ranked })) null else app(shown.packageName)
        if (app == null) return forget(key)
        val notification = shown.notification
        val loud = ranked && ranking.importance >= NotificationManager.IMPORTANCE_DEFAULT &&
            ranking.matchesInterruptionFilter()
        val again = key in told && notification.flags and FLAG_ONLY_ALERT_ONCE != 0
        told += key
        val extras = notification.extras
        fun text(name: String) = extras.getCharSequence(name)?.take(MAX_TEXT)?.toString().orEmpty()
        val lines = extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES).orEmpty()
        posted(
            key,
            app.name,
            text(Notification.EXTRA_TITLE),
            text(Notification.EXTRA_BIG_TEXT).ifBlank { text(Notification.EXTRA_TEXT) }
                .ifBlank { lines.joinToString("\n").take(MAX_TEXT) },
            shown.postTime,
            app.icon,
            reply(notification) != null,
            shown.isClearable,
            new && loud && !again,
        )
    }

    /** What nobody but its owner should see, or what is not for reading. */
    private fun isPrivate(posted: StatusBarNotification, ranking: NotificationListenerService.Ranking?): Boolean {
        val notification = posted.notification
        val secret = Notification.VISIBILITY_SECRET
        return posted.packageName == context.packageName ||
            posted.isOngoing ||
            notification.flags and (FLAG_FOREGROUND_SERVICE or FLAG_GROUP_SUMMARY) != 0 ||
            notification.category == Notification.CATEGORY_TRANSPORT ||
            notification.extras.containsKey(Notification.EXTRA_MEDIA_SESSION) ||
            notification.visibility == secret ||
            Build.VERSION.SDK_INT >= 31 && ranking?.lockscreenVisibilityOverride == secret ||
            !isLetOut(posted.packageName)
    }

    /** Null for a part of the system, which its owner could not leave out in the list. */
    private fun app(name: String): App? = apps[name] ?: try {
        val packages = context.packageManager
        packages.getLaunchIntentForPackage(name)?.let {
            val info = packages.getApplicationInfo(name, 0)
            val icon = ByteArrayOutputStream()
            info.loadIcon(packages).toBitmap(ICON_SIZE, ICON_SIZE).compress(Bitmap.CompressFormat.PNG, 100, icon)
            App(info.loadLabel(packages).toString(), icon.toByteArray()).also { app -> apps[name] = app }
        }
    } catch (_: Exception) {
        // Gone already, or with a broken icon.
        null
    }

    /** The action that takes a typed answer, unless Android would ask for the owner's finger first. */
    private fun reply(notification: Notification) = notification.actions.orEmpty().firstOrNull { action ->
        action.remoteInputs.orEmpty().any { it.allowFreeFormInput } &&
            (Build.VERSION.SDK_INT < 31 || !action.isAuthenticationRequired && !action.actionIntent.isImmutable)
    }

    private fun find(key: String) = try {
        service?.getActiveNotifications(arrayOf(key))?.firstOrNull()
    } catch (_: SecurityException) {
        null
    }

    /** From Rust, which knows only the keys that it was told. */
    fun dismiss(key: String): Boolean {
        val posted = find(key)?.takeIf { it.isClearable } ?: return false
        service?.cancelNotification(posted.key)
        return true
    }

    /** From Rust. */
    fun answer(key: String, text: String): Boolean {
        val action = find(key)?.let { reply(it.notification) } ?: return false
        val inputs = action.remoteInputs
        val results = Bundle()
        inputs.filter { it.allowFreeFormInput }.forEach { results.putCharSequence(it.resultKey, text) }
        val intent = Intent().addFlags(Intent.FLAG_RECEIVER_FOREGROUND)
        RemoteInput.addResultsToIntent(inputs, intent, results)
        if (Build.VERSION.SDK_INT >= 28) RemoteInput.setResultsSource(intent, RemoteInput.SOURCE_FREE_FORM_INPUT)
        return try {
            action.actionIntent.send(context, 0, intent)
            true
        } catch (_: PendingIntent.CanceledException) {
            false
        }
    }
}
