package app.nexus.student.school

import android.annotation.SuppressLint
import android.content.Context
import android.net.Uri
import android.webkit.*
import androidx.webkit.*
import app.nexus.student.BuildConfig
import app.nexus.student.core.Core
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.MutableSharedFlow
import org.json.JSONObject
import java.util.UUID

/**
 * Schoology in a web session of the account's own. The student signs in on the school's page; WebView keeps the cookies in a profile that belongs to this one sign-in. Nexus does not read them,
 * does not pass itself off as another browser, and hands them to nobody but the school (its own files: SchoolFiles).
 */
object SchoolWeb {
    private const val LAB = "lab.schoology.com"          // an invented school on the computer that runs the tests (NexusMobile/lab/server.py); debug builds only
    /** Which way of signing in, one part after the other: something here changed, so screens ask again. */
    val news = MutableSharedFlow<Unit>(extraBufferCapacity = 8)
    var labPort = 8765
    /** Tests search and sign in at the invented school. */
    var testing = false
    fun isLab(host: String) = BuildConfig.DEBUG && host == LAB
    private val lab get() = "http://127.0.0.1:$labPort"
    fun base(host: String) = if (isLab(host)) lab else "https://$host"
    /** The address to load for one of the school's own. */
    fun real(url: String): String { val u = Uri.parse(url); return if (isLab(u.host ?: "")) lab + (u.encodedPath ?: "") + (u.encodedQuery?.let { "?$it" } ?: "") else url }
    fun isSchool(u: Uri?): Boolean { val h = u?.host?.lowercase() ?: return false; return u.scheme == "https" && h.endsWith(".schoology.com") || BuildConfig.DEBUG && u.toString().startsWith("$lab/") }
    fun host(u: Uri): String = if (BuildConfig.DEBUG && u.toString().startsWith("$lab/")) LAB else u.host!!.lowercase()
    /** A document the school keeps with Google: the session that signed in has the school's Google account, the Google apps often have one's own. */
    fun isSchoolsGoogle(u: Uri) = u.scheme == "https" && u.host?.lowercase() in setOf("docs.google.com", "drive.google.com", "sites.google.com", "forms.gle")
    fun isSigningIn(u: Uri) = listOf("/login", "/register").any { u.path?.startsWith(it) == true }

    // MARK: Sessions

    val hasProfiles get() = WebViewFeature.isFeatureSupported(WebViewFeature.MULTI_PROFILE)
    private fun prefs(c: Context) = c.getSharedPreferences("web", Context.MODE_PRIVATE)
    /** Where this system's WebView knows no profiles there is one jar of cookies, so only one account can be signed in; the others say they are signed out. */
    fun owns(c: Context, session: String) = hasProfiles || prefs(c).getString("owner", null) == session
    fun claim(c: Context, session: String) { if (!hasProfiles && !owns(c, session)) { CookieManager.getInstance().removeAllCookies(null); WebStorage.getInstance().deleteAllData(); prefs(c).edit().putString("owner", session).commit() } }
    fun cookies(session: String): CookieManager = if (hasProfiles) ProfileStore.getInstance().getOrCreateProfile(session).cookieManager else CookieManager.getInstance()

    @SuppressLint("SetJavaScriptEnabled") fun view(c: Context, session: String): WebView = WebView(c).apply {
        if (hasProfiles) WebViewCompat.setProfile(this, ProfileStore.getInstance().getOrCreateProfile(session).name)
        settings.run { javaScriptEnabled = true; domStorageEnabled = true; allowFileAccess = false; allowContentAccess = false; mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW; setSupportMultipleWindows(false); setGeolocationEnabled(false); mediaPlaybackRequiresUserGesture = true; builtInZoomControls = true; displayZoomControls = false; useWideViewPort = true; loadWithOverviewMode = true }
        if (WebViewFeature.isFeatureSupported(WebViewFeature.ALGORITHMIC_DARKENING)) WebSettingsCompat.setAlgorithmicDarkeningAllowed(settings, true)
        cookies(session).setAcceptThirdPartyCookies(this, false)
    }
    /** Removes the cookies and everything else the session kept. A profile that was open in this run can only be deleted at the next start, so it is emptied now and deleted then. */
    fun forget(c: Context, session: String) { stop(session)
        if (hasProfiles) { val s = ProfileStore.getInstance(); if (session in s.allProfileNames) { val p = s.getOrCreateProfile(session); p.cookieManager.removeAllCookies(null); p.cookieManager.flush(); p.webStorage.deleteAllData(); if (runCatching { s.deleteProfile(session) }.isFailure) prefs(c).edit().putStringSet("gone", prefs(c).getStringSet("gone", emptySet())!! + session).commit() } }
        else if (owns(c, session)) { CookieManager.getInstance().removeAllCookies(null); WebStorage.getInstance().deleteAllData(); prefs(c).edit().remove("owner").commit() }
    }
    fun sweep(c: Context) { val gone = prefs(c).getStringSet("gone", emptySet())!!; if (gone.isEmpty() || !hasProfiles) return; val left = gone.filter { runCatching { ProfileStore.getInstance().deleteProfile(it) }.isFailure }; prefs(c).edit().putStringSet("gone", left.toSet()).apply() }

