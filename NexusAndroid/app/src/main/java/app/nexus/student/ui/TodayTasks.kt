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
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.semantics.testTag
import app.nexus.student.core.J

@Composable fun TodayScreen(n: Nexus, wide: Boolean) {
    val t = n.answer("today") ?: return; val l = LocalLook.current; val line = t.obj("line"); val stops = line?.list("stops") ?: emptyList()
    val out = n.school?.flag("signedIn") != true; val courses = t.list("courses"); val grades = t.list("grades")
    val blocks = t.list("blocks").filter { it.flag("on") }.map { it.text("id") }
    val first: LazyListScope.() -> Unit = {
        item { Opening(t.text("date"), t.text("sentence")) { if (!LocalSide.current) { if (!out) IcoButton(Ic.Mail, "Inbox") { n.open(Place.Inbox) }; IcoButton(Ic.Look, "Customize") { n.openStudio() } }; IcoButton(Ic.Search, "Search") { n.open(Place.Search) }; if (!LocalSide.current) IcoButton(Ic.Settings, "Settings") { n.open(Place.Settings) } } }
        item { FocusStrip(n); SchoolStrip(n); BreakQuestion(n) }
    }
    val todo: @Composable () -> Unit = { Column {
        if (t.has("nothing")) Nothing(if (t.flag("empty") && out) "" else t.text("nothing"), if (t.flag("empty") && out) "Add a task, or sign in to Schoology." else "") { if (t.flag("empty") && out) Button({ n.open(Place.SignIn(false)) }, shape = l.pill) { Text("Sign in to Schoology") } }
        for (s in t.list("lists")) { Head(s.text("title"), s.int("count"), danger = s.text("kind") == "overdue"); Works(s.list("items"), n); if (s.int("count") > s.list("items").size) TextButton({ n.go(Tab.Tasks) }, Modifier.padding(start = 12.dp)) { Text("All ${s.int("count")}") } }
        if (grades.isNotEmpty()) { Head("New grades"); Panel { for (x in grades) GradeRow(x) { n.open(Place.Course(x.text("course"))) } } }
    } }
    val events = t.list("events"); val projects = t.list("projects")
    val ahead: @Composable () -> Unit = { if (events.isNotEmpty()) Column { Head("Events"); Panel { for (x in events) Line(x.text("title"), listOf(x.text("when"), x.text("sub")).filter { it.isNotEmpty() }.joinToString(" · "), Ic.Calendar, { n.go(Tab.Calendar) }, tint = hex(x.text("color"))) } } }
    val bigger: @Composable () -> Unit = { if (projects.isNotEmpty()) Column { Head("Projects"); Panel { for (x in projects) ProjectLine(x, n) } } }
    val week: @Composable () -> Unit = { t.obj("progress")?.let { p -> Column { Head("This week"); WeekProgress(p, t.list("progressKinds"), n) } } }
    BoxWithConstraints { val room = maxWidth; if (wide && room >= 640.dp && !t.flag("oneColumn")) {
        // The day across the page; under it the courses, and beside them what there is to do.
        val beside = blocks.filter { it == "todo" || it == "progress" }.let { if (t.flag("arranged")) it else it.sortedBy { b -> b == "todo" } }; val hasCourses = "courses" in blocks && courses.isNotEmpty(); val column = if (room >= 1000.dp) 388.dp else if (room >= 820.dp) 340.dp else 310.dp
        LazyColumn(Modifier.fillMaxSize()) { first(); if ("day" in blocks) item { DayStrip(line, n, true) }
            item { Row {
                val main = blocks.filter { it == "courses" && hasCourses || it == "events" && events.isNotEmpty() || it == "projects" && projects.isNotEmpty() }
                if (main.isNotEmpty()) { Column(Modifier.weight(1f)) { for (b in main) when (b) { "events" -> ahead(); "projects" -> bigger(); else -> Box(Modifier.padding(start = 16.dp, top = 18.dp)) { CourseGrid(courses, n, (((room - column - 16.dp) / 190.dp).toInt()).coerceIn(1, 4)) } } }; Column(Modifier.width(column)) { for (b in beside) if (b == "todo") todo() else week() } }
                else { if ("todo" in beside) Box(Modifier.weight(1f)) { todo() }; if ("progress" in beside && t.has("progress")) Box(Modifier.width(column)) { week() } }
            } }
            item { Spacer(Modifier.height(40.dp)) } }
    } else LazyColumn(Modifier.fillMaxSize()) { first()
        for (b in blocks) item(b) { when (b) { "day" -> DayStrip(line, n, false); "todo" -> todo(); "progress" -> week(); "events" -> ahead(); "projects" -> bigger()
            "courses" -> if (courses.isNotEmpty()) Column { Head("Courses"); LazyRow(contentPadding = PaddingValues(horizontal = 16.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) { items(courses, { it.text("id") }) { CourseCard(it, n, Modifier.width(196.dp), 92.dp) } } } } }
        item { Spacer(Modifier.height(32.dp)) } } }
}
@Composable private fun CourseGrid(all: List<J>, n: Nexus, across: Int) = Column(verticalArrangement = Arrangement.spacedBy(16.dp)) { for (r in all.chunked(across)) Row(horizontalArrangement = Arrangement.spacedBy(16.dp)) { for (c in r) CourseCard(c, n, Modifier.weight(1f), 112.dp); repeat(across - r.size) { Spacer(Modifier.weight(1f)) } } }

/** What of a ring or bar is not filled yet: its own color, strong enough to be seen on white and on black. */
private const val Track = .34f
/** The week, drawn as the student likes it: rings, a bar for each course, or one line. Held, it offers the others. */
@OptIn(ExperimentalFoundationApi::class)
@Composable private fun WeekProgress(p: J, kinds: List<J>, n: Nexus) {
    val l = LocalLook.current; var menu by remember { mutableStateOf(false) }; val rings = p.list("rings"); val ink = { r: J -> if (r.has("color")) hex(r.text("color")) else l.accent }; val said = "${p.int("done")} of ${p.int("total")} done this week. ${p.text("words")}"
    Box { Panel(Modifier.combinedClickable(remember { androidx.compose.foundation.interaction.MutableInteractionSource() }, null, onLongClick = { menu = true }, onLongClickLabel = "Change how it looks") {}) { when (p.text("kind")) {
        "line" -> Column(Modifier.padding(16.dp, 12.dp).semantics(mergeDescendants = true) { contentDescription = said }) {
            Row(Modifier.clearAndSetSemantics {}, verticalAlignment = Alignment.Bottom) { Text("${p.int("percent")}%", Modifier.weight(1f), style = MaterialTheme.typography.titleLarge); Small("${p.int("done")} of ${p.int("total")} done") }
            Row(Modifier.padding(top = 8.dp).fillMaxWidth().height(10.dp).clip(l.pill).background(l.line)) { val total = maxOf(1, p.int("total")); for (r in rings) if (r.int("done") > 0) Box(Modifier.weight(r.int("done").toFloat()).fillMaxHeight().background(ink(r))); val left = total - rings.sumOf { it.int("done") }; if (left > 0) Spacer(Modifier.weight(left.toFloat())) }
        }
        "bars" -> Column(Modifier.padding(horizontal = 12.dp, vertical = 8.dp)) { for (r in rings) Column(Modifier.fillMaxWidth().clip(l.controlShape).clickable(r.has("course")) { n.open(Place.Course(r.text("course"))) }.padding(horizontal = 4.dp, vertical = 7.dp).semantics(mergeDescendants = true) {}) {
            Row { Text(r.text("name"), Modifier.weight(1f), style = MaterialTheme.typography.bodyMedium, maxLines = 1, overflow = TextOverflow.Ellipsis); Small("${r.int("done")}/${r.int("total")}") }
            Box(Modifier.padding(top = 5.dp).fillMaxWidth().height(7.dp).clip(l.pill).background(ink(r).copy(alpha = Track))) { Box(Modifier.fillMaxWidth(r.num("part").toFloat().coerceIn(0f, 1f)).fillMaxHeight().clip(l.pill).background(ink(r))) }
        } }
        else -> WeekRings(p, n)
    } }
        DropdownMenu(menu, { menu = false }) { for (k in kinds) Choice(k.text("name"), if (k.flag("on")) Ic.Check else null) { menu = false; n.act("progress.kind", "kind" to k.text("id")) } } }
}

/** A ring for each course, one inside the other, filled as its work for the week is finished. */
@Composable private fun WeekRings(p: J, n: Nexus) {
    val l = LocalLook.current; val rings = p.list("rings"); val ink = { r: J -> if (r.has("color")) hex(r.text("color")) else l.accent }
    BoxWithConstraints { val narrow = maxWidth < 330.dp; Row(Modifier.fillMaxWidth().padding(if (narrow) 12.dp else 16.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(if (narrow) 100.dp else 132.dp).semantics(mergeDescendants = true) { contentDescription = "${p.int("done")} of ${p.int("total")} done this week. ${p.text("words")}" }, contentAlignment = Alignment.Center) {
            androidx.compose.foundation.Canvas(Modifier.fillMaxSize()) {
                val step = minOf(size.width * .078f, size.width * .28f / maxOf(1, rings.size)); val wide = minOf(size.width * .056f, step * .72f)
                rings.forEachIndexed { i, r -> val at = wide / 2 + i * step; val box = androidx.compose.ui.geometry.Size(size.width - 2 * at, size.height - 2 * at); val stroke = androidx.compose.ui.graphics.drawscope.Stroke(wide, cap = androidx.compose.ui.graphics.StrokeCap.Round); val o = androidx.compose.ui.geometry.Offset(at, at)
                    drawArc(ink(r).copy(alpha = Track), 0f, 360f, false, o, box, style = stroke)
                    // A ring nothing is finished in yet still says whose it is: a dot where it will start.
                    if (r.num("part") <= 0) drawCircle(ink(r), wide / 2, androidx.compose.ui.geometry.Offset(size.width / 2, at)) else drawArc(ink(r), -90f, (r.num("part") * 360).toFloat(), false, o, box, style = stroke) }
            }
            Column(Modifier.clearAndSetSemantics {}, horizontalAlignment = Alignment.CenterHorizontally) { Text("${p.int("percent")}%", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold); Small("${p.int("done")}/${p.int("total")}", l.ink) }
        }
        Column(Modifier.padding(start = if (narrow) 8.dp else 16.dp).weight(1f)) {
            for (r in rings.take(8)) Row(Modifier.fillMaxWidth().clip(l.controlShape).clickable { if (r.has("course")) n.open(Place.Course(r.text("course"))) }.heightIn(min = 32.dp).padding(horizontal = 4.dp).semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.size(8.dp).background(ink(r), androidx.compose.foundation.shape.CircleShape)); Text(r.text("name"), Modifier.padding(horizontal = 8.dp).weight(1f), style = MaterialTheme.typography.bodyMedium, maxLines = 1, overflow = TextOverflow.Ellipsis); Small("${r.int("done")}/${r.int("total")}")
            }
        }
    } }
}

