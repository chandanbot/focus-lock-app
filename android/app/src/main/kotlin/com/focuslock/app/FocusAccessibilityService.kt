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

class FocusAccessibilityService : AccessibilityService() {
    companion object {
        const val PREFS = "focus_lock_native"
        const val KEY_END_AT = "focus_end_at"
        const val KEY_PACKAGES = "focus_packages"
    }

    private var windowManager: WindowManager? = null
    private var blockerView: LinearLayout? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private var expiryTask: Runnable? = null

    override fun onServiceConnected() {
        super.onServiceConnected()
        windowManager = getSystemService(WINDOW_SERVICE) as WindowManager
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null || event.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) return
        val prefs = getSharedPreferences(PREFS, MODE_PRIVATE)
        val endAt = prefs.getLong(KEY_END_AT, 0L)
        if (endAt <= System.currentTimeMillis()) {
            prefs.edit().remove(KEY_END_AT).remove(KEY_PACKAGES).apply()
            hideBlocker()
            return
        }
        val raw = prefs.getString(KEY_PACKAGES, "[]") ?: "[]"
        val blocked = try {
            val json = JSONArray(raw)
            (0 until json.length()).map { json.getString(it) }.toSet()
        } catch (_: Exception) { emptySet() }
        val foregroundPackage = event.packageName?.toString() ?: return
        if (foregroundPackage == packageName) return
        if (foregroundPackage in blocked) showBlocker(endAt) else hideBlocker()
    }

    private fun showBlocker(endAt: Long) {
        expiryTask?.let { mainHandler.removeCallbacks(it) }
        val expiry = Runnable { hideBlocker() }
        expiryTask = expiry
        mainHandler.postDelayed(expiry, (endAt - System.currentTimeMillis()).coerceAtLeast(0L))
        if (blockerView != null) return
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(48, 48, 48, 48)
            setBackgroundColor(Color.rgb(11, 20, 36))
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
            text = "You chose to stay focused.\nThis app is paused until your focus session ends."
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
            WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT
        )
        params.gravity = Gravity.TOP or Gravity.START
        try {
            windowManager?.addView(root, params)
            blockerView = root
        } catch (_: Exception) { blockerView = null }
    }

    private fun hideBlocker() {
        expiryTask?.let { mainHandler.removeCallbacks(it) }
        expiryTask = null
        val view = blockerView ?: return
        try { windowManager?.removeView(view) } catch (_: Exception) {}
        blockerView = null
    }

    override fun onInterrupt() { hideBlocker() }

    override fun onDestroy() {
        hideBlocker()
        super.onDestroy()
    }
}
