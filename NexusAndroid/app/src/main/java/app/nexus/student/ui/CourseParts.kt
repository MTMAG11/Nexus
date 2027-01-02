package app.nexus.student.ui

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import app.nexus.student.core.J
import org.json.JSONObject

@Composable fun CourseScreen(id: String, n: Nexus) {
    val a = n.answer("course", "id" to id) ?: return; val l = LocalLook.current; if (a.flag("gone")) { LaunchedEffect(Unit) { n.back() }; return }
    val c = a.obj("course") ?: return; val school = n.school?.flag("signedIn") == true; var chosen by rememberSaveable("materials"); val color = hex(c.text("ink"))
    val folders = c.list("folders"); val read = n.live("materials", "course" to id, on = school || chosen == "materials"); val rows = read.items
    val parts = listOfNotNull(if (school || rows.isNotEmpty() || folders.any { it.list("files").isNotEmpty() || it.text("name") != "Not in a folder" }) "materials" to "Materials" else null, "work" to "Assignments",
        if (n.school?.flag("grades") != false || c.has("percent") || c.has("letter")) "grades" to "Grades" else null, if (school) "updates" to "Updates" else null, if (school) "people" to "People" else null)
    val part = if (parts.any { it.first == chosen }) chosen else "work"
    val feed = if (part == "updates") n.live("feed", "course" to id) else null; val people = if (part == "people") n.live("members", "course" to id) else null
    val tried = remember { mutableStateMapOf<String, Pair<Double, Double>>() }; var trying by remember { mutableStateOf(false) }; var edits by remember { mutableStateOf<J?>(null) }; val sheet = if (part == "grades") { if (school) n.live("grades", "course" to id); n.answer("sheet", "id" to id, "entries" to JSONObject().apply { for ((k, v) in tried) put(k, JSONObject().put("score", v.first).put("max", v.second)) }.toString().let(::JSONObject).let(::J)) } else null
    val mark = c.maybe("percent") ?: c.maybe("letter"); val facts = listOfNotNull(c.maybe("meets"), c.int("open").let { if (it > 0) "$it open" else null }).joinToString(" · "); val soon = if (part == "work") emptyList() else c.list("soon"); val moved = if (part == "grades") emptyList() else c.list("changes")
    val head: @Composable () -> Unit = { Column {
        Box(Modifier.fillMaxWidth().height(210.dp)) {
            Art(c.obj("cover"), Modifier.fillMaxSize(), moves = true); Box(Modifier.fillMaxSize().background(Brush.verticalGradient(0f to Color.Black.copy(alpha = .4f), .35f to Color.Transparent, 1f to Color.Black.copy(alpha = .78f))))
            Row(Modifier.statusBarsPadding().padding(4.dp)) { IcoButton(Ic.Back, "Back", tint = Color.White) { n.back() }; Spacer(Modifier.weight(1f)); if (c.has("url")) IcoButton(Ic.Open, "Open in Schoology", tint = Color.White) { n.link(c.text("url"), c.text("name")) }; IcoButton(Ic.Look, "Change the picture and color", tint = Color.White) { n.sheet = Sheet.Course(c) } }
            Row(Modifier.align(Alignment.BottomStart).padding(20.dp, 14.dp), verticalAlignment = Alignment.Bottom) {
                Column(Modifier.weight(1f)) { Text(c.text("name"), Modifier.semantics { heading() }, color = Color.White, style = MaterialTheme.typography.headlineMedium, maxLines = 2, overflow = TextOverflow.Ellipsis); if (facts.isNotEmpty()) Text(facts, color = Color.White.copy(alpha = .94f), style = MaterialTheme.typography.bodyMedium, maxLines = 1, overflow = TextOverflow.Ellipsis) }
                if (mark != null) Box(Modifier.padding(start = 12.dp).clip(l.pill).background(Color.White.copy(alpha = .93f)).clickable(onClickLabel = "Show grades") { chosen = "grades" }.semantics { contentDescription = "Grade $mark" }.heightIn(min = 36.dp).padding(horizontal = 14.dp), contentAlignment = Alignment.Center) { Text(mark, color = Color.Black, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold) }
            }
        }
        Box(Modifier.fillMaxWidth().height(3.dp).background(color))
        if (parts.size > 1) Chips(parts, part, Modifier.padding(top = 14.dp)) { chosen = it }
    } }
    BoxWithConstraints { val wide = maxWidth >= 720.dp && soon.size + moved.size > 0; Column {
    // Where there is room the head stays, and what the chosen part does not say stands beside it.
    if (wide) head()
    Row { LazyColumn(Modifier.weight(1f).fillMaxHeight()) {
        if (!wide) item { head() }
        when (part) {
            "materials" -> if (rows.isNotEmpty() || school) { item { Spacer(Modifier.height(14.dp)); if (rows.isNotEmpty()) Panel { for (m in rows) MaterialRow(m, id, n) }; LiveState(read, n); if (read.page != null && rows.isEmpty()) Nothing("Nothing here yet"); Unread(read.page, read.url, "Materials", n) }
                val more = read.page?.list("sections")?.filter { it.flag("tool") } ?: emptyList(); if (more.isNotEmpty()) { item { Head("Also in this course") }; item { Panel { for (s in more) Line(s.text("title"), icon = Ic.Link, onClick = { n.link(s.text("url"), s.text("title")) }) } } } }
            else for (f in folders) { item { Head(f.text("name")) }; item { Panel { for (x in f.list("files")) FileLine(x, n); for (w in f.list("items")) key(w.text("ref")) { WorkRow(w, n, showsCourse = false) } } } }
            "updates" -> feed?.let { posts(it, "feed", n, "No updates") }
            "people" -> people?.let { v -> item { LiveState(v, n) }; for ((title, lead) in listOf("Teachers" to true, "Students" to false)) { val l2 = v.items.filter { it.flag("admin") == lead }; if (l2.isNotEmpty()) { item { Head(title, l2.size) }; item { Panel { for (p in l2) Line(p.text("name"), null, Ic.Person, if (p.has("message")) ({ n.link(p.text("message"), "Message to ${p.text("name")}") }) else null) { if (p.has("message")) Ico(Ic.Mail, "Write a message", Modifier.size(20.dp), l.quiet) } } } } }; older(v, "members", n) }
            "grades" -> if (sheet != null) grades(sheet, trying, color, { trying = it; if (!it) tried.clear() }, { edits = it }, n)
            else -> { val s = c.list("work"); if (s.isEmpty()) item { Nothing("No open work") }; for (x in s) { item { Head(x.text("title"), x.int("count"), danger = x.text("kind") == "overdue") }; item { Works(x.list("items"), n, showsCourse = false) } } }
        }
        item { Spacer(Modifier.height(48.dp).navigationBarsPadding()) }
    }
    if (wide) CourseAside(soon, moved, n) }
    } }
    edits?.let { i -> ScoreDialog(i, tried[i.text("key")], { edits = null }) { v -> if (v == null) tried.remove(i.text("key")) else tried[i.text("key")] = v } }
}
/** Rows that were there and not understood are said, with the way to the page itself. */
@Composable private fun Unread(p: J?, url: String?, title: String, n: Nexus) { val k = p?.int("unread") ?: 0; if (k > 0 && url != null) TextButton({ n.link(url, title) }, Modifier.padding(start = 12.dp)) { Text("$k more on Schoology") } }
private fun LazyListScope.older(v: Live, kind: String, n: Nexus) { if (v.more != null) item { TextButton({ n.older(v, kind) }, Modifier.fillMaxWidth().padding(top = 6.dp), enabled = !v.loading) { Text("Show earlier") } } }

