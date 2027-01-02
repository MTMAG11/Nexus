package app.nexus.student.ui

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.webkit.*
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.viewModelScope
import app.nexus.student.core.J
import app.nexus.student.core.Refused
import app.nexus.student.school.*
import kotlinx.coroutines.*
import org.json.JSONObject
import java.util.UUID

/** One line where it matters, only when something is wrong or happening. */
@Composable fun SchoolStrip(n: Nexus) {
    val s = n.school ?: return; val l = LocalLook.current; val out = s.flag("signedOut")
    when {
        s.flag("reading") -> Row(Modifier.padding(horizontal = 20.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) { CircularProgressIndicator(Modifier.size(16.dp), strokeWidth = 2.dp); Text("Reading Schoology…", Modifier.padding(start = 10.dp), color = l.quiet, style = MaterialTheme.typography.bodyMedium) }
        s.has("problem") -> Panel(Modifier.padding(vertical = 6.dp)) { Row(Modifier.padding(start = 16.dp, end = 6.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f).padding(vertical = 8.dp)) { Text(s.text("problem"), color = if (s.flag("offline")) l.ink else l.warning, style = MaterialTheme.typography.titleSmall); if (s.has("problemText")) Text(s.text("problemText"), color = l.quiet, style = MaterialTheme.typography.bodyMedium) }
            TextButton({ if (out) n.open(Place.SignIn(true)) else n.readSchool() }) { Text(if (out) "Sign in" else "Try again") } } }
    }
}

// MARK: Signing in

/** The student signs in on the school's own page. Nexus learns only whose account it was. */
@Composable fun SignInScreen(again: Boolean, n: Nexus) {
    val c = LocalContext.current; val host = n.school?.maybe("host"); var school by remember { mutableStateOf(if (again && host != null) J(JSONObject().put("id", "").put("name", "").put("host", host).put("start", "https://$host/")) else null) }
    // The same account keeps its session, with what the school and its sign-in service remember from last time.
    val old = remember { if (again) n.school?.maybe("session") else null }; var session by remember { mutableStateOf(old ?: UUID.randomUUID().toString()) }; var who by remember { mutableStateOf<Pair<String, String>?>(null) }; var kept by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    DisposableEffect(Unit) { onDispose { if (!kept && session != old) SchoolWeb.forget(c, session) } }
    fun finish(w: Pair<String, String>, grades: Boolean) {
        if (kept) return; kept = true
        val o = mutableListOf<Pair<String, Any?>>("host" to w.first, "user" to w.second, "session" to session, "grades" to grades); school?.takeIf { it.text("id").isNotEmpty() }?.let { o += "school" to it.o; o += "name" to it.text("name") }
        n.act("school.connect", *o.toTypedArray()) { n.go(Tab.Today); n.readSchool() }
    }
    val s = school; val w = who
    Column(Modifier.fillMaxSize().statusBarsPadding()) {
        Row(verticalAlignment = Alignment.CenterVertically) { IcoButton(Ic.Back, "Back") { if (s != null && !again && w == null) { SchoolWeb.forget(c, session); session = UUID.randomUUID().toString(); school = null } else n.back() }; Text(if (again) "Sign in again" else "Sign in to Schoology", style = MaterialTheme.typography.titleLarge) }
        when {
            s == null -> SchoolPicker(n) { school = it }
            w == null -> SignInPage(session, s, n, { school = null; if (again) n.back() }) { x ->
                val same = again && host == x.first && n.school?.maybe("user") == x.second
                if (same) finish(x, n.school?.flag("grades") == true) else who = x }
            else -> { val other = again && n.school?.maybe("user") != null && (n.school?.maybe("user") != w.second || host != w.first); var grades by remember { mutableStateOf(true) }; val l = LocalLook.current
                Column(Modifier.padding(24.dp).navigationBarsPadding(), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                    Spacer(Modifier.weight(1f)); Text(if (other) "That is a different account" else "You’re signed in", style = MaterialTheme.typography.headlineMedium)
                    if (other) Text("What is here stays as it is. This one opens beside it.", color = l.quiet)
                    SwitchLine("Read my grades too", grades) { grades = it }; Spacer(Modifier.weight(1f))
                    Button({ if (other) { val new = w; scope.launch { finish(new, grades) } } else finish(w, grades) }, Modifier.fillMaxWidth().heightIn(min = 52.dp), shape = l.controlShape) { Text(if (other) "Open it as another account" else "Continue") }
                } }
        }
    }
}

