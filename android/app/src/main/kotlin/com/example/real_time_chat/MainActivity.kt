package com.example.real_time_chat

import android.app.KeyguardManager
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Hosts the Flutter app, and makes it usable as an incoming-call screen.
 *
 * The call notification already sets a full-screen intent, which is what lets
 * Android launch this activity instead of showing a shade entry. But a plain
 * FlutterActivity launches *behind* the keyguard on a locked device and does
 * nothing to wake the display, so an incoming call on a sleeping phone would
 * fire the intent and still leave a black screen. These flags are what turn
 * that into a call screen the user actually sees.
 *
 * Set unconditionally rather than only while a call is ringing: they are inert
 * when the device is unlocked and awake, and gating them on call state would
 * mean reading that state before Flutter has started.
 */
class MainActivity : FlutterActivity() {
    private companion object {
        const val CHANNEL = "konvo/calls"
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        showOverLockScreen()
    }

    /**
     * Exposes Android 14's full-screen-intent permission to Dart.
     *
     * Declaring USE_FULL_SCREEN_INTENT in the manifest was enough until
     * Android 14 (API 34). From then on it is only auto-granted to apps whose
     * core function is calling or alarms; everything else is installed with it
     * denied and has to ask. A denied permission does not fail loudly - the
     * notification simply degrades to a shade entry, which is exactly the
     * reported symptom of a call never appearing on a locked phone.
     */
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "canUseFullScreenIntent" -> result.success(canUseFullScreenIntent())
                    "openFullScreenIntentSettings" -> {
                        openFullScreenIntentSettings()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun canUseFullScreenIntent(): Boolean {
        // Below API 34 the manifest declaration is sufficient.
        if (Build.VERSION.SDK_INT < 34) return true
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        return manager?.canUseFullScreenIntent() ?: false
    }

    private fun openFullScreenIntentSettings() {
        if (Build.VERSION.SDK_INT < 34) return
        try {
            startActivity(
                Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT)
                    .setData(Uri.parse("package:$packageName"))
            )
        } catch (e: Exception) {
            // Fall back to the app's notification settings if the OEM has no
            // such screen.
            startActivity(
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
            )
        }
    }

    private fun showOverLockScreen() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            // The modern API. The deprecated window flags below are ignored
            // from here on, so both paths are needed to cover older devices.
            setShowWhenLocked(true)
            setTurnScreenOn(true)

            // Only dismisses a swipe-style keyguard. A PIN, pattern or
            // biometric lock is deliberately never bypassed - the call UI
            // appears above it, and answering unlocks first. Android offers no
            // way around that, and should not.
            val keyguard = getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
            keyguard?.requestDismissKeyguard(this, null)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                    WindowManager.LayoutParams.FLAG_DISMISS_KEYGUARD
            )
        }

        // Keeps the screen up while the call UI is on it.
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }
}
