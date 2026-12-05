package com.prody.prody

import android.content.Context
import android.content.SharedPreferences
import org.json.JSONArray
import org.json.JSONObject

/**
 * What to block right now. Persisted so blocking survives the app process being killed;
 * the AccessibilityService reads it on every window change.
 */
object BlockerState {
    private const val PREFS = "prody_blocker"

    // Overtime is capped at 60 min (PRD 3.3). If Prody dies mid-session, blocking still ends.
    private const val SAFETY_AFTER_END_MS = 65L * 60 * 1000

    @Volatile var active = false
    @Volatile var sessionName = ""
    @Volatile var note: String? = null
    @Volatile var startedAt = 0L
    @Volatile var endsAt = 0L
    @Volatile var pausedUntil = 0L
    @Volatile var packages: Set<String> = emptySet()
    @Volatile var systemCategories: Set<Int> = emptySet()
    @Volatile var categoryTitles: Map<String, String> = emptyMap()
    private var loaded = false

    private fun prefs(c: Context): SharedPreferences = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    @Synchronized
    fun load(c: Context) {
        if (loaded) return
        loaded = true
        val p = prefs(c)
        active = p.getBoolean("active", false)
        sessionName = p.getString("sessionName", "") ?: ""
        note = p.getString("note", null)
        startedAt = p.getLong("startedAt", 0)
        endsAt = p.getLong("endsAt", 0)
        pausedUntil = p.getLong("pausedUntil", 0)
        packages = p.getStringSet("packages", emptySet())?.toSet() ?: emptySet()
        systemCategories = (p.getString("systemCategories", "") ?: "").split(',').mapNotNull { it.toIntOrNull() }.toSet()
        categoryTitles = try {
            val o = JSONObject(p.getString("categoryTitles", "{}") ?: "{}")
            o.keys().asSequence().associateWith { o.getString(it) }
        } catch (e: Exception) {
            emptyMap()
        }
    }

    @Synchronized
    fun save(c: Context) {
        prefs(c).edit()
            .putBoolean("active", active)
            .putString("sessionName", sessionName)
            .putString("note", note)
            .putLong("startedAt", startedAt)
            .putLong("endsAt", endsAt)
            .putLong("pausedUntil", pausedUntil)
            .putStringSet("packages", packages)
            .putString("systemCategories", systemCategories.joinToString(","))
            .putString("categoryTitles", JSONObject(categoryTitles).toString())
            .apply()
    }

    /** True when [pkg] must be covered by the shield right now. */
    fun isBlocking(now: Long = System.currentTimeMillis()): Boolean {
        if (!active) return false
        if (now < pausedUntil) return false
        if (endsAt > 0 && now > endsAt + SAFETY_AFTER_END_MS) return false
        return true
    }

    // Blocked-app events queued while Flutter isn't listening (app closed). Flushed on listen.
    @Synchronized
    fun queueEvent(c: Context, pkg: String, label: String, at: Long) {
        val p = prefs(c)
        val arr = JSONArray(p.getString("pending", "[]") ?: "[]")
        if (arr.length() < 500) {
            arr.put(JSONObject().put("package", pkg).put("label", label).put("at", at))
        }
        p.edit().putString("pending", arr.toString()).apply()
    }

    @Synchronized
    fun drainEvents(c: Context): List<Map<String, Any>> {
        val p = prefs(c)
        val arr = JSONArray(p.getString("pending", "[]") ?: "[]")
        p.edit().putString("pending", "[]").apply()
        return (0 until arr.length()).map {
            val o = arr.getJSONObject(it)
            mapOf("package" to o.getString("package"), "label" to o.getString("label"), "at" to o.getLong("at"))
        }
    }
}
