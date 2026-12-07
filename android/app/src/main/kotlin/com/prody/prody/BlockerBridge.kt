package com.prody.prody

import android.app.AlarmManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** MethodChannel 'prody/blocker' + EventChannel 'prody/blocker/events' (see lib/platform/app_blocker.dart). */
class BlockerBridge(private val ctx: Context, messenger: BinaryMessenger) : MethodChannel.MethodCallHandler {

    val channel = MethodChannel(messenger, "prody/blocker")
    private val events = EventChannel(messenger, "prody/blocker/events")

    init {
        current = this
        channel.setMethodCallHandler(this)
        events.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
                eventSink = sink
                BlockerState.drainEvents(ctx).forEach { sink.success(it) }
            }

            override fun onCancel(arguments: Any?) {
                eventSink = null
            }
        })
        BlockerState.load(ctx)
    }

    /** Tells Dart to drain the island-tap queue (see IslandActionReceiver). */
    fun pokeIslandAction() {
        main.post {
            try {
                channel.invokeMethod("islandAction", null)
            } catch (e: Throwable) {
                // Engine gone: the queue is drained on next launch instead.
            }
        }
    }

    fun dispose() {
        if (current === this) current = null
        channel.setMethodCallHandler(null)
        events.setStreamHandler(null)
        eventSink = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "status" -> result.success(BlockerService.status(ctx))
                "requestPermission" -> {
                    if (BlockerService.status(ctx) == "ready") {
                        result.success(true)
                    } else {
                        openSettings(Settings.ACTION_ACCESSIBILITY_SETTINGS)
                        result.success(false)
                    }
                }
                "listApps" -> result.success(listApps())
                "startBlocking" -> {
                    BlockerState.active = true
                    BlockerState.sessionName = call.argument<String>("sessionName") ?: "Focus"
                    BlockerState.note = call.argument<String>("note")
                    BlockerState.startedAt = call.long("startedAt") ?: System.currentTimeMillis()
                    BlockerState.endsAt = call.long("endsAt") ?: 0L
                    BlockerState.pausedUntil = 0L
                    BlockerState.packages = (call.argument<List<String>>("packages") ?: emptyList()).toSet()
                    BlockerState.systemCategories = (call.argument<List<Int>>("systemCategories") ?: emptyList()).toSet()
                    BlockerState.categoryTitles = call.argument<Map<String, String>>("categoryTitles") ?: emptyMap()
                    BlockerState.save(ctx)
                    BlockerService.instance?.recheck()
                    result.success(null)
                }
                "pauseBlocking" -> {
                    BlockerState.pausedUntil = call.long("untilMs") ?: 0L
                    BlockerState.save(ctx)
                    result.success(null)
                }
                "resumeBlocking" -> {
                    BlockerState.pausedUntil = 0L
                    BlockerState.save(ctx)
                    BlockerService.instance?.recheck()
                    result.success(null)
                }
                "stopBlocking" -> {
                    BlockerState.active = false
                    BlockerState.pausedUntil = 0L
                    BlockerState.save(ctx)
                    OngoingNotifier.cancel(ctx)
                    result.success(null)
                }
                "takeIslandActions" -> result.success(IslandActionReceiver.take(ctx))
                "updateOngoing" -> {
                    val endsAt = call.long("endsAt") ?: 0L
                    if (BlockerState.active && endsAt > 0) {
                        BlockerState.endsAt = endsAt
                        BlockerState.save(ctx)
                    }
                    OngoingNotifier.showSafely(
                        ctx,
                        call.argument<String>("title") ?: "Focus",
                        call.long("countTo") ?: endsAt,
                        call.argument<String>("status") ?: "focus",
                        call.argument<Int>("progress") ?: 0,
                        call.argument<String>("line"),
                        call.argument<String>("sub"),
                    )
                    result.success(null)
                }
                "openSetting" -> {
                    when (call.argument<String>("which")) {
                        "exactAlarm" -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
                            if (!am.canScheduleExactAlarms()) {
                                openSettings(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:${ctx.packageName}"))
                            }
                        }
                        "battery" -> openSettings(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                        // The system's own "Let Prody run in the background?" dialog.
                        "batteryAsk" -> openSettings(
                            Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                            Uri.parse("package:${ctx.packageName}"),
                        )
                        "notifications" -> {
                            val i = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                                .putExtra(Settings.EXTRA_APP_PACKAGE, ctx.packageName)
                                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            try {
                                ctx.startActivity(i)
                            } catch (e: Exception) {
                                openSettings(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${ctx.packageName}"))
                            }
                        }
                        "appInfo" -> openSettings(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${ctx.packageName}"))
                        else -> openSettings(Settings.ACTION_ACCESSIBILITY_SETTINGS)
                    }
                    result.success(null)
                }
                "ignoringBattery" -> {
                    val pm = ctx.getSystemService(Context.POWER_SERVICE) as PowerManager
                    result.success(pm.isIgnoringBatteryOptimizations(ctx.packageName))
                }
                "crashLog" -> result.success(CrashLog.read(ctx))
                "clearCrashLog" -> {
                    CrashLog.clear(ctx)
                    result.success(null)
                }
                "logError" -> {
                    CrashLog.write(ctx, "Dart error", null, call.argument<String>("text"))
                    result.success(null)
                }
                "takePendingRoute" -> {
                    result.success(pendingRoute)
                    pendingRoute = null
                }
                else -> result.notImplemented()
            }
        } catch (e: Throwable) {
            // Throwable, not Exception: an Error here (e.g. a missing OS method) must not kill the app.
            CrashLog.write(ctx, "Bridge ${call.method} failed", e)
            result.error("blocker", e.message ?: e.javaClass.simpleName, null)
        }
    }

    private fun MethodCall.long(key: String): Long? = (argument<Any>(key) as? Number)?.toLong()

    private fun openSettings(action: String, data: Uri? = null) {
        val i = Intent(action).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (data != null) i.data = data
        try {
            ctx.startActivity(i)
        } catch (e: Exception) {
            ctx.startActivity(Intent(Settings.ACTION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    }

    /** Launchable apps only (no QUERY_ALL_PACKAGES needed: see <queries> in the manifest). */
    private fun listApps(): List<Map<String, Any?>> {
        val pm = ctx.packageManager
        val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        val infos = if (Build.VERSION.SDK_INT >= 33) {
            pm.queryIntentActivities(launcher, PackageManager.ResolveInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION") pm.queryIntentActivities(launcher, 0)
        }
        return infos
            .map { it.activityInfo.applicationInfo }
            .distinctBy { it.packageName }
            .filter { it.packageName != ctx.packageName }
            .map { ai ->
                val cat = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    android.content.pm.ApplicationInfo.getCategoryTitle(ctx, ai.category)?.toString()
                } else null
                mapOf("package" to ai.packageName, "label" to pm.getApplicationLabel(ai).toString(), "category" to cat)
            }
    }

    companion object {
        @Volatile var current: BlockerBridge? = null

        @Volatile private var eventSink: EventChannel.EventSink? = null
        @Volatile var pendingRoute: String? = null
        private val main = Handler(Looper.getMainLooper())

        /** Called by the AccessibilityService; delivered live, or queued until Flutter listens. */
        fun emitBlocked(c: Context, pkg: String, label: String, at: Long) {
            val sink = eventSink
            if (sink == null) {
                BlockerState.queueEvent(c, pkg, label, at)
                return
            }
            main.post { sink.success(mapOf("package" to pkg, "label" to label, "at" to at)) }
        }
    }
}
