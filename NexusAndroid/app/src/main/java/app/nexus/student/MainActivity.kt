package app.nexus.student

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.compose.animation.*
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTagsAsResourceId
import androidx.compose.ui.unit.dp
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.core.view.WindowCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.lifecycleScope
import androidx.lifecycle.repeatOnLifecycle
import app.nexus.student.core.Core
import app.nexus.student.core.J
import app.nexus.student.ui.*
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import java.time.LocalDate

class MainActivity : ComponentActivity() {
    private val n: Nexus by viewModels()
    private var sample = false

    override fun onCreate(b: Bundle?) {
        enableEdgeToEdge(); super.onCreate(b)
        if (BuildConfig.DEBUG) { intent.getStringExtra("now")?.toDoubleOrNull()?.let { Core.stoppedAt = it }; sample = intent.getBooleanExtra("sample", false) }
        if (b == null) follow(intent)
        setContent { App(n, if (sample) ({ if (!n.ask("state").has("account")) n.ask("account.sample") }) else null) }
        lifecycleScope.launch { repeatOnLifecycle(Lifecycle.State.STARTED) { snapshotFlow { n.isReady }.first { it }; launch { n.tend() }; n.live() } }
    }
    override fun onNewIntent(i: Intent) { super.onNewIntent(i); follow(i) }
    /** A shortcut, a widget or a reminder opened the app at something. */
    private fun follow(i: Intent) {
        i.getStringExtra("ref")?.let { n.go(Tab.Today); n.open(Place.Work(it)) }
        when (i.getStringExtra("open")) { "add" -> n.sheet = Sheet.Add(i.getStringExtra(Intent.EXTRA_TEXT) ?: ""); "tasks" -> n.go(Tab.Tasks); "calendar" -> n.go(Tab.Calendar); "courses" -> n.go(Tab.Courses); "settings" -> n.open(Place.Settings); "appearance" -> n.open(Place.Appearance); "sharing" -> n.open(Place.Sharing); "focus" -> n.open(Place.Focus()); "inbox" -> n.open(Place.Inbox); "projects" -> n.open(Place.Projects); "times" -> n.open(Place.Times); "daysoff" -> n.open(Place.DaysOff); "grades" -> n.open(Place.Grades); "signin" -> n.open(Place.SignIn(false)); "report" -> n.open(Place.Report); "schools" -> n.open(Place.Schools); "published" -> n.open(Place.Published); "search" -> n.open(Place.Search); else -> i.getStringExtra("open")?.let { if (it.startsWith("course/")) n.open(Place.Course(it.drop(7))) else if (it.startsWith("work/")) n.open(Place.Work(it.drop(5))) } }
        if (i.action == Intent.ACTION_SEND && i.type == "text/plain") n.sheet = Sheet.Add((i.getStringExtra(Intent.EXTRA_TEXT) ?: "").take(500))
    }
}

@OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
@Composable private fun App(n: Nexus, first: (suspend () -> Unit)?) {
    val dark = isSystemInDarkTheme(); LaunchedEffect(dark) { n.start(dark, first) }
    val view = LocalView.current; val lightBelow = !n.look.dark; val light = lightBelow && !n.onPicture && n.path.lastOrNull().let { it !is Place.Course && it !is Place.ArtPiece }
    SideEffect { (view.context as? android.app.Activity)?.window?.let { WindowCompat.getInsetsController(it, view).run { isAppearanceLightStatusBars = light; isAppearanceLightNavigationBars = lightBelow } } }
    NexusTheme(n.look) { CompositionLocalProvider(LocalLinks provides { u -> n.link(u, android.net.Uri.parse(u).host ?: "") }) {
        val l = LocalLook.current
        Box(Modifier.fillMaxSize().semantics { testTagsAsResourceId = true }) {
            Ground(l, Modifier.fillMaxSize())
            when { n.broken != null -> Nothing("Nexus could not open", n.broken!!, Modifier.align(Alignment.Center)); !n.isReady -> {}; n.account == null -> when (val p = n.path.lastOrNull()) { null -> Welcome(n); else -> { BackHandler { n.back() }; when (p) { is Place.SignIn -> Narrow { SignInScreen(p.again, n) }; Place.OtherWays -> Narrow { OtherWaysScreen(n) }; Place.Sharing -> { LaunchedEffect(Unit) { n.act("account.local") } }; else -> Welcome(n) } } } else -> Shell(n) }
            app.nexus.student.ui.Knock(n); ConfettiLayer()
            if (n.account == null) Notices(n, Modifier.align(Alignment.BottomCenter).navigationBarsPadding())
        }
    } }
}

