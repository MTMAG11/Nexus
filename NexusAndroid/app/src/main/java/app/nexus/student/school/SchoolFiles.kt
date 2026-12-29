package app.nexus.student.school

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.webkit.MimeTypeMap
import android.webkit.URLUtil
import androidx.core.content.FileProvider
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.util.UUID

/** A file the school hands over. It is asked for with the session that is signed in to that school, which goes to the school's own address and to no other. */
object SchoolFiles {
    private const val MOST = 300_000_000L
    private fun folder(c: Context) = File(c.cacheDir, "files")
    fun empty(c: Context) { folder(c).deleteRecursively() }
    /** Only a name, whatever the server calls it. */
    fun name(suggested: String): String { val n = suggested.substringAfterLast('/').substringAfterLast('\\').filter { it.code >= 32 && it !in ":*?\"<>|" }.trim(); if (n.isEmpty() || n.all { it == '.' }) return "Attachment"; val e = n.substringAfterLast('.', ""); return if (n.length <= 120) n else n.take(100) + if (e.isEmpty() || e.length > 10) "" else ".$e" }

    fun fetch(c: Context, session: String, host: String, url: String, title: String? = null): File {
        var at = SchoolWeb.real(url); val school = Uri.parse(SchoolWeb.base(host)).host; val jar = SchoolWeb.cookies(session)
        for (hop in 0..8) {
            val u = URL(at); require(u.protocol == "https" || SchoolWeb.isLab(host)) { "not sealed" }
            val h = (u.openConnection() as HttpURLConnection).apply { instanceFollowRedirects = false; connectTimeout = 15_000; readTimeout = 60_000; if (u.host == school) jar.getCookie(at)?.let { setRequestProperty("Cookie", it) } }
            try {
                val s = h.responseCode
                if (s in 300..399) { at = URL(u, h.getHeaderField("Location") ?: error("lost")).toString(); if (Uri.parse(at).let { it.host == school && SchoolWeb.isSigningIn(it) }) throw Ended("login"); continue }
                if (s != 200) throw Ended("failed", if (s == 403) "Your school does not show this." else "The file is not there.")
                val said = h.getHeaderField("Content-Disposition"); val type = h.contentType?.substringBefore(';')?.trim()
                if (said == null && type == "text/html") throw Ended("page")                      // not a file: the page itself is opened
                if (h.contentLengthLong > MOST || h.contentLengthLong > c.cacheDir.usableSpace - 50_000_000) throw Ended("failed", "There is not enough room for this file.")
                val guess = URLUtil.guessFileName(at, said, type); val n = name(if (guess.startsWith("downloadfile") && title != null) title + (MimeTypeMap.getSingleton().getExtensionFromMimeType(type)?.let { if (title.endsWith(".$it")) "" else ".$it" } ?: "") else guess)
                val f = File(folder(c), "${UUID.randomUUID()}/$n").apply { parentFile!!.mkdirs() }
                try { h.inputStream.use { i -> f.outputStream().use { o -> val b = ByteArray(65536); var sum = 0L; while (true) { val k = i.read(b); if (k < 0) break; sum += k; if (sum > MOST) throw Ended("failed", "This file is too large."); o.write(b, 0, k) } } } } catch (t: Throwable) { f.parentFile!!.deleteRecursively(); throw t }
                return f
            } finally { h.disconnect() }
        }
        throw Ended("failed", "The file is not there.")
    }
    fun show(c: Context, f: File): Boolean {
        val u = FileProvider.getUriForFile(c, "${c.packageName}.files", f); val t = MimeTypeMap.getSingleton().getMimeTypeFromExtension(f.extension.lowercase()) ?: "application/octet-stream"
        val see = Intent(Intent.ACTION_VIEW).setDataAndType(u, t).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        return runCatching { c.startActivity(see) }.recoverCatching { c.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType(t).putExtra(Intent.EXTRA_STREAM, u).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION), f.name).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }.isSuccess
    }
}
