package com.prody.prody

import android.app.Application
import android.content.Context
import android.os.Build
import java.io.File
import java.io.PrintWriter
import java.io.StringWriter
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * On-device crash log (no network). Uncaught crashes and caught native errors are written to
 * files/crash.txt; the Me screen offers "Copy crash log" so the owner can share it.
 */
object CrashLog {
    private const val FILE = "crash.txt"
    private const val MAX_BYTES = 64 * 1024

    fun install(app: Application) {
        val previous = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { t, e ->
            write(app, "CRASH on thread ${t.name}", e)
            previous?.uncaughtException(t, e)
        }
    }

    fun write(c: Context, what: String, e: Throwable? = null, detail: String? = null) {
        try {
            val f = File(c.filesDir, FILE)
            if (f.length() > MAX_BYTES) f.delete()
            val sw = StringWriter()
            val time = SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.US).format(Date())
            sw.append("=== $time · $what\n")
            sw.append("Device: ${Build.MANUFACTURER} ${Build.MODEL} · Android ${Build.VERSION.RELEASE} (SDK ${Build.VERSION.SDK_INT})\n")
            if (detail != null) sw.append(detail).append('\n')
            e?.printStackTrace(PrintWriter(sw))
            f.appendText(sw.toString() + "\n")
        } catch (_: Throwable) {
        }
    }

    fun read(c: Context): String? = try {
        File(c.filesDir, FILE).takeIf { it.exists() && it.length() > 0 }?.readText()
    } catch (_: Throwable) {
        null
    }

    fun clear(c: Context) {
        File(c.filesDir, FILE).delete()
    }
}

class ProdyApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        CrashLog.install(this)
    }
}
