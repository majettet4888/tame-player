package com.tameplayer.tame_player

import android.accessibilityservice.AccessibilityService
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.view.KeyEvent
import android.view.accessibility.AccessibilityEvent

/**
 * Hold BACK in another app to come back to Tame. Off until you turn it on in the box's own settings.
 * It only looks at the BACK button: it can't read the screen, and it keeps nothing.
 */
class BackService : AccessibilityService() {
    private val timer = Handler(Looper.getMainLooper())
    private var held = false
    private val home = Runnable {
        held = true
        try {
            startActivity(Intent(this, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT))
        } catch (e: Exception) { }
    }

    override fun onKeyEvent(e: KeyEvent): Boolean {
        if (e.keyCode != KeyEvent.KEYCODE_BACK || MainActivity.inFront) return false
        if (e.action == KeyEvent.ACTION_DOWN && e.repeatCount == 0) {
            held = false
            timer.removeCallbacks(home)
            timer.postDelayed(home, 650)
        } else if (e.action == KeyEvent.ACTION_UP) {
            timer.removeCallbacks(home)
            val was = held
            held = false
            return was // a long press doesn't also go back inside that app; a short one works as always
        }
        return false
    }

    override fun onAccessibilityEvent(e: AccessibilityEvent?) {}
    override fun onInterrupt() {}
    override fun onDestroy() {
        timer.removeCallbacks(home)
        super.onDestroy()
    }
}