/** The app itself, and while it is being customized the panel under it or beside it. */
@Composable private fun Shell(n: Nexus) = BoxWithConstraints { if (n.studio == null) { Pages(n); return@BoxWithConstraints }
    BackHandler { n.endStudio(false) }
    if (maxWidth >= 720.dp) Row { Box(Modifier.weight(1f)) { Pages(n, true, this@BoxWithConstraints.maxWidth >= 1000.dp) }; StudioPanel(n, Modifier.width(380.dp).fillMaxHeight().statusBarsPadding()) } else Column { Box(Modifier.weight(1f)) { Pages(n, true) }; StudioPanel(n, Modifier.fillMaxWidth().height(minOf(372.dp, this@BoxWithConstraints.maxHeight * .6f))) }
}
@Composable private fun Pages(n: Nexus, trying: Boolean = false, side: Boolean = false) = BoxWithConstraints {
    val wide = side || maxWidth >= 720.dp; val l = LocalLook.current; val place = n.path.lastOrNull()
    BackHandler(!trying && (place != null || n.tab != Tab.Today)) { if (place != null) n.back() else n.tab = Tab.Today }
    Row(Modifier.fillMaxSize()) {
        if (wide) { val keep = prefs(LocalView.current.context); var folded by remember { mutableIntStateOf(keep.getInt("side", 0)) }; val whole = !trying && (if (folded == 0) this@BoxWithConstraints.maxWidth >= 1000.dp else folded == 1); SideBar(n, whole, if (trying) null else ({ folded = if (whole) 2 else 1; keep.edit().putInt("side", folded).apply() })) }
        CompositionLocalProvider(LocalSide provides wide) {
        Scaffold(Modifier.weight(1f), containerColor = Color.Transparent, contentColor = l.ink, contentWindowInsets = WindowInsets(0),
            bottomBar = { if (!wide && !trying && place == null) Column { HorizontalDivider(color = l.line); NavigationBar(containerColor = l.panel, tonalElevation = 0.dp) { for (t in Tab.entries) { if (t == Tab.entries[2]) NewButton(n); NavigationBarItem(n.tab == t, { n.go(t) }, { Badged(t, n) }, label = { Capped { Text(t.label, maxLines = 1, softWrap = false) } }, modifier = Modifier.testTag("tab-${t.name}"), colors = NavigationBarItemDefaults.colors(selectedTextColor = l.accent, indicatorColor = l.accent.copy(alpha = .16f))) } } } },
            snackbarHost = { Notices(n, if (wide || place != null) Modifier.navigationBarsPadding() else Modifier) }) { p ->
            Box(Modifier.padding(p).consumeWindowInsets(p)) {
                AnimatedContent(place to n.tab, transitionSpec = { if (targetState.first != null && initialState.first == null) (fadeIn(tween(180)) + slideInHorizontally(tween(220)) { it / 10 }) togetherWith fadeOut(tween(120)) else fadeIn(tween(180)) togetherWith fadeOut(tween(120)) }, label = "place") { (p, t) ->
                    when (p) {
                        is Place.Work -> WorkScreen(p.ref, n); is Place.Course -> CourseScreen(p.id, n); Place.Search -> Narrow { SearchScreen(n) }; Place.Settings -> Narrow { SettingsScreen(n) }; Place.Sharing -> Narrow { SharingScreen(n) }; Place.Appearance -> AppearanceScreen(n); is Place.ArtPiece -> Narrow { ArtScreen(p.ref, n) }
                        is Place.SignIn -> Narrow { SignInScreen(p.again, n) }; Place.OtherWays -> Narrow { OtherWaysScreen(n) }; is Place.Web -> WebScreen(p, n); Place.Inbox -> Narrow { InboxScreen(n) }; Place.Grades -> Narrow { GPAScreen(n) }; is Place.Folder -> FolderScreen(p, n); is Place.Talk -> Narrow { TalkScreen(p, n) }
                        is Place.Focus -> Narrow { FocusScreen(p.ref, n) }; Place.Projects -> Narrow { ProjectsScreen(n) }; is Place.Project -> Narrow { ProjectScreen(p.id, n) }; is Place.Note -> Narrow { NoteScreen(p, n) }; Place.Times -> Narrow { TimesScreen(n) }; Place.DaysOff -> Narrow { DaysOffScreen(n) }; Place.Report -> Narrow { ReportScreen(n) }; Place.Account -> Narrow { AccountScreen(n) }; Place.Drive -> Narrow { DriveScreen(n) }; Place.GoogleDays -> Narrow { GoogleDaysScreen(n) }; Place.Deleted -> Narrow { DeletedScreen(n) }; Place.Schools -> Narrow { SchoolsScreen(n) }; Place.ShareSchool -> Narrow { ShareSchoolScreen(n) }; Place.Published -> Narrow { PublishedScreen(n) }
                        null -> Box(Modifier.statusBarsPadding()) { when (t) { Tab.Today -> TodayScreen(n, wide); Tab.Tasks -> Narrow { TasksScreen(n) }; Tab.Calendar -> CalendarScreen(n, wide); Tab.Courses -> CoursesScreen(n) } }
                    }
                }
            }
        }
        }
    }
    Sheets(n)
}
/** What is new begins between the places, where the thumb is. It stands in the bar and not over the page, so it never hides a row. */
@Composable private fun RowScope.NewButton(n: Nexus) { val l = LocalLook.current; val day = n.tab == Tab.Calendar; val says = if (day) "New event" else "New task"
    Box(Modifier.weight(1f).height(80.dp), contentAlignment = Alignment.Center) { Box(Modifier.size(52.dp, 44.dp).clip(l.pill).background(l.accent).clickable(role = androidx.compose.ui.semantics.Role.Button) { n.sheet = if (day) Sheet.Event(null, "", n.today) else Sheet.Add() }.semantics { contentDescription = says }.testTag("new"), contentAlignment = Alignment.Center) { Ico(Ic.Plus, null, Modifier.size(24.dp), l.onAccent) } } }
