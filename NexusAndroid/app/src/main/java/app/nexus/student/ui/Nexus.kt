package app.nexus.student.ui

import android.app.Application
import android.content.Intent
import android.net.Uri
import androidx.compose.runtime.*
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import app.nexus.student.BuildConfig
import app.nexus.student.core.Core
import app.nexus.student.core.J
import app.nexus.student.core.Refused
import app.nexus.student.school.SchoolWeb
import app.nexus.student.system.Background
import androidx.compose.ui.graphics.toArgb
import kotlinx.coroutines.*
import org.json.JSONObject
import java.time.LocalDate

sealed interface Place {
    data class Work(val ref: String) : Place; data class Course(val id: String) : Place; data object Search : Place; data object Settings : Place; data object Appearance : Place; data object Sharing : Place; data class ArtPiece(val ref: String) : Place
    data class SignIn(val again: Boolean) : Place; data object OtherWays : Place; data class Web(val url: String, val title: String) : Place; data object Inbox : Place; data object Grades : Place; data class Folder(val course: String, val folder: String, val title: String) : Place; data class Talk(val url: String, val title: String, val course: String? = null) : Place
    data class Focus(val ref: String? = null) : Place; data object Projects : Place; data class Project(val id: String) : Place; data class Note(val id: String?, val project: String? = null) : Place; data object Times : Place; data object DaysOff : Place; data object Report : Place
    data object Account : Place; data object Drive : Place; data object GoogleDays : Place; data object Deleted : Place; data object Schools : Place; data object ShareSchool : Place; data object Published : Place
}
enum class Tab(val label: String, val icon: Ic) { Today("Today", Ic.Today), Tasks("Tasks", Ic.Tasks), Calendar("Calendar", Ic.Calendar), Courses("Courses", Ic.Courses) }
sealed interface Sheet { data class Add(val text: String = "", val project: String? = null) : Sheet; data class Task(val ref: String) : Sheet; data class Event(val event: J?, val title: String, val day: LocalDate, val minute: Int = 960) : Sheet; data class Course(val course: J) : Sheet; data class Project(val project: J?) : Sheet; data class Plan(val ref: String) : Sheet; data class Block(val day: J, val block: J?, val table: J) : Sheet; data class Lesson(val lesson: J?, val courses: List<J>) : Sheet; data class Off(val name: String = "", val from: String? = null, val to: String? = null) : Sheet }
data class Notice(val text: String, val undo: Boolean, val bad: Boolean = false, val n: Int)

/** What is open and what was last answered. It decides nothing about schoolwork: it asks. */
class Nexus(private val app: Application) : AndroidViewModel(app) {
    var look by mutableStateOf(Look(J(JSONObject()))); private set
    var account by mutableStateOf<J?>(null); private set
    var school by mutableStateOf<J?>(null); private set
    var courses by mutableStateOf<List<J>>(emptyList()); private set
    var focus by mutableStateOf<J?>(null); var studio by mutableStateOf<J?>(null); private set
    /** The clock above stands on a picture. */
    var onPicture by mutableStateOf(false)
    var isReady by mutableStateOf(false); private set
    var broken by mutableStateOf<String?>(null); private set
    var today: LocalDate by mutableStateOf(LocalDate.now()); private set
    var revision by mutableIntStateOf(0); private set
    var due by mutableIntStateOf(0); private set
    var notice by mutableStateOf<Notice?>(null)
    /** A new device of the student's that wants in, with the digits it shows too. */
    var knock by mutableStateOf<J?>(null)
    var tab by mutableStateOf(Tab.Today)
    val path = mutableStateListOf<Place>()
    var sheet by mutableStateOf<Sheet?>(null)
    var dark = false
    private var notices = 0; private var exchange: Job? = null

    fun open(p: Place) { if (path.lastOrNull() != p) path.add(p) }
    fun back() { path.removeLastOrNull() }
    fun go(t: Tab) { path.clear(); tab = t }
    /** From the side bar: a page of its own, not one more on top of what was open. */
    fun jump(p: Place) { if (path.size != 1 || path.last() != p) { path.clear(); path.add(p) } }

    suspend fun ask(what: String, vararg a: Pair<String, Any?>): J {
        val r = Core.ask(app, what, "dark" to dark, *a)
        r.obj("notice")?.let { say(it.text("text"), it.flag("undo")) }; revision = r.int("revision"); return r
    }
    fun say(t: String, undo: Boolean = false, bad: Boolean = false) { notice = Notice(t, undo, bad, ++notices) }
    suspend fun refresh() { try { val s = ask("state"); look = Look(s.obj("look")!!); account = s.obj("account"); school = s.obj("school"); focus = s.obj("focus"); studio = s.obj("studio"); today = LocalDate.parse(s.text("today")); due = s.int("due"); courses = s.list("courses"); isReady = true } catch (e: Refused) { broken = e.message } }
    fun start(isDark: Boolean, first: (suspend () -> Unit)? = null) { if (isReady && dark == isDark) return; dark = isDark; viewModelScope.launch { first?.invoke(); refresh() } }