    // MARK: What the core asks

    private val open = mutableSetOf<Reader>(); private var desk: Reader? = null; private var rest: Job? = null
    private val scope = MainScope()
    private fun failure(t: Throwable): JSONObject = when (t) { is Ended -> JSONObject().put("problem", t.why).put("text", t.words); is TimeoutCancellationException -> JSONObject().put("problem", "failed").put("text", "Schoology took too long to answer."); else -> JSONObject().put("problem", "failed").put("text", "Schoology did not answer.") }

    /** `school.run`: a whole reading, in a page that is never shown. Called from a thread of the core's that may wait. */
    fun run(c: Context, session: String, host: String, args: JSONObject): JSONObject = runBlocking {
        val seconds = args.optInt("seconds", 120)
        try { withTimeout((seconds + if (seconds < 30) 6 else 60) * 1000L) { withContext(Dispatchers.Main) {
            if (!owns(c, session)) throw Ended("login")
            val r = Reader(c, session, host) { t -> scope.launch(Dispatchers.IO) { runCatching { Core.now(c, "school.part", "session" to session, "reading" to t) }; news.tryEmit(Unit) } }
            open += r; try { r.arrive(); JSONObject(r.script("reader", args)) } finally { open -= r; r.close() }
        } } } catch (t: Throwable) { failure(t) }
    }
    /** `school.page`: one page. The page that asks stays ready for the next question for a while. */
    fun page(c: Context, session: String, host: String, args: JSONObject): JSONObject = runBlocking {
        var out = JSONObject()
        for (again in listOf(false, true)) {
            out = try { withTimeout(50_000) { withContext(Dispatchers.Main) {
                if (!owns(c, session)) throw Ended("login")
                val r = desk?.takeIf { it.session == session && it.host == host } ?: Reader(c, session, host).also { desk?.let { d -> open -= d; d.close() }; desk = it; open += it }
                rest?.cancel(); rest = scope.launch { delay(120_000); leaveDesk() }
                r.arrive(); JSONObject(r.script("page", args))
            } } } catch (t: Throwable) { failure(t) }
            val p = out.optString("problem"); if (p.isEmpty() || p !in setOf("login", "failed")) break
            withContext(Dispatchers.Main) { leaveDesk() }                     // the session may only have moved on: asked once more from the start
        }
        out
    }
    private fun leaveDesk() { desk?.let { open -= it; it.close() }; desk = null; rest?.cancel() }
    /** Ends what is being read, of one session or of all. */
    fun stop(session: String? = null) { scope.launch { for (r in open.toList()) if (session == null || r.session == session) { if (r === desk) leaveDesk() else r.end(Ended("stopped")) } } }
    fun refuseGrades() { scope.launch { for (r in open) r.refuseGrades() } }
}

class Ended(val why: String, val words: String = "") : Exception(why)

/**
 * A page that is never shown. It first opens the school's own first page, so that a sign-in service that knows the student lets them in as it would in any browser. Then the extension's page readers run in
 * an empty page at the school's address: the school's scripts cannot see them there, and they can ask the school for what the student may open, and for nothing else.
 */
class Reader(c: Context, val session: String, val host: String, private val part: ((String) -> Unit)? = null) {
    private val app = c.applicationContext; private val web = SchoolWeb.view(app, session); private val base = SchoolWeb.base(host)
    private val waiting = mutableMapOf<String, CompletableDeferred<String>>(); private var loaded = CompletableDeferred<Unit>(); private var ready = false; private var loading = false; private var moved = 0L; private var trouble: Ended? = null

