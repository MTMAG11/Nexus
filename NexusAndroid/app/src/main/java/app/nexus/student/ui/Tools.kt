package app.nexus.student.ui

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import app.nexus.student.core.J
import kotlinx.coroutines.delay
import java.time.LocalDate
import kotlin.math.ceil

// MARK: Focus

fun clockWords(s: Double): String { val x = maxOf(0, ceil(s).toInt()); return if (x >= 3600) "%d:%02d:%02d".format(x / 3600, x / 60 % 60, x % 60) else "%d:%02d".format(x / 60, x % 60) }
/** What is left, counted from the moment it ends: right after any pause, sleep or restart. Drawn once a second and only while it shows. */
@Composable fun left(t: J): Double {
    var now by remember { mutableLongStateOf(System.currentTimeMillis()) }; if (t.flag("paused") || app.nexus.student.core.Core.stoppedAt != null) return t.num("left")
    LaunchedEffect(t) { while (true) { now = System.currentTimeMillis(); if (t.num("end") * 1000 <= now) break; delay(1000 - now % 1000 + 5) } }; return maxOf(0.0, t.num("end") - now / 1000.0)
}
@Composable fun FocusScreen(ref: String?, n: Nexus) {
    val a = n.answer("focus")?.obj("focus") ?: return; val l = LocalLook.current; val t = a.obj("on"); var target by rememberSaveable(ref ?: ""); var minutes by androidx.compose.runtime.saveable.rememberSaveable { mutableIntStateOf(25) }; var choosing by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding()) {
        Title("Focus", if (a.int("worked") > 0) "${a.int("worked")} minutes worked today" else "") { Leave(n) }
        Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(24.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
            if (t == null) {
                val w = if (target.isEmpty()) null else n.answer("work", "ref" to target)?.obj("work")
                Ring(1f, l.accent) { Text("$minutes", style = MaterialTheme.typography.displayLarge, fontWeight = FontWeight.Light); Text("minutes", color = l.quiet) }
                Spacer(Modifier.height(26.dp)); Chips(a.numbers("lengths").map { "${it.toInt()}" to "${it.toInt()} min" }, "$minutes") { minutes = it.toInt() }
                Panel(Modifier.padding(top = 18.dp)) { Line(w?.text("title") ?: "Nothing in particular", w?.maybe("course") ?: "What are you working on?", Ic.Tasks, { choosing = true }) { if (target.isNotEmpty()) IcoButton(Ic.Close, "Nothing in particular", tint = l.quiet) { target = "" } } }
                Button({ n.act("focus.start", "ref" to target.ifEmpty { null }, "minutes" to minutes) { app.nexus.student.system.FocusAlarm.set(n.getApplication(), it.obj("focus")?.obj("on")) } }, Modifier.padding(top = 26.dp).fillMaxWidth().heightIn(min = 54.dp), shape = l.pill) { Ico(Ic.Play, null, Modifier.size(20.dp), l.onAccent); Text("Start", Modifier.padding(start = 8.dp)) }
            } else {
                val s = left(t); val over = s <= 0 && !t.flag("paused"); val rest = t.flag("rest"); val color = if (t.has("color")) hex(t.text("color")) else l.accent
                LaunchedEffect(over) { if (over && !t.flag("over")) { n.ask("focus"); n.refresh() } }
                fun go(what: String, vararg x: Pair<String, Any?>) = n.act(what, *x) { app.nexus.student.system.FocusAlarm.set(n.getApplication(), it.obj("focus")?.obj("on")) }
                Ring(if (over) 0f else (s / t.num("length", 1.0)).toFloat(), color) { Text(if (over) (if (rest) "Break over" else "Time is up") else clockWords(s), style = if (over) MaterialTheme.typography.headlineMedium else MaterialTheme.typography.displayLarge, fontWeight = FontWeight.Light, modifier = Modifier.testTagOf("focus-left")); if (!over) Text(if (t.flag("paused")) "Paused" else if (rest) "Break" else "of ${t.int("minutes")} minutes", color = l.quiet) }
                if (t.text("title").isNotEmpty()) Text(t.text("title"), Modifier.padding(top = 22.dp), style = MaterialTheme.typography.titleLarge, maxLines = 2, overflow = TextOverflow.Ellipsis); if (t.text("course").isNotEmpty()) Small(t.text("course"))
                Row(Modifier.padding(top = 26.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    if (over) { if (!rest) FilledTonalButton({ go("focus.rest") }, shape = l.pill, modifier = Modifier.heightIn(min = 50.dp)) { Text("Take a break") }; Button({ go("focus.again") }, shape = l.pill, modifier = Modifier.heightIn(min = 50.dp)) { Text(if (rest) "Back to work" else "Go on") } }
                    else { FilledTonalButton({ go("focus.add", "minutes" to 5) }, shape = l.pill, modifier = Modifier.heightIn(min = 50.dp)) { Text("+5 min") }; val p = t.flag("paused"); Button({ go(if (p) "focus.resume" else "focus.pause") }, shape = l.pill, modifier = Modifier.heightIn(min = 50.dp)) { Ico(if (p) Ic.Play else Ic.Pause, null, Modifier.size(20.dp), l.onAccent); Text(if (p) "Go on" else "Pause", Modifier.padding(start = 6.dp)) } }
                }
                Row(Modifier.padding(top = 8.dp)) { if (over && t.has("ref") && !rest) TextButton({ n.act("done", "ref" to t.text("ref"), "done" to true); go("focus.stop") }) { Text("It is done") }; TextButton({ go("focus.stop") }) { Text(if (over) "Finish" else "Stop", color = l.quiet) } }
            }
        }
    }
    if (choosing) { val all = n.answer("tasks")?.list("sections")?.filter { it.text("kind") != "done" }?.flatMap { it.list("items") }?.distinctBy { it.text("ref") } ?: emptyList()
        AlertDialog({ choosing = false }, { TextButton({ choosing = false }) { Text("Close") } }, title = { Text("Work on") }, text = { LazyColumn(Modifier.heightIn(max = 380.dp)) { for (w in all) item { Line(w.text("title"), listOf(w.text("course"), w.text("due")).filter { it.isNotEmpty() }.joinToString(" · "), onClick = { target = w.text("ref"); choosing = false }) } } }) }
}
@Composable private fun Ring(part: Float, color: Color, inside: @Composable ColumnScope.() -> Unit) { val l = LocalLook.current; Box(Modifier.size(260.dp), contentAlignment = Alignment.Center) {
    Canvas(Modifier.fillMaxSize().padding(8.dp)) { drawArc(l.line, 0f, 360f, false, style = Stroke(10.dp.toPx())); drawArc(color, -90f, 360f * part.coerceIn(0f, 1f), false, style = Stroke(10.dp.toPx(), cap = StrokeCap.Round)) }; Column(horizontalAlignment = Alignment.CenterHorizontally, content = inside) } }