@Composable fun FolderScreen(p: Place.Folder, n: Nexus) {
    val v = n.live("materials", "course" to p.course, "folder" to p.folder); val c = n.answer("course", "id" to p.course)?.obj("course"); val soon = c?.list("soon") ?: emptyList()
    BoxWithConstraints { val wide = maxWidth >= 720.dp && soon.isNotEmpty(); Column { Banner(c, p.title, v.url, n); Row { LazyColumn(Modifier.weight(1f).fillMaxHeight().padding(top = 14.dp)) {
        if (v.items.isNotEmpty()) item { Panel { for (m in v.items) MaterialRow(m, p.course, n) } }
        item { LiveState(v, n); if (v.page != null && v.items.isEmpty()) Nothing("This folder is empty"); Unread(v.page, v.url, p.title, n); Spacer(Modifier.height(48.dp).navigationBarsPadding()) }
    }; if (wide) CourseAside(soon, emptyList(), n) } } }
}
/** What is still to do in the course and how its grade moved, beside whatever is read of it. */
@Composable private fun CourseAside(soon: List<J>, moved: List<J>, n: Nexus) = Column(Modifier.width(320.dp).fillMaxHeight().verticalScroll(rememberScrollState()).padding(end = 8.dp, bottom = 32.dp)) {
    if (soon.isNotEmpty()) { Head("To do"); Works(soon, n, showsCourse = false) }
    if (moved.isNotEmpty()) { Head("Grade changes"); Panel { for (x in moved.take(4)) GradeRow(x) } }
}
/** The head of a page that belongs to a course: its picture, low, with the way back to it over the title. */
@Composable fun Banner(c: J?, title: String, url: String?, n: Nexus) {
    val on = c != null; val ink = if (on) Color.White else LocalLook.current.ink; DisposableEffect(on) { n.onPicture = on; onDispose { n.onPicture = false } }
    Column { Box(Modifier.fillMaxWidth()) {
        if (c != null) { Art(c.obj("cover"), Modifier.matchParentSize()); Box(Modifier.matchParentSize().background(Brush.verticalGradient(0f to Color.Black.copy(alpha = .42f), .4f to Color.Black.copy(alpha = .3f), 1f to Color.Black.copy(alpha = .78f)))) }
        Column(Modifier.statusBarsPadding()) {
            Row(Modifier.padding(4.dp), verticalAlignment = Alignment.CenterVertically) { IcoButton(Ic.Back, "Back", tint = ink) { n.back() }; Spacer(Modifier.weight(1f)); if (url != null) IcoButton(Ic.Open, "Open in Schoology", tint = ink) { n.link(url, title) } }
            Column(Modifier.padding(start = 20.dp, end = 20.dp, bottom = 12.dp)) { if (c != null) Text(c.text("name"), color = ink, style = MaterialTheme.typography.labelLarge); Text(title, Modifier.semantics { heading() }, color = ink, style = MaterialTheme.typography.headlineMedium, maxLines = 3, overflow = TextOverflow.Ellipsis) }
        }
    }; if (c != null) Box(Modifier.fillMaxWidth().height(3.dp).background(hex(c.text("ink")))) }
}
@Composable private fun MaterialRow(m: J, course: String, n: Nexus) {
    val row = m.obj("row"); if (row != null) { WorkRow(row, n, showsCourse = false); return }
    val kind = m.text("kind"); val l = LocalLook.current; val icon = when (kind) { "folder" -> Ic.Folder; "link" -> Ic.Link; "discussion" -> Ic.Talk; "assignment", "test", "assessment" -> Ic.Tasks; else -> Ic.File }; val tint = if (kind == "folder" && m.has("color")) hex(m.text("color")) else l.quiet
    Column(Modifier.fillMaxWidth().clickable(!m.flag("locked")) { n.material(m, course) }.semantics(mergeDescendants = true) {}.padding(horizontal = 16.dp, vertical = 10.dp).heightIn(min = 36.dp), verticalArrangement = Arrangement.Center) {
        Row(verticalAlignment = Alignment.CenterVertically) { Ico(icon, null, Modifier.size(22.dp), tint); Column(Modifier.padding(start = 14.dp).weight(1f)) { Text(m.text("title"), color = if (m.flag("locked")) l.quiet else l.ink); val sub = listOf(if (m.flag("locked")) "Locked" else "", m.text("note"), m.text("about")).filter { it.isNotBlank() }.joinToString(" · "); if (sub.isNotEmpty()) Text(sub, color = l.quiet, style = MaterialTheme.typography.bodyMedium, maxLines = 2, overflow = TextOverflow.Ellipsis) }
            if (m.flag("done")) Ico(Ic.Check, "Done", Modifier.size(18.dp), l.positive) else if (kind == "folder") Ico(Ic.Next, null, Modifier.size(18.dp), l.quiet) }
    }
    for (f in m.list("files")) if (kind != "file" || m.list("files").size > 1) Box(Modifier.padding(start = 24.dp)) { FileLine(f, n) }
}

