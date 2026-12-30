package app.nexus.student.ui

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.*
import androidx.compose.ui.unit.dp
import app.nexus.student.core.J
import app.nexus.student.core.Refused
import kotlinx.coroutines.launch
import java.io.File
import java.time.LocalDate

@Composable fun TimesScreen(n: Nexus) {
    val a = n.answer("timetable") ?: return; val t = a.obj("table"); val l = LocalLook.current; if (t == null) { NewTimes(a, n); return }
    val days = t.list("days"); var on by rememberSaveable(days.firstOrNull { it.text("name") == t.text("todayIs") }?.text("id") ?: days.firstOrNull()?.text("id") ?: ""); val day = days.firstOrNull { it.text("id") == on } ?: days.firstOrNull(); var menu by remember { mutableStateOf(false) }; var gone by remember { mutableStateOf(false) }; var copy by remember { mutableStateOf(false) }; var term by remember { mutableStateOf(false) }
    LazyColumn(Modifier.statusBarsPadding()) {
        item { Title("Class times", t.text("term")) { Box { IcoButton(Ic.More, "More") { menu = true }; DropdownMenu(menu, { menu = false }) { Choice("First and last day", Ic.Calendar) { menu = false; term = true }; if (days.size > 1) Choice("Copy these times to another day", Ic.Repeat) { menu = false; copy = true }; Choice("Delete class times", Ic.Trash, l.danger) { menu = false; gone = true } } }; IcoButton(Ic.Close, "Close") { n.back() } } }
        if (days.size > 1) item { Chips(days.map { it.text("id") to it.text("name") }, day?.text("id") ?: "") { on = it } }
        if (day != null) item { Panel(Modifier.padding(top = 12.dp)) {
            for (b in day.list("blocks")) Row(Modifier.fillMaxWidth().clickable { n.sheet = Sheet.Block(day, b, t) }.semantics(mergeDescendants = true) {}.padding(16.dp, 10.dp), verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.width(4.dp).height(36.dp).background(if (b.has("color")) hex(b.text("color")) else l.line, CircleShape)); Column(Modifier.padding(start = 12.dp).weight(1f)) { Text(b.maybe("className") ?: b.text("label")); Small(listOf(if (b.has("className")) b.text("label") else if (b.text("kind") == "classPeriod") "Free" else "", b.text("room")).filter { it.isNotEmpty() }.joinToString(" · ")); if (b.has("clash")) Small(b.text("clash"), l.warning, true) }; Text(b.text("times"), color = l.quiet, style = MaterialTheme.typography.bodyMedium) }
            Line("Add to this day", icon = Ic.Plus, onClick = { n.sheet = Sheet.Block(day, null, t) }) } }
        if (t.flag("rotates")) { item { Head("Today is") }; item { val names = t.texts("rotation"); Chips(names.mapIndexed { i, x -> "$i" to x }, "${names.indexOf(t.text("todayIs"))}") { n.act("timetable.today", "position" to it.toInt()) } } }
        item { Head("Classes", t.list("classes").size) }
        item { Panel { for (c in t.list("classes")) Line(c.text("name"), listOf(c.text("room"), c.text("teacher")).filter { it.isNotEmpty() }.joinToString(" · "), onClick = { n.sheet = Sheet.Lesson(c, a.list("courses")) }) { Box(Modifier.size(10.dp).background(hex(c.text("ink")), CircleShape)) }; Line("Add a class", icon = Ic.Plus, onClick = { n.sheet = Sheet.Lesson(null, a.list("courses")) }) } }
        item { Panel(Modifier.padding(top = 12.dp)) { Line("Days off and special days", icon = Ic.Calendar, onClick = { n.open(Place.DaysOff) }); if (n.answer("service")?.flag("open") == true) { Line("Find your school", icon = Ic.Search, onClick = { n.open(Place.Schools) }); Line("Share your school’s schedule", icon = Ic.School, onClick = { n.open(Place.ShareSchool) }) } } }; item { Spacer(Modifier.height(48.dp)) }
    }
    if (gone) Sure("Delete your class times?", "Classes no longer appear on Today and in the calendar.", "Delete", { gone = false }) { n.act("timetable.delete") }
    if (copy && day != null) AlertDialog({ copy = false }, { TextButton({ copy = false }) { Text("Close") } }, title = { Text("Copy the times of ${day.text("name")} to") }, text = { Column { for (d in days) if (d != day) Line(d.text("name"), onClick = { n.act("timetable.copy", "from" to day.text("id"), "day" to d.text("id")); copy = false; on = d.text("id") }) } })
    if (term) { var x by remember { mutableStateOf(LocalDate.parse(t.text("start"))) }; var y by remember { mutableStateOf(t.maybe("end")?.let(LocalDate::parse)) }; AlertDialog({ term = false }, { TextButton({ n.act("timetable.term", "start" to x.toString(), "end" to (y?.toString() ?: "")); term = false }) { Text("Save") } }, title = { Text("School year or term") }, text = { Column(verticalArrangement = Arrangement.spacedBy(8.dp)) { DayField("First day", x) { it?.let { d -> x = d } }; DayField("Last day", y, true) { y = it } } }) }
}
/** Enough to begin: how days repeat, how many classes, when they start. Everything can be corrected afterwards. */
@OptIn(ExperimentalLayoutApi::class)
@Composable private fun NewTimes(a: J, n: Nexus) {
    val service = n.answer("service")?.flag("open") == true
    var kind by rememberSaveable("fixedDaily"); var cycle by remember { mutableIntStateOf(3) }; var count by remember { mutableIntStateOf(6) }; var first by remember { mutableStateOf<Int?>(480) }; var long by remember { mutableIntStateOf(50) }; var gap by remember { mutableIntStateOf(5) }; val l = LocalLook.current
    LazyColumn(Modifier.statusBarsPadding()) {
        item { Title("Class times") { IcoButton(Ic.Close, "Close") { n.back() } } }
        if (service) item { Panel(Modifier.offset(y = (-14).dp).padding(bottom = 12.dp)) { Line("Find your school", "Schedules other students shared", Ic.Search, { n.open(Place.Schools) }) } }
        val p = a.list("presets"); if (p.isNotEmpty()) { item { Head("Schools Nexus knows", modifier = Modifier.offset(y = (-14).dp)) }; item { Panel(Modifier.offset(y = (-14).dp)) { for (x in p) Line(x.text("name"), icon = Ic.School, onClick = { n.act("timetable.new", "preset" to x.text("id")) }) } } }
        item { Head("Any other school", modifier = Modifier.offset(y = (-14).dp)); Chips(a.list("kinds").map { it.text("id") to it.text("name") }, kind) { kind = it } }
        item { Panel(Modifier.padding(top = 14.dp)) { if (kind == "rotation") Count("Days in the rotation", cycle, 2..10) { cycle = it }; Count("Classes a day", count, 1..12) { count = it }; Count("Minutes each", long, 15..180, 5) { long = it }; Count("Minutes between", gap, 0..60, 5) { gap = it }; Box(Modifier.padding(16.dp, 8.dp)) { TimeField("The first starts", first) { first = it } } } }
        item { Button({ n.act("timetable.new", "kind" to kind, "cycle" to cycle, "count" to count, "first" to (first ?: 480), "length" to long, "gap" to gap) }, Modifier.fillMaxWidth().padding(20.dp).heightIn(min = 52.dp), shape = l.controlShape) { Text("Continue") }; if (kind == "rotation" || kind == "alternatingDays") Text("Today counts as the first day. You can change that next.", Modifier.padding(horizontal = 20.dp), color = l.quiet, style = MaterialTheme.typography.bodyMedium) }
    }
}
@Composable private fun Count(name: String, v: Int, r: IntRange, step: Int = 1, set: (Int) -> Unit) = Row(Modifier.fillMaxWidth().padding(start = 16.dp, end = 8.dp).semantics(mergeDescendants = false) {}, verticalAlignment = Alignment.CenterVertically) { Text(name, Modifier.weight(1f)); TextButton({ set(v - step) }, Modifier.semantics { contentDescription = "Less: $name" }, enabled = v - step >= r.first) { Text("−") }; Text("$v"); TextButton({ set(v + step) }, Modifier.semantics { contentDescription = "More: $name" }, enabled = v + step <= r.last) { Text("+") } }

