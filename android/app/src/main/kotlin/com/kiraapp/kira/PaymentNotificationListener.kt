package com.kiraapp.kira

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject

/**
 * Receives every notification posted on the phone once the person grants
 * "Notification access". Keeps only those that mention an amount in RM/MYR
 * and queues them for the Flutter side to read. From apps in [NOTE_APPS] it also
 * remembers recent notes with no amount, which say what a payment was for.
 * Nothing leaves the phone.
 */
class PaymentNotificationListener : NotificationListenerService() {

    override fun onListenerConnected() {
        connected = true
        connectedAt = System.currentTimeMillis()
        instance = this
        catchUp()
        CaptureCheck.clear(this)
        CaptureCheck.schedule(this)
    }

    /**
     * Android, or the phone maker's battery manager, dropped the listener.
     * It stays dropped until someone asks for it back, so ask straight away.
     */
    override fun onListenerDisconnected() {
        connected = false
        instance = null
        rebind(this)
    }

    override fun onDestroy() {
        connected = false
        instance = null
        super.onDestroy()
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        handle(sbn, late = false)
    }

    /**
     * Reads notifications still on the phone that came after the last one Kira heard:
     * ones posted while the listener was dropped, or while the phone kept it bound but
     * stopped passing anything on (Honor did this for two days in Dec 2026).
     */
    fun catchUp(): Int {
        val since = Heard.last(this)
        if (since == 0L) {
            // First connection: what is on the phone now is from before Kira listened.
            Heard.mark(this, System.currentTimeMillis())
            return 0
        }
        val missed = unheard(since)
        missed.forEach { handle(it, late = true) }
        return missed.size
    }

    /** Other apps' notifications on the phone now, posted after [since], oldest first. */
    fun unheard(since: Long): List<StatusBarNotification> {
        val now = System.currentTimeMillis()
        val active = try {
            activeNotifications
        } catch (_: Exception) {
            null
        } ?: return emptyList()
        return active
            .filter {
                it.packageName != packageName &&
                    it.postTime > since &&
                    now - it.postTime < CATCH_UP_LIMIT_MS &&
                    (it.notification?.flags ?: 0) and Notification.FLAG_GROUP_SUMMARY == 0
            }
            .sortedBy { it.postTime }
    }

    private fun handle(sbn: StatusBarNotification, late: Boolean) {
        if (sbn.packageName == packageName) return
        Heard.mark(this, sbn.postTime)
        val n = sbn.notification ?: return
        if (n.flags and Notification.FLAG_GROUP_SUMMARY != 0) return
        val ex = n.extras ?: return

        val title = ex.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty()
        val text = ex.getCharSequence(Notification.EXTRA_TEXT)?.toString().orEmpty()
        val big = ex.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString().orEmpty()
        val lines = ex.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)
            ?.joinToString("\n") { it.toString() }
            .orEmpty()
        val body = listOf(big.ifBlank { text }, lines).filter { it.isNotBlank() }.joinToString("\n")
        val channel = if (Build.VERSION.SDK_INT >= 26) n.channelId.orEmpty() else ""
        val notes = sbn.packageName in NOTE_APPS
        if (!AMOUNT.containsMatchIn("$title\n$body")) {
            if (notes) EarlierNotes.add(this, sbn.packageName, sbn.key, title, body, channel, sbn.postTime)
            return
        }

