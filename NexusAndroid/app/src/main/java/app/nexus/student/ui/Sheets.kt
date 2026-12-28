package app.nexus.student.ui

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import app.nexus.student.core.J
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

@OptIn(ExperimentalMaterial3Api::class)
@Composable fun Sheets(n: Nexus) {
    val s = n.sheet ?: return; val l = LocalLook.current
    ModalBottomSheet({ n.sheet = null }, sheetState = rememberModalBottomSheetState(true), containerColor = l.panel, contentColor = l.ink) {
        Column(Modifier.fillMaxWidth().imePadding().verticalScroll(rememberScrollState()).padding(start = 20.dp, end = 20.dp, bottom = 24.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            when (s) { is Sheet.Add -> AddTask(s, n); is Sheet.Task -> TaskEditor(s.ref, n); is Sheet.Event -> EventEditor(s, n); is Sheet.Course -> CourseEditor(s.course, n) }
        }
    }
}

/** One line in one's own words. What was understood is shown while typing. */
@Composable private fun AddTask(s: Sheet.Add, n: Nexus) {
    var t by remember { mutableStateOf(s.text) }; val f = remember { FocusRequester() }; val r = n.answer("capture", "text" to t, "look" to true); val l = LocalLook.current
    LaunchedEffect(Unit) { f.requestFocus() }
    fun add() { if (t.isNotBlank()) { n.act("capture", "text" to t); n.sheet = null } }
    Text("New task", style = MaterialTheme.typography.titleLarge)
    OutlinedTextField(t, { t = it }, Modifier.fillMaxWidth().focusRequester(f), placeholder = { Text("Print poem friday 4pm !high") }, singleLine = true, shape = l.controlShape, keyboardOptions = KeyboardOptions(KeyboardCapitalization.Sentences, imeAction = ImeAction.Done), keyboardActions = KeyboardActions { add() })
    Row(Modifier.heightIn(min = 36.dp).horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        if (t.isNotBlank() && r != null) { r.maybe("due")?.let { Understood(Ic.Calendar, it) }; r.maybe("repeats")?.let { Understood(Ic.Repeat, it.replaceFirstChar(Char::uppercase)) }; if (r.flag("high")) Understood(Ic.Bell, "High"); r.maybe("course")?.let { Understood(Ic.Courses, it) } }
    }
    Row { Spacer(Modifier.weight(1f)); Button(::add, enabled = t.isNotBlank(), shape = l.controlShape) { Text("Add") } }
}
@Composable private fun Understood(i: Ic, t: String) = Row(Modifier.background(LocalLook.current.raised, LocalLook.current.controlShape).padding(horizontal = 10.dp, vertical = 7.dp), verticalAlignment = Alignment.CenterVertically) { Ico(i, null, Modifier.size(16.dp)); Text(t, Modifier.padding(start = 6.dp), style = MaterialTheme.typography.labelLarge) }

private val dayFormat get() = DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM); private val timeFormat get() = DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT)
private fun min(m: Int) = LocalTime.of(m / 60, m % 60)

@OptIn(ExperimentalMaterial3Api::class)
@Composable private fun DayField(label: String, day: LocalDate?, clear: Boolean = false, set: (LocalDate?) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Picked(label, day?.format(dayFormat) ?: "None", if (clear && day != null) ({ set(null) }) else null) { open = true }
    if (open) { val st = rememberDatePickerState((day ?: LocalDate.now()).atStartOfDay().toInstant(ZoneOffset.UTC).toEpochMilli()); DatePickerDialog({ open = false }, { TextButton({ st.selectedDateMillis?.let { set(Instant.ofEpochMilli(it).atOffset(ZoneOffset.UTC).toLocalDate()) }; open = false }) { Text("OK") } }) { DatePicker(st) } }
}
@OptIn(ExperimentalMaterial3Api::class)
@Composable private fun TimeField(label: String, minute: Int?, clear: Boolean = false, set: (Int?) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Picked(label, minute?.let { min(it).format(timeFormat) } ?: "None", if (clear && minute != null) ({ set(null) }) else null) { open = true }
    if (open) { val st = rememberTimePickerState((minute ?: 960) / 60, (minute ?: 960) % 60); AlertDialog({ open = false }, { TextButton({ set(st.hour * 60 + st.minute); open = false }) { Text("OK") } }, text = { TimePicker(st) }) }
}
@Composable private fun Picked(label: String, value: String, clear: (() -> Unit)?, go: () -> Unit) = Row(Modifier.clip(LocalLook.current.controlShape).background(LocalLook.current.raised).clickable(onClick = go).heightIn(min = 52.dp).padding(start = 14.dp, end = if (clear == null) 14.dp else 0.dp), verticalAlignment = Alignment.CenterVertically) {
    Column { Small(label); Text(value) }; if (clear != null) IcoButton(Ic.Close, "No ${label.lowercase()}", tint = LocalLook.current.quiet, onClick = clear)
}
@Composable private fun <T> Pick(label: String, all: List<Pair<T, String>>, now: T, set: (T) -> Unit) { var open by remember { mutableStateOf(false) }; Box { Picked(label, all.firstOrNull { it.first == now }?.second ?: "None", null) { open = true }; DropdownMenu(open, { open = false }) { for ((v, t) in all) Choice(t, null) { set(v); open = false } } } }
private val repeats = listOf("" to "Never", "daily" to "Every day", "weekdays" to "Weekdays", "weekly" to "Every week", "monthly" to "Every month", "yearly" to "Every year")
@OptIn(ExperimentalLayoutApi::class)
@Composable private fun Fields(content: @Composable FlowRowScope.() -> Unit) = FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp), content = content)