    /** While the student is customizing: only tried, so nothing is shared, and no widget changes. */
    fun tryOut(what: String, vararg a: Pair<String, Any?>) = viewModelScope.launch { try { ask(what, *a); refresh() } catch (e: Refused) { say(e.message ?: "", bad = true) } }
    fun openStudio() { if (tab != Tab.Courses) tab = Tab.Today; path.clear(); tryOut("studio.open") }
    fun endStudio(keep: Boolean) = act("studio.close", "keep" to keep)
    /** Does something, then lets every screen ask again. */
    fun act(what: String, vararg a: Pair<String, Any?>, then: (J) -> Unit = {}) = viewModelScope.launch {
        try { val r = ask(what, *a); refresh(); then(r); Background.changed(app); if (!what.startsWith("sharing") && !what.startsWith("focus")) soon() } catch (e: Refused) { say(e.message ?: "", bad = true) }
    }
    private var saving = false
    /** What a sheet saves. The sheet closes once it is kept; what could not be kept stays in it, to be tried again. */
    fun save(what: String, vararg a: Pair<String, Any?>) {
        if (saving) return; saving = true; val from = sheet
        viewModelScope.launch { try { ask(what, *a); if (sheet === from) sheet = null; refresh(); Background.changed(app); soon() } catch (e: Refused) { android.widget.Toast.makeText(app, e.message, android.widget.Toast.LENGTH_LONG).show() } finally { saving = false } }
    }
    /** Sends a change to the other devices a moment after it was made. */
    private fun soon() { exchange?.cancel(); exchange = viewModelScope.launch { delay(3000); share() } }
    private suspend fun share() { try { if (ask("sharing").flag("on")) { ask("sharing.now"); refresh() } } catch (_: Refused) { } }

    /** While the app is in front: the minute turns, and other devices may have left something. */
    /** Once a day at most, and only when there is a service. What is found stands in Settings. */
    private suspend fun lookForUpdate() { val me = arrayOf<Pair<String, Any?>>("build" to BuildConfig.VERSION_CODE, "system" to android.os.Build.VERSION.RELEASE); try { val u = ask("updates", *me); if (u.flag("open") && u.flag("due")) ask("updates.check", *me) } catch (_: Refused) { } }
    /** While the app is in front, on every screen. */
    suspend fun tend() { var said = ""; while (true) { var wait = 10; try { val r = ask("drive.tend"); wait = r.int("wait"); val a = r.obj("ask"); val d = a?.text("digits").orEmpty(); if (d != said) { said = d; knock = a } } catch (_: Refused) { }; delay(maxOf(2, wait) * 1000L) } }
    suspend fun live() { SchoolWeb.sweep(app); lookForUpdate(); if (school?.flag("due") == true) readSchool(); share(); while (true) { delay(15_000); val before = revision; refresh(); try { if (ask("sharing.look").flag("news")) share() } catch (_: Refused) { }; if (revision != before) Background.changed(app) } }

    // MARK: Schoology

    /** Reads the school. Several minutes the first time; what is found shows as it comes. */
    fun readSchool() { if (school?.flag("reading") == true) return; viewModelScope.launch { val r = async { try { ask("school.read") } catch (e: Refused) { say(e.message ?: "", bad = true) } }; delay(300); refresh(); val w = launch { SchoolWeb.news.collect { refresh() } }; r.await(); w.cancel(); refresh(); Background.changed(app); share() } }
    /** Something may have been handed in on that page: read again, but not every time a page is glanced at. */
    private var visitedAt = 0L
    fun visited() { val t = android.os.SystemClock.elapsedRealtime(); if (school?.flag("signedIn") == true && t - visitedAt > 300_000) { visitedAt = t; readSchool() } }
    /** Schoology's pages and the school's Google documents open here when signed in, everything else in the browser. */
    fun link(url: String, title: String) { val u = Uri.parse(url); if (account?.text("kind") == "sample") say("This is the sample student. With your own account, this opens in Schoology.") else if (school?.flag("signedIn") == true && (SchoolWeb.isSchool(u) || SchoolWeb.isSchoolsGoogle(u))) open(Place.Web(url, title)) else outside(url) }
    /** A tab of the student's own browser over the app: signed in there with whatever they use, Google too. */
    fun outside(url: String) { val u = Uri.parse(url); if (u.scheme == "https" || u.scheme == "http") try { val c = androidx.browser.customtabs.CustomTabColorSchemeParams.Builder().setToolbarColor(look.panel.toArgb()).build(); androidx.browser.customtabs.CustomTabsIntent.Builder().setDefaultColorSchemeParams(c).setShowTitle(true).build().apply { intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }.launchUrl(app, u); return } catch (_: Exception) { }; web(url) }
    /** Where a material leads: a folder or a discussion is shown here; a kept link goes to its place, everything else to its own page. */
    fun material(m: J, course: String) { val url = m.text("url"); val title = m.text("title"); when {
        m.text("kind") == "folder" && m.has("folder") -> open(Place.Folder(course, m.text("folder"), title)); m.text("kind") == "discussion" && school?.flag("signedIn") == true -> open(Place.Talk(url, title, course.ifEmpty { null }))
        url.contains("/materials/link/view/") && school?.flag("signedIn") == true -> viewModelScope.launch { val to = try { ask("school.page", "kind" to "target", "url" to url).obj("page")?.maybe("url") } catch (_: Refused) { null }; link(to?.takeIf { it.startsWith("http") } ?: url, title) }
        else -> link(url, title) } }
    fun page(kind: String, url: String, scope: CoroutineScope, then: (J) -> Unit) = scope.launch { try { val r = ask("school.page", "kind" to kind, "url" to url); r.obj("page")?.let(then) ?: say(r.maybe("problem") ?: "Schoology did not answer.", bad = true) } catch (e: Refused) { say(e.message ?: "", bad = true) } }

    fun web(url: String) { try { app.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) } catch (_: Exception) { say("No app here opens this link.", bad = true) } }
}

/** What the core says about something, asked again whenever anything changed. Keeps the last answer on the screen meanwhile. */
@Composable fun Nexus.answer(what: String, vararg a: Pair<String, Any?>): J? {
    var r by remember(what) { mutableStateOf<J?>(null) }
    LaunchedEffect(what, a.toList(), revision, today) { try { r = Core.ask(getApplication(), what, "dark" to dark, *a) } catch (_: Refused) { r = J(JSONObject().put("gone", true)) } }
    return r
}
