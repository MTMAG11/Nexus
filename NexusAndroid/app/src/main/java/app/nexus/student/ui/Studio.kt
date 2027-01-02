package app.nexus.student.ui

import androidx.compose.foundation.*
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
            Spacer(Modifier.weight(1f)); Button({ n.endStudio(true) }, Modifier.testTag("studio-done"), shape = l.controlShape) { Text("Done") }
        }
        Chips(listOf("Themes", "Colors", "Covers", "Today", "Motion").map { it to it }, subject) { subject = it }
        Box(Modifier.weight(1f).padding(top = 10.dp)) { when (subject) { "Themes" -> Themes(n); "Colors" -> Colors(n); "Covers" -> Covers(n); "Today" -> Parts(n); else -> Movement() } }
    } }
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
    val l = LocalLook.current; var group by rememberSaveable { mutableStateOf("") }; val a = n.answer("themes", "collection" to group.ifEmpty { null }); val size = Dp2(148.dp, 150.dp); val tile = Modifier.size(size.w, 142.dp)
    Column { Chips(listOf("" to "All") + (a?.list("collections")?.map { it.text("id") to it.text("name") } ?: emptyList()), group, Modifier.padding(bottom = 8.dp)) { group = it }
        Shelf(size) {
            if (group.isEmpty()) item { Pick("Automatic", l.chosen == "system", tile, { n.tryOut("wear", "theme" to "system") }) { Row { Box(Modifier.weight(1f).fillMaxHeight().background(Color(0xfff2f2ef))); Box(Modifier.weight(1f).fillMaxHeight().background(Color(0xff161719))) } } }
            items((if (group.isEmpty()) a?.list("own") ?: emptyList() else emptyList()) + (a?.list("themes") ?: emptyList()), { it.text("id") }) { t -> Pick(t.text("name"), l.chosen == t.text("id"), tile.testTag("try-${t.text("id")}"), { n.tryOut("wear", "theme" to t.text("id")) }) { Miniature(remember(t.text("id")) { Look(t) }, Modifier.fillMaxSize()) } }
        } }
}
@OptIn(ExperimentalLayoutApi::class)
@Composable private fun Colors(n: Nexus) {
    val l = LocalLook.current; var scale by remember(l.scale) { mutableFloatStateOf(l.scale) }; val back = l.back; var deep by remember(back?.num("opacity")) { mutableFloatStateOf(back?.num("opacity", .2)?.toFloat() ?: .2f) }; val own = l.j.maybe("ownAccent") ?: ""
    Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 20.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        FlowRow(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) { for ((h, name) in listOf("" to "The theme’s own", "#5550d6" to "Indigo", "#2f6fdb" to "Blue", "#0f8a7e" to "Teal", "#3f8f3a" to "Green", "#c98a00" to "Gold", "#d2562a" to "Orange", "#c93a5b" to "Red", "#a349b8" to "Purple")) { val on = own.equals(h, true)
            Box(Modifier.size(48.dp).clip(CircleShape).clickable { n.tryOut("tune", "accent" to h) }.semantics { contentDescription = name; selected = on }, contentAlignment = Alignment.Center) { Box(Modifier.size(34.dp).clip(CircleShape).background(if (h.isEmpty()) l.raised else hex(h)).then(if (on) Modifier.border(3.dp, l.ink, CircleShape) else Modifier), contentAlignment = Alignment.Center) { if (h.isEmpty()) Ico(Ic.Look, null, Modifier.size(18.dp), l.ink) } } } }
        Row(verticalAlignment = Alignment.CenterVertically) { Text("Text size", Modifier.width(96.dp)); Slider(scale, { scale = it }, Modifier.semantics { contentDescription = "Text size" }, valueRange = .85f..1.3f, steps = 8, onValueChangeFinished = { n.tryOut("tune", "scale" to scale.toDouble()) }) }
        if (back != null) Row(verticalAlignment = Alignment.CenterVertically) { Text("Background", Modifier.width(96.dp)); Slider(deep, { deep = it }, Modifier.semantics { contentDescription = "Strength of the background" }, valueRange = 0f..1f, onValueChangeFinished = { n.tryOut("tune", "opacity" to deep.toDouble()) }) }
        TextButton({ n.tryOut("tune", "reset" to true) }) { Text("As the theme was made") }
    }
}
@Composable private fun Covers(n: Nexus) {
    val all = n.answer("courses")?.list("courses") ?: return; var id by rememberSaveable { mutableStateOf("") }; val c = all.firstOrNull { it.text("id") == id } ?: all.firstOrNull() ?: run { Nothing("No courses yet"); return }; val a = n.answer("art"); val now = c.obj("cover")?.text("file")
    val size = Dp2(132.dp, 84.dp); val tile = Modifier.size(size.w, 80.dp)
    Column { Chips(all.map { it.text("id") to it.text("name") }, c.text("id"), Modifier.padding(bottom = 8.dp)) { id = it }
        Shelf(size) {
            item { Pick("The theme’s", false, tile, { n.tryOut("place", "art" to "", "courses" to listOf(c.text("id"))) }) { Box(Modifier.fillMaxSize().background(LocalLook.current.raised), contentAlignment = Alignment.Center) { Ico(Ic.Look, null, Modifier.size(20.dp)) } } }
            items(a?.list("art") ?: emptyList(), { it.text("ref") }) { p -> Pick(p.text("title"), p.maybe("file") != null && p.text("file") == now, tile, { n.tryOut("place", "art" to p.text("ref"), "courses" to listOf(c.text("id"))) }) { Art(p, Modifier.fillMaxSize(), width = 260) } }
        } }
}
@Composable private fun Parts(n: Nexus) { val p = n.answer("today")?.list("parts") ?: return; Column(Modifier.verticalScroll(rememberScrollState())) { for (x in p) SwitchLine(x.text("name"), x.flag("on")) { n.tryOut("part", "part" to x.text("id"), "on" to it) } } }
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
