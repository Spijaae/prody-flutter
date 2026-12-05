package com.prody.prody

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.AccessibilityServiceInfo
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityManager

/**
 * Watches which app comes to the front (window-state changes only; no window content is read)
 * and covers blocked apps with [ShieldActivity] while a focus session runs.
 */
class BlockerService : AccessibilityService() {

    private var lastShieldPkg: String? = null
    private var lastShieldAt = 0L

    private val handler = Handler(Looper.getMainLooper())
    private var lastForeground: String? = null
    private var wasBlocking = false

    /** Every 2 s: when blocking switches on (session start, end of pause/break/unblock), cover the app already open. */
    private val watch = object : Runnable {
        override fun run() {
            try {
                val now = BlockerState.isBlocking()
                if (now && !wasBlocking) recheck()
                wasBlocking = now
            } catch (e: Throwable) {
                CrashLog.write(this@BlockerService, "BlockerService watch failed", e)
            }
            handler.postDelayed(this, 2000)
        }
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        BlockerState.load(this)
        instance = this
        wasBlocking = BlockerState.isBlocking()
        handler.removeCallbacks(watch)
        handler.postDelayed(watch, 2000)
    }

    override fun onDestroy() {
        handler.removeCallbacks(watch)
        if (instance === this) instance = null
        super.onDestroy()
    }

    /** Shields the app in front right now, if it is blocked. */
    fun recheck() {
        val pkg = lastForeground ?: return
        lastShieldAt = 0L
        maybeShield(pkg)
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        try {
            handle(event)
        } catch (e: Throwable) {
            CrashLog.write(this, "BlockerService event failed", e)
        }
    }

    private var home: String? = null
    private var homeAt = 0L

    /** The default launcher is never blocked, whatever its category (vivo, Xiaomi, … use their own). */
    private fun homePackage(): String? {
        val now = System.currentTimeMillis()
        if (now - homeAt > 60_000) {
            homeAt = now
            home = try {
                packageManager.resolveActivity(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME), PackageManager.MATCH_DEFAULT_ONLY)
                    ?.activityInfo?.packageName
            } catch (e: Exception) {
                null
            }
        }
        return home
    }

    private fun handle(event: AccessibilityEvent?) {
        if (event?.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) return
        val pkg = event.packageName?.toString() ?: return
        // Keyboards and the notification shade fire events on top of the app; they don't change what's in front.
        if (pkg !in overlays && !pkg.contains("inputmethod")) lastForeground = pkg
        maybeShield(pkg)
    }

    private fun maybeShield(pkg: String) {
        if (pkg == packageName || pkg in neverBlock || pkg == homePackage()) return
        BlockerState.load(this)
        if (!BlockerState.isBlocking()) return
        if (!shouldBlock(pkg)) return

        val now = System.currentTimeMillis()
        // Avoid a relaunch loop while the shield is closing.
        if (pkg == lastShieldPkg && now - lastShieldAt < 800) return
        lastShieldPkg = pkg
        lastShieldAt = now

        val label = labelOf(this, pkg)
        startActivity(
            Intent(this, ShieldActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_NO_ANIMATION)
                .putExtra(ShieldActivity.EXTRA_PACKAGE, pkg)
                .putExtra(ShieldActivity.EXTRA_LABEL, label)
        )
        BlockerBridge.emitBlocked(this, pkg, label, now)
    }

    private fun shouldBlock(pkg: String): Boolean {
        if (pkg in BlockerState.packages) return true
        if (BlockerState.systemCategories.isEmpty() || Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        return try {
            val info = packageManager.getApplicationInfo(pkg, 0)
            info.category in BlockerState.systemCategories
        } catch (e: PackageManager.NameNotFoundException) {
            false
        }
    }

    override fun onInterrupt() {}

    companion object {
        /** The running service (same process as the app), or null when Android hasn't bound it. */
        @Volatile var instance: BlockerService? = null

        private val overlays = setOf("com.android.systemui")

        /** System surfaces that must never be covered, so the phone stays usable. */
        private val neverBlock = setOf(
            "com.android.systemui",
            "com.android.settings",
            "com.android.phone",
            "com.android.server.telecom",
            "com.google.android.dialer",
            "com.android.dialer",
            "com.android.emergency",
            "com.google.android.apps.safetyhub",
            "com.android.permissioncontroller",
            "com.google.android.permissioncontroller",
            "com.android.packageinstaller",
            "com.google.android.packageinstaller",
        )

        /**
         * "ready": switched on and actually running. "stopped": switched on in Settings but Android
         * isn't running it (it crashed, or the phone's battery manager stopped it): it must be
         * turned off and on again. "needsPermission": switched off.
         */
        fun status(c: Context): String {
            if (!isEnabled(c)) return "needsPermission"
            if (instance != null) return "ready"
            val am = c.getSystemService(Context.ACCESSIBILITY_SERVICE) as AccessibilityManager
            val me = ComponentName(c, BlockerService::class.java)
            val bound = am.getEnabledAccessibilityServiceList(AccessibilityServiceInfo.FEEDBACK_ALL_MASK)
                .any { ComponentName.unflattenFromString(it.id) == me }
            return if (bound) "ready" else "stopped"
        }

        /** Settings may store "pkg/.BlockerService" or "pkg/pkg.BlockerService": compare parsed names. */
        fun isEnabled(c: Context): Boolean {
            val me = ComponentName(c, BlockerService::class.java)
            val enabled = Settings.Secure.getString(c.contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES) ?: return false
            return enabled.split(':').any { ComponentName.unflattenFromString(it.trim()) == me }
        }

        fun labelOf(c: Context, pkg: String): String = try {
            val pm = c.packageManager
            pm.getApplicationLabel(pm.getApplicationInfo(pkg, 0)).toString()
        } catch (e: Exception) {
            pkg
        }
    }
}
