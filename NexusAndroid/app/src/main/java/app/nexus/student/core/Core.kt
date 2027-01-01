package app.nexus.student.core

import android.content.Context
import android.os.Build
import android.provider.Settings
import app.nexus.student.BuildConfig
import app.nexus.student.system.Google
import app.nexus.student.system.Trouble
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.Locale
import java.util.TimeZone

/** The shared Swift core, by way of its plain C interface (Shared/Sources/CNexusJNI). */
object Native {
    init { System.loadLibrary("NexusHost") }
    @JvmStatic external fun begin(host: Host)
    @JvmStatic external fun call(message: ByteArray): ByteArray?
}

/** What the core answered, read leniently. */
class J(val o: JSONObject) {
    fun text(k: String): String = if (o.isNull(k)) "" else o.optString(k)
    fun maybe(k: String): String? = if (o.isNull(k)) null else o.optString(k)
    fun flag(k: String) = o.optBoolean(k)
    fun int(k: String) = o.optInt(k)
    fun long(k: String) = o.optLong(k)
    fun num(k: String, d: Double = 0.0) = o.optDouble(k, d)
    fun has(k: String) = o.has(k) && !o.isNull(k)
    fun obj(k: String): J? = o.optJSONObject(k)?.let(::J)
    fun list(k: String): List<J> = o.optJSONArray(k)?.let { a -> (0 until a.length()).mapNotNull { a.optJSONObject(it)?.let(::J) } } ?: emptyList()
    fun texts(k: String): List<String> = o.optJSONArray(k)?.let { a -> (0 until a.length()).map { a.optString(it) } } ?: emptyList()
    fun numbers(k: String): List<Double> = o.optJSONArray(k)?.let { a -> (0 until a.length()).map { a.optDouble(it) } } ?: emptyList()
    override fun equals(other: Any?) = other is J && other.o.toString() == o.toString()
    override fun hashCode() = o.toString().hashCode()
}

class Refused(message: String) : Exception(message)

/** Asks the core. It waits for the answer, so it is never asked from the thread that draws. */
object Core {
    @Volatile private var started = false
    private val lock = Any()
    /** Stops the clock, for tests and pictures (debug builds only). */
    var stoppedAt: Double? = null

    private fun send(what: String, args: Array<out Pair<String, Any?>>): J {
        val o = JSONObject().put("do", what)
        for ((k, v) in args) o.put(k, when (v) { null -> JSONObject.NULL; is J -> v.o; is Collection<*> -> JSONArray(v); is Map<*, *> -> JSONObject(v); else -> v })
        val a = Native.call(o.toString().toByteArray()) ?: throw Refused("Nexus did not answer.")
        val r = J(JSONObject(String(a)))
        if (!r.flag("ok")) throw Refused(r.text("error"))
        return r
    }
    /** Starts it once in the life of the process; a reminder or a widget may be the first to need it. */
    fun ready(c: Context) = synchronized(lock) {
        if (started) return@synchronized
        val app = c.applicationContext; Google.testing(); Trouble.watch(app); Native.begin(Host(app))
        val name = Settings.Global.getString(app.contentResolver, Settings.Global.DEVICE_NAME) ?: Build.MODEL
        val now = if (BuildConfig.DEBUG) stoppedAt else null
        send("start", listOfNotNull("root" to File(app.filesDir, "nexus").path, "device" to name, "prefix" to "droid", "zone" to TimeZone.getDefault().id, "locale" to Locale.getDefault().toLanguageTag().replace('-', '_'), now?.let { "now" to it }).toTypedArray())
        val files = listOf("util", "grades", "gpa", "gradebook", "report", "whatif", "timetable"); send("scripts", arrayOf("files" to JSONObject().apply { for (f in files) put(f, app.assets.open("readers/$f.js").use { it.readBytes().decodeToString() }) }))
        Google.offered()?.let { send("drive.offer", arrayOf("client" to it, "system" to true, "calendars" to Google.offersDays())) }
        started = true
    }
    fun now(c: Context, what: String, vararg args: Pair<String, Any?>): J { ready(c); return send(what, args) }
    suspend fun ask(c: Context, what: String, vararg args: Pair<String, Any?>): J = withContext(Dispatchers.IO) { ready(c); send(what, args) }
}