/** The day in one strip: what is on now with its picture and how long it still takes, and the rest beside or under it. Opened, the whole day. */
@Composable private fun DayStrip(line: J?, n: Nexus, wide: Boolean) {
    val l = LocalLook.current; val stops = line?.list("stops") ?: emptyList(); val hero = stops.firstOrNull { it.flag("now") } ?: stops.firstOrNull { !it.flag("past") }; val rest = stops.filter { !it.flag("past") && it !== hero }; var whole by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(false) }; val allDay = line?.list("allDay") ?: emptyList()
    if (hero == null && line?.has("note") != true && allDay.isEmpty()) return
    val next: @Composable (Modifier) -> Unit = { m -> Row(m, verticalAlignment = Alignment.CenterVertically) {
        Row(Modifier.weight(1f).horizontalScroll(rememberScrollState()).padding(start = 14.dp), horizontalArrangement = Arrangement.spacedBy(18.dp)) {
            for (a in allDay) Chip("All day", a.text("title"), null, hex(a.text("color")), null)
            for (s in rest) Chip(s.maybe("soon") ?: s.text("time"), s.text("title"), if (wide) s.maybe("place") else null, if (s.flag("quiet")) l.line else hex(s.text("color")), if (s.has("course")) ({ n.open(Place.Course(s.text("course"))) }) else null)
            if (rest.isEmpty() && allDay.isEmpty()) Text("Nothing after this", color = l.quiet, style = MaterialTheme.typography.bodyMedium)
        }
        if (stops.size > 1) IcoButton(if (whole) Ic.Up else Ic.Down, if (whole) "Less" else "The whole day", tint = l.quiet) { whole = !whole }
    } }
    Column(Modifier.padding(horizontal = 16.dp).fillMaxWidth().panel(l).clip(l.shape).semantics { testTag = "day" }) {
        if (line?.has("note") == true) Column(Modifier.padding(16.dp, 12.dp)) { Text(line.text("note"), style = MaterialTheme.typography.titleMedium); if (line.has("noteText")) Text(line.text("noteText"), color = l.quiet, style = MaterialTheme.typography.bodyMedium) }
        if (wide && hero != null) Row(Modifier.height(112.dp)) { Hero(hero, n, Modifier.weight(.42f).fillMaxHeight()); next(Modifier.weight(.58f).fillMaxHeight()) }
        else { if (hero != null) Hero(hero, n, Modifier.fillMaxWidth().height(104.dp)); if (stops.size > 1 && hero != null || allDay.isNotEmpty()) next(Modifier.fillMaxWidth().heightIn(min = 60.dp)) }
        androidx.compose.animation.AnimatedVisibility(whole, Modifier) { Column { HorizontalDivider(color = l.line); for (s in stops) StopRow(s, n); Spacer(Modifier.height(6.dp)) } }
    }
}
@Composable private fun Chip(time: String, title: String, place: String?, color: Color, go: (() -> Unit)?) = Row((if (go != null) Modifier.clickable(onClick = go) else Modifier).height(IntrinsicSize.Min).semantics(mergeDescendants = true) {}.padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
    Box(Modifier.width(4.dp).fillMaxHeight().background(color, LocalLook.current.pill)); Column(Modifier.padding(start = 10.dp)) { Small(time); Text(title, Modifier.widthIn(max = 170.dp), style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis); if (place != null) Small(place) }
}
/** What is on, or next: its picture, and how long. */
@Composable private fun Hero(s: J, n: Nexus, modifier: Modifier) {
    val now = s.flag("now"); val l = LocalLook.current
    Box(modifier.clickable(s.has("course")) { n.open(Place.Course(s.text("course"))) }.semantics(mergeDescendants = true) {}) {
        Art(s.obj("cover") ?: l.art ?: n.courses.firstOrNull()?.obj("cover"), Modifier.fillMaxSize(), moves = true)
        Box(Modifier.fillMaxSize().background(Brush.verticalGradient(0f to Color.Black.copy(alpha = .06f), .34f to Color.Black.copy(alpha = .44f), 1f to Color.Black.copy(alpha = .7f))))
        Row(Modifier.align(Alignment.BottomStart).fillMaxWidth().padding(start = 16.dp, end = 16.dp, bottom = 13.dp), verticalAlignment = Alignment.Bottom) {
            Column(Modifier.weight(1f)) {
                Text(if (now) "Now · until ${s.text("until")}" else "Next · ${s.text("time")}", color = Color.White.copy(alpha = .92f), style = MaterialTheme.typography.labelMedium, maxLines = 1)
                Text(s.text("title"), color = Color.White, style = MaterialTheme.typography.headlineSmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
                if (s.has("place")) Text(s.text("place"), color = Color.White.copy(alpha = .92f), style = MaterialTheme.typography.bodySmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            if (now) Row(Modifier.padding(start = 12.dp), verticalAlignment = Alignment.Bottom) { Text("${s.int("left")}", Modifier.alignByBaseline(), color = Color.White, style = MaterialTheme.typography.displaySmall, fontWeight = FontWeight.Light); Text(" min left", Modifier.alignByBaseline(), color = Color.White.copy(alpha = .92f), style = MaterialTheme.typography.labelMedium) }
            else if (s.has("soon")) Text(s.text("soon"), color = Color.White, style = MaterialTheme.typography.titleMedium)
        }
        if (now) Box(Modifier.align(Alignment.BottomStart).fillMaxWidth().height(3.dp).background(Color.White.copy(alpha = .3f))) { Box(Modifier.fillMaxWidth(s.num("part").toFloat().coerceIn(0f, 1f)).fillMaxHeight().background(Color.White)) }
    }
}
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
        val said = n.answer("tasks", "filter" to "all")?.list("sections"); fun count(k: String) = said?.firstOrNull { it.text("kind") == k }?.int("count") ?: 0
        Title("Tasks", if (said == null) " " else listOfNotNull(if (count("today") == 0) "Nothing due today" else "${count("today")} due today", if (count("overdue") > 0) "${count("overdue")} overdue" else null).joinToString(" · ")) { if (!LocalSide.current) { IcoButton(Ic.Clock, "Focus") { n.open(Place.Focus()) }; IcoButton(Ic.Folder, "Projects") { n.open(Place.Projects) } }; IcoButton(Ic.Search, "Search") { n.open(Place.Search) } }
        Tabs(t?.list("filters")?.map { it.text("id") to it.text("name") } ?: emptyList(), filter, Modifier.padding(horizontal = 16.dp).fillMaxWidth()) { filter = it }
        val s = t?.list("sections") ?: return@Column
        LazyColumn(Modifier.fillMaxSize()) {
            if (s.isEmpty()) item { Nothing(if (filter == "done") "Nothing done yet" else "Nothing to do") }
            for (x in s) { item(x.text("kind")) { Head(x.text("title"), x.int("count"), danger = x.text("kind") == "overdue") }; item(x.text("kind") + "-list") { Works(x.list("items"), n) } }
            item { Spacer(Modifier.height(32.dp)) }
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
    val hand = p?.maybe("submit")?.ifEmpty { null }; val color = hex(w.text("color"))
    val whole = p?.text("text") ?: ""; val short = w.text("text"); val cut = w.flag("preview") || short.isBlank(); val words = if (cut && whole.length >= short.length) whole else short
    val head: @Composable () -> Unit = { Column {
        val over = w.has("cover"); Box(Modifier.fillMaxWidth()) { if (over) { Art(w.obj("cover"), Modifier.matchParentSize()); Box(Modifier.matchParentSize().background(Brush.verticalGradient(0f to Color.Black.copy(alpha = .42f), .4f to Color.Black.copy(alpha = .3f), 1f to Color.Black.copy(alpha = .78f)))) }
            Column(Modifier.statusBarsPadding()) {
                Row(Modifier.padding(4.dp)) { val c = if (w.has("cover")) Color.White else l.ink; IcoButton(Ic.Back, "Back", tint = c) { n.back() }; Spacer(Modifier.weight(1f)); if (!done) IcoButton(Ic.Clock, "Focus on this", tint = c) { n.open(Place.Focus(ref)) }; if (mine) IcoButton(Ic.Edit, "Edit", tint = c) { n.sheet = Sheet.Task(ref) }; Box { IcoButton(Ic.More, "More", tint = c) { menu = true }; WorkMenu(w, n, menu) { menu = false } } }
                if (over) Column(Modifier.padding(start = 20.dp, end = 20.dp, bottom = 12.dp)) {
                    if (w.has("course")) Text(w.text("course"), if (w.has("courseID")) Modifier.clickable { n.open(Place.Course(w.text("courseID"))) } else Modifier, color = Color.White, style = MaterialTheme.typography.labelLarge)
                    Text(w.text("title"), Modifier.semantics { heading() }, color = Color.White, style = MaterialTheme.typography.headlineMedium, maxLines = 4, overflow = TextOverflow.Ellipsis); Text(w.text("dueLong"), color = Color.White.copy(alpha = .92f))
                }
            } }
        if (w.has("cover")) Box(Modifier.fillMaxWidth().height(3.dp).background(color))
    } }
    val title: @Composable () -> Unit = { Column(Modifier.padding(horizontal = 20.dp, vertical = 14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        if (!w.has("cover")) {
            if (w.has("course")) Text(w.text("course"), if (w.has("courseID")) Modifier.clickable { n.open(Place.Course(w.text("courseID"))) } else Modifier, color = hex(w.maybe("inkText") ?: w.text("color")), fontWeight = FontWeight.SemiBold)
            Text(w.text("title"), Modifier.semantics { heading() }, style = MaterialTheme.typography.headlineMedium)
            Text(w.text("dueLong"), color = if (w.flag("late") || w.flag("missing")) l.danger else l.quiet)
        }
        val facts = listOfNotNull(w.maybe("score")?.let { "Score $it" }, w.maybe("handIn"), w.maybe("folder"), w.maybe("project"), w.maybe("repeats")?.let { "Repeats $it" }).filter { it.isNotEmpty() }
        if (facts.isNotEmpty()) FlowRow(Modifier.padding(top = 2.dp), horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) { for (f in facts) Box(Modifier.clip(l.pill).background(l.raised).padding(horizontal = 11.dp, vertical = 4.dp)) { Small(f, l.ink) } }
        Row(Modifier.padding(top = 8.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Button({ n.act("done", "ref" to ref, "done" to !done) }, shape = l.pill, colors = if (done) ButtonDefaults.buttonColors(l.raised, l.ink) else ButtonDefaults.buttonColors(), modifier = Modifier.heightIn(min = 48.dp)) { Ico(Ic.Check, null, Modifier.padding(end = 8.dp).size(20.dp), if (done) l.ink else l.onAccent); Text(if (done) "Done" else "Mark done") }
            if (hand != null) FilledTonalButton({ n.link(hand, w.text("title")) }, shape = l.pill, modifier = Modifier.heightIn(min = 48.dp)) { Ico(Ic.Open, null, Modifier.padding(end = 8.dp).size(18.dp)); Text(if (mineFiles.isEmpty()) "Hand in" else "Hand in again") }
            else if (url != null) FilledTonalButton({ n.link(url, w.text("title")) }, shape = l.pill, modifier = Modifier.heightIn(min = 48.dp)) { Ico(Ic.Open, null, Modifier.padding(end = 8.dp).size(18.dp)); Text("Schoology") }
        }
    } }
    // What there is to read, and what belongs to it. A phone has them in one column, in this order; a tablet beside each other.
    val parts = buildList<Pair<Boolean, (@Composable () -> Unit)>> {
        fun read(c: @Composable () -> Unit) { add(Pair(false, c)) }
        fun beside(c: @Composable () -> Unit) { add(Pair(true, c)) }
        // Lists show only the beginning of a long text; the page itself has the rest.
        if (words.isNotBlank()) read { Panel { androidx.compose.foundation.text.selection.SelectionContainer { Text(linked(words, l), Modifier.padding(16.dp, 10.dp), style = MaterialTheme.typography.bodyLarge) }
            val pics = p?.int("pictures") ?: 0; if (words == short && w.flag("preview") && url != null) TextButton({ n.link(url, w.text("title")) }, Modifier.padding(start = 4.dp)) { Text("Read all on Schoology") } else if (pics > 0 && url != null) TextButton({ n.link(url, w.text("title")) }, Modifier.padding(start = 4.dp)) { Text(if (pics == 1) "1 picture on Schoology" else "$pics pictures on Schoology") } } }
        val files = (w.list("files") + (p?.list("links") ?: emptyList())).distinctBy { it.text("url") }; if (files.isNotEmpty()) beside { Head("Attachments", files.size); Panel { for (f in files) FileLine(f, n) } }
        if (mineFiles.isNotEmpty()) beside { Head("Handed in", mineFiles.size); Panel { for (f in mineFiles) FileLine(f, n) } }
        val feedback = said?.items ?: emptyList(); if (feedback.isNotEmpty()) beside { Head("Feedback"); TalkList(feedback, n) }
        val rubric = p?.list("criteria") ?: emptyList(); if (rubric.isNotEmpty()) read { Head("Rubric"); Panel { for (r in rubric) Column(Modifier.padding(16.dp, 8.dp)) { Text(r.text("title"), fontWeight = FontWeight.SemiBold); if (r.text("about").isNotEmpty()) Small(r.text("about")); for (x in r.list("levels")) Text(listOf(x.text("title"), x.text("about")).filter { it.isNotEmpty() }.joinToString(": "), Modifier.padding(top = 4.dp), color = l.quiet, style = MaterialTheme.typography.bodyMedium) } } }
        val talked = p?.list("talk") ?: emptyList(); if (talked.isNotEmpty()) read { Head("Comments", talked.size); TalkList(talked, n) }
        talk?.page?.let { d -> read { TalkBody(d, url!!, w.text("title"), n) } }
        if (live.a?.has("problem") == true || talk != null) read { LiveState(talk ?: live, n) }
        val plans = w.list("plans"); if (plans.isNotEmpty() || !done) beside { Head("Time set aside"); Panel { for (x in plans) Line(x.text("words"), icon = if (x.flag("done")) Ic.Check else Ic.Clock) { Row { if (!x.flag("done")) IcoButton(Ic.Check, "Done: ${x.text("words")}", tint = l.quiet) { n.act("plan.done", "id" to x.text("id")) }; IcoButton(Ic.Close, "Delete ${x.text("words")}", tint = l.quiet) { n.act("plan.delete", "id" to x.text("id")) } } }; if (!done) Line("Set time aside", icon = Ic.Plus, onClick = { n.sheet = Sheet.Plan(ref) }) } }
        beside { Head(if (mine) "Notes" else "My notes"); Notes(w.text("notes")) { v -> if (mine) n.act("task.save", "id" to w.text("id"), "notes" to v) else n.act("work.save", "ref" to ref, "notes" to v) }; if (w.has("checked")) Box(Modifier.padding(start = 20.dp, top = 8.dp)) { Small(w.text("checked")) } }
    }
    BoxWithConstraints { if (maxWidth >= 720.dp) Column(Modifier.fillMaxSize().imePadding().verticalScroll(rememberScrollState())) { head(); Row(Modifier.navigationBarsPadding().padding(bottom = 48.dp)) { Column(Modifier.weight(1f)) { title(); for ((side, c) in parts) if (!side) c() }; Column(Modifier.width(360.dp).padding(end = 8.dp)) { for ((side, c) in parts) if (side) c() } } }
        else LazyColumn(Modifier.fillMaxSize().imePadding()) { item { head(); title() }; for ((_, c) in parts) item { Column { c() } }; item { Spacer(Modifier.height(48.dp).navigationBarsPadding()) } } }
}
@Composable fun FileLine(f: J, n: Nexus) = Line(f.text("title"), f.maybe("of"), if (f.text("title").contains('.')) Ic.File else Ic.Link, { n.link(f.text("url"), f.text("title")) }) { Ico(Ic.Open, null, Modifier.size(18.dp), LocalLook.current.quiet) }
@Composable private fun Notes(now: String, save: (String) -> Unit) {
    var t by remember(now) { mutableStateOf(now) }
    Column(Modifier.padding(horizontal = 16.dp)) { OutlinedTextField(t, { t = it }, Modifier.fillMaxWidth(), placeholder = { Text("Only for you") }, minLines = 2, shape = LocalLook.current.shape); if (t != now) TextButton({ save(t) }, Modifier.align(Alignment.End)) { Text("Save") } }
}

@Composable fun SearchScreen(n: Nexus) {
    var q by rememberSaveable(""); val r = n.answer("search", "text" to q)?.list("results") ?: emptyList(); val f = remember { androidx.compose.ui.focus.FocusRequester() }; LaunchedEffect(Unit) { f.requestFocus() }
    Column(Modifier.statusBarsPadding()) {
        Row(Modifier.padding(end = 16.dp), verticalAlignment = Alignment.CenterVertically) { IcoButton(Ic.Back, "Back") { n.back() }; TextField(q, { q = it }, Modifier.weight(1f).focusRequester(f), placeholder = { Text("Search everything") }, singleLine = true, colors = TextFieldDefaults.colors(focusedContainerColor = Color.Transparent, unfocusedContainerColor = Color.Transparent)) }
        LazyColumn { if (q.length > 1 && r.isEmpty()) item { Nothing("Nothing found") }
            items(r) { x -> Line(x.text("title"), x.text("sub").take(120), when { x.has("url") -> if (x.text("materialKind") == "folder") Ic.Folder else Ic.File; x.has("course") -> Ic.Courses; x.has("ref") -> Ic.Tasks; else -> Ic.Calendar }, { when { x.has("url") -> n.material(J(org.json.JSONObject().put("kind", x.text("materialKind")).put("url", x.text("url")).put("title", x.text("title")).apply { if (x.has("folder")) put("folder", x.text("folder")) }), x.text("in")); x.has("ref") -> n.open(Place.Work(x.text("ref"))); x.has("course") -> n.open(Place.Course(x.text("course"))); else -> { n.go(Tab.Calendar) } } }) } }
    }
}