/** Lines of text stay short enough to read on a tablet. */
@Composable private fun Narrow(content: @Composable () -> Unit) = Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) { Box(Modifier.widthIn(max = 760.dp).fillMaxHeight()) { content() } }
@Composable private fun Badged(t: Tab, n: Nexus) = BadgedBox({ if (t == Tab.Tasks && n.due > 0) Badge(containerColor = LocalLook.current.accent, contentColor = LocalLook.current.onAccent) { Text("${n.due}") } }) { Ico(t.icon, null, tint = if (n.tab == t) LocalLook.current.accent else LocalLook.current.quiet) }

@Composable private fun Notices(n: Nexus, modifier: Modifier = Modifier) {
    val s = remember { SnackbarHostState() }; val l = LocalLook.current; val x = n.notice
    LaunchedEffect(x) { if (x != null) { if (s.showSnackbar(x.text, if (x.undo) "Undo" else null, duration = if (x.undo || x.bad) SnackbarDuration.Long else SnackbarDuration.Short) == SnackbarResult.ActionPerformed) n.act("undo"); if (n.notice == x) n.notice = null } }
    SnackbarHost(s, modifier) { Snackbar(it, shape = l.controlShape, containerColor = l.ink, contentColor = l.ground, actionColor = l.ground) }
}