// MARK: What people wrote

fun LazyListScope.posts(v: Live, kind: String, n: Nexus, nothing: String) {
    item { LiveState(v, n); if (v.page != null && v.items.isEmpty() && !v.loading) Nothing(nothing) }
    items(v.items, { it.text("id") + it.text("url") }) { p -> PostCard(p, n) }
    older(v, kind, n)
}
@Composable private fun PostCard(p: J, n: Nexus) {
    val l = LocalLook.current; var whole by remember { mutableStateOf<J?>(null) }; val scope = rememberCoroutineScope()
    Panel(Modifier.padding(top = 12.dp)) { Column(Modifier.padding(16.dp, 10.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) { Face(p.text("who")); Column(Modifier.padding(start = 10.dp)) { Text(p.text("who"), fontWeight = FontWeight.SemiBold); Small(listOf(p.text("place"), p.text("when")).filter { it.isNotEmpty() }.joinToString(" · ")) } }
        val t = whole?.text("text") ?: p.text("text"); var open by remember { mutableStateOf(false) }; var long by remember { mutableStateOf(false) }
        if (t.isNotEmpty()) SelectionContainer { Text(linked(t, l), maxLines = if (open) Int.MAX_VALUE else 8, overflow = TextOverflow.Ellipsis, onTextLayout = { if (!open) long = it.hasVisualOverflow }) }
        if (!open && (long || p.has("whole"))) Text("Show all", Modifier.clickable { open = true; if (p.has("whole") && whole == null) n.page("whole", p.text("whole"), scope) { whole = it } }.heightIn(min = 32.dp), color = l.accent)
        for (f in p.list("files") + (whole?.list("links") ?: emptyList())) FileLine(f, n)
        val rest = listOfNotNull(if (p.flag("poll")) "A poll" else null, p.int("pictures").let { if (it > 0) (if (it == 1) "1 picture" else "$it pictures") else null }, p.int("comments").let { if (it > 0) (if (it == 1) "1 comment" else "$it comments") else null })
        val u = p.maybe("url"); if (rest.isNotEmpty() && u != null) Text(rest.joinToString(" · ") + " on Schoology", Modifier.clickable { n.link(u, "Update") }.heightIn(min = 32.dp), color = l.accent, style = MaterialTheme.typography.bodyMedium)
    } }
}
@Composable fun Face(name: String) { val l = LocalLook.current; Box(Modifier.size(34.dp).background(l.raised, CircleShape), contentAlignment = Alignment.Center) { Text(name.split(" ").filter { it.isNotEmpty() }.let { (it.firstOrNull()?.take(1) ?: "") + (if (it.size > 1) it.last().take(1) else "") }, style = MaterialTheme.typography.labelMedium, color = l.quiet) } }
@Composable fun TalkList(items: List<J>, n: Nexus) = Panel { for (t in items) Column(Modifier.padding(start = (16 + 16 * t.int("depth").coerceIn(0, 4)).dp, end = 16.dp, top = 8.dp, bottom = 8.dp)) {
    val l = LocalLook.current; Row(verticalAlignment = Alignment.CenterVertically) { Text(t.text("who"), fontWeight = FontWeight.SemiBold, style = MaterialTheme.typography.bodyMedium); if (t.flag("admin")) Small("  Teacher", l.accent); Small("  " + t.text("when")) }; SelectionContainer { Text(linked(t.text("text"), l)) }; for (f in t.list("files")) FileLine(f, n) } }
