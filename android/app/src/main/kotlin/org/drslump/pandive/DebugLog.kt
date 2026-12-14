package org.drslump.pandive

import android.content.Context
import android.os.Build
import android.os.Process
import android.util.Log
import java.io.File
import java.util.Date

/**
 * Keeps the dive computer messages (tags PandiveDC and PandiveBLE) in a file
 * the user can share, so finding out why a download fails doesn't take a
 * computer with adb. Off unless the debug setting is on.
 */
object DebugLog {
    private const val MAX_BYTES = 10L * 1024 * 1024

    @Volatile
    var enabled = false

    private fun file(context: Context) = File(context.cacheDir, "pandive-dive-computer-log.txt")

    /** Path of the log, or null if nothing has been recorded. */
    fun path(context: Context): String? =
        file(context).takeIf { it.exists() && it.length() > 0 }?.absolutePath

    fun clear(context: Context) {
        file(context).delete()
    }

    /** Runs [block] (a download) saving what it logs after what was there. */
    fun <T> record(context: Context, title: String, block: () -> T): T {
        val logcat = if (enabled) start(context, title) else null
        try {
            return block()
        } finally {
            if (logcat != null) {
                Thread.sleep(500) // let logcat write the last lines
                logcat.destroy()
            }
        }
    }

    // An app may read its own lines from logcat without any permission.
    private fun start(context: Context, title: String): java.lang.Process? = try {
        val f = file(context)
        if (f.length() > MAX_BYTES) f.delete()
        val version = context.packageManager.getPackageInfo(context.packageName, 0).versionName
        f.appendText(
            "\n=== ${Date()} - $title\n=== Pandive $version, Android " +
                "${Build.VERSION.RELEASE}, ${Build.MANUFACTURER} ${Build.MODEL}\n")
        ProcessBuilder(
            "logcat", "--pid=${Process.myPid()}", "-T", "1", "-v", "time",
            "-f", f.absolutePath, "-s", "PandiveDC:V", "PandiveBLE:V",
        ).redirectErrorStream(true).start()
    } catch (e: Exception) {
        Log.w("PandiveDC", "Could not record the debug log: ${e.message}")
        null
    }
}