@OptIn(ExperimentalLayoutApi::class)
@Composable fun BlockEditor(s: Sheet.Block, n: Nexus) {
    val b = s.block; val l = LocalLook.current; val last = s.day.list("blocks").maxOfOrNull { it.int("end") }; var kind by remember { mutableStateOf(b?.text("kind") ?: "classPeriod") }; var label by remember { mutableStateOf(b?.text("label") ?: "") }; var cl by remember { mutableStateOf(b?.text("class") ?: "") }; var from by remember { mutableIntStateOf(b?.int("start") ?: ((last ?: 475) + 5).coerceAtMost(1380)) }; var to by remember { mutableIntStateOf(b?.int("end") ?: (from + 50).coerceAtMost(1439)) }; var here by remember { mutableStateOf(false) }
    Text("${s.day.text("name")}: ${b?.text("label") ?: "something new"}", style = MaterialTheme.typography.titleLarge)
    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) { Pick("Kind", s.table.list("kinds").map { it.text("id") to it.text("name") }, kind) { kind = it }; if (kind == "classPeriod") Pick("Class", listOf("" to "Free") + s.table.list("classes").map { it.text("id") to it.text("name") }, cl) { cl = it }; TimeField("Starts", from) { it?.let { m -> val k = to - from; from = m; to = (m + k).coerceAtMost(1439) } }; TimeField("Ends", to) { it?.let { m -> to = m } } }
    OutlinedTextField(label, { label = it }, Modifier.fillMaxWidth(), label = { Text("Name") }, placeholder = { Text(if (kind == "classPeriod") "Period ${s.day.list("blocks").count { it.text("kind") == "classPeriod" } + 1}" else "") }, singleLine = true, shape = l.controlShape)
    if (b?.has("period") == true && kind == "classPeriod" && cl != b.text("class")) Row(verticalAlignment = Alignment.CenterVertically) { Text("Only on ${s.day.text("name")}", Modifier.weight(1f)); Switch(here, { here = it }) }
    Row { if (b != null) TextButton({ n.act("timetable.block.delete", "id" to b.text("id")); n.sheet = null }) { Text("Delete", color = l.danger) }; Spacer(Modifier.weight(1f)); Button({ n.act("timetable.block", *listOfNotNull(b?.let { "id" to it.text("id") }, "day" to s.day.text("id"), "kind" to kind, if (kind == "classPeriod") "class" to cl else null, if (label.isNotBlank() || b != null) "label" to label else null, "start" to from, "end" to to, "onlyHere" to here).toTypedArray()); n.sheet = null }, enabled = to > from, shape = l.controlShape) { Text("Save") } }
}
@Composable fun LessonEditor(s: Sheet.Lesson, n: Nexus) {
    val c = s.lesson; val l = LocalLook.current; var name by remember { mutableStateOf(c?.text("name") ?: "") }; var room by remember { mutableStateOf(c?.text("room") ?: "") }; var teacher by remember { mutableStateOf(c?.text("teacher") ?: "") }; var course by remember { mutableStateOf(c?.text("course") ?: "") }; var color by remember { mutableStateOf(c?.text("color") ?: "") }
    Text(if (c == null) "New class" else "Edit class", style = MaterialTheme.typography.titleLarge)
    if (s.courses.isNotEmpty()) Pick("Course", listOf("" to "None") + s.courses.map { it.text("id") to it.text("name") }, course) { v -> course = v; if (name.isBlank()) name = s.courses.firstOrNull { it.text("id") == v }?.text("name") ?: "" }
    OutlinedTextField(name, { name = it }, Modifier.fillMaxWidth(), label = { Text("Name") }, singleLine = true, shape = l.controlShape); Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) { OutlinedTextField(room, { room = it }, Modifier.weight(1f), label = { Text("Room") }, singleLine = true, shape = l.controlShape); OutlinedTextField(teacher, { teacher = it }, Modifier.weight(1f), label = { Text("Teacher") }, singleLine = true, shape = l.controlShape) }; Swatches(color) { color = it }
    Row { if (c != null) TextButton({ n.act("timetable.class.delete", "id" to c.text("id")); n.sheet = null }) { Text("Delete", color = l.danger) }; Spacer(Modifier.weight(1f)); Button({ n.act("timetable.class", *listOfNotNull(c?.let { "id" to it.text("id") }, "name" to name, "room" to room, "teacher" to teacher, "course" to course, if (color.isNotEmpty() && color != c?.text("color")) "color" to color else null).toTypedArray()); n.sheet = null }, enabled = name.isNotBlank(), shape = l.controlShape) { Text("Save") } }
}

