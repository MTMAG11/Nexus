package app.nexus.student.ui

import android.app.Application
import android.content.Intent
import android.net.Uri
import androidx.compose.runtime.*
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import app.nexus.student.core.Core
import app.nexus.student.core.J
import app.nexus.student.core.Refused
import app.nexus.student.system.Background
import kotlinx.coroutines.*
import org.json.JSONObject
import java.time.LocalDate

sealed interface Place {
    data class Work(val ref: String) : Place; data class Course(val id: String) : Place; data object Search : Place; data object Settings : Place; data object Appearance : Place; data object Sharing : Place; data class ArtPiece(val ref: String) : Place
}
enum class Tab(val label: String, val icon: Ic) { Today("Today", Ic.Today), Tasks("Tasks", Ic.Tasks), Calendar("Calendar", Ic.Calendar), Courses("Courses", Ic.Courses) }
sealed interface Sheet { data class Add(val text: String = "") : Sheet; data class Task(val ref: String) : Sheet; data class Event(val event: J?, val title: String, val day: LocalDate, val minute: Int = 960) : Sheet; data class Course(val course: J) : Sheet }
data class Notice(val text: String, val undo: Boolean, val bad: Boolean = false, val n: Int)

/** What is open and what was last answered. It decides nothing about schoolwork: it asks. */
class Nexus(private val app: Application) : AndroidViewModel(app) {
    var look by mutableStateOf(Look(J(JSONObject()))); private set
    var account by mutableStateOf<J?>(null); private set
    var isReady by mutableStateOf(false); private set
    var broken by mutableStateOf<String?>(null); private set
    var today: LocalDate by mutableStateOf(LocalDate.now()); private set
    var revision by mutableIntStateOf(0); private set
    var due by mutableIntStateOf(0); private set
    var notice by mutableStateOf<Notice?>(null)
    var tab by mutableStateOf(Tab.Today)
    val path = mutableStateListOf<Place>()
    var sheet by mutableStateOf<Sheet?>(null)
    var dark = false
    private var notices = 0; private var exchange: Job? = null

    fun open(p: Place) { if (path.lastOrNull() != p) path.add(p) }
    fun back() { path.removeLastOrNull() }
    fun go(t: Tab) { path.clear(); tab = t }

    suspend fun ask(what: String, vararg a: Pair<String, Any?>): J {
        val r = Core.ask(app, what, "dark" to dark, *a)
        r.obj("notice")?.let { say(it.text("text"), it.flag("undo")) }; revision = r.int("revision"); return r
    }
    fun say(t: String, undo: Boolean = false, bad: Boolean = false) { notice = Notice(t, undo, bad, ++notices) }
    suspend fun refresh() { try { val s = ask("state"); look = Look(s.obj("look")!!); account = s.obj("account"); today = LocalDate.parse(s.text("today")); due = s.int("due"); isReady = true } catch (e: Refused) { broken = e.message } }
    fun start(isDark: Boolean, first: (suspend () -> Unit)? = null) { if (isReady && dark == isDark) return; dark = isDark; viewModelScope.launch { first?.invoke(); refresh() } }

    /** Does something, then lets every screen ask again. */
    fun act(what: String, vararg a: Pair<String, Any?>, then: (J) -> Unit = {}) = viewModelScope.launch {
        try { val r = ask(what, *a); refresh(); then(r); Background.changed(app); if (!what.startsWith("sharing")) soon() } catch (e: Refused) { say(e.message ?: "", bad = true) }
    }
    /** Sends a change to the other devices a moment after it was made. */
    private fun soon() { exchange?.cancel(); exchange = viewModelScope.launch { delay(3000); share() } }
    private suspend fun share() { try { if (ask("sharing").flag("on")) { ask("sharing.now"); refresh() } } catch (_: Refused) { } }

    /** While the app is in front: the minute turns, and other devices may have left something. */
    suspend fun live() { share(); while (true) { delay(15_000); val before = revision; refresh(); try { if (ask("sharing.look").flag("news")) share() } catch (_: Refused) { }; if (revision != before) Background.changed(app) } }

    fun web(url: String) { try { app.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) } catch (_: Exception) { say("No app here opens this link.", bad = true) } }
}

/** What the core says about something, asked again whenever anything changed. Keeps the last answer on the screen meanwhile. */
@Composable fun Nexus.answer(what: String, vararg a: Pair<String, Any?>): J? {
    var r by remember(what) { mutableStateOf<J?>(null) }
    LaunchedEffect(what, a.toList(), revision, today) { try { r = Core.ask(getApplication(), what, "dark" to dark, *a) } catch (_: Refused) { r = J(JSONObject().put("gone", true)) } }
    return r
}
