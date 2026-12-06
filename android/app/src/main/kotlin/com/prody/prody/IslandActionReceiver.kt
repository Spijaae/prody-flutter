package com.prody.prody

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Pause / Break / Resume / End break from the ongoing notification (Origin Island, Live Update).
 *
 * Works without opening Prody: blocking and the island change here at once; the tap is queued
 * with its time and the Dart session applies it (now if Prody is running, else on next launch),
 * then re-posts the island with the exact text.
 */
class IslandActionReceiver : BroadcastReceiver() {
    override fun onReceive(c: Context, intent: Intent) {
        val action = intent.getStringExtra(EXTRA_ACTION) ?: return
        val now = System.currentTimeMillis()
        try {
            BlockerState.load(c)
            val last = OngoingNotifier.last
            when (action) {
                PAUSE -> {
                    BlockerState.pausedUntil = now + PAUSE_CAP_MS
                    OngoingNotifier.freeze(now)
                    OngoingNotifier.showSafely(c, last.title, now, "paused", last.progress, "Paused · apps unblocked", last.sub)
                }
                BREAK5 -> {
                    val end = now + BREAK_MS
                    BlockerState.pausedUntil = end + 2000
                    OngoingNotifier.freeze(now)
                    OngoingNotifier.showSafely(c, last.title, end, "break", last.progress, "Break · back at ${hm(end)} · apps unblocked", last.sub)
                }
                RESUME, END_BREAK -> {
                    BlockerState.pausedUntil = 0L
                    val countTo = now + OngoingNotifier.frozenRemainingMs
                    OngoingNotifier.showSafely(c, last.title, countTo, "focus", last.progress, "Back to focus · ends ${hm(countTo)}", last.sub)
                }
                else -> return
            }
            BlockerState.save(c)
            BlockerService.instance?.recheck()
            enqueue(c, action, now)
            BlockerBridge.current?.pokeIslandAction()
        } catch (e: Throwable) {
            CrashLog.write(c, "Island action '$action' failed", e)
        }
    }

    companion object {
        const val EXTRA_ACTION = "action"
        const val PAUSE = "pause"
        const val RESUME = "resume"
        const val BREAK5 = "break5"
        const val END_BREAK = "endBreak"

        private const val PREFS = "prody_island"
        private const val KEY = "queue"

        // Same as Dart's _pauseUnblockCap and the island's 5-minute break.
        private const val PAUSE_CAP_MS = 3L * 60 * 60 * 1000
        private const val BREAK_MS = 5L * 60 * 1000

        private fun hm(ms: Long) = SimpleDateFormat("HH:mm", Locale.getDefault()).format(Date(ms))

        @Synchronized
        private fun enqueue(c: Context, action: String, at: Long) {
            val p = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val arr = try { JSONArray(p.getString(KEY, "[]")) } catch (e: Exception) { JSONArray() }
            arr.put(JSONObject().put("action", action).put("at", at))
            p.edit().putString(KEY, arr.toString()).apply()
        }

        /** Returns queued taps oldest first and clears the queue. */
        @Synchronized
        fun take(c: Context): List<Map<String, Any>> {
            val p = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val arr = try { JSONArray(p.getString(KEY, "[]")) } catch (e: Exception) { JSONArray() }
            p.edit().remove(KEY).apply()
            return (0 until arr.length()).map {
                val o = arr.getJSONObject(it)
                mapOf("action" to o.getString("action"), "at" to o.getLong("at"))
            }
        }
    }
}
