package app.nexus.student.ui

import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.lazy.grid.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.zIndex
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import app.nexus.student.core.J

/** Customizing beside the real pages: whatever is touched here is worn at once by the page above or next to it, and nothing is kept before Done. */
@Composable fun StudioPanel(n: Nexus, modifier: Modifier = Modifier) {
    val l = LocalLook.current; val s = n.studio ?: return; var subject by rememberSaveable { mutableStateOf("Themes") }
    Surface(modifier, color = l.panel, contentColor = l.ink, shape = androidx.compose.foundation.shape.RoundedCornerShape(topStart = 24.dp, topEnd = 24.dp), shadowElevation = 12.dp) { Column(Modifier.navigationBarsPadding()) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
            TextButton({ n.endStudio(false) }, Modifier.testTag("studio-cancel")) { Text("Cancel") }; Spacer(Modifier.weight(1f))
            val undo = s.flag("undo"); val redo = s.flag("redo")
            IconButton({ n.tryOut("studio.undo") }, enabled = undo) { Ico(Ic.Undo, "Undo", Modifier.size(22.dp), if (undo) l.ink else l.quiet.copy(alpha = .4f)) }; IconButton({ n.tryOut("studio.redo") }, enabled = redo) { Ico(Ic.Redo, "Redo", Modifier.size(22.dp), if (redo) l.ink else l.quiet.copy(alpha = .4f)) }
            // Held, the page shows what it was.
            val changed = s.flag("changed"); Box(Modifier.size(48.dp).pointerInput(changed) { if (changed) awaitEachGesture { awaitFirstDown(); n.tryOut("studio.compare", "on" to true); try { waitForUpOrCancellation() } finally { n.tryOut("studio.compare", "on" to false) } } }.semantics { role = Role.Button; contentDescription = "Compare with before"; onClick { n.tryOut("studio.compare", "on" to !s.flag("comparing")); true } }, contentAlignment = Alignment.Center) { Ico(Ic.Compare, null, Modifier.size(22.dp), if (changed) l.ink else l.quiet.copy(alpha = .4f)) }
            Spacer(Modifier.weight(1f)); Button({ n.endStudio(true) }, Modifier.testTag("studio-done"), shape = l.pill) { Text("Done") }
        }
        Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal = 10.dp)) { for ((name, icon) in listOf("Themes" to Ic.Look, "Today" to Ic.Today, "Covers" to Ic.Courses, "Colors" to Ic.Drop, "Background" to Ic.Picture, "Text" to Ic.Words, "Motion" to Ic.Spark)) { val on = name == subject
            Column(Modifier.widthIn(min = 64.dp).heightIn(min = 52.dp).clip(l.controlShape).background(if (on) l.accent.copy(alpha = .15f) else Color.Transparent).clickable(role = Role.Tab) { subject = name }.semantics(mergeDescendants = true) { selected = on }.padding(horizontal = 6.dp, vertical = 6.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(3.dp)) { val ink = if (on) l.accent else l.quiet; Ico(icon, null, Modifier.size(20.dp), ink); Text(name, color = ink, style = MaterialTheme.typography.labelSmall, maxLines = 1) } } }
        Box(Modifier.weight(1f).padding(top = 10.dp)) { when (subject) { "Themes" -> Themes(n); "Colors" -> Colors(n); "Covers" -> Covers(n); "Background" -> Behind(n); "Text" -> Words(n); "Today" -> Parts(n); else -> Movement() } }
    } }
}
@Composable private fun Seek(text: String, hint: String, set: (String) -> Unit) { val l = LocalLook.current
    Row(Modifier.padding(horizontal = 16.dp).padding(bottom = 10.dp).fillMaxWidth().heightIn(min = 42.dp).clip(l.pill).background(l.raised).padding(horizontal = 14.dp), verticalAlignment = Alignment.CenterVertically) { Ico(Ic.Search, null, Modifier.size(18.dp), l.quiet); androidx.compose.foundation.text.BasicTextField(text, set, Modifier.padding(start = 10.dp).weight(1f).semantics { contentDescription = "Search" }, singleLine = true, textStyle = MaterialTheme.typography.bodyMedium.copy(color = l.ink), cursorBrush = SolidColor(l.accent), decorationBox = { f -> if (text.isEmpty()) Text(hint, color = l.quiet, style = MaterialTheme.typography.bodyMedium); f() }) }
}
@Composable private fun Pick(name: String, on: Boolean, modifier: Modifier, go: () -> Unit, picture: @Composable () -> Unit) { val l = LocalLook.current
    Column(modifier.clip(l.controlShape).clickable(onClick = go).semantics(mergeDescendants = true) { selected = on }) {
        Box(Modifier.fillMaxWidth().weight(1f).clip(l.controlShape).border(if (on) 3.dp else 1.dp, if (on) l.accent else l.line, l.controlShape)) { picture() }
        Text(name, Modifier.padding(4.dp, 4.dp), style = MaterialTheme.typography.labelMedium, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}
/** One row where the panel is low, as many as fit beside a page. */
@Composable private fun Shelf(tall: Dp2, content: LazyGridScope.() -> Unit) = BoxWithConstraints(Modifier.fillMaxSize()) {
    if (maxHeight > 420.dp) LazyVerticalGrid(GridCells.Adaptive(tall.w), contentPadding = PaddingValues(16.dp, 0.dp, 16.dp, 24.dp), horizontalArrangement = Arrangement.spacedBy(10.dp), verticalArrangement = Arrangement.spacedBy(10.dp), content = content)
    else LazyHorizontalGrid(GridCells.Fixed(maxOf(1, (maxHeight / tall.h).toInt())), contentPadding = PaddingValues(16.dp, 0.dp, 16.dp, 10.dp), horizontalArrangement = Arrangement.spacedBy(10.dp), verticalArrangement = Arrangement.spacedBy(6.dp), content = content)
}
private data class Dp2(val w: androidx.compose.ui.unit.Dp, val h: androidx.compose.ui.unit.Dp)

@Composable private fun Themes(n: Nexus) {
    val l = LocalLook.current; var group by rememberSaveable { mutableStateOf("") }; var text by rememberSaveable { mutableStateOf("") }; val a = n.answer("themes", "collection" to group.ifEmpty { null }, "text" to text); val size = Dp2(148.dp, 150.dp); val tile = Modifier.size(size.w, 142.dp); val made = a?.list("themes") ?: emptyList(); val first = group.isEmpty() && text.isEmpty()
    BoxWithConstraints { val tall = maxHeight > 480.dp; Column {
        Row(Modifier.padding(bottom = 8.dp), verticalAlignment = Alignment.CenterVertically) { Box(Modifier.padding(start = 16.dp).size(44.dp, 36.dp).clip(l.pill).background(l.raised).clickable(role = Role.Button) { made.filter { it.text("id") != l.chosen }.randomOrNull()?.let { n.tryOut("wear", "theme" to it.text("id")) } }.testTag("surprise").semantics { contentDescription = "Surprise me" }, contentAlignment = Alignment.Center) { Ico(Ic.Shuffle, null, Modifier.size(18.dp)) }; Chips(listOf("" to "All") + (a?.list("collections")?.map { it.text("id") to it.text("name") } ?: emptyList()), group) { group = it } }
        if (tall) Seek(text, "Space, cozy, dark…") { text = it }
        Shelf(size) {
            if (first) item { Pick("Automatic", l.chosen == "system", tile, { n.tryOut("wear", "theme" to "system") }) { Row { Box(Modifier.weight(1f).fillMaxHeight().background(Color(0xfff2f2ef))); Box(Modifier.weight(1f).fillMaxHeight().background(Color(0xff161719))) } } }
            items((if (first) a?.list("own") ?: emptyList() else emptyList()) + made, { it.text("id") }) { t -> Pick(t.text("name"), l.chosen == t.text("id"), tile.testTag("try-${t.text("id")}"), { n.tryOut("wear", "theme" to t.text("id")) }) { Miniature(remember(t.text("id")) { Look(t) }, Modifier.fillMaxSize()) } }
        } } }
}
@OptIn(ExperimentalLayoutApi::class)
@Composable private fun Colors(n: Nexus) {
    val l = LocalLook.current; val own = l.j.maybe("ownAccent") ?: ""
    Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 20.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        FlowRow(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) { for ((h, name) in listOf("" to "The theme’s own", "#5550d6" to "Indigo", "#2f6fdb" to "Blue", "#0f8a7e" to "Teal", "#3f8f3a" to "Green", "#c98a00" to "Gold", "#d2562a" to "Orange", "#c93a5b" to "Red", "#a349b8" to "Purple")) { val on = own.equals(h, true)
            Box(Modifier.size(48.dp).clip(CircleShape).clickable { n.tryOut("tune", "accent" to h) }.semantics { contentDescription = name; selected = on }, contentAlignment = Alignment.Center) { Box(Modifier.size(34.dp).clip(CircleShape).background(if (h.isEmpty()) l.raised else hex(h)).then(if (on) Modifier.border(3.dp, l.ink, CircleShape) else Modifier), contentAlignment = Alignment.Center) { if (h.isEmpty()) Ico(Ic.Look, null, Modifier.size(18.dp), l.ink) } } } }
        Small("Your courses keep their own colors. Hold a course to change one.")
    }
}
@Composable private fun Covers(n: Nexus) {
    val l = LocalLook.current; val all = n.answer("courses")?.list("courses") ?: return; var id by rememberSaveable { mutableStateOf("") }; var text by rememberSaveable { mutableStateOf("") }; val c = all.firstOrNull { it.text("id") == id } ?: all.firstOrNull() ?: run { Nothing("No courses yet"); return }; val a = n.answer("art", "text" to text); val now = c.maybe("own")
    val size = Dp2(132.dp, 84.dp); val tile = Modifier.size(size.w, 80.dp); fun put(ref: String) { n.tryOut("place", "art" to ref, "courses" to listOf(c.text("id"))) }
    BoxWithConstraints { val tall = maxHeight > 480.dp; Column {
        Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(start = 16.dp, end = 16.dp, bottom = 10.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) { for (x in all) { val on = x.text("id") == c.text("id"); Row(Modifier.heightIn(min = 40.dp).clip(l.pill).background(if (on) l.accent.copy(alpha = .18f) else l.raised).clickable(role = Role.Tab) { id = x.text("id") }.semantics(mergeDescendants = true) { selected = on }.padding(start = 6.dp, end = 13.dp), verticalAlignment = Alignment.CenterVertically) { Art(x.obj("cover"), Modifier.size(38.dp, 28.dp).clip(l.pill), width = 130); Text(x.text("name"), Modifier.padding(start = 8.dp), style = MaterialTheme.typography.labelLarge, maxLines = 1) } } }
        if (tall) Seek(text, "Rain, flowers, city…") { text = it }
        Shelf(size) {
            item { Pick("The theme’s", now == null, tile, { put("") }) { Box(Modifier.fillMaxSize().background(l.raised), contentAlignment = Alignment.Center) { Ico(Ic.Look, null, Modifier.size(20.dp)) } } }
            items(a?.list("art") ?: emptyList(), { it.text("ref") }) { p -> Pick(p.text("title"), p.text("ref") == now, tile, { put(p.text("ref")) }) { Art(p, Modifier.fillMaxSize(), width = 260) } }
        } } }
}
/** The picture behind the pages: none, or any of the artwork, as strong as the student likes. */
@Composable private fun Behind(n: Nexus) {
    val l = LocalLook.current; var text by rememberSaveable { mutableStateOf("") }; val back = l.back; val a = n.answer("art", "text" to text); val now = back?.obj("art")?.text("file"); var deep by remember(back?.num("opacity")) { mutableFloatStateOf((back?.num("opacity", .2) ?: .2).toFloat().coerceIn(.05f, .7f)) }; val size = Dp2(132.dp, 84.dp); val tile = Modifier.size(size.w, 80.dp)
    BoxWithConstraints { val tall = maxHeight > 480.dp; Column {
        if (back != null) Row(Modifier.padding(horizontal = 16.dp), verticalAlignment = Alignment.CenterVertically) { Text("How strong", Modifier.padding(end = 14.dp), style = MaterialTheme.typography.bodyMedium, color = l.quiet); Slider(deep, { deep = it }, Modifier.semantics { contentDescription = "How strong the picture is" }, valueRange = .05f..0.7f, onValueChangeFinished = { n.tryOut("tune", "opacity" to deep.toDouble()) }) }
        if (tall) Seek(text, "Rain, flowers, city…") { text = it }
        Shelf(size) {
            item { Pick("None", back == null, tile, { n.tryOut("tune", "behind" to false) }) { Box(Modifier.fillMaxSize().background(l.raised), contentAlignment = Alignment.Center) { Ico(Ic.Close, null, Modifier.size(18.dp)) } } }
            items(a?.list("art") ?: emptyList(), { it.text("ref") }) { p -> Pick(p.text("title"), !now.isNullOrEmpty() && p.text("file") == now, tile, { n.tryOut("place", "art" to p.text("ref"), "courses" to emptyList<String>(), "behind" to true) }) { Art(p, Modifier.fillMaxSize(), width = 260) } }
        } } }
}
@Composable private fun Words(n: Nexus) {
    val l = LocalLook.current; var scale by remember(l.scale) { mutableFloatStateOf(l.scale) }
    Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 20.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Small("Text size"); Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) { Text("A", style = MaterialTheme.typography.bodySmall); Slider(scale, { scale = it }, Modifier.weight(1f).semantics { contentDescription = "Text size" }, valueRange = .85f..1.3f, steps = 8, onValueChangeFinished = { n.tryOut("tune", "scale" to scale.toDouble()) }); Text("A", style = MaterialTheme.typography.headlineMedium) }
        Small("Spacing"); Tabs(listOf("compact" to "Compact", "comfortable" to "Normal", "spacious" to "Roomy"), l.j.maybe("density") ?: "comfortable", Modifier.fillMaxWidth()) { n.tryOut("tune", "density" to it) }
        TextButton({ n.tryOut("tune", "reset" to true) }, contentPadding = PaddingValues(0.dp)) { Text("As the theme was made") }
    }
}
/** Today's parts: shown or not, in the order they are dragged to, and how the progress is drawn. */
@Composable private fun Parts(n: Nexus) {
    val t = n.answer("today") ?: return; val l = LocalLook.current; val all = t.list("blocks"); val kinds = t.list("progressKinds"); var held by remember { mutableStateOf<String?>(null) }; var by by remember { mutableFloatStateOf(0f) }; val row = 54.dp; val high = with(androidx.compose.ui.platform.LocalDensity.current) { row.toPx() }
    Column(Modifier.verticalScroll(rememberScrollState())) {
        all.forEachIndexed { i, b -> val id = b.text("id"); val name = b.text("name"); val up = held == id; fun move(to: Int) { if (to != i && to in all.indices) n.tryOut("block", "block" to id, "to" to to) }
            Row(Modifier.zIndex(if (up) 1f else 0f).graphicsLayer { translationY = if (up) by else 0f }.fillMaxWidth().height(row).background(if (up) l.raised else l.panel).padding(start = 16.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(name, Modifier.weight(1f)); if (b.has("part")) Switch(b.flag("on"), { n.tryOut("part", "part" to b.text("part"), "on" to it) }, Modifier.testTag("show-${b.text("part")}").semantics { contentDescription = name })
                Box(Modifier.size(48.dp).pointerInput(all.map { it.text("id") }) { detectVerticalDragGestures({ held = id; by = 0f }, { held?.let { move((i + Math.round(by / high)).coerceIn(0, all.size - 1)) }; held = null }, { held = null }) { c, d -> c.consume(); by += d } }.semantics { contentDescription = "Move $name"; customActions = listOf(CustomAccessibilityAction("Move up") { move(i - 1); true }, CustomAccessibilityAction("Move down") { move(i + 1); true }) }, contentAlignment = Alignment.Center) { Ico(Ic.Grip, null, Modifier.size(20.dp), l.quiet) }
            } }
        HorizontalDivider(color = l.line)
        Row(Modifier.padding(16.dp, 10.dp), verticalAlignment = Alignment.CenterVertically) { Text("Progress as", Modifier.weight(1f)); Tabs(kinds.map { it.text("id") to it.text("name") }, kinds.firstOrNull { it.flag("on") }?.text("id") ?: "rings", Modifier.width(226.dp)) { n.tryOut("progress.kind", "kind" to it) } }
Box(Modifier.padding(start = 16.dp, top = 12.dp)) { Small("In the to-do list") }; for (x in t.list("parts")) SwitchLine(x.text("name"), x.flag("on")) { n.tryOut("part", "part" to x.text("id"), "on" to it) }
        if (LocalSide.current || androidx.compose.ui.platform.LocalConfiguration.current.screenWidthDp >= 720) { HorizontalDivider(color = l.line); SwitchLine("Everything in one column", t.flag("oneColumn")) { n.tryOut("column", "on" to it) } }
        TextButton({ n.tryOut("home.reset") }, Modifier.padding(start = 4.dp)) { Text("Back to the usual layout") }
        Spacer(Modifier.height(16.dp))
    }
}
/** Of this device, not of the theme: kept at once. */
@Composable private fun Movement() { val c = LocalContext.current; var moving by remember { mutableStateOf(prefs(c).getBoolean("moving", true)) }; var paper by remember { mutableStateOf(prefs(c).getBoolean("confetti", true)) }
    Column { SwitchLine("Moving pictures", moving) { moving = it; prefs(c).edit().putBoolean("moving", it).apply(); Films.looked++ }; SwitchLine("Confetti when something is done", paper) { paper = it; prefs(c).edit().putBoolean("confetti", it).apply() } } }

// MARK: Something was finished

/** A handful of paper from where the tick was, once, and gone in under a second. */
object Confetti { data class Burst(val at: androidx.compose.ui.geometry.Offset, val color: Color, val n: Int); var burst by mutableStateOf<Burst?>(null); fun from(c: android.content.Context, at: androidx.compose.ui.geometry.Offset, color: Color) { if (mayMove(c, pictures = false) && prefs(c).getBoolean("confetti", true)) burst = Burst(at, color, (burst?.n ?: 0) + 1) } }
@Composable fun ConfettiLayer() {
    val b = Confetti.burst ?: return; val l = LocalLook.current; val t = remember(b.n) { androidx.compose.animation.core.Animatable(0f) }; LaunchedEffect(b.n) { t.animateTo(1f, androidx.compose.animation.core.tween(820, easing = androidx.compose.animation.core.LinearOutSlowInEasing)); if (Confetti.burst === b) Confetti.burst = null }
    val bits = remember(b.n) { val r = kotlin.random.Random(b.n); List(22) { floatArrayOf((r.nextFloat() * 6.283f), 40f + r.nextFloat() * 80f, 3f + r.nextFloat() * 4f, r.nextFloat() * 360f, r.nextInt(3).toFloat()) } }
    Canvas(Modifier.fillMaxSize().clearAndSetSemantics {}) { val k = t.value; val ink = listOf(b.color, l.accent, l.warning)
        for (p in bits) { val x = b.at.x + kotlin.math.cos(p[0]) * p[1].dp.toPx() * k; val y = b.at.y + kotlin.math.sin(p[0]) * p[1].dp.toPx() * k + 60.dp.toPx() * k * k; val s = p[2].dp.toPx()
            rotate(p[3] + 300 * k, androidx.compose.ui.geometry.Offset(x, y)) { drawRect(ink[p[4].toInt()], androidx.compose.ui.geometry.Offset(x - s, y - s / 2), androidx.compose.ui.geometry.Size(s * 2, s), alpha = (1 - k * k)) } } }
}