@Composable private fun SchoolPicker(n: Nexus, pick: (J) -> Unit) {
    var q by remember { mutableStateOf("") }; var found by remember { mutableStateOf<List<J>?>(null) }; var wrong by remember { mutableStateOf<String?>(null) }; var busy by remember { mutableStateOf(false) }; val l = LocalLook.current; val recent = n.answer("school.recent")?.list("schools") ?: emptyList()
    val at = if (app.nexus.student.BuildConfig.DEBUG && SchoolWeb.testing) arrayOf<Pair<String, Any?>>("at" to SchoolWeb.base("lab.schoology.com")) else emptyArray(); val f = remember { androidx.compose.ui.focus.FocusRequester() }
    LaunchedEffect(q) {
        wrong = null; found = null; if (q.trim().length < 3) return@LaunchedEffect; delay(400); busy = true
        try { if (q.contains('.')) found = listOf(n.ask("school.typed", "text" to q).obj("school")!!) else found = n.ask("school.find", "text" to q, *at).list("schools") } catch (e: Refused) { wrong = e.message } finally { busy = false }
    }
    Column(Modifier.fillMaxSize()) {
        OutlinedTextField(q, { q = it }, Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 8.dp), placeholder = { Text("Your school’s name, or its address") }, singleLine = true, shape = l.controlShape, trailingIcon = { if (busy) CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp) })
        LazyColumn(Modifier.weight(1f).imePadding()) {
            val all = found ?: if (q.isBlank()) recent else emptyList()
            if (wrong != null) item { Text(wrong!!, Modifier.padding(20.dp, 8.dp), color = l.danger) }
            if (found?.isEmpty() == true) item { Text("No school by that name. Its address works too, such as yourschool.schoology.com.", Modifier.padding(20.dp, 8.dp), color = l.quiet) }
            items(all) { s -> val away = s.has("elsewhere"); Line(s.text("name"), if (away) "It uses an address of its own, which Nexus cannot open. The calendar link in Settings still brings your due dates." else s.maybe("place")?.ifEmpty { null } ?: s.text("host"), Ic.School, if (away) null else ({ pick(s) })) }
            if (q.isBlank()) { item { Spacer(Modifier.height(8.dp)); Line("Pick it on Schoology’s own page", icon = Ic.Open, onClick = { pick(J(JSONObject().put("id", "").put("name", "").put("host", "app.schoology.com").put("start", "https://app.schoology.com/login"))) }) }
                item { Line("My school signs in with Google", "Other ways in, for when Google says no", Ic.Link, { n.open(Place.OtherWays) }) } }
        }
    }
}

/** Every way to have schoolwork here without signing in on this device. */
@Composable fun OtherWaysScreen(n: Nexus) {
    val l = LocalLook.current; var link by remember { mutableStateOf(false) }
    LazyColumn(Modifier.statusBarsPadding()) {
        item { Title("Other ways in") { IcoButton(Ic.Close, "Close") { n.back() } } }
        item { Text("Google often refuses its sign-in inside other apps, for your safety. Schools that use it can still be read:", Modifier.padding(20.dp, 0.dp, 20.dp, 12.dp), color = l.quiet) }
        item { Panel { Line("From your computer", "Everything, also grades: Nexus beside your browser reads Schoology and shares it, sealed, with this device", Ic.Devices, { n.open(Place.Sharing) }); Line("With your calendar link", "What is due and when, straight from Schoology", Ic.Calendar, { link = true }); Line("Try to sign in here anyway", "Some schools offer more than one way", Ic.Person, { n.back() }) } }
    }
    if (link) FeedDialog(n) { link = false }
}
@Composable fun FeedDialog(n: Nexus, close: () -> Unit) {
    var t by remember { mutableStateOf("") }; var busy by remember { mutableStateOf(false) }; val on = n.school?.flag("feed") == true; val scope = rememberCoroutineScope(); var wrong by remember { mutableStateOf<String?>(null) }
    fun set(v: String) { busy = true; wrong = null; scope.launch { try { if (n.account == null) n.ask("account.local"); n.ask("feed.set", "link" to v); n.refresh(); close(); if (v.isNotEmpty()) n.go(Tab.Today) } catch (e: Refused) { wrong = e.message } finally { busy = false } } }
    AlertDialog(close, { if (busy) CircularProgressIndicator(Modifier.size(24.dp), strokeWidth = 2.dp) else TextButton({ set(t) }, enabled = t.length > 12) { Text(if (on) "Replace" else "Use it") } }, dismissButton = { if (on) TextButton({ set("") }) { Text("Remove") } else TextButton(close) { Text("Cancel") } }, title = { Text("Calendar link") },
        text = { Column(verticalArrangement = Arrangement.spacedBy(10.dp)) { Text("In Schoology in a browser: Settings, Account Settings, Share Your Schoology Calendar, Enable. Copy the link it shows and paste it here."); OutlinedTextField(t, { t = it }, Modifier.fillMaxWidth(), placeholder = { Text("webcal://…") }, singleLine = true, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri)); wrong?.let { Text(it, color = LocalLook.current.danger) }; Text("It is private to you and kept in this device’s keystore.", style = MaterialTheme.typography.bodySmall, color = LocalLook.current.quiet) } })
}

