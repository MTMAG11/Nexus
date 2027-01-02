package app.nexus.student.ui

import android.graphics.Bitmap
import android.graphics.ImageDecoder
import android.util.Base64
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.grid.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.nexus.student.core.J
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.ByteArrayOutputStream

@Composable fun AppearanceScreen(n: Nexus) {
    val c = LocalContext.current; val scope = rememberCoroutineScope(); val l = LocalLook.current
    var part by rememberSaveable(prefs(c).getString("part", "themes")!!); var q by rememberSaveable(""); var group by rememberSaveable(""); var trying by remember { mutableStateOf<J?>(null) }; var tune by remember { mutableStateOf(false) }
    val open = n.answer("service")?.flag("open") == true; LaunchedEffect(open) { if (!open && part == "others") part = "themes" }; val a = if (part != "art") n.answer("themes", "text" to q, "collection" to group.ifEmpty { null }) else n.answer("art", "text" to q, "collection" to group.ifEmpty { null })
    val pick = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri -> if (uri != null) scope.launch { val d = withContext(Dispatchers.IO) { runCatching { small(c, uri) }.getOrNull() }; if (d == null) n.say("That picture cannot be used.", bad = true) else n.act("picture.keep", "data" to d, "name" to "My picture") { group = "mine" } } }
    Column(Modifier.statusBarsPadding()) {
        Row(verticalAlignment = Alignment.CenterVertically) { IcoButton(Ic.Back, "Back") { n.back() }; TextField(q, { q = it }, Modifier.weight(1f), placeholder = { Text(if (part != "art") "Search themes" else "Search artwork") }, singleLine = true, colors = TextFieldDefaults.colors(focusedContainerColor = Color.Transparent, unfocusedContainerColor = Color.Transparent, unfocusedIndicatorColor = Color.Transparent))
            if (part == "art") IcoButton(Ic.Plus, "Add a picture of yours") { pick.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) }; IcoButton(Ic.Settings, "Adjust") { tune = true } }
        val tabs = listOfNotNull("themes" to "Themes", if (open) "others" to "Community" else null, "art" to "Artwork"); PrimaryTabRow(tabs.indexOfFirst { it.first == part }.coerceAtLeast(0), containerColor = Color.Transparent) { for ((id, t) in tabs) Tab(part == id, { part = id; group = ""; prefs(c).edit().putString("part", id).apply() }, text = { Text(t) }) }
        if (part == "others") { OthersGrid(n, q); return@Column }
        Chips(listOf("" to "All") + (a?.list("collections")?.map { it.text("id") to it.text("name") } ?: emptyList()), group, Modifier.padding(vertical = 10.dp)) { group = it }
        LazyVerticalGrid(GridCells.Adaptive(160.dp), Modifier.testTag("library"), contentPadding = PaddingValues(12.dp, 0.dp, 12.dp, 32.dp), horizontalArrangement = Arrangement.spacedBy(12.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            if (part == "themes") {
                if (q.isEmpty() && group.isEmpty()) item { Choosable("Automatic", l.chosen == "system", { n.act("wear", "theme" to "system") }) { Row(Modifier.fillMaxWidth().height(116.dp)) { Box(Modifier.weight(1f).fillMaxHeight().background(Color(0xfff2f2ef))); Box(Modifier.weight(1f).fillMaxHeight().background(Color(0xff161719))) } } }
                items((a?.list("own") ?: emptyList()) + (a?.list("themes") ?: emptyList()), { it.text("id") }) { t -> Choosable(t.text("name"), l.chosen == t.text("id"), { trying = t }) { Miniature(Look(t), Modifier.fillMaxWidth().height(116.dp)) } }
            } else { items(a?.list("art") ?: emptyList(), { it.text("ref") }) { p -> Choosable(p.text("title"), false, { n.open(Place.ArtPiece(p.text("ref"))) }) { Art(p, Modifier.fillMaxWidth().height(96.dp), width = 400) } } }
            if (a != null && a.list("art").isEmpty() && a.list("themes").isEmpty()) item(span = { GridItemSpan(maxLineSpan) }) { Nothing("Nothing by that name") }
        }
    }
    trying?.let { Trying(Look(it), n) { trying = null } }
    if (tune) Tune(n) { tune = false }
}
/** Small enough to be shared, turned the right way up, and without what the camera noted. */
internal fun small(c: android.content.Context, uri: android.net.Uri): String {
    val b = ImageDecoder.decodeBitmap(ImageDecoder.createSource(c.contentResolver, uri)) { d, i, _ -> d.allocator = ImageDecoder.ALLOCATOR_SOFTWARE; val s = maxOf(i.size.width, i.size.height); if (s > 1600) d.setTargetSize(i.size.width * 1600 / s, i.size.height * 1600 / s) }
    return ByteArrayOutputStream().use { b.compress(Bitmap.CompressFormat.JPEG, 82, it); Base64.encodeToString(it.toByteArray(), Base64.NO_WRAP) }
}
@Composable private fun Choosable(name: String, on: Boolean, go: () -> Unit, by: String = "", picture: @Composable () -> Unit) { val l = LocalLook.current
    Column(Modifier.clip(l.shape).clickable(onClick = go).semantics(mergeDescendants = true) {}) { Box(Modifier.clip(l.shape).then(if (on) Modifier.border(3.dp, l.accent, l.shape) else Modifier.border(1.dp, l.line, l.shape))) { picture() }; Text(name, Modifier.padding(6.dp, 5.dp), style = MaterialTheme.typography.bodyMedium, maxLines = 1, overflow = TextOverflow.Ellipsis, color = if (on) l.accent else l.ink); if (by.isNotEmpty()) Text(by, Modifier.padding(6.dp, 0.dp, 6.dp, 4.dp), style = MaterialTheme.typography.bodySmall, color = l.quiet, maxLines = 1, overflow = TextOverflow.Ellipsis) } }

