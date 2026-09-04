package com.example.real_time_chat

import android.app.KeyguardManager
import android.content.Context
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity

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
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        showOverLockScreen()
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
