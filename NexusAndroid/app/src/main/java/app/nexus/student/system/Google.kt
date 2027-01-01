package app.nexus.student.system

import android.accounts.Account
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.IntentSender
import app.nexus.student.BuildConfig
import com.google.android.gms.auth.api.identity.AuthorizationRequest
import com.google.android.gms.auth.api.identity.AuthorizationResult
import com.google.android.gms.auth.api.identity.ClearTokenRequest
import com.google.android.gms.auth.api.identity.Identity
import com.google.android.gms.common.api.ApiException
import com.google.android.gms.common.api.Scope
import com.google.android.gms.tasks.Tasks
import org.json.JSONObject
import java.util.concurrent.ExecutionException
import java.util.concurrent.TimeUnit

/** What a pass is for. Each is its own question to the student, and none includes another. */
enum class Want { FOLDER, DAYS, EXPORT }
/** The pass to Nexus's own hidden folder in the student's Google Drive. Android asks the student itself and hands out passes for an hour; Nexus never sees a password. */
object Google {
    private const val FOLDER = "https://www.googleapis.com/auth/drive.appdata"
    /** Google Calendar is a permission of its own, only for reading, and asked for only when the student wants it. */
    private val DAYS = listOf("https://www.googleapis.com/auth/calendar.calendarlist.readonly", "https://www.googleapis.com/auth/calendar.events.readonly")
    /** Schoolwork into a calendar Nexus makes itself. Google keeps every other calendar out of its reach. */
    private val EXPORT = listOf("https://www.googleapis.com/auth/calendar.app.created", "https://www.googleapis.com/auth/calendar.calendarlist.readonly")
    private fun scopes(w: Want) = when (w) { Want.FOLDER -> listOf(FOLDER); Want.DAYS -> DAYS; Want.EXPORT -> EXPORT }
    /** A stand-in for Google on this computer (Cloud/test/google.mjs), for tests. Debug builds only. */
    @Volatile var stand: String? = null
    fun testing() { if (BuildConfig.DEBUG) stand?.let { android.system.Os.setenv("NEXUS_GOOGLE", it, true) } }
    fun offered(): String? = if (BuildConfig.DEBUG && stand != null) "test" else BuildConfig.GOOGLE.ifEmpty { null }
    fun offersDays() = (BuildConfig.DEBUG && stand != null) || BuildConfig.GOOGLE_CALENDAR
    private val last = java.util.concurrent.ConcurrentHashMap<Want, String>()

    private fun request(email: String, want: Want) = AuthorizationRequest.builder().setRequestedScopes(scopes(want).map { Scope(it) }).apply { if (email.isNotEmpty()) setAccount(Account(email, "com.google")) }.build()
    private fun pass(r: AuthorizationResult, want: Want): String? = r.accessToken?.takeIf { want == Want.FOLDER || r.grantedScopes.containsAll(scopes(want)) }?.let { last[want] = it; JSONObject().put("pass", it).put("ends", System.currentTimeMillis() / 1000.0 + 3000).toString() }
    private fun test(want: Want): String { val u = java.net.URL("$stand/auth?response_type=token&scope=${java.net.URLEncoder.encode(scopes(want).joinToString(" "), "UTF-8")}&redirect_uri=${java.net.URLEncoder.encode("http://127.0.0.1/", "UTF-8")}").openConnection() as java.net.HttpURLConnection; u.instanceFollowRedirects = false
        val t = android.net.Uri.parse("http://x/?" + u.getHeaderField("location").substringAfter('#')).getQueryParameter("access_token"); return JSONObject().put("pass", t).put("ends", System.currentTimeMillis() / 1000.0 + 3000).toString() }

    /** The next pass, without a word to the student. Null: Google wants to ask them. Asked only when the last one ran out or was refused, so that one is thrown away first. */
    fun again(c: Context, email: String, want: Want = Want.FOLDER): String? {
        if (BuildConfig.DEBUG && stand != null) return test(want); val g = Identity.getAuthorizationClient(c)
        try { last.remove(want)?.let { Tasks.await(g.clearToken(ClearTokenRequest.builder().setToken(it).build()), 20, TimeUnit.SECONDS) }; val r = Tasks.await(g.authorize(request(email, want)), 30, TimeUnit.SECONDS); return if (r.hasResolution()) null else pass(r, want) }
        catch (e: ExecutionException) { if ((e.cause as? ApiException)?.statusCode == com.google.android.gms.common.api.CommonStatusCodes.SIGN_IN_REQUIRED) return null; throw IllegalStateException("Google did not answer.") }
    }
    /** The student pressed the button. `ask` shows Google's own question; what comes back goes to `answer`. `done` gets the pass, or null when they did not finish. */
    fun signIn(a: Activity, email: String, want: Want = Want.FOLDER, ask: (IntentSender) -> Unit, done: (String?) -> Unit) {
        if (BuildConfig.DEBUG && stand != null) { Thread { val p = runCatching { test(want) }.getOrNull(); a.runOnUiThread { done(p) } }.start(); return }
        Identity.getAuthorizationClient(a).authorize(request(email, want)).addOnSuccessListener { r -> val p = r.pendingIntent; if (r.hasResolution() && p != null) ask(p.intentSender) else done(pass(r, want)) }.addOnFailureListener { done(null) }
    }
    fun answer(a: Activity, i: Intent?, want: Want = Want.FOLDER): String? = try { i?.let { pass(Identity.getAuthorizationClient(a).getAuthorizationResultFromIntent(it), want) } } catch (_: ApiException) { null }
}