/** Addresses in what someone wrote can be touched. */
@Composable fun linked(t: String, l: Look): androidx.compose.ui.text.AnnotatedString { val open = LocalLinks.current; return remember(t, l) { androidx.compose.ui.text.buildAnnotatedString { append(t); for (m in Regex("https?://[^\\s<>\"”’)]+").findAll(t)) { val u = m.value.trimEnd('.', ',', ';', ':', '!', '?'); addLink(androidx.compose.ui.text.LinkAnnotation.Clickable("u", androidx.compose.ui.text.TextLinkStyles(androidx.compose.ui.text.SpanStyle(l.accent))) { open(u) }, m.range.first, m.range.first + u.length) } } } }
val LocalLinks = staticCompositionLocalOf<(String) -> Unit> { {} }

@Composable fun TalkScreen(p: Place.Talk, n: Nexus) {
    val v = n.live("discussion", "url" to p.url); val d = v.page; val l = LocalLook.current
    val c = p.course?.let { n.answer("course", "id" to it)?.obj("course") }
    LazyColumn(Modifier.fillMaxSize()) {
        item { Banner(c, p.title, p.url, n) }
        if (d != null) { item { TalkBody(d, p.url, p.title, n) } }
        item { LiveState(v, n); Spacer(Modifier.height(48.dp)) }
    }
}
@Composable fun TalkBody(d: J, url: String, title: String, n: Nexus) { val l = LocalLook.current; Column {
    if (d.text("text").isNotBlank()) Panel(Modifier.padding(top = 14.dp)) { SelectionContainer { Text(linked(d.text("text"), l), Modifier.padding(16.dp, 10.dp)) }; for (f in d.list("links") + d.list("files")) FileLine(f, n) }
    val posts = d.list("posts"); if (posts.isNotEmpty()) { Head("Posts", posts.size); TalkList(posts, n) } else if (d.flag("hidden")) Text("Others’ posts appear once you have posted.", Modifier.padding(20.dp, 14.dp), color = l.quiet)
    Button({ n.link(url, title) }, Modifier.padding(20.dp, 14.dp), shape = l.pill) { Text(if (d.flag("canPost")) "Post or reply" else "Open on Schoology") } } }

