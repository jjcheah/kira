package com.kiraapp.kira

import android.Manifest
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private val main = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kira/capture")
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "isEnabled" -> result.success(listenerEnabled())
                "isConnected" -> {
                    val hearing = PaymentNotificationListener.hearing(this)
                    if (hearing) CaptureCheck.clear(this)
                    result.success(hearing)
                }
                "reconnect" -> reconnect(result)
                "manufacturer" -> result.success(Build.MANUFACTURER ?: "")
                "openSettings" -> {
                    try {
                        startActivity(
                            Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
                                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        )
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("unavailable", e.message, null)
                    }
                }
                "openBackgroundSettings" -> result.success(openBackgroundSettings())
                "drain" -> result.success(CaptureStore.drain(this))
                else -> result.notImplemented()
            }
        }
        CaptureBridge.channel = channel
        CaptureCheck.schedule(this)
    }

    override fun onResume() {
        super.onResume()
        askForAlerts()
    }

    /**
     * Kira's background check can only warn about capture problems if it may post
     * notifications (Android 13 and later ask). Asked once, after capture is set up.
     */
    private fun askForAlerts() {
        if (Build.VERSION.SDK_INT < 33 || !listenerEnabled()) return
        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) return
        val prefs = getSharedPreferences("kira_listener", MODE_PRIVATE)
        if (prefs.getBoolean("askedAlerts", false)) return
        prefs.edit().putBoolean("askedAlerts", true).apply()
        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1)
    }

    override fun onDestroy() {
        CaptureBridge.channel = null
        super.onDestroy()
    }

    private fun listenerEnabled() = PaymentNotificationListener.accessGranted(this)

    /**
     * Asks Android to bind the listener again, then waits up to a few seconds
     * for it to connect. If a plain rebind is ignored, restarts the service.
     * A listener that is bound but deaf is caught up and restarted straight away.
     */
    private fun reconnect(result: MethodChannel.Result) {
        if (!listenerEnabled()) {
            result.success(false)
            return
        }
        if (PaymentNotificationListener.hearing(this)) {
            result.success(true)
            return
        }
        var restarted = false
        if (PaymentNotificationListener.connected) {
            PaymentNotificationListener.recover(this)
            restarted = true
        } else {
            PaymentNotificationListener.rebind(this)
        }
        var waited = 0
        val check = object : Runnable {
            override fun run() {
                if (PaymentNotificationListener.connected) {
                    result.success(true)
                    return
                }
                waited += STEP_MS
                if (!restarted && waited >= RESTART_AFTER_MS) {
                    restarted = true
                    PaymentNotificationListener.restart(this@MainActivity)
                }
                if (waited >= GIVE_UP_MS) {
                    result.success(false)
                    return
                }
                main.postDelayed(this, STEP_MS.toLong())
            }
        }
        main.postDelayed(check, STEP_MS.toLong())
    }

    /**
     * Opens the phone maker's page for letting apps run in the background,
     * falling back to Kira's app info page.
     */
    private fun openBackgroundSettings(): Boolean {
        val pages = listOf(
            // Honor: Settings → Apps → App launch.
            Intent().setComponent(
                ComponentName("com.hihonor.systemmanager", "com.hihonor.systemmanager.startupmgr.ui.StartupNormalAppListActivity")
            ),
            // Huawei: same page under the older package name.
            Intent().setComponent(
                ComponentName("com.huawei.systemmanager", "com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity")
            ),
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")),
        )
        for (page in pages) {
            try {
                startActivity(page.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return true
            } catch (_: Exception) {
            }
        }
        return false
    }

    companion object {
        private const val STEP_MS = 250
        private const val RESTART_AFTER_MS = 1500
        private const val GIVE_UP_MS = 4000
    }
}
