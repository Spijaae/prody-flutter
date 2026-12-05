package com.prody.prody

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build

/** Ongoing "Focus · counting down" notification with a chronometer (Android stand-in for D3). */
object OngoingNotifier {
    private const val CHANNEL = "prody_ongoing"
    private const val ID = 4242

    fun show(c: Context, title: String, endsAt: Long, paused: Boolean) {
        val nm = c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL, "Focus in progress", NotificationManager.IMPORTANCE_LOW).apply {
                    description = "Shows time left while a focus session runs"
                    setShowBadge(false)
                }
            )
        }
        val open = PendingIntent.getActivity(
            c, 0,
            Intent(c, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP).putExtra(MainActivity.EXTRA_ROUTE, "/session"),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val b = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) Notification.Builder(c, CHANNEL) else @Suppress("DEPRECATION") Notification.Builder(c)
        b.setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(if (paused) "Paused · apps stay blocked" else "Focusing · apps blocked")
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(open)
            .setCategory(Notification.CATEGORY_PROGRESS)
        if (!paused && endsAt > System.currentTimeMillis() && Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            b.setUsesChronometer(true).setChronometerCountDown(true).setWhen(endsAt).setShowWhen(true)
        } else {
            b.setShowWhen(false)
        }
        try {
            nm.notify(ID, b.build())
        } catch (e: SecurityException) {
            // POST_NOTIFICATIONS not granted: the session still runs, just without the indicator.
        }
    }

    fun cancel(c: Context) {
        (c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).cancel(ID)
    }
}
