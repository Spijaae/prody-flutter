package com.prody.prody

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.os.Build
import android.os.Bundle

/**
 * The focus "island": one ongoing notification with a live countdown.
 *
 * On Android 16+ it is requested as a promoted Live Update, so the system shows it as a
 * status-bar chip, and OEM islands that read Live Updates (e.g. vivo Origin Island,
 * HyperOS island) can pick it up. On older versions it is a normal ongoing notification.
 */
object OngoingNotifier {
    /** What the island last showed, so island buttons can re-post it without Dart. */
    data class Last(val title: String = "Focus", val countTo: Long = 0L, val status: String = "focus", val progress: Int = 0, val sub: String? = null)

    @Volatile var last = Last()
        private set

    /** Focus time left when a pause/break started from the island (restored on resume). */
    @Volatile var frozenRemainingMs = 0L
        private set

    fun freeze(now: Long) {
        if (last.status == "focus") frozenRemainingMs = (last.countTo - now).coerceAtLeast(0L)
    }

    private const val CHANNEL = "prody_ongoing"
    private const val ID = 4242
    private const val NAVY = 0xFF1E3A8A.toInt()
    private const val BAR_BLUE = 0xFF5B8CFF.toInt()
    private const val BUTTER = 0xFFE9CF7A.toInt()

    // Values of Notification.EXTRA_REQUEST_PROMOTED_ONGOING / the short critical text extra.
    private const val EXTRA_REQUEST_PROMOTED_ONGOING = "android.requestPromotedOngoing"
    private const val EXTRA_SHORT_CRITICAL_TEXT = "android.shortCriticalText"

    /**
     * [status]: "focus", "overtime", "paused" or "break".
     * [countTo]: the moment the chronometer counts down to (session end, or break end).
     * [progress]: 0–100 of the planned session.
     */
    private fun show(c: Context, title: String, countTo: Long, status: String, progress: Int, line: String?, sub: String?, live: Boolean) {
        val nm = c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            // DEFAULT importance (silent): Live Updates are not promoted from LOW/MIN channels.
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL, "Focus in progress", NotificationManager.IMPORTANCE_DEFAULT).apply {
                    description = "Live countdown while a focus session runs"
                    setSound(null, null)
                    enableVibration(false)
                    setShowBadge(false)
                }
            )
        }
        val open = PendingIntent.getActivity(
            c, 0,
            Intent(c, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP).putExtra(MainActivity.EXTRA_ROUTE, "/session"),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val resting = status == "paused" || status == "break"
        // [line] / [sub] come from Dart (minutes left, end time, step, what's blocked);
        // these are fallbacks for older app builds.
        val text = line ?: when (status) {
            "paused" -> "Paused · Flux is waiting · apps unblocked"
            "break" -> "On a break · apps unblocked"
            "overtime" -> "Overtime · apps blocked"
            else -> "Focusing · apps blocked"
        }
        last = Last(title, countTo, status, progress, sub)
        if (status == "focus") frozenRemainingMs = (countTo - System.currentTimeMillis()).coerceAtLeast(0L)
        val b = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) Notification.Builder(c, CHANNEL) else @Suppress("DEPRECATION") Notification.Builder(c)
        b.setSmallIcon(R.drawable.ic_stat_flux)
            .setColor(NAVY)
            .setContentTitle(title)
            .setContentText(text)
            .setSubText(sub)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(open)
            .setCategory(Notification.CATEGORY_PROGRESS)
            .setVisibility(Notification.VISIBILITY_PUBLIC)

        // Island buttons: one or two, matching what the session can do right now.
        when (status) {
            "focus" -> {
                // No Pause here on purpose: pausing takes a long hold and a "Leave Flux now?"
                // check in the app (PRD 3.2). A one-tap Pause would skip both.
                b.addAction(action(c, IslandActionReceiver.BREAK5, "Break 5 min", 2))
            }
            // Overtime: no pause/break in the session rules; wrap up happens in the app.
            "paused" -> b.addAction(action(c, IslandActionReceiver.RESUME, "Resume", 3))
            "break" -> b.addAction(action(c, IslandActionReceiver.END_BREAK, "End break", 4))
        }

        val counting = status != "paused" && status != "overtime" && countTo > System.currentTimeMillis()
        if (counting && Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            b.setUsesChronometer(true).setChronometerCountDown(true).setWhen(countTo).setShowWhen(true)
        } else {
            b.setShowWhen(false)
        }

        if (live && Build.VERSION.SDK_INT >= 36) {
            // Live Update: progress bar in the shade, short text in the chip/island when not counting.
            // Bright blue reads on the black island and on the light shade; Flux rides the bar.
            val style = Notification.ProgressStyle()
                .setProgress(progress.coerceIn(0, 100))
                .setStyledByProgress(true)
                .setProgressSegments(listOf(Notification.ProgressStyle.Segment(100).setColor(if (resting) BUTTER else BAR_BLUE)))
            try {
                style.setProgressTrackerIcon(Icon.createWithResource(c, R.drawable.ic_progress_flux))
            } catch (e: Throwable) {
                // Optional decoration: keep the Live Update without it.
            }
            b.setStyle(style)
            // setRequestPromotedOngoing / setShortCriticalText only exist from Android 16 QPR
            // (API 36.1); some Android 16 builds (e.g. vivo, SDK 36.0) lack them and throw
            // NoSuchMethodError. The builder methods just write these extras, so set them
            // directly: works on every Android 16 build and is ignored where unsupported.
            val extras = Bundle().apply {
                putBoolean(EXTRA_REQUEST_PROMOTED_ONGOING, true)
                if (!counting) putString(EXTRA_SHORT_CRITICAL_TEXT, if (resting) (if (status == "break") "Break" else "Paused") else "Focus")
            }
            b.addExtras(extras)
        } else if (!resting && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            b.setProgress(100, progress.coerceIn(0, 100), false)
        }

        try {
            nm.notify(ID, b.build())
        } catch (e: SecurityException) {
            // POST_NOTIFICATIONS not granted: the session still runs, just without the island.
        }
    }

    /** Never let the indicator take the app down: on any failure, post a plain notification. */
    fun showSafely(c: Context, title: String, countTo: Long, status: String, progress: Int, line: String? = null, sub: String? = null) {
        try {
            show(c, title, countTo, status, progress, line, sub, live = true)
        } catch (e: Throwable) {
            CrashLog.write(c, "Live Update notification failed, using plain one", e)
            try {
                show(c, title, countTo, status, progress, line, sub, live = false)
            } catch (e2: Throwable) {
                CrashLog.write(c, "Plain notification failed", e2)
            }
        }
    }

    private fun action(c: Context, what: String, label: String, req: Int): Notification.Action {
        val pi = PendingIntent.getBroadcast(
            c, 100 + req,
            Intent(c, IslandActionReceiver::class.java).putExtra(IslandActionReceiver.EXTRA_ACTION, what),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        @Suppress("DEPRECATION")
        return Notification.Action.Builder(Icon.createWithResource(c, R.drawable.ic_stat_flux), label, pi).build()
    }

    fun cancel(c: Context) {
        (c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).cancel(ID)
    }
}