private enum class Wrong { Google, Offline }
@Composable private fun SignInPage(session: String, school: J, n: Nexus, back: () -> Unit, done: (Pair<String, String>) -> Unit) {
    val c = LocalContext.current; var host by remember { mutableStateOf(school.text("host")) }; var busy by remember { mutableStateOf(true) }; var wrong by remember { mutableStateOf<Wrong?>(null) }; val l = LocalLook.current; val asks by rememberUpdatedState(done); var pop by remember { mutableStateOf<WebView?>(null) }
    val start = SchoolWeb.real(school.text("start"))
    val scopeScript = remember { c.assets.open("readers/scope.js").use { it.readBytes().decodeToString() } }
    val web = remember(session) { SchoolWeb.claim(c, session); SchoolWeb.view(c, session).apply {
        settings.setSupportMultipleWindows(true); settings.javaScriptCanOpenWindowsAutomatically = false
        fun client() = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(v: WebView, r: WebResourceRequest) = r.isForMainFrame && r.url.scheme != "https" && !(app.nexus.student.BuildConfig.DEBUG && SchoolWeb.testing)
            override fun onPageStarted(v: WebView, u: String?, f: android.graphics.Bitmap?) { busy = true; wrong = null; Uri.parse(u ?: "").host?.let { host = it } }
            override fun onPageFinished(v: WebView, u: String?) { busy = false; val at = Uri.parse(u ?: return)
                if (at.host == "accounts.google.com") v.evaluateJavascript("document.documentElement.innerText.includes('disallowed_useragent') || location.pathname.includes('/signin/rejected')") { if (it == "true") wrong = Wrong.Google }
                // The page names whose it is. Asked only once the school has let someone in.
                else if (SchoolWeb.isSchool(at) && !SchoolWeb.isSigningIn(at)) v.evaluateJavascript("$scopeScript;NexusScope.detectUser(document)") { r -> val id = r?.trim('"') ?: ""; if (id.isNotEmpty() && id.all(Char::isDigit)) { SchoolWeb.cookies(session).flush(); asks(SchoolWeb.host(at) to id) } } }
            override fun onReceivedError(v: WebView, r: WebResourceRequest, e: WebResourceError) { if (r.isForMainFrame) { busy = false; wrong = Wrong.Offline } }
        }
        webViewClient = client()
        // Some sign-in services open a window of their own.
        webChromeClient = object : WebChromeClient() {
            override fun onCreateWindow(v: WebView, dialog: Boolean, gesture: Boolean, m: android.os.Message): Boolean { val w = SchoolWeb.view(c, session); w.webViewClient = client(); w.webChromeClient = object : WebChromeClient() { override fun onCloseWindow(x: WebView) { pop = null } }; pop = w; (m.obj as WebView.WebViewTransport).webView = w; m.sendToTarget(); return true }
        }
        loadUrl(start) } }
    DisposableEffect(web) { onDispose { pop?.destroy(); web.stopLoading(); web.destroy() } }
    BackHandler { if (pop != null) pop = null else if (web.canGoBack()) web.goBack() else back() }
    Column(Modifier.fillMaxSize()) {
        Row(Modifier.padding(horizontal = 20.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) { Ico(Ic.Lock, null, Modifier.size(14.dp), l.quiet); Text(host, Modifier.padding(start = 6.dp).weight(1f), color = l.quiet, style = MaterialTheme.typography.bodySmall, maxLines = 1, overflow = TextOverflow.Ellipsis); if (busy) CircularProgressIndicator(Modifier.size(14.dp), strokeWidth = 2.dp) }
        Box(Modifier.weight(1f).fillMaxWidth().imePadding()) {
            when (wrong) {
                Wrong.Google -> Nothing("Google does not allow signing in here", "It wants its own app or browser for this account.", Modifier.align(Alignment.Center)) { Button({ n.open(Place.OtherWays) }) { Text("See other ways in") } }
                Wrong.Offline -> Nothing("The school’s page did not open", "Check the connection and the school.", Modifier.align(Alignment.Center)) { Button({ wrong = null; web.loadUrl(start) }) { Text("Try again") } }
                null -> { val w = pop ?: web; key(w) { AndroidView({ w }, Modifier.fillMaxSize()) } }
            }
        }
    }
}