    init {
        web.layout(0, 0, 1200, 2000); web.settings.blockNetworkImage = true
        WebViewCompat.addWebMessageListener(web, "nexusBack", setOf(base)) { _, m, _, main, _ -> if (main) hear(m.data ?: "") }
        web.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(v: WebView, r: WebResourceRequest): Boolean = r.isForMainFrame && r.url.scheme !in (if (SchoolWeb.isLab(host)) setOf("https", "http") else setOf("https"))
            override fun onPageStarted(v: WebView, url: String?, f: android.graphics.Bitmap?) { loading = true; moved = now() }
            override fun onPageFinished(v: WebView, url: String?) { loading = false; moved = now(); loaded.complete(Unit) }
            override fun onReceivedError(v: WebView, r: WebResourceRequest, e: WebResourceError) { if (r.isForMainFrame) { trouble = if (e.errorCode in setOf(ERROR_HOST_LOOKUP, ERROR_CONNECT, ERROR_TIMEOUT, ERROR_IO, ERROR_UNKNOWN)) Ended("offline") else Ended("failed", "Schoology did not answer."); loaded.complete(Unit) } }
            override fun onRenderProcessGone(v: WebView, d: RenderProcessGoneDetail): Boolean { end(Ended("failed", "The page stopped. Try again.")); return true }
        }
    }
    private fun now() = android.os.SystemClock.elapsedRealtime()
    private suspend fun js(s: String): String = CompletableDeferred<String>().also { d -> web.evaluateJavascript(s) { d.complete(it ?: "null") } }.await()
    /** Only the readers' own page is heard. The school's page, which stood here before, is at the same address and could speak as well. */
    private fun hear(t: String) { if (!ready) return; val o = runCatching { JSONObject(t) }.getOrNull() ?: return; if (o.has("part")) part?.invoke(o.getString("part")) else waiting.remove(o.optString("id"))?.let { if (o.has("text")) it.complete(o.getString("text")) else it.completeExceptionally(Ended(if (o.optBoolean("net")) "offline" else "failed", "Schoology did not answer.")) } }

    suspend fun arrive() {
        trouble?.let { throw it }; if (ready) return
        web.onResume(); loading = true; moved = now(); web.loadUrl("$base/home"); val until = now() + 25_000
        while (true) {
            trouble?.let { throw it }
            val u = web.url?.let(Uri::parse); val home = !loading && u != null && SchoolWeb.isSchool(u) && SchoolWeb.host(u) == host && !SchoolWeb.isSigningIn(u)
            if (home) break
            // A school that signs in elsewhere may pass through several pages by itself, each of which looks finished for a moment: only one that stays, or asks for something, means nobody is signed in.
            val still = now() - moved
            if (now() > until || !loading && still > 4000) throw Ended("login")
            if (!loading && still > 1000 && js("[...document.querySelectorAll('input')].some((i) => !['hidden','submit','button'].includes(i.type) && i.offsetParent)") == "true") throw Ended("login")
            delay(150)
        }
        loaded = CompletableDeferred(); web.stopLoading(); web.loadDataWithBaseURL("$base/", "<!doctype html><meta charset=utf-8><title>Nexus</title>", "text/html", "utf-8", null); loaded.await(); trouble?.let { throw it }
        for (f in listOf("util", "grades", "gpa", "gradebook", "report", "scope", "assignments", "parser", "scanner", "shared", "course")) js(read(f) + "\n;0")
        ready = true
    }
    private fun read(n: String) = app.assets.open("readers/$n.js").use { it.readBytes().decodeToString() }

    /** Runs reader.js or page.js, which answer with JSON. The page whose student is asked for is the school's first page, asked for anew. */
    suspend fun script(name: String, more: JSONObject): String {
        val id = UUID.randomUUID().toString(); val d = CompletableDeferred<String>(); waiting[id] = d
        more.put("origin", "https://$host").put("local", SchoolWeb.isLab(host))
        js("""(async () => { const back = (o) => nexusBack.postMessage(JSON.stringify(o)), id = '$id'; try {
          const args = $more, webkit = { messageHandlers: { part: { postMessage: (t) => back({ part: t }) } } };
          let document = globalThis.document;
          if ('$name' === 'reader') { const r = await fetch('/home', { credentials: 'same-origin' }); if (/\/login|\/register/.test(new URL(r.url).pathname)) return back({ id, text: '{"problem":"login"}' }); document = new DOMParser().parseFromString(await r.text(), 'text/html'); }
          const text = await (async () => { ${read(name)}
          })();
          back({ id, text });
        } catch (e) { back({ id, net: e instanceof TypeError, error: String(e).slice(0, 200) }); } })(); 0""")
        try { return d.await() } finally { waiting.remove(id) }
    }
    fun refuseGrades() { web.evaluateJavascript("globalThis.nexusNoGrades = true; 0", null) }
    fun end(e: Ended) { trouble = e; loaded.complete(Unit); for (w in waiting.values.toList()) w.completeExceptionally(e); waiting.clear() }
    fun close() { end(Ended("stopped")); web.stopLoading(); web.destroy() }
}