/** A theme as it is: its ground, its picture, a panel with a title, a course and a button. */
@Composable fun Miniature(t: Look, modifier: Modifier) = Box(modifier) {
    if (t.art != null) {              // a world shows its picture, with a corner of its page lying on it
        Art(t.art, Modifier.fillMaxSize())
        Column(Modifier.align(Alignment.BottomEnd).width(104.dp).background(t.ground, androidx.compose.foundation.shape.RoundedCornerShape(topStart = 8.dp)).padding(9.dp, 6.dp), verticalArrangement = Arrangement.spacedBy(5.dp)) {
            Text(t.title("Today"), color = t.ink, fontFamily = t.headingFont, fontWeight = t.heading, fontSize = 12.sp)
            for ((i, w) in listOf(.85f, .6f).withIndex()) Row(verticalAlignment = Alignment.CenterVertically) { Box(Modifier.size(7.dp).border(1.5.dp, listOf(t.accent, t.positive)[i], androidx.compose.foundation.shape.CircleShape)); Box(Modifier.padding(start = 5.dp).fillMaxWidth(w).height(4.dp).background(t.ink.copy(alpha = .75f), t.controlShape)) }
        }
        return@Box
    }
    Ground(t, Modifier.fillMaxSize())
    Column(Modifier.fillMaxSize().padding(10.dp), verticalArrangement = Arrangement.spacedBy(7.dp)) {
        Text(t.title("Today"), color = t.ink, fontFamily = t.headingFont, fontWeight = t.heading, fontSize = 14.sp)
        Column(Modifier.fillMaxWidth().panel(t).padding(9.dp, 7.dp), verticalArrangement = Arrangement.spacedBy(5.dp)) {
            for ((i, w) in listOf(.75f, .55f).withIndex()) Row(verticalAlignment = Alignment.CenterVertically) { Box(Modifier.size(8.dp).border(1.5.dp, listOf(t.accent, t.positive)[i], androidx.compose.foundation.shape.CircleShape)); Box(Modifier.padding(start = 6.dp).fillMaxWidth(w).height(5.dp).background(t.ink.copy(alpha = .75f), t.controlShape)) }
            Box(Modifier.width(38.dp).height(11.dp).background(t.accent, t.controlShape))
        }
    }
}
@Composable private fun OthersGrid(n: Nexus, q: String) {
    var tag by rememberSaveable(""); var base by rememberSaveable(""); val w = n.answer("community.words"); val o = rememberOthers(n, q, tag, base); val scope = rememberCoroutineScope(); var trying by remember { mutableStateOf<J?>(null) }
    LazyVerticalGrid(GridCells.Adaptive(160.dp), contentPadding = PaddingValues(12.dp, 12.dp, 12.dp, 32.dp), horizontalArrangement = Arrangement.spacedBy(12.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        item(span = { GridItemSpan(maxLineSpan) }) { Column(verticalArrangement = Arrangement.spacedBy(8.dp)) { Chips(listOf("" to "All", "light" to "Light", "dark" to "Dark"), base) { base = it }; Chips(listOf("" to "Any style") + (w?.texts("tags") ?: emptyList()).map { it to cap(it) }, tag) { tag = it }; TextButton({ n.open(Place.Published) }) { Text("What you published") } } }
        o.wrong?.let { w -> item(span = { GridItemSpan(maxLineSpan) }) { Panel { Line(w, icon = Ic.Devices) { TextButton({ scope.launch { o.look(q, tag, base) } }) { Text("Try again") } } } } }
        for (t in o.all) { t.maybe("head")?.let { h -> item("h:$h", { GridItemSpan(maxLineSpan) }) { Text(h, style = MaterialTheme.typography.titleMedium) } }; item(t.text("id")) { Choosable(t.text("name"), false, { trying = t }, t.text("by").let { if (it.isEmpty()) "By a student" else "By $it" }) { Miniature(Look(t), Modifier.fillMaxWidth().height(116.dp)) } } }
        if (o.isDone && o.wrong == null && o.all.isEmpty()) item(span = { GridItemSpan(maxLineSpan) }) { Nothing("Nothing like that here yet") }
        if (!o.next.isNullOrEmpty()) item(span = { GridItemSpan(maxLineSpan) }) { TextButton({ scope.launch { o.look(q, tag, base, true) } }) { Text("More") } }
    }
    trying?.let { Trying(Look(it), n, it) { trying = null } }
}
@OptIn(ExperimentalMaterial3Api::class)
@Composable private fun Trying(t: Look, n: Nexus, from: J? = null, close: () -> Unit) {
    var publish by remember { mutableStateOf(false) }; val own = from == null && n.answer("service")?.flag("open") == true && n.answer("themes")?.list("own")?.any { it.text("id") == t.id } == true; if (publish) PublishTheme(t.id, t.name, n) { publish = false }
    val here = LocalLook.current; val art = t.art
    ModalBottomSheet(close, sheetState = rememberModalBottomSheetState(true), containerColor = t.ground, contentColor = t.ink) {
        NexusTheme(t) { Column(Modifier.padding(start = 20.dp, end = 20.dp, bottom = 28.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            Text(t.title(t.name), style = MaterialTheme.typography.headlineSmall)
            if (art != null) Art(art, Modifier.fillMaxWidth().height(170.dp).clip(t.shape), moves = true)
            Column(Modifier.fillMaxWidth().panel(t).padding(16.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) { Text("Cell respiration lab report", style = MaterialTheme.typography.bodyLarge); Text("Biology · Tonight", color = t.quiet, style = MaterialTheme.typography.bodyMedium); Text("Overdue", color = t.danger, style = MaterialTheme.typography.bodyMedium) }
            if (from != null) Row(verticalAlignment = Alignment.CenterVertically) { Text((listOf(if (from.text("by").isNotEmpty()) "By ${from.text("by")}" else "By a student") + from.texts("badges") + listOf(from.text("from"), from.text("license"))).filter { it.isNotEmpty() }.joinToString(" · "), Modifier.weight(1f), color = t.quiet, style = MaterialTheme.typography.bodySmall); ReportButton(n, from.text("id"), from.int("rev")) }
            Button({ if (from != null) n.act("community.take", "id" to from.text("id")) else n.act("wear", "theme" to t.id); close() }, Modifier.fillMaxWidth().heightIn(min = 50.dp), shape = t.controlShape) { Text(if (from == null && here.chosen == t.id) "Wearing it" else "Use this theme") }
            if (own) TextButton({ publish = true }) { Text("Publish…") }
        } }
    }
}
@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable private fun Tune(n: Nexus, close: () -> Unit) {
    val l = LocalLook.current; val c = LocalContext.current; var moving by remember { mutableStateOf(prefs(c).getBoolean("moving", true)) }; var scale by remember { mutableFloatStateOf(l.scale) }
    ModalBottomSheet(close, containerColor = l.panel, contentColor = l.ink) { Column(Modifier.padding(start = 20.dp, end = 20.dp, bottom = 28.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text("Accent", style = MaterialTheme.typography.titleMedium)
        FlowRow(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) { for (h in listOf("", "#5550d6", "#2f6fdb", "#0f8a7e", "#3f8f3a", "#c98a00", "#d2562a", "#c93a5b", "#a349b8")) Box(Modifier.size(40.dp).clip(l.controlShape).background(if (h.isEmpty()) l.raised else hex(h)).clickable(onClickLabel = if (h.isEmpty()) "The theme’s own" else "Accent $h") { n.act("tune", "accent" to h) }, contentAlignment = Alignment.Center) { if ((l.j.maybe("ownAccent") ?: "") == h) Ico(Ic.Check, "Chosen", Modifier.size(20.dp), if (h.isEmpty()) l.ink else Color.White) } }
        Row(verticalAlignment = Alignment.CenterVertically) { Text("Text size", Modifier.width(96.dp)); Slider(scale, { scale = it }, valueRange = .85f..1.3f, steps = 8, onValueChangeFinished = { n.act("tune", "scale" to scale.toDouble()) }) }
        Row(verticalAlignment = Alignment.CenterVertically) { Text("Moving pictures", Modifier.weight(1f)); Switch(moving, { moving = it; prefs(c).edit().putBoolean("moving", it).apply() }) }
        if (l.back != null) Row(verticalAlignment = Alignment.CenterVertically) { Text("Picture behind the pages", Modifier.weight(1f)); Switch(true, { n.act("tune", "behind" to false) }) }
        TextButton({ n.act("tune", "reset" to true); scale = 1f }) { Text("As the theme was made") }
    } }
}

/** One picture, large and moving, and where to put it. */
@Composable fun ArtScreen(ref: String, n: Nexus) {
    val l = LocalLook.current; val a = n.answer("art")?.list("art")?.firstOrNull { it.text("ref") == ref } ?: return; val courses = n.answer("courses")?.list("courses") ?: emptyList(); val on = remember { mutableStateListOf<String>() }; var behind by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
        Box { Art(a, Modifier.fillMaxWidth().height(280.dp), moves = true, wide = true, width = 1100); Row(Modifier.statusBarsPadding().padding(4.dp)) { FilledTonalIconButton({ n.back() }) { Ico(Ic.Back, "Back") } } }
        Title(a.text("title")) { if (a.has("key") && a.text("key").isNotEmpty()) IcoButton(if (a.flag("starred")) Ic.Starred else Ic.Star, "Favorite", tint = l.warning) { n.act("star.look", "key" to a.text("key")) } }
        Head("On courses"); Panel { for (c in courses) { val id = c.text("id"); SwitchLine(c.text("name"), id in on) { if (it) on += id else on -= id } } }
        Panel(Modifier.padding(top = 12.dp)) { SwitchLine("Behind every page", behind) { behind = it } }
        Button({ n.act("place", "art" to ref, "courses" to on.toList(), "behind" to behind) { n.back() } }, Modifier.padding(20.dp).fillMaxWidth().heightIn(min = 50.dp), enabled = on.isNotEmpty() || behind, shape = l.pill) { Text("Use this picture") }
    }
}