// MARK: Grades

private fun LazyListScope.grades(g: J, trying: Boolean, color: Color, setTrying: (Boolean) -> Unit, edit: (J) -> Unit, n: Nexus) {
    if (g.flag("off")) { item { Nothing("Grades are not read", "You chose that. It can be changed in Settings.") }; return }
    val groups = g.list("groups"); val changes = g.list("changes"); val w = g.obj("would")
    if (!g.has("percent") && !g.has("letter") && groups.isEmpty()) { item { Nothing("No grades yet") }; return }
    item { Panel(Modifier.padding(top = 14.dp)) { val l = LocalLook.current; Column(Modifier.padding(16.dp, 10.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                if (trying && w?.has("percent") == true) { Text(w.text("percent"), color = l.accent, style = MaterialTheme.typography.displaySmall, fontWeight = FontWeight.Light); Small(listOf(w.text("letter"), if (w.has("from")) "from ${w.text("from")}" else "").filter { it.isNotEmpty() }.joinToString(" · ")) }
                else { Text(g.maybe("percent") ?: g.text("letter"), style = MaterialTheme.typography.displaySmall, fontWeight = FontWeight.Light); Small(listOf(if (g.has("percent")) g.text("letter") else "", g.text("period"), g.text("read")).filter { it.isNotEmpty() }.joinToString(" · ")) }
            }
            if (g.flag("canTry")) FilledTonalButton({ setTrying(!trying) }, shape = l.pill) { Text(if (trying) "Done" else "What if") }
        }
        if (trying && w == null) Text("Touch a score to change it. Nothing is kept or sent.", color = l.quiet, style = MaterialTheme.typography.bodyMedium)
        if (trying && g.has("guide")) Text(g.text("guide"), color = l.quiet, style = MaterialTheme.typography.bodyMedium)
        val s = g.o.optJSONArray("series"); if (!trying && s != null && s.length() > 1) Steps(s, color, Modifier.fillMaxWidth().padding(top = 12.dp).height(96.dp))
    } } }
    for (x in groups) {
        item { GroupHead(x) }
        if (x.list("items").isNotEmpty()) item { Panel { for (i in x.list("items")) Scored(i, trying, color, { edit(i) }, n) } }
    }
    if (!trying && changes.isNotEmpty()) { item { Head("Changes", changes.size) }; item { var all by remember { mutableStateOf(false) }; Panel { for (c in if (all) changes else changes.take(4)) GradeRow(c); if (changes.size > 4 && !all) TextButton({ all = true }, Modifier.padding(start = 8.dp)) { Text("All ${changes.size}") } } } }
    val history = g.list("history"); if (!trying && history.size > 1) { item { Head("Recorded grade", history.size) }; item { var all by remember { mutableStateOf(false) }; Panel { for (h in if (all) history else history.take(4)) Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 9.dp)) { Text(h.text("on"), Modifier.weight(1f), color = LocalLook.current.quiet); Text(h.text("percent")) }; if (history.size > 4 && !all) TextButton({ all = true }, Modifier.padding(start = 8.dp)) { Text("All ${history.size}") } } } }
}
@Composable private fun GroupHead(x: J) { val period = x.text("kind") == "period"; Row(Modifier.padding(start = 20.dp, end = 28.dp, top = if (period) 26.dp else 18.dp, bottom = 6.dp).semantics(mergeDescendants = true) { heading() }, verticalAlignment = Alignment.Bottom) { Text(x.text("name"), style = if (period) MaterialTheme.typography.titleLarge else MaterialTheme.typography.titleSmall); if (x.has("weight")) Small("  " + x.text("weight")); Spacer(Modifier.weight(1f)); if (x.has("mark")) Text(x.text("mark"), color = LocalLook.current.quiet, style = MaterialTheme.typography.bodyMedium) } }
@Composable private fun Scored(i: J, trying: Boolean, color: Color, edit: () -> Unit, n: Nexus) {
    val l = LocalLook.current; val open: (() -> Unit)? = if (trying) edit else if (i.has("ref")) ({ n.open(Place.Work(i.text("ref"))) }) else if (i.has("url")) ({ n.link(i.text("url"), i.text("title")) }) else null
    Column(Modifier.fillMaxWidth().then(if (open != null) Modifier.clickable(onClick = open) else Modifier).semantics(mergeDescendants = true) {}.padding(horizontal = 16.dp, vertical = 10.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) { Column(Modifier.weight(1f)) { Text(i.text("title"), maxLines = 3, overflow = TextOverflow.Ellipsis); if (i.has("under")) Small(i.text("under")) }
            Text(i.maybe("tried")?.takeIf { trying } ?: i.text("shown"), Modifier.padding(start = 10.dp), color = when { trying && i.has("tried") -> l.accent; i.flag("missing") -> l.danger; i.flag("graded") -> l.ink; else -> l.quiet }, fontWeight = if (trying && i.has("tried")) FontWeight.SemiBold else null) }
        if (i.has("comment")) Text(i.text("comment"), Modifier.padding(top = 6.dp).drawBehind { drawRect(color, Offset.Zero, Size(2.dp.toPx(), size.height)) }.padding(start = 10.dp), color = l.quiet, style = MaterialTheme.typography.bodyMedium)
    }
}
@Composable private fun ScoreDialog(i: J, now: Pair<Double, Double>?, close: () -> Unit, set: (Pair<Double, Double>?) -> Unit) {
    fun s(d: Double) = if (d == Math.floor(d)) "${d.toLong()}" else "$d"
    var a by remember { mutableStateOf(now?.first?.let(::s) ?: if (i.has("score")) s(i.num("score")) else "") }; var b by remember { mutableStateOf(now?.second?.let(::s) ?: if (i.has("max")) s(i.num("max")) else "") }
    fun num(t: String): Double? = t.trim().replace(',', '.').toDoubleOrNull()?.takeIf { it.isFinite() && it >= 0.0 }
    val ok = num(a) != null && (num(b) ?: 0.0) > 0
    val f = remember { androidx.compose.ui.focus.FocusRequester() }; LaunchedEffect(Unit) { f.requestFocus() }
    AlertDialog(close, { TextButton({ set(num(a)!! to num(b)!!); close() }, enabled = ok) { Text("Try") } }, dismissButton = { if (now != null) TextButton({ set(null); close() }) { Text("Put back") } else TextButton(close) { Text("Cancel") } }, title = { Text(i.text("title"), maxLines = 2, overflow = TextOverflow.Ellipsis) },
        text = { Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) { OutlinedTextField(a, { a = it }, Modifier.weight(1f).focusRequester(f), label = { Text("Score") }, singleLine = true, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal)); Text("of"); OutlinedTextField(b, { b = it }, Modifier.weight(1f), label = { Text("Points") }, singleLine = true, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal)) } })
}
/** What has been recorded, drawn as steps because that is what it is. */
@Composable private fun Steps(s: org.json.JSONArray, color: Color, modifier: Modifier) {
    val v = (0 until s.length()).map { s.getJSONArray(it).let { p -> p.getDouble(0) to p.getDouble(1) } }; val l = LocalLook.current; val first = v.first().second; val last = v.last().second
    Canvas(modifier.semantics { contentDescription = "Recorded grade, $first to $last percent" }) {
        val lo = v.minOf { it.second } - 1; val hi = v.maxOf { it.second } + 1; val from = v.first().first; val to = maxOf(v.last().first, from + 1); val p = Path(); var y0 = 0f; var x0 = 0f
        for (k in 0..2) drawLine(l.line, Offset(0f, size.height * k / 2), Offset(size.width, size.height * k / 2), 1f)
        v.forEachIndexed { i, (t, y) -> val x = ((t - from) / (to - from)).toFloat() * (size.width - 8.dp.toPx()); val h = (1 - ((y - lo) / (hi - lo)).toFloat()) * (size.height - 6.dp.toPx()) + 3.dp.toPx(); if (i == 0) p.moveTo(x, h) else { p.lineTo(x, y0); p.lineTo(x, h) }; x0 = x; y0 = h }
        drawPath(p, color, style = androidx.compose.ui.graphics.drawscope.Stroke(2.5.dp.toPx(), join = StrokeJoin.Round)); drawCircle(color, 4.dp.toPx(), Offset(x0, y0))
    }
}

