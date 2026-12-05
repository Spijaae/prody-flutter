package com.prody.prody

import android.accessibilityservice.AccessibilityService
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.provider.Settings
import android.view.accessibility.AccessibilityEvent

/**
 * Watches which app comes to the front (window-state changes only; no window content is read)
 * and covers blocked apps with [ShieldActivity] while a focus session runs.
 */
class BlockerService : AccessibilityService() {

    private var lastShieldPkg: String? = null
    private var lastShieldAt = 0L

    override fun onServiceConnected() {
        super.onServiceConnected()
        BlockerState.load(this)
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