// MARK: Schoology's own pages

/** For what Nexus leaves to Schoology: handing in, answering, tests. Signed in as this account, inside the app. */
@Composable fun WebScreen(p: Place.Web, n: Nexus) {
    val c = LocalContext.current; val l = LocalLook.current; val session = n.school?.maybe("session"); val host = n.school?.maybe("host"); var busy by remember { mutableStateOf(true) }; var wrong by remember { mutableStateOf(false) }; var shown by remember { mutableStateOf(false) }; val scope = rememberCoroutineScope(); var saving by remember { mutableStateOf(false) }
    if (session == null || host == null) { LaunchedEffect(Unit) { n.back(); n.outside(p.url) }; return }
    var files by remember { mutableStateOf<ValueCallback<Array<Uri>>?>(null) }
    val pick = rememberLauncherForActivityResult(ActivityResultContracts.StartActivityForResult()) { r -> files?.onReceiveValue(WebChromeClient.FileChooserParams.parseResult(r.resultCode, r.data) ?: if (r.resultCode == Activity.RESULT_OK) r.data?.clipData?.let { d -> Array(d.itemCount) { d.getItemAt(it).uri } } else null); files = null }
    fun take(url: String) { if (saving) return; saving = true; scope.launch { try { val f = withContext(Dispatchers.IO) { SchoolFiles.fetch(c, session, host, url, p.title) }; if (!SchoolFiles.show(c, f)) n.say("No app here opens this kind of file.", bad = true) } catch (e: Ended) { if (e.why == "login") n.say("Schoology asks you to sign in again.", bad = true) else n.say(e.words.ifEmpty { "The file did not arrive." }, bad = true) } catch (e: Exception) { if (e is CancellationException) throw e; n.say("The file did not arrive. Check the connection.", bad = true) } finally { saving = false; if (!shown) n.back() } } }
    val web = remember { SchoolWeb.view(c, session).apply {
        webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(v: WebView, r: WebResourceRequest): Boolean {
                if (!r.isForMainFrame) return false; val u = r.url
                if (u.scheme !in setOf("https", "http")) { n.outside(u.toString()); return true }
                // The school, what it signs in with, and its Google documents stay here; a link the student touches that leads elsewhere opens in the browser.
                if (SchoolWeb.isSchool(u) || SchoolWeb.isSchoolsGoogle(u) || !r.hasGesture() || r.isRedirect) return u.scheme == "http" && !SchoolWeb.isSchool(u) && !(app.nexus.student.BuildConfig.DEBUG && SchoolWeb.testing)
                val from = Uri.parse(v.url ?: ""); if (!SchoolWeb.isSchool(from) || SchoolWeb.isSigningIn(from)) return false
                n.outside(u.toString()); return true
            }
            override fun onPageStarted(v: WebView, u: String?, f: android.graphics.Bitmap?) { busy = true; wrong = false }
            override fun onPageFinished(v: WebView, u: String?) { busy = false; shown = true }
            override fun onReceivedError(v: WebView, r: WebResourceRequest, e: WebResourceError) { if (r.isForMainFrame && !saving) { busy = false; wrong = true } }
        }
        webChromeClient = object : WebChromeClient() {
            override fun onShowFileChooser(v: WebView, back: ValueCallback<Array<Uri>>, q: FileChooserParams): Boolean { files?.onReceiveValue(null); files = back; val i = q.createIntent(); if (q.mode == FileChooserParams.MODE_OPEN_MULTIPLE) i.putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true); return runCatching { pick.launch(i) }.onFailure { files = null; back.onReceiveValue(null) }.isSuccess }
        }
        setDownloadListener { u, _, _, _, _ -> busy = false; if (u.startsWith("https:") || SchoolWeb.isSchool(Uri.parse(u))) take(u) else n.say("This file can only be saved in a browser.", bad = true) }
        loadUrl(SchoolWeb.real(p.url)) } }
    DisposableEffect(web) { onDispose { files?.onReceiveValue(null); web.stopLoading(); web.destroy(); n.visited() } }
    BackHandler { if (web.canGoBack()) web.goBack() else n.back() }
    Column(Modifier.fillMaxSize().statusBarsPadding()) {
        Row(verticalAlignment = Alignment.CenterVertically) { IcoButton(Ic.Close, "Close") { n.back() }; Text(p.title, Modifier.weight(1f), style = MaterialTheme.typography.titleMedium, maxLines = 1, overflow = TextOverflow.Ellipsis); if (busy || saving) CircularProgressIndicator(Modifier.padding(8.dp).size(20.dp), strokeWidth = 2.dp); IcoButton(Ic.Open, "Open in the browser") { n.outside(p.url) } }
        Box(Modifier.weight(1f).fillMaxWidth().background(l.ground).imePadding().navigationBarsPadding()) {
            if (wrong) Nothing("This page did not open", "Check the connection.", Modifier.align(Alignment.Center)) { Button({ web.reload() }) { Text("Try again") } } else AndroidView({ web }, Modifier.fillMaxSize())
        }
    }
}