/** The whole of grades: what they come to, and what other letters would. Trying a letter changes nothing that is kept. */
@Composable fun GPAScreen(n: Nexus) {
    val tried = remember { mutableStateMapOf<String, String>() }; val a = n.answer("gpa", "tried" to J(JSONObject(tried.toMap()))) ?: return; val l = LocalLook.current; var open by remember { mutableStateOf<String?>(null) }; val letters = a.texts("letters")
    val side = LocalSide.current
    LazyColumn(Modifier.statusBarsPadding()) {
        item { Title("Grades", if (tried.isEmpty()) "From Schoology" else "What if, only on this page") { Leave(n) } }
        if (a.list("courses").isEmpty()) { item { Nothing("No courses yet") }; return@LazyColumn }
        item { Panel { Column(Modifier.padding(16.dp, 12.dp)) {
            Text(if (tried.isEmpty()) "GPA" else "What if", color = if (tried.isEmpty()) l.quiet else l.warning, style = MaterialTheme.typography.labelLarge); Text(a.maybe("unweighted") ?: "None yet", style = MaterialTheme.typography.displayMedium, fontWeight = FontWeight.Light)
            if (a.has("weighted")) Text("${a.text("weighted")} with extra points for honors and AP"); val k = a.int("counted"); Text(if (k == 0) "No letter grades yet. Touch a grade below to try one." else "From $k ${if (k == 1) "letter" else "letters"} on a 4.0 scale. Your school may count differently.", color = l.quiet, style = MaterialTheme.typography.bodyMedium)
            if (tried.isNotEmpty()) TextButton({ tried.clear() }, contentPadding = PaddingValues(0.dp)) { Text("Back to my grades") }
        } } }
        val across = if (side) 2 else 1
        for (pair in a.list("courses").chunked(across)) item(pair[0].text("id")) { Row { for (c in pair) Panel(Modifier.weight(1f).padding(top = 10.dp)) { val id = c.text("id"); var menu by remember { mutableStateOf(false) }
            Row(Modifier.fillMaxWidth().clickable { open = if (open == id) null else id }.padding(start = 10.dp, end = 8.dp).heightIn(min = 62.dp), verticalAlignment = Alignment.CenterVertically) {
                Art(n.courses.firstOrNull { it.text("id") == id }?.obj("cover"), Modifier.size(64.dp, 44.dp).clip(l.controlShape), width = 220); Column(Modifier.padding(start = 12.dp).weight(1f)) { Text(c.text("name"), color = if (c.flag("counts")) l.ink else l.quiet); if (c.has("words")) Small(c.text("words")) }
                if (c.has("percent")) Text(c.text("percent"), Modifier.padding(end = 4.dp), color = l.quiet, style = MaterialTheme.typography.bodyMedium)
                Box { TextButton({ menu = true }, Modifier.semantics { contentDescription = "Try another grade in ${c.text("name")}" }) { Text(c.maybe("letter") ?: "None", color = if (c.flag("tried")) l.warning else l.accent, fontWeight = FontWeight.SemiBold) }; DropdownMenu(menu, { menu = false }) { for (x in letters) Choice(x, null) { menu = false; tried[id] = x } } }
            }
            if (open == id) Column(Modifier.padding(horizontal = 16.dp).padding(bottom = 12.dp)) {
                Chips(listOf("regular" to "Regular", "honors" to "Honors", "ap" to "AP"), c.text("level")) { n.act("gpa.set", "id" to id, "level" to it) }
                Row(verticalAlignment = Alignment.CenterVertically) { Text("Credits", Modifier.weight(1f)); val v = c.num("credits"); TextButton({ n.act("gpa.set", "id" to id, "credits" to v - .25) }, enabled = v > .25) { Text("−") }; Text(if (v % 1 == 0.0) "${v.toInt()}" else "$v"); TextButton({ n.act("gpa.set", "id" to id, "credits" to v + .25) }) { Text("+") } }
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) { Text("Counts", Modifier.weight(1f)); Switch(c.flag("counts"), { n.act("gpa.set", "id" to id, "counts" to it) }) }; TextButton({ n.open(Place.Course(id)) }, contentPadding = PaddingValues(0.dp)) { Text("Open the course") }
            }
        }; if (pair.size < across) Spacer(Modifier.weight(1f)) } }
        item { Spacer(Modifier.height(48.dp)) }
    }
}

