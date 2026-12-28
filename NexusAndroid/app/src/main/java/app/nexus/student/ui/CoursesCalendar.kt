package app.nexus.student.ui

import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.lazy.grid.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.*
import app.nexus.student.core.J
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.temporal.TemporalAdjusters

@Composable fun CoursesScreen(n: Nexus) {
    val a = n.answer("courses") ?: return; val all = a.list("courses"); val hidden = a.list("hidden"); val l = LocalLook.current
    LazyVerticalGrid(GridCells.Adaptive(if (androidx.compose.ui.platform.LocalConfiguration.current.screenWidthDp >= 720) 230.dp else 160.dp), contentPadding = PaddingValues(start = 12.dp, end = 12.dp, bottom = 96.dp), horizontalArrangement = Arrangement.spacedBy(12.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        item(span = { GridItemSpan(maxLineSpan) }) { Title("Courses", modifier = Modifier.padding(end = 0.dp)) { IcoButton(Ic.Look, "Appearance") { n.open(Place.Appearance) } } }
        if (all.isEmpty()) item(span = { GridItemSpan(maxLineSpan) }) { Nothing("No courses yet", "They come from your computer or another device.") { FilledTonalButton({ n.open(Place.Sharing) }) { Text("Connect a device") } } }
        items(all, { it.text("id") }) { c -> CourseCard(c, n) }
        if (hidden.isNotEmpty()) item(span = { GridItemSpan(maxLineSpan) }) { Column { Head("Hidden", hidden.size, Modifier.padding(horizontal = 0.dp)); for (h in hidden) Line(h.text("name"), end = { TextButton({ n.act("course.save", "id" to h.text("id"), "hidden" to false) }) { Text("Show") } }) } }
    }
}
@OptIn(ExperimentalFoundationApi::class)
@Composable private fun CourseCard(c: J, n: Nexus) {
    val l = LocalLook.current
    Column(Modifier.panel(l).clip(l.shape).combinedClickable(onLongClick = { n.sheet = Sheet.Course(c) }, onLongClickLabel = "Change") { n.open(Place.Course(c.text("id"))) }.semantics(mergeDescendants = true) {}) {
        Art(c.obj("cover"), Modifier.fillMaxWidth().height(96.dp), width = 500)
        Box(Modifier.fillMaxWidth().height(3.dp).background(hex(c.text("color"))))
        Column(Modifier.padding(horizontal = 12.dp, vertical = 10.dp).heightIn(min = 92.dp)) {
            Text(c.text("name"), style = MaterialTheme.typography.titleSmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (c.has("percent") || c.has("letter")) Row(verticalAlignment = Alignment.Bottom) { Text(c.maybe("percent") ?: c.text("letter"), style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Light); if (c.has("percent") && c.has("letter")) Text(c.text("letter"), Modifier.padding(start = 6.dp, bottom = 3.dp), color = l.quiet, style = MaterialTheme.typography.bodyMedium) }
            Spacer(Modifier.weight(1f, false).height(4.dp))
            val x = c.obj("next"); Text(if (x == null) "Nothing due" else x.text("title"), color = if (x == null) l.quiet else l.ink, style = MaterialTheme.typography.bodySmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (x != null) Small(x.text("due"), if (x.flag("late")) l.danger else l.quiet)
        }
    }
}

@Composable fun CourseScreen(id: String, n: Nexus) {
    val a = n.answer("course", "id" to id) ?: return; val l = LocalLook.current; if (a.flag("gone")) { LaunchedEffect(Unit) { n.back() }; return }
    val c = a.obj("course") ?: return; val folders = c.list("folders"); val changes = c.list("changes")
    val parts = listOfNotNull("work" to "Work", if (folders.any { it.list("files").isNotEmpty() || it.text("name") != "Not in a folder" }) "materials" to "Materials" else null, if (c.has("percent") || c.has("letter") || changes.isNotEmpty()) "grades" to "Grades" else null)
    var part by rememberSaveable("work")
    LazyColumn(Modifier.fillMaxSize()) {
        item {
            Box(Modifier.fillMaxWidth().height(230.dp)) {
                Art(c.obj("cover"), Modifier.fillMaxSize(), moves = true); Box(Modifier.fillMaxSize().background(Brush.verticalGradient(0f to Color.Black.copy(alpha = .4f), .35f to Color.Transparent, 1f to Color.Black.copy(alpha = .75f))))
                Row(Modifier.statusBarsPadding().padding(4.dp)) { IcoButton(Ic.Back, "Back", tint = Color.White) { n.back() }; Spacer(Modifier.weight(1f)); if (c.has("url")) IcoButton(Ic.Open, "Open in Schoology", tint = Color.White) { n.web(c.text("url")) }; IcoButton(Ic.Look, "Change the picture and color", tint = Color.White) { n.sheet = Sheet.Course(c) } }
                Row(Modifier.align(Alignment.BottomStart).padding(20.dp, 14.dp), verticalAlignment = Alignment.Bottom) { Text(c.text("name"), Modifier.weight(1f).semantics { heading() }, color = Color.White, style = MaterialTheme.typography.headlineMedium); if (c.has("percent") || c.has("letter")) Text(c.maybe("percent") ?: c.text("letter"), color = Color.White, style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Light) }
            }
        }
        if (parts.size > 1) item { Chips(parts, part, Modifier.padding(top = 14.dp)) { part = it } }
        when (part) {
            "materials" -> for (f in folders) { item { Head(f.text("name")) }; item { Panel { for (x in f.list("files")) FileLine(x, n); for (w in f.list("items")) key(w.text("ref")) { WorkRow(w, n, showsCourse = false) } } } }
            "grades" -> {
                item { Panel(Modifier.padding(top = 14.dp)) { Row(Modifier.padding(16.dp, 10.dp), verticalAlignment = Alignment.CenterVertically) { Column(Modifier.weight(1f)) { Text(c.maybe("percent") ?: c.text("letter"), style = MaterialTheme.typography.displaySmall, fontWeight = FontWeight.Light); Small(listOf(c.text("letter"), c.text("period"), c.text("read")).filter { it.isNotEmpty() }.joinToString(" · ")) }; Spark(c.numbers("series"), hex(c.text("ink")), Modifier.width(120.dp).height(48.dp)) } } }
                if (changes.isNotEmpty()) { item { Head("Changes") }; item { Panel { for (g in changes) GradeRow(g) } } }
            }
            else -> { val s = c.list("work"); if (s.isEmpty()) item { Nothing("No open work") }; for (x in s) { item { Head(x.text("title"), x.int("count"), danger = x.text("kind") == "overdue") }; item { Panel { for (w in x.list("items")) key(w.text("ref")) { WorkRow(w, n, showsCourse = false) } } } } }
        }
        item { Spacer(Modifier.height(48.dp)) }
    }
}
@Composable private fun Spark(v: List<Double>, color: Color, modifier: Modifier) { if (v.size > 1) Canvas(modifier) { val lo = v.min(); val hi = maxOf(v.max(), lo + 1); val p = Path(); v.forEachIndexed { i, d -> val x = size.width * i / (v.size - 1); val y = size.height * (1 - ((d - lo) / (hi - lo)).toFloat()) * .85f + size.height * .07f; if (i == 0) p.moveTo(x, y) else p.lineTo(x, y); if (i == v.size - 1) drawCircle(color, 3.5.dp.toPx(), Offset(x, y)) }; drawPath(p, color, style = Stroke(2.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round)) } }

// MARK: Calendar

@Composable fun CalendarScreen(n: Nexus, wide: Boolean) {
    var at by androidx.compose.runtime.saveable.rememberSaveable(stateSaver = androidx.compose.runtime.saveable.Saver<LocalDate, String>({ it.toString() }, { LocalDate.parse(it) })) { mutableStateOf(n.today) }; var month by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(false) }
    var starts by remember { mutableStateOf(DayOfWeek.SUNDAY) }
    val first = if (month) at.withDayOfMonth(1).with(TemporalAdjusters.previousOrSame(starts)) else at.with(TemporalAdjusters.previousOrSame(starts))
    val a = n.answer("days", "from" to first.toString(), "days" to if (month) 42 else 7, "hours" to !month, "month" to at.toString()); val days = a?.list("days") ?: emptyList()
    LaunchedEffect(a?.int("weekStart")) { a?.int("weekStart")?.let { if (it > 0) starts = if (it == 1) DayOfWeek.SUNDAY else DayOfWeek.of(it - 1) } }
    val one = days.firstOrNull { it.text("day") == at.toString() }
    Column(Modifier.fillMaxSize()) {
        Title(a?.text("title") ?: "") {
            if (at != n.today) TextButton({ at = n.today }) { Text("Today") }
            IcoButton(Ic.Back, if (month) "Month before" else "Week before") { at = if (month) at.minusMonths(1) else at.minusWeeks(1) }; IcoButton(Ic.Next, if (month) "Next month" else "Next week") { at = if (month) at.plusMonths(1) else at.plusWeeks(1) }
            IcoButton(if (month) Ic.Today else Ic.Calendar, if (month) "Show the day" else "Show the month") { month = !month }
        }
        if (month) {
            Row(Modifier.padding(horizontal = 10.dp)) { for (d in days.take(7)) Text(d.text("weekday").take(if (wide) 3 else 1), Modifier.weight(1f), color = LocalLook.current.quiet, style = MaterialTheme.typography.labelMedium, textAlign = androidx.compose.ui.text.style.TextAlign.Center) }
            for (w in days.chunked(7)) Row(Modifier.padding(horizontal = 10.dp)) { for (d in w) DayCell(d, d.text("day") == at.toString(), LocalDate.parse(d.text("day")).month == at.month, Modifier.weight(1f)) { at = LocalDate.parse(d.text("day")) } }
            LazyColumn(Modifier.weight(1f)) { item { Head(one?.text("name") ?: "") }; item { DayList(one, n) }; item { Spacer(Modifier.height(96.dp)) } }
        } else if (wide) { Row(Modifier.padding(start = 58.dp, end = 10.dp)) { for (d in days) DayCell(d, d.flag("today"), true, Modifier.weight(1f), d.text("weekday")) { at = LocalDate.parse(d.text("day")) } }; Hours(days, a?.int("nowMinute") ?: 0, n, Modifier.weight(1f)) }
        else {
            Row(Modifier.padding(horizontal = 10.dp)) { for (d in days) DayCell(d, d.text("day") == at.toString(), true, Modifier.weight(1f), d.text("weekday")) { at = LocalDate.parse(d.text("day")) } }
            if (one != null) { val quiet = one.list("items").filter { it.flag("allDay") || it.flag("deadline") && it.text("time") == "Tonight" }
                Text(listOf(one.text("name"), one.maybe("closed") ?: one.text("label")).filter { it.isNotEmpty() }.joinToString(" · "), Modifier.padding(20.dp, 10.dp, 20.dp, 6.dp), color = LocalLook.current.quiet)
                if (quiet.isNotEmpty()) Column(Modifier.padding(horizontal = 12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) { for (x in quiet.take(3)) Block(x, Modifier.fillMaxWidth().height(36.dp), n, one, true); if (quiet.size > 3) Small("   and ${quiet.size - 3} more") }
                Hours(listOf(one), a?.int("nowMinute") ?: 0, n, Modifier.weight(1f)) }
        }
    }
}
@Composable private fun DayCell(d: J, on: Boolean, inMonth: Boolean, modifier: Modifier, name: String? = null, go: () -> Unit) {
    val l = LocalLook.current; val today = d.flag("today"); val things = d.list("items").filter { !it.flag("class") }
    Column(modifier.clip(l.controlShape).clickable(onClick = go).semantics(mergeDescendants = true) { selected = on; contentDescription = d.text("name") + ", ${things.size}" }.padding(vertical = 4.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        if (name != null) Text(name.take(3), color = l.quiet, style = MaterialTheme.typography.labelMedium)
        Box(Modifier.padding(2.dp).size(34.dp).background(if (on) l.accent else Color.Transparent, CircleShape), contentAlignment = Alignment.Center) { Text("${d.int("number")}", color = when { on -> l.onAccent; today -> l.accent; !inMonth || d.has("closed") -> l.quiet.copy(alpha = if (inMonth) 1f else .5f); else -> l.ink }, fontWeight = if (today || on) FontWeight.Bold else null) }
        Row(Modifier.height(6.dp), horizontalArrangement = Arrangement.spacedBy(3.dp)) { for (x in things.take(3)) Box(Modifier.size(5.dp).background(hex(x.text("color")).copy(alpha = if (x.flag("done")) .4f else 1f), CircleShape)) }
    }
}
private fun openItem(x: J, d: J?, n: Nexus) { when { x.has("ref") -> n.open(Place.Work(x.text("ref"))); x.has("event") -> n.sheet = Sheet.Event(x.obj("event"), x.text("title"), LocalDate.parse(d?.text("day") ?: n.today.toString())); x.has("course") -> n.open(Place.Course(x.text("course"))) } }
@Composable private fun DayList(d: J?, n: Nexus) {
    val all = d?.list("items") ?: emptyList(); if (d != null && all.isEmpty()) Nothing(d.maybe("closed") ?: "Nothing on this day") else Panel { for (x in all) Row(Modifier.fillMaxWidth().clickable { openItem(x, d, n) }.padding(horizontal = 16.dp, vertical = 9.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.width(4.dp).height(34.dp).background(hex(x.text("color")), CircleShape)); Column(Modifier.padding(start = 12.dp).weight(1f)) { Text(x.text("title"), maxLines = 1, overflow = TextOverflow.Ellipsis, color = if (x.flag("done")) LocalLook.current.quiet else LocalLook.current.ink); Small(x.text("sub")) }; Small(x.text("time")) } }
}
/** The hours of one day or of a week. The core says where each thing goes; here it is only measured. */
@Composable private fun Hours(days: List<J>, nowMinute: Int, n: Nexus, modifier: Modifier) {
    val l = LocalLook.current; val hour = 62.dp; val s = rememberScrollState(); val d = androidx.compose.ui.platform.LocalDensity.current; val all = days.flatMap { it.list("hours") }; val key = days.firstOrNull()?.text("day")
    LaunchedEffect(key, all.isEmpty()) { val m = all.minOfOrNull { it.int("from") } ?: 480; s.scrollTo(with(d) { (hour * ((m - 30).coerceAtLeast(0) / 60f)).roundToPx() }) }
    Row(modifier.fillMaxWidth().padding(top = 8.dp).verticalScroll(s).height(hour * 24 + 96.dp)) {
        Column(Modifier.width(58.dp)) { for (h in 0..23) Text(if (h == 0) "" else if (h < 12) "$h AM" else if (h == 12) "12 PM" else "${h - 12} PM", Modifier.height(hour).fillMaxWidth().padding(end = 8.dp).offset(y = (-8).dp), color = l.quiet, style = MaterialTheme.typography.labelSmall, textAlign = androidx.compose.ui.text.style.TextAlign.End) }
        for (day in days) { val things = day.list("hours")
            Layout({ for (x in things) Block(x, Modifier, n, day) }, Modifier.weight(1f).height(hour * 24).pointerInput(day.text("day")) { detectTapGestures(onLongPress = { p -> val m = (p.y / hour.toPx() * 60).toInt() / 30 * 30; n.sheet = Sheet.Event(null, "", LocalDate.parse(day.text("day")), m) }) }
                .drawBehindHours(l, hour, if (day.flag("today")) nowMinute else null)) { ms, c ->
                val placed = ms.mapIndexed { i, m -> val x = things[i]; val w = c.maxWidth / x.int("lanes").coerceAtLeast(1); val h = (hour.toPx() * (x.int("to") - x.int("from")) / 60).toInt(); m.measure(Constraints.fixed((w - 3.dp.roundToPx()).coerceAtLeast(1), (h - 2.dp.roundToPx()).coerceAtLeast(26.dp.roundToPx()))) to Offset((w * x.int("lane")).toFloat(), hour.toPx() * x.int("from") / 60) }
                layout(c.maxWidth, c.maxHeight) { for ((p, o) in placed) p.place(o.x.toInt(), o.y.toInt()) }
            }
        }
        Spacer(Modifier.width(10.dp))
    }
}
private fun Modifier.drawBehindHours(l: Look, hour: Dp, now: Int?) = drawWithContent { for (h in 0..24) drawLine(l.line, Offset(0f, hour.toPx() * h), Offset(size.width, hour.toPx() * h), 1f); drawContent(); if (now != null) { val y = hour.toPx() * now / 60; drawLine(l.danger, Offset(0f, y), Offset(size.width, y), 2.dp.toPx()) } }
@Composable private fun Block(x: J, modifier: Modifier, n: Nexus, d: J, thin: Boolean = false) {
    val l = LocalLook.current; val c = hex(x.text("color")); val isClass = x.flag("class")
    Row(modifier.clip(l.controlShape).background(lerp(l.panel, c, if (isClass) .16f else .3f)).clickable { openItem(x, d, n) }.semantics(mergeDescendants = true) {}) {
        Box(Modifier.width(4.dp).fillMaxHeight().background(c))
        Column(Modifier.padding(horizontal = 8.dp, vertical = if (thin) 8.dp else 3.dp)) { Text(x.text("title"), style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Medium, color = if (x.flag("done")) l.quiet else l.ink, maxLines = if (thin || x.int("to") - x.int("from") < 60) 1 else 2, overflow = TextOverflow.Ellipsis); if (!thin && x.int("to") - x.int("from") >= 40) Small(x.text("sub")) }
    }
}