// MARK: One page of Schoology, read

/** What a page said last and what it says now. The last reading is there at once; the new one replaces it when it comes. */
@Stable class Live { var a by mutableStateOf<J?>(null); var loading by mutableStateOf(false); var older by mutableStateOf(emptyList<J>()); var more by mutableStateOf<String?>(null); var force by mutableIntStateOf(0)
    val page get() = a?.obj("page"); val items get() = (page?.list("items") ?: emptyList()) + older; val url get() = a?.maybe("url") }
@Composable fun Nexus.live(kind: String, vararg a: Pair<String, Any?>, on: Boolean = true): Live {
    val v = remember(kind, a.toList()) { Live() }
    LaunchedEffect(v, revision) { if (on) try { val r = ask("school.page", "kind" to kind, "kept" to true, *a); if (r.has("page") || v.page == null) { if (v.a == null || r.has("page")) v.a = r } } catch (_: Refused) { } }
    LaunchedEffect(v, v.force, on) { if (!on) return@LaunchedEffect; v.loading = true; try { val r = ask("school.page", "kind" to kind, "force" to (v.force > 0), *a); v.a = r; v.older = emptyList(); v.more = r.obj("page")?.maybe("more")?.ifEmpty { null } } catch (_: Refused) { } finally { v.loading = false } }
    return v
}
fun Nexus.older(v: Live, kind: String) { val u = v.more ?: return; v.more = null; viewModelScope.launch { v.loading = true; try { val r = ask("school.page", "kind" to kind, "url" to u); val had = v.items.map { it.text("id") }.toSet(); v.older += (r.obj("page")?.list("items") ?: emptyList()).filter { it.text("id") !in had }; v.more = r.obj("page")?.maybe("more")?.ifEmpty { null }?.takeIf { it != u } } catch (e: Refused) { say(e.message ?: "", bad = true) } finally { v.loading = false } } }
/** Under a live page: that it loads, or why it could not. */
@Composable fun LiveState(v: Live, n: Nexus) { val l = LocalLook.current; val a = v.a
    if (v.loading && v.items.isEmpty() && v.page == null) Box(Modifier.fillMaxWidth().padding(32.dp), contentAlignment = Alignment.Center) { CircularProgressIndicator() }
    else if (a?.has("problem") == true) Row(Modifier.padding(start = 20.dp, end = 8.dp, top = 6.dp), verticalAlignment = Alignment.CenterVertically) { Column(Modifier.weight(1f)) { Text(a.text("problem"), style = MaterialTheme.typography.titleSmall); Text(if (v.page != null && a.has("read")) a.text("read") else a.text("problemText"), color = l.quiet, style = MaterialTheme.typography.bodyMedium) }; if (n.school?.flag("canSignIn") == true) TextButton({ if (a.flag("signedOut")) n.open(Place.SignIn(n.school?.has("host") == true)) else v.force++ }) { Text(if (a.flag("signedOut")) "Sign in" else "Try again") } }
}