@Composable private fun TaskEditor(ref: String, n: Nexus) {
    val w = n.answer("work", "ref" to ref)?.obj("work") ?: return; val courses = n.answer("courses")?.list("courses") ?: emptyList(); val l = LocalLook.current
    var title by remember { mutableStateOf(w.text("title")) }; var day by remember { mutableStateOf(w.maybe("day")?.let(LocalDate::parse)) }; var minute by remember { mutableStateOf(if (w.has("minute")) w.int("minute") else null) }
    var rep by remember { mutableStateOf(w.text("repeats")) }; var pri by remember { mutableIntStateOf(w.int("priority")) }; var course by remember { mutableStateOf(w.text("courseID")) }
    Text("Edit task", style = MaterialTheme.typography.titleLarge)
    OutlinedTextField(title, { title = it }, Modifier.fillMaxWidth(), label = { Text("Name") }, shape = l.controlShape)
    Fields { DayField("Day", day, true) { day = it; if (it == null) minute = null }; if (day != null) { TimeField("Time", minute, true) { minute = it }; Pick("Repeats", repeats, rep) { rep = it } }; Pick("Course", listOf("" to "None") + courses.map { it.text("id") to it.text("name") }, course) { course = it }; Pick("Priority", listOf(0 to "None", 1 to "Low", 2 to "Medium", 3 to "High"), pri) { pri = it } }
    Row { Spacer(Modifier.weight(1f)); Button({ n.act("task.save", "id" to w.text("id"), "title" to title, "day" to (day?.toString() ?: ""), "minute" to minute, "repeats" to rep, "priority" to pri, "course" to course); n.sheet = null }, enabled = title.isNotBlank(), shape = l.controlShape) { Text("Save") } }
}

