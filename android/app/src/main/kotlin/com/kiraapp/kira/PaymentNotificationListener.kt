package com.kiraapp.kira

import android.app.Notification
import android.content.Context
import android.content.pm.ApplicationInfo
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject

/**
 * Receives every notification posted on the phone once the person grants
 * "Notification access". Keeps only those that mention an amount in RM/MYR
 * and queues them for the Flutter side to read. Nothing leaves the phone.
 */
class PaymentNotificationListener : NotificationListenerService() {

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        if (sbn.packageName == packageName) return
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
        if (!AMOUNT.containsMatchIn("$title\n$body")) return

        val item = JSONObject()
            .put("package", sbn.packageName)
            // Same key = Android re-posting or updating the same notification.
            .put("key", sbn.key)
            .put("app", appLabel(sbn.packageName, ex))
            .put("title", title)
            .put("text", body)
            .put("postedAt", sbn.postTime)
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
        private val AMOUNT = Regex("(RM|MYR)\\s?\\d", RegexOption.IGNORE_CASE)
    }
}

/** A small queue in SharedPreferences, so captures survive until the app opens. */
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