        val item = JSONObject()
            .put("package", sbn.packageName)
            // Same key = Android re-posting or updating the same notification.
            .put("key", sbn.key)
            .put("app", appLabel(sbn.packageName, ex))
            .put("title", title)
            .put("text", body)
            .put("postedAt", sbn.postTime)
        if (late) item.put("late", true)
        if (notes) item.put("earlier", EarlierNotes.recent(this, sbn.packageName, sbn.postTime))
        CaptureStore.add(this, item)
        CaptureBridge.notifyCaptured()
    }

    private fun appLabel(pkg: String, ex: android.os.Bundle): String {
        try {
            val info: ApplicationInfo? = if (Build.VERSION.SDK_INT >= 33) {
                ex.getParcelable("android.appInfo", ApplicationInfo::class.java)
            } else {
                @Suppress("DEPRECATION")
                ex.getParcelable("android.appInfo")
            }
            if (info != null) return packageManager.getApplicationLabel(info).toString()
        } catch (_: Exception) {
        }
        return try {
            packageManager.getApplicationLabel(packageManager.getApplicationInfo(pkg, 0)).toString()
        } catch (_: Exception) {
            pkg
        }
    }

    companion object {
        // Some apps put a non-breaking space between RM and the amount.
        private val AMOUNT = Regex("(RM|MYR)[\\s\\u00A0]?\\d", RegexOption.IGNORE_CASE)

        /** Apps whose payment wording is the same for different things (a GrabFood meal, a Grab ride). */
        val NOTE_APPS = setOf("com.grabtaxi.passenger")

        /**
         * True while Android is running this listener. It lives in the app's own
         * process, so after the phone drops the listener it reads false.
         */
        @Volatile
        var connected = false

        @Volatile
        private var connectedAt = 0L

        @Volatile
        var instance: PaymentNotificationListener? = null
            private set

        /** Only notifications from the last day are read late. */
        private const val CATCH_UP_LIMIT_MS = 24 * 60 * 60 * 1000L

        /** A notification this much newer than the last one heard means the listener is deaf. */
        private const val MISSED_AFTER_MS = 60 * 1000L

        /** Hearing nothing at all for this long is taken as deaf too. Restarting costs nothing. */
        private const val QUIET_LIMIT_MS = 6 * 60 * 60 * 1000L

        /**
         * True when the listener is connected and is really being passed notifications.
         * A phone can keep it bound while handing it nothing; then the phone shows
         * notifications Kira never heard, or Kira has heard nothing for hours.
         */
        fun hearing(context: Context): Boolean {
            val l = instance ?: return false
            if (!connected) return false
            val since = maxOf(Heard.last(context), connectedAt)
            if (System.currentTimeMillis() - since > QUIET_LIMIT_MS) return false
            return l.unheard(since + MISSED_AFTER_MS).isEmpty()
        }

        /**
         * Reads what is still on the phone, then makes Android bind the listener
         * fresh. Used when [hearing] says the bound listener is deaf.
         */
        fun recover(context: Context) {
            instance?.catchUp()
            connected = false
            restart(context)
        }

        fun component(context: Context) = ComponentName(context, PaymentNotificationListener::class.java)

        /** Whether the person has allowed Kira notification access in Android settings. */
        fun accessGranted(context: Context): Boolean {
            val enabled = Settings.Secure.getString(context.contentResolver, "enabled_notification_listeners") ?: return false
            val me = component(context)
            return enabled.split(":").any { ComponentName.unflattenFromString(it) == me }
        }

        fun rebind(context: Context) {
            try {
                NotificationListenerService.requestRebind(component(context))
            } catch (_: Exception) {
            }
        }

        /**
         * Last resort when Android ignores [rebind]: turning the service off and
         * on makes Android drop its stale record and bind it fresh.
         */
        fun restart(context: Context) {
            val pm = context.packageManager
            val c = component(context)
            try {
                pm.setComponentEnabledSetting(c, PackageManager.COMPONENT_ENABLED_STATE_DISABLED, PackageManager.DONT_KILL_APP)
                pm.setComponentEnabledSetting(c, PackageManager.COMPONENT_ENABLED_STATE_ENABLED, PackageManager.DONT_KILL_APP)
            } catch (_: Exception) {
            }
            rebind(context)
        }
    }
}

/** A small queue in SharedPreferences, so captures survive until the app opens. */
/**
 * The last few notes with no amount from each app in NOTE_APPS, such as "Your food is
 * on the way". A note updated in place (same key) replaces its older version.
 */
object EarlierNotes {
    private const val PREFS = "kira_notes"
    private const val KEEP = 10
    private const val MAX_AGE_MS = 3 * 60 * 60 * 1000L

    @Synchronized
    fun add(context: Context, pkg: String, key: String, title: String, text: String, channel: String, at: Long) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val kept = read(prefs.getString(pkg, "[]"))
            .filter { it.optString("key") != key && at - it.optLong("postedAt") <= MAX_AGE_MS }
            .toMutableList()
        kept.add(
            JSONObject()
                .put("key", key)
                .put("title", title.take(200))
                .put("text", text.take(300))
                .put("channel", channel)
                .put("postedAt", at)
        )
        val out = JSONArray()
        kept.takeLast(KEEP).forEach { out.put(it) }
        prefs.edit().putString(pkg, out.toString()).apply()
    }

    /** Notes from the 3 hours before [at], oldest first. */
    @Synchronized
    fun recent(context: Context, pkg: String, at: Long): JSONArray {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val out = JSONArray()
        read(prefs.getString(pkg, "[]")).filter { at - it.optLong("postedAt") <= MAX_AGE_MS }.forEach { out.put(it) }
        return out
    }

    private fun read(s: String?): List<JSONObject> = try {
        val arr = JSONArray(s ?: "[]")
        (0 until arr.length()).mapNotNull { arr.optJSONObject(it) }.sortedBy { it.optLong("postedAt") }
    } catch (_: Exception) {
        emptyList()
    }
}

/** When the listener last heard a notification from any other app. */
object Heard {
    private const val PREFS = "kira_listener"
    private const val KEY = "lastHeardAt"

    fun last(context: Context): Long =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getLong(KEY, 0L)

    @Synchronized
    fun mark(context: Context, at: Long) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        if (at > prefs.getLong(KEY, 0L)) prefs.edit().putLong(KEY, at).apply()
    }
}

object CaptureStore {
    private const val PREFS = "kira_capture"
    private const val KEY = "queue"
    private const val MAX = 200

    @Synchronized
    fun add(context: Context, item: JSONObject) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val arr = try {
            JSONArray(prefs.getString(KEY, "[]"))
        } catch (_: Exception) {
            JSONArray()
        }
        arr.put(item)
        val trimmed = JSONArray()
        val start = maxOf(0, arr.length() - MAX)
        for (i in start until arr.length()) trimmed.put(arr.get(i))
        prefs.edit().putString(KEY, trimmed.toString()).apply()
    }

    @Synchronized
    fun drain(context: Context): String {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val s = prefs.getString(KEY, "[]") ?: "[]"
        prefs.edit().putString(KEY, "[]").apply()
        return s
    }
}

/** Tells the Flutter side a capture arrived, when the app is open. */
object CaptureBridge {
    @Volatile
    var channel: MethodChannel? = null
    private val main = Handler(Looper.getMainLooper())

    fun notifyCaptured() {
        main.post {
            try {
                channel?.invokeMethod("captured", null)
            } catch (_: Exception) {
            }
        }
    }
}