private fun Modifier.testTagOf(t: String) = this.semantics { testTag = t }
/** A running timer, in one line wherever the student is. */
@Composable fun FocusStrip(n: Nexus) { val t = n.focus ?: return; val l = LocalLook.current; val s = left(t); Row(Modifier.padding(horizontal = 12.dp, vertical = 6.dp).fillMaxWidth().clip(l.controlShape).background(l.raised).clickable { n.open(Place.Focus()) }.padding(14.dp, 10.dp), verticalAlignment = Alignment.CenterVertically) { Ico(if (t.flag("paused")) Ic.Pause else Ic.Clock, null, Modifier.size(18.dp), l.accent); Text(t.text("title").ifEmpty { if (t.flag("rest")) "Break" else "Focus" }, Modifier.padding(horizontal = 10.dp).weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis); Text(if (s <= 0) (if (t.flag("rest")) "Break over" else "Time is up") else clockWords(s), fontWeight = FontWeight.SemiBold) } }

// MARK: Projects and notes

@Composable fun ProjectsScreen(n: Nexus) {
    val a = n.answer("projects") ?: return; val all = a.list("projects"); val old = a.list("archived"); val notes = a.list("notes"); var shows by remember { mutableStateOf(false) }
    LazyColumn(Modifier.statusBarsPadding()) {
        item { Title("Projects") { IcoButton(Ic.File, "New note") { n.open(Place.Note(null)) }; IcoButton(Ic.Plus, "New project") { n.sheet = Sheet.Project(null) }; Leave(n) } }
        if (all.isEmpty() && notes.isEmpty()) item { Nothing("No projects yet", "Keep the tasks, steps and notes of something bigger together.") { Button({ n.sheet = Sheet.Project(null) }) { Text("New project") } } }
        for (p in all) item(p.text("id")) { ProjectCard(p, n) }
        if (notes.isNotEmpty()) { item { Head("Notes", notes.size) }; item { Panel { for (x in notes) NoteLine(x, n) } } }
        if (old.isNotEmpty()) { item { TextButton({ shows = !shows }, Modifier.padding(start = 12.dp, top = 12.dp)) { Text(if (shows) "Hide archived" else "Archived (${old.size})") } }; if (shows) for (p in old) item(p.text("id")) { ProjectCard(p, n) } }
        item { Spacer(Modifier.height(48.dp)) }
    }
}
/** A project in few words, in a list beside others. */
@Composable fun ProjectLine(p: J, n: Nexus) { val l = LocalLook.current; val k = p.int("all"); Column(Modifier.fillMaxWidth().clickable { n.open(Place.Project(p.text("id"))) }.semantics(mergeDescendants = true) {}.padding(16.dp, 10.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
    Row { Text(p.text("name"), Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis); if (p.has("due")) Text(p.text("due"), color = if (p.flag("late")) l.danger else l.quiet, style = MaterialTheme.typography.bodyMedium) }
    if (k > 0) Row(verticalAlignment = Alignment.CenterVertically) { LinearProgressIndicator({ p.int("done").toFloat() / k }, Modifier.weight(1f).height(5.dp), color = hex(p.text("color")), trackColor = l.line, drawStopIndicator = {}); Small("  ${p.int("done")} of $k") } } }
@Composable private fun ProjectCard(p: J, n: Nexus) { val l = LocalLook.current; val c = hex(p.text("color")); Panel(Modifier.padding(bottom = 10.dp).clip(l.shape).clickable { n.open(Place.Project(p.text("id"))) }) { Column(Modifier.padding(16.dp, 10.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
    Row(verticalAlignment = Alignment.CenterVertically) { Text(p.text("name"), Modifier.weight(1f), style = MaterialTheme.typography.titleMedium, maxLines = 2, overflow = TextOverflow.Ellipsis); if (p.has("due")) Text(p.text("due"), color = if (p.flag("late")) l.danger else l.quiet, style = MaterialTheme.typography.bodyMedium) }
    val k = p.int("all"); if (k > 0) Row(verticalAlignment = Alignment.CenterVertically) { LinearProgressIndicator({ p.int("done").toFloat() / k }, Modifier.weight(1f).height(5.dp), color = c, trackColor = l.line, drawStopIndicator = {}); Small("  ${p.int("done")} of $k") }
} } }
@Composable private fun NoteLine(x: J, n: Nexus) = Line(x.maybe("title")?.ifEmpty { null } ?: x.text("body").lineSequence().firstOrNull { it.isNotBlank() }?.take(60) ?: "Untitled", listOf(x.text("on"), if (x.text("title").isEmpty()) "" else x.text("body").replace('\n', ' ').take(60)).filter { it.isNotEmpty() }.joinToString(" · "), Ic.File, { n.open(Place.Note(x.text("id"))) })

@Composable fun ProjectScreen(id: String, n: Nexus) {
    val a = n.answer("project", "id" to id) ?: return; if (a.flag("gone")) { LaunchedEffect(Unit) { n.back() }; return }; val p = a.obj("project") ?: return; val l = LocalLook.current; val color = hex(p.text("color")); var step by remember { mutableStateOf("") }; var menu by remember { mutableStateOf(false) }; var gone by remember { mutableStateOf(false) }
    LazyColumn(Modifier.fillMaxSize().statusBarsPadding().imePadding()) {
        item { Row(Modifier.padding(4.dp)) { IcoButton(Ic.Back, "Back") { n.back() }; Spacer(Modifier.weight(1f)); Box { IcoButton(Ic.More, "More") { menu = true }; DropdownMenu(menu, { menu = false }) { Choice("Edit", Ic.Edit) { menu = false; n.sheet = Sheet.Project(p) }; Choice(if (p.flag("archived")) "Bring back" else "Archive", Ic.Folder) { menu = false; n.act("project.save", "id" to id, "archived" to !p.flag("archived")) }; Choice("Delete", Ic.Trash, l.danger) { menu = false; gone = true } } } }
            Column(Modifier.padding(horizontal = 20.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) { Text(p.text("name"), Modifier.semantics { heading() }, style = MaterialTheme.typography.headlineMedium); if (p.has("due")) Text("Due ${p.text("due")}", color = if (p.flag("late")) l.danger else l.quiet); if (p.int("all") > 0) LinearProgressIndicator({ p.int("done").toFloat() / p.int("all") }, Modifier.fillMaxWidth().padding(vertical = 6.dp).height(5.dp), color = color, trackColor = l.line, drawStopIndicator = {}); if (p.text("notes").isNotEmpty()) Text(p.text("notes")) } }
        item { Head("Steps") }
        item { Panel { for (s in a.list("steps")) key(s.text("id")) { Row(Modifier.padding(start = 4.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically) { Tick(s.flag("done"), color, s.text("title")) { n.act("step.done", "id" to id, "step" to s.text("id"), "done" to !s.flag("done")) }; Text(s.text("title"), Modifier.weight(1f), color = if (s.flag("done")) l.quiet else l.ink, textDecoration = if (s.flag("done")) TextDecoration.LineThrough else null); if (s.has("due")) Small(s.text("due")); IcoButton(Ic.Close, "Delete ${s.text("title")}", tint = l.quiet) { n.act("step.delete", "id" to id, "step" to s.text("id")) } } }
            TextField(step, { step = it }, Modifier.fillMaxWidth(), placeholder = { Text("Add a step, such as Draft friday") }, singleLine = true, leadingIcon = { Ico(Ic.Plus, null, Modifier.size(20.dp), l.quiet) }, colors = TextFieldDefaults.colors(focusedContainerColor = Color.Transparent, unfocusedContainerColor = Color.Transparent, focusedIndicatorColor = Color.Transparent, unfocusedIndicatorColor = Color.Transparent), keyboardOptions = KeyboardOptions(KeyboardCapitalization.Sentences, imeAction = ImeAction.Done), keyboardActions = KeyboardActions { if (step.isNotBlank()) { n.act("step.add", "id" to id, "text" to step); step = "" } }) } }
        item { Head("Tasks") }; item { Works(a.list("tasks"), n); Panel(Modifier.padding(top = 8.dp)) { Line("New task", icon = Ic.Plus, onClick = { n.sheet = Sheet.Add(project = id) }) } }
        item { Head("Notes") }; item { Panel { for (x in a.list("notes")) NoteLine(x, n); Line("New note", icon = Ic.Plus, onClick = { n.open(Place.Note(null, id)) }) } }
        item { Spacer(Modifier.height(48.dp)) }
    }
    if (gone) Sure("Delete “${p.text("name")}”?", "Its steps are deleted. Its tasks and notes stay, on their own.", "Delete", { gone = false }) { n.act("project.delete", "id" to id); n.back() }
}
@Composable fun ProjectEditor(p: J?, n: Nexus) {
    var name by remember { mutableStateOf(p?.text("name") ?: "") }; var day by remember { mutableStateOf(p?.maybe("day")?.let(LocalDate::parse)) }; var color by remember { mutableStateOf(p?.text("hex") ?: "") }; var notes by remember { mutableStateOf(p?.text("notes") ?: "") }; val l = LocalLook.current
    Text(if (p == null) "New project" else "Edit project", style = MaterialTheme.typography.titleLarge); OutlinedTextField(name, { name = it }, Modifier.fillMaxWidth(), label = { Text("Name") }, singleLine = true, shape = l.controlShape); DayField("Due", day, true) { day = it }; Swatches(color) { color = it }; OutlinedTextField(notes, { notes = it }, Modifier.fillMaxWidth(), label = { Text("Notes") }, minLines = 2, shape = l.controlShape)
    Row { Spacer(Modifier.weight(1f)); Button({ n.act("project.save", *listOfNotNull(p?.let { "id" to it.text("id") }, "name" to name, "day" to (day?.toString() ?: ""), if (color.isNotEmpty()) "color" to color else null, "notes" to notes).toTypedArray()) { if (p == null) n.open(Place.Project(it.text("id"))) }; n.sheet = null }, enabled = name.isNotBlank(), shape = l.pill) { Text("Save") } }
}
/** Saved as it is written, a moment after the last key and when it is left. */
@Composable fun NoteScreen(p: Place.Note, n: Nexus) {
    var id by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(p.id) }; val a = if (p.id != null) n.answer("note", "id" to p.id) else null; if (p.id != null && a == null) return; if (a?.flag("gone") == true) { LaunchedEffect(Unit) { n.back() }; return }
    val was = a?.obj("note"); var title by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(was?.text("title") ?: "") }; var body by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(was?.text("body") ?: "") }; var kept by remember { mutableStateOf(title to body) }; var gone by remember { mutableStateOf(false) }; val l = LocalLook.current
    fun save() { if (gone || kept == title to body) return; kept = title to body; n.act("note.save", *listOfNotNull(id?.let { "id" to it }, "title" to title, "body" to body, if (id == null && p.project != null) "project" to p.project else null).toTypedArray()) { r -> r.maybe("id")?.let { id = it } } }
    LaunchedEffect(title, body) { delay(1200); save() }; val last by rememberUpdatedState(::save); DisposableEffect(Unit) { onDispose { last() } }
    Column(Modifier.fillMaxSize().statusBarsPadding().imePadding()) {
        Row(Modifier.padding(4.dp)) { IcoButton(Ic.Back, "Back") { n.back() }; Spacer(Modifier.weight(1f)); if (id != null) IcoButton(Ic.Trash, "Delete") { gone = true; n.act("note.delete", "id" to id); n.back() } }
        val plain = TextFieldDefaults.colors(focusedContainerColor = Color.Transparent, unfocusedContainerColor = Color.Transparent, focusedIndicatorColor = Color.Transparent, unfocusedIndicatorColor = Color.Transparent)
        TextField(title, { title = it }, Modifier.fillMaxWidth(), placeholder = { Text("Title", style = MaterialTheme.typography.headlineSmall) }, textStyle = MaterialTheme.typography.headlineSmall, colors = plain, keyboardOptions = KeyboardOptions(KeyboardCapitalization.Sentences))
        TextField(body, { body = it }, Modifier.fillMaxWidth().weight(1f), placeholder = { Text("Write something") }, textStyle = MaterialTheme.typography.bodyLarge, colors = plain, keyboardOptions = KeyboardOptions(KeyboardCapitalization.Sentences)); if (was?.has("projectName") == true) Small("   " + was.text("projectName"))
    }
}
@OptIn(ExperimentalLayoutApi::class)
@Composable fun Swatches(on: String, pick: (String) -> Unit) = FlowRow(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
    for (h in listOf("#3E8EDE", "#D9547A", "#E8912D", "#8A6BD1", "#5FA05A", "#2AA39A", "#C74440", "#B58A1B", "#5B6FD6", "#A65FA8", "#4C7A89", "#7A6A5B")) Box(Modifier.size(40.dp).clip(CircleShape).background(hex(h)).clickable(onClickLabel = "Color $h") { pick(h) }, contentAlignment = Alignment.Center) { if (h.equals(on, true)) Ico(Ic.Check, "Chosen", Modifier.size(20.dp), Color.White) }
}

/** Time set aside for a piece of work: free hours before it is due, or an hour of one's own. */
@OptIn(ExperimentalLayoutApi::class)
@Composable fun PlanEditor(ref: String, n: Nexus) {
    var long by remember { mutableStateOf("45") }; val offers = n.answer("plan.offer", "ref" to ref, "minutes" to long.toInt())?.list("offers"); var day by remember { mutableStateOf<LocalDate?>(n.today) }; var minute by remember { mutableStateOf<Int?>(960) }; val l = LocalLook.current
    fun keep(d: String, m: Int, k: Int) { n.act("plan.save", "ref" to ref, "day" to d, "minute" to m, "minutes" to k); n.sheet = null }
    Text("Set time aside", style = MaterialTheme.typography.titleLarge); Row(Modifier.offset(x = (-16).dp)) { Chips(listOf("15" to "15 min", "30" to "30 min", "45" to "45 min", "60" to "1 hour", "90" to "1½ hours"), long) { long = it } }
    if (!offers.isNullOrEmpty()) Column(Modifier.clip(l.controlShape).background(l.raised)) { for (o in offers) Line(o.text("words"), icon = Ic.Calendar, onClick = { keep(o.text("day"), o.int("minute"), o.int("minutes")) }) }
    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) { DayField("Day", day) { day = it }; TimeField("At", minute) { minute = it }; Button({ keep(day.toString(), minute!!, long.toInt()) }, enabled = day != null && minute != null, shape = l.pill, modifier = Modifier.heightIn(min = 52.dp)) { Text("Set aside") } }
}
