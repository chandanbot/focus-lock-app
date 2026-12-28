package com.focuslock.app

import android.accessibilityservice.AccessibilityService
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.os.Handler
import android.os.Looper
import android.view.Gravity
import android.view.WindowManager
import android.view.accessibility.AccessibilityEvent
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import org.json.JSONArray

/**
 * Android app-blocking layer.
 *
 * This service watches foreground-window changes while a focus session is active.
 * When a selected package comes to the foreground, a full-screen accessibility
 * overlay is placed above it. The session deadline is stored by MainActivity, so
 * the deadline survives an app-process restart.
 */
class FocusAccessibilityService : AccessibilityService() {
    companion object {
        const val PREFS = "focus_lock_native"
        const val KEY_END_AT = "focus_end_at"
        const val KEY_PACKAGES = "focus_packages"
    }

    private var windowManager: WindowManager? = null
    private var blockerView: LinearLayout? = null
    private var blockedPackage: String? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private var expiryTask: Runnable? = null

    override fun onServiceConnected() {
        super.onServiceConnected()
        windowManager = getSystemService(WINDOW_SERVICE) as WindowManager
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return
        // Android may report either event when the foreground activity changes.
        if (event.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED &&
            event.eventType != AccessibilityEvent.TYPE_WINDOWS_CHANGED) return

        val foregroundPackage = event.packageName?.toString() ?: return
        // Let the user return to Focus Lock to pause or end the active session.
        if (foregroundPackage == packageName) {
            hideBlocker()
            return
        }

        val prefs = getSharedPreferences(PREFS, MODE_PRIVATE)
        val endAt = prefs.getLong(KEY_END_AT, 0L)
        if (endAt <= System.currentTimeMillis()) {
            clearExpiredSession(prefs)
            hideBlocker()
            return
        }

        val raw = prefs.getString(KEY_PACKAGES, "[]") ?: "[]"
        val blocked = try {
            val json = JSONArray(raw)
            (0 until json.length()).map { json.getString(it) }.toSet()
        } catch (_: Exception) {
            emptySet()
        }

        if (foregroundPackage in blocked) {
            showBlocker(endAt, foregroundPackage)
        } else {
            hideBlocker()
        }
    }

    private fun clearExpiredSession(prefs: android.content.SharedPreferences) {
        prefs.edit()
            .remove(KEY_END_AT)
            .remove(KEY_PACKAGES)
            .apply()
    }

    private fun showBlocker(endAt: Long, targetPackage: String) {
        // Always refresh the expiry callback, even if the overlay is already visible.
        expiryTask?.let { mainHandler.removeCallbacks(it) }
        val expiry = Runnable {
            val prefs = getSharedPreferences(PREFS, MODE_PRIVATE)
            if (prefs.getLong(KEY_END_AT, 0L) <= System.currentTimeMillis()) {
                clearExpiredSession(prefs)
            }
            hideBlocker()
        }
        expiryTask = expiry
        mainHandler.postDelayed(
            expiry,
            (endAt - System.currentTimeMillis()).coerceAtLeast(0L)
        )

        if (blockerView != null) {
            blockedPackage = targetPackage
            return
        }

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(48, 48, 48, 48)
            setBackgroundColor(Color.rgb(11, 20, 36))
            isClickable = true
            isFocusable = true
        }
        val title = TextView(this).apply {
            text = "FOCUS LOCK"
            textSize = 15f
            letterSpacing = .18f
            setTextColor(Color.rgb(160, 143, 255))
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
        }
        val message = TextView(this).apply {
            text = "You chose to stay focused.\\nThis app is paused until your focus session ends."
            textSize = 22f
            setTextColor(Color.WHITE)
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            setPadding(0, 28, 0, 28)
        }
        val home = Button(this).apply {
            text = "Back to home"
            setOnClickListener { performGlobalAction(GLOBAL_ACTION_HOME) }
        }
        root.addView(title)
        root.addView(message)
        root.addView(home)

        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
            WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            // Keep the blocking surface above the selected app while allowing
            // the user to interact with the explicit "Back to home" control.
            windowAnimations = 0
        }

        try {
            windowManager?.addView(root, params)
            blockerView = root
            blockedPackage = targetPackage
        } catch (_: Exception) {
            blockerView = null
            blockedPackage = null
        }
    }

    private fun hideBlocker() {
        expiryTask?.let { mainHandler.removeCallbacks(it) }
        expiryTask = null
        val view = blockerView
        blockerView = null
        blockedPackage = null
        if (view != null) {
            try {
                windowManager?.removeView(view)
            } catch (_: Exception) {
                // The system may already have removed the accessibility window.
            }
        }
    }

    override fun onInterrupt() {
        // Do not clear the persisted focus session on an accessibility interrupt.
        // A later foreground-window event can show the blocker again.
        hideBlocker()
    }

    override fun onDestroy() {
        hideBlocker()
        super.onDestroy()
    }
}
