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

/** The pass to Nexus's own hidden folder in the student's Google Drive. Android asks the student itself and hands out passes for an hour; Nexus never sees a password. */
object Google {
    private const val FOLDER = "https://www.googleapis.com/auth/drive.appdata"
    /** Google Calendar is a permission of its own, only for reading, and asked for only when the student wants it. */
    private val DAYS = listOf("https://www.googleapis.com/auth/calendar.calendarlist.readonly", "https://www.googleapis.com/auth/calendar.events.readonly")
    /** A stand-in for Google on this computer (Cloud/test/google.mjs), for tests. Debug builds only. */
    @Volatile var stand: String? = null
    fun testing() { if (BuildConfig.DEBUG) stand?.let { android.system.Os.setenv("NEXUS_GOOGLE", it, true) } }
    fun offered(): String? = if (BuildConfig.DEBUG && stand != null) "test" else BuildConfig.GOOGLE.ifEmpty { null }
    fun offersDays() = (BuildConfig.DEBUG && stand != null) || BuildConfig.GOOGLE_CALENDAR
    private val last = java.util.concurrent.ConcurrentHashMap<Boolean, String>()

    private fun request(email: String, days: Boolean) = AuthorizationRequest.builder().setRequestedScopes(if (days) DAYS.map { Scope(it) } else listOf(Scope(FOLDER))).apply { if (email.isNotEmpty()) setAccount(Account(email, "com.google")) }.build()
    private fun pass(r: AuthorizationResult, days: Boolean): String? = r.accessToken?.takeIf { !days || r.grantedScopes.containsAll(DAYS) }?.let { last[days] = it; JSONObject().put("pass", it).put("ends", System.currentTimeMillis() / 1000.0 + 3000).toString() }
    private fun test(days: Boolean): String { val u = java.net.URL("$stand/auth?response_type=token&scope=${java.net.URLEncoder.encode(if (days) DAYS.joinToString(" ") else FOLDER, "UTF-8")}&redirect_uri=${java.net.URLEncoder.encode("http://127.0.0.1/", "UTF-8")}").openConnection() as java.net.HttpURLConnection; u.instanceFollowRedirects = false
        val t = android.net.Uri.parse("http://x/?" + u.getHeaderField("location").substringAfter('#')).getQueryParameter("access_token"); return JSONObject().put("pass", t).put("ends", System.currentTimeMillis() / 1000.0 + 3000).toString() }

    /** The next pass, without a word to the student. Null: Google wants to ask them. Asked only when the last one ran out or was refused, so that one is thrown away first. */
    fun again(c: Context, email: String, days: Boolean = false): String? {
        if (BuildConfig.DEBUG && stand != null) return test(days); val g = Identity.getAuthorizationClient(c)
        try { last.remove(days)?.let { Tasks.await(g.clearToken(ClearTokenRequest.builder().setToken(it).build()), 20, TimeUnit.SECONDS) }; val r = Tasks.await(g.authorize(request(email, days)), 30, TimeUnit.SECONDS); return if (r.hasResolution()) null else pass(r, days) }
        catch (e: ExecutionException) { if ((e.cause as? ApiException)?.statusCode == com.google.android.gms.common.api.CommonStatusCodes.SIGN_IN_REQUIRED) return null; throw IllegalStateException("Google did not answer.") }
    }
    /** The student pressed the button. `ask` shows Google's own question; what comes back goes to `answer`. `done` gets the pass, or null when they did not finish. */
    fun signIn(a: Activity, email: String, days: Boolean = false, ask: (IntentSender) -> Unit, done: (String?) -> Unit) {
        if (BuildConfig.DEBUG && stand != null) { Thread { val p = runCatching { test(days) }.getOrNull(); a.runOnUiThread { done(p) } }.start(); return }
        Identity.getAuthorizationClient(a).authorize(request(email, days)).addOnSuccessListener { r -> val p = r.pendingIntent; if (r.hasResolution() && p != null) ask(p.intentSender) else done(pass(r, days)) }.addOnFailureListener { done(null) }
    }
    fun answer(a: Activity, i: Intent?, days: Boolean = false): String? = try { i?.let { pass(Identity.getAuthorizationClient(a).getAuthorizationResultFromIntent(it), days) } } catch (_: ApiException) { null }
}
