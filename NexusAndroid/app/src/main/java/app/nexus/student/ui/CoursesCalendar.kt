package app.nexus.student.ui

import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.lazy.grid.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.layout.layout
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
    var shape by remember { mutableStateOf(prefs(n.getApplication()).getString("courses", "large")!!) }; var menu by remember { mutableStateOf(false) }; val wide = LocalSide.current; val due = all.count { it.obj("next")?.text("dueDay") == n.today.toString() }
    val least = when (shape) { "list" -> if (wide) 340.dp else 300.dp; "small" -> if (wide) 168.dp else 108.dp; else -> if (wide) 220.dp else 160.dp }; val gap = if (shape == "large") 14.dp else 10.dp
    LazyVerticalGrid(GridCells.Adaptive(if (large()) maxOf(least, 260.dp) else least), contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 96.dp), horizontalArrangement = Arrangement.spacedBy(gap), verticalArrangement = Arrangement.spacedBy(gap)) {
        item(span = { GridItemSpan(maxLineSpan) }) { Title("Courses", if (due == 0) "${all.size} this term" else if (due == 1) "1 has something due today" else "$due have something due today", modifier = Modifier.layout { m, k -> val p = m.measure(k.copy(minWidth = 0, maxWidth = k.maxWidth + 32.dp.roundToPx())); layout(k.maxWidth, p.height) { p.place(-16.dp.roundToPx(), 0) } }) { if (!wide) { TextButton({ n.open(Place.Grades) }) { Text("Grades") }; IcoButton(Ic.Look, "Customize") { n.openStudio() } }
            Box { IcoButton(when (shape) { "list" -> Ic.Rows; "small" -> Ic.SmallGrid; else -> Ic.Grid }, "How courses are shown") { menu = true }; DropdownMenu(menu, { menu = false }) { for ((id, name, icon) in listOf(Triple("large", "Covers", Ic.Grid), Triple("small", "Small", Ic.SmallGrid), Triple("list", "List", Ic.Rows))) Choice(name, icon) { menu = false; shape = id; prefs(n.getApplication()).edit().putString("courses", id).apply() } } } } }
        if (all.isEmpty()) item(span = { GridItemSpan(maxLineSpan) }) { Nothing("No courses yet", if (n.school?.flag("reading") == true) "Schoology is being read." else "They come from Schoology.") { if (n.school?.flag("reading") != true) Button({ n.open(Place.SignIn(false)) }) { Text("Sign in to Schoology") } } }
        items(all, { it.text("id") }) { c -> if (shape == "list") CourseLine(c, n) else CourseCard(c, n, height = if (shape == "small") 66.dp else if (wide) 124.dp else 104.dp) }
        if (hidden.isNotEmpty()) item(span = { GridItemSpan(maxLineSpan) }) { Column { Head("Hidden", hidden.size, Modifier.padding(horizontal = 0.dp)); for (h in hidden) Line(h.text("name"), end = { TextButton({ n.act("course.save", "id" to h.text("id"), "hidden" to false) }) { Text("Show") } }) } }
    }
}
/** A course as one line, with more room for what comes next. */
@OptIn(ExperimentalFoundationApi::class)
@Composable private fun CourseLine(c: J, n: Nexus) { val l = LocalLook.current; val x = c.obj("next"); val said = listOfNotNull(c.maybe("percent"), c.maybe("letter")?.ifEmpty { null }).joinToString(" · ")
    Row(Modifier.panel(l).clip(l.shape).combinedClickable(onLongClick = { n.sheet = Sheet.Course(c) }, onLongClickLabel = "Change") { n.open(Place.Course(c.text("id"))) }.semantics(mergeDescendants = true) {}.padding(10.dp), verticalAlignment = Alignment.CenterVertically) {
        Art(c.obj("cover"), Modifier.size(74.dp, 50.dp).clip(l.controlShape), width = 260)
        Column(Modifier.padding(start = 12.dp).weight(1f)) { Text(c.text("name"), color = hex(c.text("text")), style = MaterialTheme.typography.titleMedium, maxLines = 1, overflow = TextOverflow.Ellipsis); Text(x?.let { listOfNotNull(it.text("title"), it.maybe("due")).joinToString(" · ") } ?: "Nothing due", color = if (x?.flag("late") == true) l.danger else l.quiet, style = MaterialTheme.typography.bodyMedium, maxLines = 1, overflow = TextOverflow.Ellipsis) }
        if (said.isNotEmpty()) Text(said, Modifier.padding(start = 10.dp, end = 4.dp), color = hex(c.text("text")), style = MaterialTheme.typography.labelLarge, fontWeight = FontWeight.SemiBold)
    }
}
/** A course as its cover: the picture moves, the grade lies on it, and what comes next stands under the name. */
@OptIn(ExperimentalFoundationApi::class)
@Composable fun CourseCard(c: J, n: Nexus, modifier: Modifier = Modifier, height: Dp = 104.dp) {
    val l = LocalLook.current; val x = c.obj("next"); val said = listOfNotNull(c.maybe("percent"), c.maybe("letter")?.ifEmpty { null }).joinToString(" · ")
    Column(modifier.panel(l).clip(l.shape).combinedClickable(onLongClick = { n.sheet = Sheet.Course(c) }, onLongClickLabel = "Change") { n.open(Place.Course(c.text("id"))) }.semantics(mergeDescendants = true) {}) {
        Box(Modifier.fillMaxWidth().height(height)) {
            Art(c.obj("cover"), Modifier.fillMaxSize(), moves = true, width = 500)
            if (said.isNotEmpty()) Text(said, Modifier.padding(9.dp).background(Color.White.copy(alpha = .9f), CircleShape).padding(horizontal = 9.dp, vertical = 3.dp), color = hex(c.text("pill")), style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.SemiBold)
        }
        Column(Modifier.padding(start = 13.dp, end = 13.dp, top = 10.dp, bottom = 11.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(c.text("name"), color = hex(c.text("text")), style = MaterialTheme.typography.titleMedium, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(if (x == null) "Nothing due" else x.text("title"), color = if (x == null) l.quiet else l.ink, style = MaterialTheme.typography.bodyMedium, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Small(x?.maybe("due") ?: " ", if (x?.flag("late") == true) l.danger else l.quiet)
        }
    }
}

// MARK: Calendar

@Composable fun CalendarScreen(n: Nexus, wide: Boolean) {
    var at by androidx.compose.runtime.saveable.rememberSaveable(stateSaver = androidx.compose.runtime.saveable.Saver<LocalDate, String>({ it.toString() }, { LocalDate.parse(it) })) { mutableStateOf(n.today) }; var month by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(false) }
    var starts by remember { mutableStateOf(DayOfWeek.SUNDAY) }
    val first = if (month) at.withDayOfMonth(1).with(TemporalAdjusters.previousOrSame(starts)) else at.with(TemporalAdjusters.previousOrSame(starts))
    val a = n.answer("days", "from" to first.toString(), "days" to if (month) 42 else 7, "hours" to !month, "month" to at.toString()); val days = a?.list("days") ?: emptyList()
    LaunchedEffect(a?.int("weekStart")) { a?.int("weekStart")?.let { if (it > 0) starts = if (it == 1) DayOfWeek.SUNDAY else DayOfWeek.of(it - 1) } }
    val one = days.firstOrNull { it.text("day") == at.toString() }
    Column(Modifier.fillMaxSize()) {
        Title(a?.text("title") ?: "", one?.let { it.maybe("closed") ?: it.text("name").substringBefore(",") } ?: " ") {
            if (wide) Tabs(listOf("week" to "Week", "month" to "Month"), if (month) "month" else "week", Modifier.width(220.dp).padding(end = 6.dp, bottom = 4.dp)) { month = it == "month" }
            if (at != n.today) TextButton({ at = n.today }) { Text("Today") }
            IcoButton(Ic.Back, if (month) "Month before" else "Week before") { at = if (month) at.minusMonths(1) else at.minusWeeks(1) }; IcoButton(Ic.Next, if (month) "Next month" else "Next week") { at = if (month) at.plusMonths(1) else at.plusWeeks(1) }
            if (!wide) IcoButton(if (month) Ic.Today else Ic.Calendar, if (month) "Show the day" else "Show the month") { month = !month }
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
                if (quiet.isNotEmpty()) Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) { for (x in quiet.take(3)) Block(x, Modifier.fillMaxWidth().height(36.dp * androidx.compose.ui.platform.LocalDensity.current.fontScale.coerceIn(1f, 1.8f)), n, one, true); if (quiet.size > 3) Small("   and ${quiet.size - 3} more") }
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
private fun openItem(x: J, d: J?, n: Nexus) { when { x.maybe("link")?.startsWith("https://") == true -> runCatching { n.getApplication<android.app.Application>().startActivity(android.content.Intent(android.content.Intent.ACTION_VIEW, android.net.Uri.parse(x.text("link"))).addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)) }; x.obj("plan")?.has("ref") == true -> n.open(Place.Work(x.obj("plan")!!.text("ref"))); x.has("project") -> n.open(Place.Project(x.text("project"))); x.has("ref") -> n.open(Place.Work(x.text("ref"))); x.has("event") -> n.sheet = Sheet.Event(x.obj("event"), x.text("title"), LocalDate.parse(d?.text("day") ?: n.today.toString())); x.has("course") -> n.open(Place.Course(x.text("course"))) } }
@Composable private fun DayList(d: J?, n: Nexus) {
    val all = d?.list("items") ?: emptyList(); if (d != null && all.isEmpty()) Nothing(d.maybe("closed") ?: "Nothing on this day") else Panel { for (x in all) Row(Modifier.fillMaxWidth().clickable { openItem(x, d, n) }.padding(horizontal = 16.dp, vertical = 9.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.width(4.dp).height(34.dp).background(hex(x.text("color")), CircleShape)); Column(Modifier.padding(start = 12.dp).weight(1f)) { Text(x.text("title"), maxLines = 1, overflow = TextOverflow.Ellipsis, color = if (x.flag("done")) LocalLook.current.quiet else LocalLook.current.ink); Small(x.text("sub")) }; Small(x.text("time")) } }
}
/** The hours of one day or of a week. The core says where each thing goes; here it is only measured. */
@Composable private fun Hours(days: List<J>, nowMinute: Int, n: Nexus, modifier: Modifier) {
    val l = LocalLook.current; val s = rememberScrollState(); val d = androidx.compose.ui.platform.LocalDensity.current; val big = d.fontScale.coerceIn(1f, 1.8f); val hour = 62.dp * big; val all = days.flatMap { it.list("hours") }; val key = days.firstOrNull()?.text("day")
    LaunchedEffect(key, all.isEmpty()) { val m = all.minOfOrNull { it.int("from") } ?: 480; s.scrollTo(with(d) { (hour * ((m - 30).coerceAtLeast(0) / 60f)).roundToPx() }) }
    Row(modifier.fillMaxWidth().padding(top = 8.dp).verticalScroll(s).height(hour * 24 + 96.dp)) {
        Column(Modifier.width(58.dp * big.coerceAtMost(1.4f))) { for (h in 0..23) Text(if (h == 0) "" else if (h < 12) "$h AM" else if (h == 12) "12 PM" else "${h - 12} PM", Modifier.height(hour).fillMaxWidth().padding(end = 8.dp).offset(y = (-8).dp), color = l.quiet, style = MaterialTheme.typography.labelSmall, textAlign = androidx.compose.ui.text.style.TextAlign.End, maxLines = 1, softWrap = false) }
        for (day in days) { val things = day.list("hours")
            Layout({ for (x in things) Block(x, Modifier, n, day) }, Modifier.weight(1f).height(hour * 24).pointerInput(day.text("day")) { detectTapGestures(onLongPress = { p -> val m = (p.y / hour.toPx() * 60).toInt() / 30 * 30; n.sheet = Sheet.Event(null, "", LocalDate.parse(day.text("day")), m) }) }
                .drawBehindHours(l, hour, if (day.flag("today")) nowMinute else null)) { ms, c ->
                val placed = ms.mapIndexed { i, m -> val x = things[i]; val w = c.maxWidth / x.int("lanes").coerceAtLeast(1); val h = (hour.toPx() * (x.int("to") - x.int("from")) / 60).toInt(); m.measure(Constraints.fixed((w - 3.dp.roundToPx()).coerceAtLeast(1), (h - 2.dp.roundToPx()).coerceAtLeast((26.dp * big).roundToPx()))) to Offset((w * x.int("lane")).toFloat(), hour.toPx() * x.int("from") / 60) }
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
