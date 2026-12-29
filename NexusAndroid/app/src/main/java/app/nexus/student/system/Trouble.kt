package app.nexus.student.system

import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.Context
import android.os.Build
import app.nexus.student.BuildConfig
import app.nexus.student.core.Core
import java.io.File

/** What a tester can send along: where in Nexus it ended, never what was on the screen. An exception's own words are left out, since they can quote what a student wrote. Nothing is sent by itself. */
object Trouble {
    private var watched = false
    private fun file(c: Context) = File(c.filesDir, "ended.txt")
    fun watch(c: Context) {
        if (watched) return; watched = true; val before = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { t, e -> runCatching { file(c).writeText(words(e)) }; before?.uncaughtException(t, e) }
    }
    fun words(e: Throwable): String {
        var x = e; for (i in 0 until 5) x = x.cause ?: break
        val at = x.stackTrace.filter { it.className.startsWith("app.nexus") }.take(5).ifEmpty { x.stackTrace.take(3) }.joinToString(", ") { "${it.fileName} ${it.lineNumber}" }; return "Last crash: ${x.javaClass.simpleName} at $at"
    }
    private fun ends(c: Context): List<String> = runCatching {
        val week = System.currentTimeMillis() - 7 * 86_400_000L
        c.getSystemService(ActivityManager::class.java).getHistoricalProcessExitReasons(null, 0, 20).filter { it.timestamp > week }.mapNotNull { when (it.reason) { ApplicationExitInfo.REASON_CRASH -> "crash"; ApplicationExitInfo.REASON_CRASH_NATIVE -> "crash in the core"; ApplicationExitInfo.REASON_ANR -> "not answering"; ApplicationExitInfo.REASON_LOW_MEMORY -> "low memory"; ApplicationExitInfo.REASON_EXCESSIVE_RESOURCE_USAGE -> "too much used"; else -> null } }
            .groupingBy { it }.eachCount().map { "Ended this week: ${it.key} ${it.value}" }
    }.getOrDefault(emptyList())
    suspend fun text(c: Context): String {
        val crash = runCatching { file(c).readText() }.getOrNull(); val web = runCatching { android.webkit.WebView.getCurrentWebViewPackage()?.versionName }.getOrNull(); val w = c.resources.configuration
        val more = listOfNotNull("Device: ${Build.MANUFACTURER} ${Build.MODEL}, ${w.screenWidthDp} by ${w.screenHeightDp}, text ${w.fontScale}", web?.let { "Web view $it" }, crash) + ends(c)
        return Core.ask(c, "trouble", "app" to "for Android ${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})", "system" to "Android ${Build.VERSION.RELEASE}", "more" to more).text("text")
    }
}
