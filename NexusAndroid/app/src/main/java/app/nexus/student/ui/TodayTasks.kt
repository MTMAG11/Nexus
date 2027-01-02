package app.nexus.student.ui

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import app.nexus.student.core.J

@Composable fun TodayScreen(n: Nexus, wide: Boolean) {
    val t = n.answer("today") ?: return; val l = LocalLook.current; val line = t.obj("line"); val stops = line?.list("stops") ?: emptyList()
    val hero = stops.firstOrNull { it.flag("now") && it.has("course") } ?: stops.firstOrNull { !it.flag("past") && it.has("course") }
    val out = n.school?.flag("signedIn") != true; val courses = t.list("courses")
    val top: LazyListScope.() -> Unit = {
        item { Opening(t.text("date"), t.text("sentence")) { if (!out) IcoButton(Ic.Mail, "Inbox") { n.open(Place.Inbox) }; IcoButton(Ic.Look, "Customize") { n.openStudio() }; IcoButton(Ic.Search, "Search") { n.open(Place.Search) }; IcoButton(Ic.Settings, "Settings") { n.open(Place.Settings) } } }
        item { FocusStrip(n); SchoolStrip(n); BreakQuestion(n) }
        if (hero != null) item { Hero(hero, n) }
        if (line?.has("note") == true) item { Column(Modifier.padding(horizontal = 20.dp, vertical = 6.dp)) { Text(line.text("note"), style = MaterialTheme.typography.titleMedium); if (line.has("noteText")) Text(line.text("noteText"), color = l.quiet) } }
        for (a in line?.list("allDay") ?: emptyList()) item { Row(Modifier.padding(horizontal = 20.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) { Box(Modifier.size(8.dp).background(hex(a.text("color")), l.controlShape)); Text(a.text("title"), Modifier.padding(start = 10.dp)) } }
    }
    val lists: LazyListScope.() -> Unit = {
        if (t.has("nothing")) item { Nothing(if (t.flag("empty") && out) "" else t.text("nothing"), if (t.flag("empty") && out) "Add a task, or sign in to Schoology." else "") { if (t.flag("empty") && out) Button({ n.open(Place.SignIn(false)) }) { Text("Sign in to Schoology") } } }
        for (s in t.list("lists")) { item { Head(s.text("title"), s.int("count"), danger = s.text("kind") == "overdue") }; item { Works(s.list("items"), n); if (s.int("count") > s.list("items").size) TextButton({ n.go(Tab.Tasks) }, Modifier.padding(start = 12.dp)) { Text("All ${s.int("count")}") } } }
        t.obj("progress")?.let { p -> item { Head("This week") }; item { Panel { WeekRings(p, n) } } }
        val g = t.list("grades"); if (g.isNotEmpty()) { item { Head("New grades") }; item { Panel { for (x in g) GradeRow(x) { n.open(Place.Course(x.text("course"))) } } } }
        item { Spacer(Modifier.height(96.dp)) }
    }
    val day: LazyListScope.() -> Unit = { if (stops.isNotEmpty()) item { DayLine(stops, n) } }
    BoxWithConstraints { val room = maxWidth; if (wide && room >= 720.dp) Row {
        val across = if (room >= 1000.dp) 3 else 2
        LazyColumn(Modifier.weight(1.25f)) { top(); day(); if (courses.isNotEmpty()) { item { Head("Courses") }; items(courses.chunked(across)) { r -> Row(Modifier.padding(horizontal = 12.dp).padding(bottom = 12.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) { for (c in r) CourseCard(c, n, Modifier.weight(1f)); repeat(across - r.size) { Spacer(Modifier.weight(1f)) } } } }; item { Spacer(Modifier.height(96.dp)) } }
        LazyColumn(Modifier.weight(1f).padding(top = 44.dp)) { lists() }
    } else LazyColumn(Modifier.fillMaxSize()) { top(); day(); if (courses.isNotEmpty()) { item { Head("Courses") }; item { LazyRow(contentPadding = PaddingValues(horizontal = 12.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) { items(courses, { it.text("id") }) { CourseCard(it, n, Modifier.width(212.dp)) } } } }; lists() } }
}

/** A ring for each course, one inside the other, filled as its work for the week is finished. */
@Composable private fun WeekRings(p: J, n: Nexus) {
    val l = LocalLook.current; val rings = p.list("rings"); val ink = { r: J -> if (r.has("color")) hex(r.text("color")) else l.accent }
    Row(Modifier.fillMaxWidth().padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(132.dp).semantics(mergeDescendants = true) { contentDescription = "${p.int("done")} of ${p.int("total")} done this week. ${p.text("words")}" }, contentAlignment = Alignment.Center) {
            androidx.compose.foundation.Canvas(Modifier.fillMaxSize()) {
                val step = minOf(size.width * .062f, size.width * .235f / maxOf(1, rings.size)); val wide = minOf(size.width * .042f, step * .68f)
                rings.forEachIndexed { i, r -> val at = wide / 2 + i * step; val box = androidx.compose.ui.geometry.Size(size.width - 2 * at, size.height - 2 * at); val stroke = androidx.compose.ui.graphics.drawscope.Stroke(wide, cap = androidx.compose.ui.graphics.StrokeCap.Round); val o = androidx.compose.ui.geometry.Offset(at, at)
                    drawArc(ink(r).copy(alpha = .24f), 0f, 360f, false, o, box, style = stroke); if (r.num("part") > 0) drawArc(ink(r), -90f, (r.num("part") * 360).toFloat(), false, o, box, style = stroke) }
            }
            Column(Modifier.clearAndSetSemantics {}, horizontalAlignment = Alignment.CenterHorizontally) { Text("${p.int("percent")}%", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold); Small("${p.int("done")}/${p.int("total")}", l.ink) }
        }
        Column(Modifier.padding(start = 16.dp).weight(1f)) {
            for (r in rings.take(8)) Row(Modifier.fillMaxWidth().clip(l.controlShape).clickable { if (r.has("course")) n.open(Place.Course(r.text("course"))) }.heightIn(min = 32.dp).padding(horizontal = 4.dp).semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.size(8.dp).background(ink(r), androidx.compose.foundation.shape.CircleShape)); Text(r.text("name"), Modifier.padding(horizontal = 8.dp).weight(1f), style = MaterialTheme.typography.bodyMedium, maxLines = 1, overflow = TextOverflow.Ellipsis); Small("${r.int("done")}/${r.int("total")}")
            }
        }
    }
}

/** The class that is on, or the next one: its picture, and how long. */
@Composable private fun Hero(s: J, n: Nexus) {
    val l = LocalLook.current; val now = s.flag("now")
    Box(Modifier.padding(horizontal = 12.dp).fillMaxWidth().height(178.dp).panel(l).clip(l.shape).clickable { n.open(Place.Course(s.text("course"))) }.semantics(mergeDescendants = true) {}) {
        Art(s.obj("cover"), Modifier.fillMaxSize(), moves = true)
        Box(Modifier.fillMaxSize().background(Brush.verticalGradient(.25f to Color.Transparent, 1f to Color.Black.copy(alpha = .78f))))
        Column(Modifier.align(Alignment.BottomStart).padding(16.dp)) {
            Row(verticalAlignment = Alignment.Bottom) {
                Column(Modifier.weight(1f)) {
                    Text(if (now) "Now · until ${s.text("until")}" else "Next · ${s.text("time")}", color = Color.White.copy(alpha = .9f), style = MaterialTheme.typography.labelLarge)
                    Text(s.text("title"), color = Color.White, style = MaterialTheme.typography.headlineSmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    if (s.has("place")) Text(s.text("place"), color = Color.White.copy(alpha = .9f), style = MaterialTheme.typography.bodyMedium, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
                if (now) Column(horizontalAlignment = Alignment.End, modifier = Modifier.padding(start = 12.dp)) { Text("${s.int("left")}", color = Color.White, style = MaterialTheme.typography.displaySmall, fontWeight = FontWeight.Light); Text("min left", color = Color.White.copy(alpha = .9f), style = MaterialTheme.typography.labelMedium) }
                else if (s.has("soon")) Text(s.text("soon"), color = Color.White, style = MaterialTheme.typography.titleMedium)
            }
            if (now) LinearProgressIndicator({ s.num("part").toFloat() }, Modifier.padding(top = 10.dp).fillMaxWidth().height(4.dp), color = Color.White, trackColor = Color.White.copy(alpha = .3f), drawStopIndicator = {})
        }
    }
}
/** The day as one line: blocks as wide as they are long, in the colours of their courses. */
@Composable private fun DayLine(stops: List<J>, n: Nexus) {
    val l = LocalLook.current; val at = stops.indexOfFirst { !it.flag("past") }.coerceAtLeast(0); val state = rememberLazyListState(maxOf(0, at - if (stops.getOrNull(at)?.flag("now") == true) 0 else 1))
    LazyRow(state = state, contentPadding = PaddingValues(horizontal = 12.dp), horizontalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.padding(top = 12.dp)) {
        items(stops) { s ->
            val min = ((s.num("end") - s.num("start")) / 60).toInt(); val color = hex(s.text("color")); val on = s.flag("now")
            Column(Modifier.width((min * 2.1f).coerceIn(92f, 190f).dp).height(74.dp).alpha(if (s.flag("past")) .55f else 1f).clip(l.controlShape).background(if (on) color.copy(alpha = .22f).compositeOver(l.panel) else l.panel).clickable(s.has("course")) { n.open(Place.Course(s.text("course"))) }.semantics(mergeDescendants = true) {}) {
                Box(Modifier.fillMaxWidth().height(4.dp).background(if (s.flag("quiet")) l.line else color))
                Column(Modifier.padding(horizontal = 10.dp, vertical = 7.dp)) { Small(s.text("time")); Text(s.text("title"), style = MaterialTheme.typography.bodyMedium, fontWeight = if (on) FontWeight.SemiBold else FontWeight.Medium, maxLines = 2, overflow = TextOverflow.Ellipsis) }
            }
        }
    }
}
private fun Color.compositeOver(b: Color) = androidx.compose.ui.graphics.lerp(b, copy(alpha = 1f), alpha)
@Composable private fun StopRow(s: J, n: Nexus) = Row(Modifier.fillMaxWidth().alpha(if (s.flag("past")) .55f else 1f).clickable(s.has("course")) { n.open(Place.Course(s.text("course"))) }.padding(horizontal = 16.dp, vertical = 9.dp), verticalAlignment = Alignment.CenterVertically) {
    Text(s.text("time"), Modifier.width(76.dp), color = LocalLook.current.quiet, style = MaterialTheme.typography.bodyMedium); Box(Modifier.width(4.dp).height(34.dp).background(hex(s.text("color")), LocalLook.current.controlShape))
    Column(Modifier.padding(start = 12.dp).weight(1f)) { Text(s.text("title"), fontWeight = if (s.flag("now")) FontWeight.SemiBold else null, maxLines = 1, overflow = TextOverflow.Ellipsis); if (s.has("place")) Small(s.text("place")) }
    if (s.flag("now")) Text("${s.int("left")} min left", color = LocalLook.current.accent, style = MaterialTheme.typography.bodyMedium)
}
@Composable fun GradeRow(x: J, onClick: (() -> Unit)? = null) = Row(Modifier.fillMaxWidth().then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier).padding(horizontal = 16.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
    val l = LocalLook.current
    Column(Modifier.weight(1f)) { Text(x.text("title"), maxLines = 2, overflow = TextOverflow.Ellipsis); Row(verticalAlignment = Alignment.CenterVertically) { if (x.has("name")) { Box(Modifier.size(7.dp).background(hex(x.text("color")), androidx.compose.foundation.shape.CircleShape)); Spacer(Modifier.width(6.dp)); Small(x.text("name")) } else Small(x.text("on")) } }
    if (x.has("from")) Text(x.text("from") + "  →  ", color = l.quiet, style = MaterialTheme.typography.bodyMedium); Text(x.text("to"), fontWeight = FontWeight.SemiBold)
}

@Composable fun TasksScreen(n: Nexus) {
    var filter by rememberSaveable("all"); val t = n.answer("tasks", "filter" to filter); val l = LocalLook.current
    Column {
        Title("Tasks") { IcoButton(Ic.Clock, "Focus") { n.open(Place.Focus()) }; IcoButton(Ic.Folder, "Projects") { n.open(Place.Projects) }; IcoButton(Ic.Search, "Search") { n.open(Place.Search) } }
        Chips(t?.list("filters")?.map { it.text("id") to it.text("name") } ?: emptyList(), filter) { filter = it }
        val s = t?.list("sections") ?: return@Column
        LazyColumn(Modifier.fillMaxSize()) {
            if (s.isEmpty()) item { Nothing(if (filter == "done") "Nothing done yet" else "Nothing to do") }
            for (x in s) { item(x.text("kind")) { Head(x.text("title"), x.int("count"), danger = x.text("kind") == "overdue") }; item(x.text("kind") + "-list") { Works(x.list("items"), n) } }
            item { Spacer(Modifier.height(96.dp)) }
        }
    }
}
@Composable fun rememberSaveable(first: String) = androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(first) }

@Composable fun WorkScreen(ref: String, n: Nexus) {
    val a = n.answer("work", "ref" to ref) ?: return; val l = LocalLook.current; var menu by remember { mutableStateOf(false) }
    if (a.flag("gone")) { LaunchedEffect(Unit) { n.back() }; return }
    val w = a.obj("work") ?: return; val done = w.flag("done"); val mine = w.flag("mine"); val url = w.maybe("url"); val signed = n.school?.flag("signedIn") == true; val isTalk = url?.contains("/discussion/") == true
    val live = n.live("assignment", "ref" to ref, on = signed && !mine && url != null && !isTalk); val p = live.page; val talk = if (signed && isTalk) n.live("discussion", "url" to url) else null
    val mineFiles = p?.list("mine") ?: emptyList(); val newest = mineFiles.maxByOrNull { android.net.Uri.parse(it.text("url")).let { u -> if (u.isHierarchical) u.getQueryParameter("revision")?.toIntOrNull() ?: 0 else 0 } }?.text("url"); val said = if (newest != null && n.school?.flag("grades") == true) n.live("submission", "url" to newest) else null
    DisposableEffect(w.has("cover")) { n.onPicture = w.has("cover"); onDispose { n.onPicture = false } }
    LazyColumn(Modifier.fillMaxSize().imePadding()) {
        item {
            Box { if (w.has("cover")) { Art(w.obj("cover"), Modifier.fillMaxWidth().height(148.dp)); Box(Modifier.fillMaxWidth().height(148.dp).background(Brush.verticalGradient(listOf(Color.Black.copy(alpha = .45f), Color.Transparent)))) }
                Row(Modifier.statusBarsPadding().padding(4.dp)) { val c = if (w.has("cover")) Color.White else l.ink; IcoButton(Ic.Back, "Back", tint = c) { n.back() }; Spacer(Modifier.weight(1f)); if (!done) IcoButton(Ic.Clock, "Focus on this", tint = c) { n.open(Place.Focus(ref)) }; if (mine) IcoButton(Ic.Edit, "Edit", tint = c) { n.sheet = Sheet.Task(ref) }; Box { IcoButton(Ic.More, "More", tint = c) { menu = true }; WorkMenu(w, n, menu) { menu = false } } } }
            Column(Modifier.padding(horizontal = 20.dp, vertical = 14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                if (w.has("course")) Text(w.text("course"), if (w.has("courseID")) Modifier.clickable { n.open(Place.Course(w.text("courseID"))) } else Modifier, color = hex(w.text("color")), fontWeight = FontWeight.SemiBold)
                Text(w.text("title"), style = MaterialTheme.typography.headlineMedium)
                Text(w.text("dueLong"), color = if (w.flag("late") || w.flag("missing")) l.danger else l.quiet)
                val facts = listOfNotNull(w.maybe("score")?.let { "Score $it" }, w.maybe("handIn"), w.maybe("folder"), w.maybe("project"), w.maybe("repeats")?.let { "Repeats $it" }).filter { it.isNotEmpty() }; if (facts.isNotEmpty()) Small(facts.joinToString(" · "))
                Row(Modifier.padding(top = 10.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Button({ n.act("done", "ref" to ref, "done" to !done) }, shape = l.controlShape, colors = if (done) ButtonDefaults.buttonColors(l.raised, l.ink) else ButtonDefaults.buttonColors(), modifier = Modifier.heightIn(min = 48.dp)) { Ico(Ic.Check, null, Modifier.padding(end = 8.dp).size(20.dp), if (done) l.ink else l.onAccent); Text(if (done) "Done" else "Mark done") }
                    val hand = p?.maybe("submit")?.ifEmpty { null }
                    if (hand != null) FilledTonalButton({ n.link(hand, w.text("title")) }, shape = l.controlShape, modifier = Modifier.heightIn(min = 48.dp)) { Ico(Ic.Open, null, Modifier.padding(end = 8.dp).size(18.dp)); Text(if (mineFiles.isEmpty()) "Hand in" else "Hand in again") }
                    else if (url != null) FilledTonalButton({ n.link(url, w.text("title")) }, shape = l.controlShape, modifier = Modifier.heightIn(min = 48.dp)) { Ico(Ic.Open, null, Modifier.padding(end = 8.dp).size(18.dp)); Text("Schoology") }
                }
            }
        }
        // Lists show only the beginning of a long text; the page itself has the rest.
        val whole = p?.text("text") ?: ""; val short = w.text("text"); val cut = w.flag("preview") || short.isBlank(); val words = if (cut && whole.length >= short.length) whole else short
        if (words.isNotBlank()) item { Panel { androidx.compose.foundation.text.selection.SelectionContainer { Text(linked(words, l), Modifier.padding(16.dp, 10.dp), style = MaterialTheme.typography.bodyLarge) }
            val pics = p?.int("pictures") ?: 0; if (words == short && w.flag("preview") && url != null) TextButton({ n.link(url, w.text("title")) }, Modifier.padding(start = 4.dp)) { Text("Read all on Schoology") } else if (pics > 0 && url != null) TextButton({ n.link(url, w.text("title")) }, Modifier.padding(start = 4.dp)) { Text(if (pics == 1) "1 picture on Schoology" else "$pics pictures on Schoology") } } }
        val files = (w.list("files") + (p?.list("links") ?: emptyList())).distinctBy { it.text("url") }; if (files.isNotEmpty()) { item { Head("Attachments", files.size) }; item { Panel { for (f in files) FileLine(f, n) } } }
        if (mineFiles.isNotEmpty()) { item { Head("Handed in", mineFiles.size) }; item { Panel { for (f in mineFiles) FileLine(f, n) } } }
        val feedback = said?.items ?: emptyList(); if (feedback.isNotEmpty()) { item { Head("Feedback") }; item { TalkList(feedback, n) } }
        val rubric = p?.list("criteria") ?: emptyList(); if (rubric.isNotEmpty()) { item { Head("Rubric") }; item { Panel { for (r in rubric) Column(Modifier.padding(16.dp, 8.dp)) { Text(r.text("title"), fontWeight = FontWeight.SemiBold); if (r.text("about").isNotEmpty()) Small(r.text("about")); for (x in r.list("levels")) Text(listOf(x.text("title"), x.text("about")).filter { it.isNotEmpty() }.joinToString(": "), Modifier.padding(top = 4.dp), color = l.quiet, style = MaterialTheme.typography.bodyMedium) } } } }
        val talked = p?.list("talk") ?: emptyList(); if (talked.isNotEmpty()) { item { Head("Comments", talked.size) }; item { TalkList(talked, n) } }
        talk?.page?.let { d -> item { TalkBody(d, url!!, w.text("title"), n) } }
        if (live.a?.has("problem") == true || talk != null) item { LiveState(talk ?: live, n) }
        val plans = w.list("plans"); if (plans.isNotEmpty() || !done) item { Head("Time set aside") }
        if (plans.isNotEmpty() || !done) item { Panel { for (x in plans) Line(x.text("words"), icon = if (x.flag("done")) Ic.Check else Ic.Clock) { Row { if (!x.flag("done")) IcoButton(Ic.Check, "Done: ${x.text("words")}", tint = l.quiet) { n.act("plan.done", "id" to x.text("id")) }; IcoButton(Ic.Close, "Delete ${x.text("words")}", tint = l.quiet) { n.act("plan.delete", "id" to x.text("id")) } } }; if (!done) Line("Set time aside", icon = Ic.Plus, onClick = { n.sheet = Sheet.Plan(ref) }) } }
        item { Head(if (mine) "Notes" else "My notes") }
        item { Notes(w.text("notes")) { v -> if (mine) n.act("task.save", "id" to w.text("id"), "notes" to v) else n.act("work.save", "ref" to ref, "notes" to v) } }
        item { if (w.has("checked")) Small("      " + w.text("checked")); Spacer(Modifier.height(48.dp)) }
    }
}
@Composable fun FileLine(f: J, n: Nexus) = Line(f.text("title"), f.maybe("of"), if (f.text("title").contains('.')) Ic.File else Ic.Link, { n.link(f.text("url"), f.text("title")) }) { Ico(Ic.Open, null, Modifier.size(18.dp), LocalLook.current.quiet) }
@Composable private fun Notes(now: String, save: (String) -> Unit) {
    var t by remember(now) { mutableStateOf(now) }
    Column(Modifier.padding(horizontal = 12.dp)) { OutlinedTextField(t, { t = it }, Modifier.fillMaxWidth(), placeholder = { Text("Only for you") }, minLines = 2, shape = LocalLook.current.shape); if (t != now) TextButton({ save(t) }, Modifier.align(Alignment.End)) { Text("Save") } }
}

@Composable fun SearchScreen(n: Nexus) {
    var q by rememberSaveable(""); val r = n.answer("search", "text" to q)?.list("results") ?: emptyList(); val f = remember { androidx.compose.ui.focus.FocusRequester() }; LaunchedEffect(Unit) { f.requestFocus() }
    Column(Modifier.statusBarsPadding()) {
        Row(Modifier.padding(end = 16.dp), verticalAlignment = Alignment.CenterVertically) { IcoButton(Ic.Back, "Back") { n.back() }; TextField(q, { q = it }, Modifier.weight(1f).focusRequester(f), placeholder = { Text("Search everything") }, singleLine = true, colors = TextFieldDefaults.colors(focusedContainerColor = Color.Transparent, unfocusedContainerColor = Color.Transparent)) }
        LazyColumn { if (q.length > 1 && r.isEmpty()) item { Nothing("Nothing found") }
            items(r) { x -> Line(x.text("title"), x.text("sub").take(120), when { x.has("url") -> if (x.text("materialKind") == "folder") Ic.Folder else Ic.File; x.has("course") -> Ic.Courses; x.has("ref") -> Ic.Tasks; else -> Ic.Calendar }, { when { x.has("url") -> n.material(J(org.json.JSONObject().put("kind", x.text("materialKind")).put("url", x.text("url")).put("title", x.text("title")).apply { if (x.has("folder")) put("folder", x.text("folder")) }), x.text("in")); x.has("ref") -> n.open(Place.Work(x.text("ref"))); x.has("course") -> n.open(Place.Course(x.text("course"))); else -> { n.go(Tab.Calendar) } } }) } }
    }
}