// MARK: Inbox

@Composable fun InboxScreen(n: Nexus) {
    var part by rememberSaveable("feed"); val v = n.live(part); val l = LocalLook.current
    LazyColumn(Modifier.fillMaxSize().statusBarsPadding()) {
        item { Title("Inbox", "From Schoology") { if (v.loading) CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp) else IcoButton(Ic.Repeat, "Look again") { v.force++ }; Leave(n) } }
        item { Tabs(listOf("feed" to "Updates", "messages" to "Messages", "notifications" to "Notifications"), part, Modifier.padding(horizontal = 16.dp).fillMaxWidth()) { part = it } }
        when (part) {
            "feed" -> posts(v, "feed", n, "No updates")
            "messages" -> { item { LiveState(v, n); if (v.page != null && v.items.isEmpty()) Nothing("No messages") }
                if (v.items.isNotEmpty()) item { Panel(Modifier.padding(top = 12.dp)) { for (m in v.items) Row(Modifier.fillMaxWidth().clickable { n.link(m.text("url"), m.text("title")) }.semantics(mergeDescendants = true) {}.padding(16.dp, 10.dp)) { Face(m.text("who")); Column(Modifier.padding(start = 12.dp).weight(1f)) { Row { Text(m.text("who"), Modifier.weight(1f), fontWeight = if (m.flag("isNew")) FontWeight.Bold else null, maxLines = 1, overflow = TextOverflow.Ellipsis); Small(m.text("when")) }; Text(m.text("title"), fontWeight = if (m.flag("isNew")) FontWeight.SemiBold else null, maxLines = 1, overflow = TextOverflow.Ellipsis); Text(m.text("text"), color = l.quiet, style = MaterialTheme.typography.bodyMedium, maxLines = 1, overflow = TextOverflow.Ellipsis) } } } }
                older(v, "messages", n); if (v.url != null && v.page != null) item { TextButton({ n.link(v.url!!, "Messages") }, Modifier.padding(start = 12.dp, top = 6.dp)) { Text("Write a message on Schoology") } } }
            else -> { item { LiveState(v, n); if (v.page != null && v.items.isEmpty()) Nothing("No notifications") }
                for ((day, all) in v.items.groupBy { it.text("day") }) { item { if (day.isNotEmpty()) Head(day) else Spacer(Modifier.height(12.dp)) }; item { Panel { for (x in all) Line(x.maybe("title") ?: x.text("text"), if (x.has("title")) x.text("text") else x.text("when"), when (x.text("kind")) { "grade" -> Ic.Star; "discussion", "comment", "post" -> Ic.Talk; "assignment" -> Ic.Tasks; else -> Ic.Bell }, { n.link(x.text("url"), x.maybe("title") ?: "Schoology") }) } } }
                older(v, "notifications", n) }
        }
        item { Spacer(Modifier.height(48.dp)) }
    }
}
