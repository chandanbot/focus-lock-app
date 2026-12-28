package com.focuslock.app

import android.content.Intent
import android.provider.Settings
import android.content.ComponentName
import android.content.Context
import android.content.pm.ApplicationInfo
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray

class MainActivity : FlutterActivity() {
    private val channelName = "focus_lock/native"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getInstalledApps" -> result.success(getLaunchableApps())
                    "openAccessibilitySettings" -> {
                        startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                        result.success(null)
                    }
                    "isAccessibilityEnabled" -> result.success(isFocusServiceEnabled())
                    "getActiveFocusSession" -> {
                        val prefs = getSharedPreferences(FocusAccessibilityService.PREFS, Context.MODE_PRIVATE)
                        val endAt = prefs.getLong(FocusAccessibilityService.KEY_END_AT, 0L)
                        if (endAt <= System.currentTimeMillis()) {
                            prefs.edit().remove(FocusAccessibilityService.KEY_END_AT)
                                .remove(FocusAccessibilityService.KEY_PACKAGES).apply()
                            result.success(null)
                        } else {
                            val raw = prefs.getString(FocusAccessibilityService.KEY_PACKAGES, "[]") ?: "[]"
                            val packages = try {
                                val json = JSONArray(raw)
                                (0 until json.length()).map { json.getString(it) }
                            } catch (_: Exception) { emptyList<String>() }
                            result.success(mapOf("endAtMillis" to endAt, "packages" to packages))
                        }
                    }
                    "startFocusLock" -> {
                        val seconds = call.argument<Int>("durationSeconds") ?: 0
                        val packages = call.argument<List<String>>("packages") ?: emptyList()
                        if (seconds <= 0 || packages.isEmpty()) {
                            result.error("INVALID_SESSION", "Duration and selected apps are required.", null)
                        } else {
                            getSharedPreferences(FocusAccessibilityService.PREFS, Context.MODE_PRIVATE)
                                .edit()
                                .putLong(FocusAccessibilityService.KEY_END_AT, System.currentTimeMillis() + seconds * 1000L)
                                .putString(FocusAccessibilityService.KEY_PACKAGES, JSONArray(packages).toString())
                                .apply()
                            result.success(true)
                        }
                    }
                    "stopFocusLock" -> {
                        getSharedPreferences(FocusAccessibilityService.PREFS, Context.MODE_PRIVATE)
                            .edit().remove(FocusAccessibilityService.KEY_END_AT)
                            .remove(FocusAccessibilityService.KEY_PACKAGES).apply()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun getLaunchableApps(): List<Map<String, String>> {
        val pm = packageManager
        val intent = Intent(Intent.ACTION_MAIN, null).addCategory(Intent.CATEGORY_LAUNCHER)
        return pm.queryIntentActivities(intent, 0)
            .mapNotNull { resolve ->
                val info = resolve.activityInfo.applicationInfo
                if (info.packageName == packageName) return@mapNotNull null
                mapOf(
                    "name" to resolve.loadLabel(pm).toString(),
                    "packageName" to info.packageName,
                    "icon" to ""
                )
            }
            .distinctBy { it["packageName"] }
            .sortedBy { it["name"]?.lowercase() }
    }

    private fun isFocusServiceEnabled(): Boolean {
        val expected = ComponentName(this, FocusAccessibilityService::class.java).flattenToString()
        val enabled = Settings.Secure.getString(contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES) ?: return false
        return enabled.split(':').any { it.equals(expected, ignoreCase = true) }
    }
}