@Composable private fun EventEditor(s: Sheet.Event, n: Nexus) {
    val e = s.event; val l = LocalLook.current
    fun day(k: String) = e?.maybe(k)?.take(10)?.let(LocalDate::parse)
    fun minute(k: String) = e?.maybe(k)?.drop(11)?.takeIf { it.length >= 5 }?.let { it.take(2).toInt() * 60 + it.drop(3).take(2).toInt() }
    var title by remember { mutableStateOf(s.title) }; var place by remember { mutableStateOf(e?.text("place") ?: "") }; var all by remember { mutableStateOf(e?.flag("allDay") ?: false) }; var rep by remember { mutableStateOf(e?.text("repeats") ?: "") }
    var from by remember { mutableStateOf(day("start") ?: s.day) }; var a by remember { mutableIntStateOf(minute("start") ?: s.minute) }; var to by remember { mutableStateOf(day("end") ?: s.day) }; var b by remember { mutableIntStateOf(minute("end") ?: (s.minute + 60).coerceAtMost(1439)) }
    var cat by remember { mutableStateOf(e?.text("category") ?: "personal") }; var asks by remember { mutableStateOf<String?>(null) }
    val fixed = e != null && !e.flag("movable")
    if (fixed) { Text(s.title, style = MaterialTheme.typography.titleLarge); if (place.isNotEmpty()) Text(place, color = l.quiet); Small("This comes from a calendar and is changed there."); return }
    fun wall(d: LocalDate, m: Int) = "${d}T%02d:%02d".format(m / 60, m % 60)
    fun send(what: String, scope: String) { val at = listOf("id" to e?.text("id"), "occurrence" to e?.maybe("occurrence"), "scope" to scope)
        n.act(if (what == "delete") "event.delete" else "event.save", *(at.filter { e != null } + listOf("title" to title, "place" to place, "category" to cat, "allDay" to all, "start" to wall(from, if (all) 0 else a), "end" to if (all) wall(to.plusDays(1), 0) else wall(to, b), "repeats" to rep)).toTypedArray()); n.sheet = null }
    fun ask(what: String) { if (e?.has("repeats") == true) asks = what else send(what, "all") }
    Text(if (e == null) "New event" else "Edit event", style = MaterialTheme.typography.titleLarge)
    OutlinedTextField(title, { title = it }, Modifier.fillMaxWidth(), label = { Text("Name") }, singleLine = true, shape = l.controlShape); OutlinedTextField(place, { place = it }, Modifier.fillMaxWidth(), label = { Text("Place") }, singleLine = true, shape = l.controlShape)
    Row(verticalAlignment = Alignment.CenterVertically) { Text("All day", Modifier.weight(1f)); Switch(all, { all = it; if (it && b == 0) to = from }) }
    Fields { DayField("Starts", from) { it?.let { d -> val k = to.toEpochDay() - from.toEpochDay(); from = d; to = d.plusDays(k) } }; if (!all) TimeField("At", a) { it?.let { m -> val k = b - a; a = m; if (from == to) b = (m + k).coerceIn(m, 1439) } } }
    Fields { DayField("Ends", to) { it?.let { d -> to = d } }; if (!all) TimeField("At", b) { it?.let { m -> b = m } } }
    Fields { Pick("Repeats", repeats, rep) { rep = it }; Pick("Kind", listOf("personal" to "Personal", "school" to "School", "activity" to "Sports and activities", "work" to "Work", "appointment" to "Appointment", "other" to "Other"), cat) { cat = it } }
    Row { if (e != null) TextButton({ ask("delete") }) { Text("Delete", color = l.danger) }; Spacer(Modifier.weight(1f)); Button({ ask("save") }, enabled = title.isNotBlank(), shape = l.controlShape) { Text("Save") } }
    asks?.let { what -> AlertDialog({ asks = null }, {}, title = { Text(if (what == "delete") "Delete which?" else "Change which?") }, text = { Column { for ((id, t) in listOf("this" to "This event", "following" to "This and following events", "all" to "All events")) Line(t, onClick = { asks = null; send(what, id) }) } }) }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable private fun CourseEditor(c: J, n: Nexus) {
    var name by remember { mutableStateOf(c.text("name")) }; var color by remember { mutableStateOf(c.text("color")) }; val id = c.text("id"); val l = LocalLook.current
    Art(c.obj("cover"), Modifier.fillMaxWidth().height(120.dp).clip(l.shape), moves = true)
    OutlinedTextField(name, { name = it }, Modifier.fillMaxWidth(), label = { Text("Name") }, placeholder = { Text(c.text("fullName")) }, singleLine = true, shape = l.controlShape)
    FlowRow(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        for (h in listOf("#3E8EDE", "#D9547A", "#E8912D", "#8A6BD1", "#5FA05A", "#2AA39A", "#C74440", "#B58A1B", "#5B6FD6", "#A65FA8", "#4C7A89", "#7A6A5B")) Box(Modifier.size(40.dp).clip(CircleShape).background(hex(h)).clickable(onClickLabel = "Color $h") { color = h }, contentAlignment = Alignment.Center) { if (h.equals(color, true)) Ico(Ic.Check, "Chosen", Modifier.size(20.dp), androidx.compose.ui.graphics.Color.White) }
    }
    Column {
        Line("Choose a picture", icon = Ic.Look, onClick = { n.sheet = null; prefs(n.getApplication()).edit().putString("part", "art").apply(); n.open(Place.Appearance) }); Line(if (c.flag("pinned")) "Do not keep first" else "Keep first", icon = Ic.Star, onClick = { n.act("course.save", "id" to id, "pinned" to !c.flag("pinned")); n.sheet = null })
        Line("Hide this course", icon = Ic.Close, onClick = { n.act("course.save", "id" to id, "hidden" to true); n.sheet = null; if (n.path.lastOrNull() is Place.Course) n.back() })
    }
    Row { Spacer(Modifier.weight(1f)); Button({ n.act("course.save", "id" to id, "name" to name, "color" to color); n.sheet = null }, shape = l.controlShape) { Text("Save") } }
}
