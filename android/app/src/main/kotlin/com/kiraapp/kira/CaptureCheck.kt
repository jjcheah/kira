package com.kiraapp.kira

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.app.Notification

/**
 * Every few hours, even when Kira is closed: is the listener still hearing notifications?
 * If not, it is reconnected, and only when that fails does Kira post its own alert.
 * The phone may hold this job back too (Honor's battery manager does for apps it may
 * not launch), so the same check still runs whenever the app opens.
 */
class CaptureCheckJob : JobService() {
    override fun onStartJob(params: JobParameters): Boolean {
        Thread {
            try {
                CaptureCheck.run(applicationContext)
            } finally {
                jobFinished(params, false)
            }
        }.start()
        return true
    }

    /** Stopped early by Android: try again later. */
    override fun onStopJob(params: JobParameters) = true
}

object CaptureCheck {
    private const val JOB_ID = 4711
    private const val EVERY_MS = 3 * 60 * 60 * 1000L
    private const val FLEX_MS = 60 * 60 * 1000L
    private const val CHANNEL = "kira_status"
    private const val ALERT_ID = 1
    private const val PREFS = "kira_listener"
    private const val WARNED_OFF = "warnedOff"
    private const val STEP_MS = 250L
    private const val RESTART_AFTER_MS = 3_000L
    private const val GIVE_UP_MS = 10_000L

    fun schedule(context: Context) {
        val js = context.getSystemService(JobScheduler::class.java) ?: return
        if (js.getPendingJob(JOB_ID) != null) return
        val job = JobInfo.Builder(JOB_ID, ComponentName(context, CaptureCheckJob::class.java))
            .setPeriodic(EVERY_MS, FLEX_MS)
            .setPersisted(true)
            .build()
        try {
            js.schedule(job)
        } catch (_: Exception) {
        }
    }

    /** The check itself. Blocks for up to [GIVE_UP_MS]; not for the main thread. */
    fun run(context: Context) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        if (!PaymentNotificationListener.accessGranted(context)) {
            // Once each time access goes off, not every few hours: the person may have chosen it.
            if (!prefs.getBoolean(WARNED_OFF, false)) {
                alert(context, off = true)
                prefs.edit().putBoolean(WARNED_OFF, true).apply()
            }
            return
        }
        prefs.edit().putBoolean(WARNED_OFF, false).apply()
        if (PaymentNotificationListener.hearing(context)) {
            clear(context)
            return
        }

        var restarted = false
        if (PaymentNotificationListener.connected) {
            PaymentNotificationListener.recover(context)
            restarted = true
        } else {
            PaymentNotificationListener.rebind(context)
        }
        var waited = 0L
        while (!PaymentNotificationListener.connected && waited < GIVE_UP_MS) {
            Thread.sleep(STEP_MS)
            waited += STEP_MS
            if (!restarted && waited >= RESTART_AFTER_MS) {
                restarted = true
                PaymentNotificationListener.restart(context)
            }
        }
        if (PaymentNotificationListener.connected) clear(context) else alert(context, off = false)
    }

    fun clear(context: Context) {
        try {
            context.getSystemService(NotificationManager::class.java)?.cancel(ALERT_ID)
        } catch (_: Exception) {
        }
    }

    private fun alert(context: Context, off: Boolean) {
        if (Build.VERSION.SDK_INT >= 33 &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) return
        val nm = context.getSystemService(NotificationManager::class.java) ?: return
        if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL, "Capture problems", NotificationManager.IMPORTANCE_DEFAULT).apply {
                    description = "When Kira can't read payment notifications"
                }
            )
        }
        val open = PendingIntent.getActivity(
            context,
            0,
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val title = if (off) "Automatic capture is off" else "Kira stopped receiving notifications"
        val text = if (off) {
            "Kira can't read payment notifications. Tap to turn it back on."
        } else {
            "Payments aren't being recorded. Tap to fix it."
        }
        @Suppress("DEPRECATION")
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, CHANNEL) else Notification.Builder(context)
        val n = builder
            .setSmallIcon(R.drawable.ic_stat_kira)
            .setContentTitle(title)
            .setContentText(text)
            .setContentIntent(open)
            .setAutoCancel(true)
            .build()
        try {
            nm.notify(ALERT_ID, n)
        } catch (_: Exception) {
        }
    }
}