// MARK: Days off

@Composable fun DaysOffScreen(n: Nexus) {
    val a = n.answer("daysoff") ?: return; var import by remember { mutableStateOf(false) }; val l = LocalLook.current
    LazyColumn(Modifier.statusBarsPadding()) {
        item { Title("Days off") { IcoButton(Ic.Plus, "Add") { n.sheet = Sheet.Off() }; IcoButton(Ic.Close, "Close") { n.back() } } }
        if (a.list("usual").isNotEmpty()) item { Chips(a.list("usual").map { it.text("name") to it.text("name") }, "", Modifier.padding(bottom = 12.dp)) { x -> a.list("usual").first { it.text("name") == x }.let { n.sheet = Sheet.Off(it.text("name"), it.text("from"), it.text("to")) } } }
        if (a.list("ahead").isEmpty()) item { Nothing("No breaks or special days ahead") }
        else item { Panel { for (d in a.list("ahead")) Line(d.text("name"), "${d.text("words")} · ${d.text("count")}", if (d.flag("closed")) Ic.Look else Ic.Clock) { IcoButton(Ic.Close, "Delete ${d.text("name")}", tint = l.quiet) { n.act("dayoff.remove", "ids" to d.texts("ids")) } } } }
        item { Panel(Modifier.padding(top = 12.dp)) { Line("From your school’s calendar", icon = Ic.Link, onClick = { import = true }) } }; item { Spacer(Modifier.height(48.dp)) }
    }
    if (import) CalendarImport(a.text("link"), n) { import = false }
}
@Composable fun OffEditor(s: Sheet.Off, n: Nexus) {
    val a = n.answer("daysoff"); val l = LocalLook.current; var kind by remember { mutableStateOf("off") }; var name by remember { mutableStateOf(s.name) }; var from by remember { mutableStateOf(s.from?.let(LocalDate::parse) ?: n.today) }; var to by remember { mutableStateOf(s.to?.let(LocalDate::parse) ?: from) }; var late by remember { mutableStateOf("early") }; var minute by remember { mutableStateOf<Int?>(750) }; var squeezed by remember { mutableStateOf(true) }; var shape by remember { mutableStateOf("") }; var waits by remember { mutableStateOf<Boolean?>(null) }
    val all = listOfNotNull("kind" to kind, "name" to name, "from" to from.toString(), "to" to to.toString(), "late" to (late == "late"), "minute" to minute, "squeezed" to squeezed, if (shape.isNotEmpty()) "shape" to shape else null, waits?.let { "waits" to it }).toTypedArray(); val back = if (kind == "off" && a?.flag("rotates") == true) n.answer("daysoff.look", *all)?.maybe("back") else null
    Text("Special day", style = MaterialTheme.typography.titleLarge); if (a?.flag("hasTimes") == true) Row(Modifier.offset(x = (-16).dp)) { Chips(listOf("off" to "Day off", "short" to "Short day", "other" to "Exams"), kind) { kind = it } }
    OutlinedTextField(name, { name = it }, Modifier.fillMaxWidth(), label = { Text("Name") }, placeholder = { Text(if (kind == "off") "No school" else if (kind == "other") "Exams" else if (late == "late") "Late start" else "Early dismissal") }, singleLine = true, shape = l.controlShape)
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) { DayField("First day", from) { it?.let { d -> from = d; if (to < d) to = d } }; DayField("Last day", to) { it?.let { d -> to = maxOf(d, from) } } }
    if (kind == "short") { Row(Modifier.offset(x = (-16).dp)) { Chips(listOf("early" to "Ends early", "late" to "Starts late"), late) { late = it; minute = if (it == "late") 600 else 750 } }; TimeField(if (late == "late") "Starts at" else "Ends at", minute) { minute = it }; Row(verticalAlignment = Alignment.CenterVertically) { Text("Every class, but shorter", Modifier.weight(1f)); Switch(squeezed, { squeezed = it }) } }
    if (kind == "other") Pick("Schedule", listOf("" to "As usual") + (a?.list("shapes") ?: emptyList()).map { it.text("id") to it.text("name") }, shape) { shape = it }
    if (kind == "off" && a?.flag("rotates") == true) { Row(verticalAlignment = Alignment.CenterVertically) { Column(Modifier.weight(1f)) { Text("The rotation waits"); if (back != null) Small(back) }; Switch(waits ?: a.flag("waits"), { waits = it }) } }
    Row { Spacer(Modifier.weight(1f)); Button({ n.act("daysoff.add", *all); n.sheet = null }, shape = l.controlShape) { Text("Add") } }
}
/** Read once and looked through: only what changes the school day is offered, and only what is ticked goes in. */
@Composable private fun CalendarImport(old: String, n: Nexus, close: () -> Unit) {
    val c = LocalContext.current; val scope = rememberCoroutineScope(); var link by remember { mutableStateOf(old) }; var found by remember { mutableStateOf<List<J>?>(null) }; val on = remember { mutableStateMapOf<String, Boolean>() }; var wrong by remember { mutableStateOf<String?>(null) }; var busy by remember { mutableStateOf(false) }; val l = LocalLook.current
    fun find(vararg a: Pair<String, Any?>) { busy = true; wrong = null; scope.launch { try { found = n.ask("daysoff.find", *a).list("days").onEach { on[it.text("id")] = it.flag("sure") } } catch (e: Refused) { wrong = e.message } finally { busy = false; File(c.cacheDir, "in.ics").delete() } } }
    val pick = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { u -> if (u != null) { val f = File(c.cacheDir, "in.ics"); runCatching { c.contentResolver.openInputStream(u)!!.use { i -> f.outputStream().use { i.copyTo(it) } } }.onSuccess { find("path" to f.path) }.onFailure { wrong = "That file could not be read." } } }
    val f = found; val k = on.count { it.value }
    AlertDialog(close, { if (busy) CircularProgressIndicator(Modifier.size(24.dp), strokeWidth = 2.dp) else if (f == null) TextButton({ find("link" to link) }, enabled = link.isNotBlank()) { Text("Find") } else TextButton({ n.act("daysoff.take", "ids" to on.filter { it.value }.keys.toList()); close() }, enabled = k > 0) { Text("Add $k") } }, dismissButton = { TextButton(close) { Text("Cancel") } }, title = { Text("School calendar") }, text = {
        if (f == null) Column(verticalArrangement = Arrangement.spacedBy(10.dp)) { OutlinedTextField(link, { link = it }, Modifier.fillMaxWidth(), label = { Text("Link to the calendar") }, singleLine = true); TextButton({ pick.launch(arrayOf("text/calendar", "*/*")) }, contentPadding = PaddingValues(0.dp)) { Text("Open a calendar file") }; Text(wrong ?: "Look for “Subscribe” or “iCal” on your school’s website.", color = if (wrong != null) l.danger else l.quiet, style = MaterialTheme.typography.bodyMedium) }
        else if (f.isEmpty()) Text("Nothing ahead in it changes a school day.") else LazyColumn(Modifier.heightIn(max = 400.dp)) { items(f) { d -> val id = d.text("id"); Row(Modifier.fillMaxWidth().clickable { on[id] = on[id] != true }.padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) { Checkbox(on[id] == true, null); Column(Modifier.padding(start = 10.dp)) { Text(d.text("name")); Text(d.text("words"), color = l.quiet, style = MaterialTheme.typography.bodyMedium) } } } } })
}
/** Asked on Today when a usual break has come and nobody has told Nexus: otherwise it goes on announcing classes. */
@Composable fun BreakQuestion(n: Nexus) { val u = n.answer("daysoff")?.obj("question") ?: return; Panel(Modifier.padding(vertical = 6.dp)) { Row(Modifier.padding(start = 16.dp, end = 6.dp), verticalAlignment = Alignment.CenterVertically) { Text("Is school out for ${u.text("name").lowercase()}?", Modifier.weight(1f)); TextButton({ n.act("daysoff.refuse") }) { Text("No") }; TextButton({ n.sheet = Sheet.Off(u.text("name"), u.text("from"), u.text("to")) }) { Text("Yes") } } } }
