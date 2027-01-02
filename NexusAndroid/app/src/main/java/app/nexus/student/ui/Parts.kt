package app.nexus.student.ui

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.*
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import app.nexus.student.core.J

/** The student reads with large letters: what usually stands side by side goes one under the other. */
@Composable fun large() = androidx.compose.ui.platform.LocalDensity.current.fontScale >= 1.35f
/** For the bar at the bottom, which cannot grow: letters grow with the system's up to what fits there. */
@Composable fun Capped(content: @Composable () -> Unit) { val d = androidx.compose.ui.platform.LocalDensity.current; CompositionLocalProvider(androidx.compose.ui.platform.LocalDensity provides androidx.compose.ui.unit.Density(d.density, d.fontScale.coerceAtMost(1.2f)), content = content) }
/** How every page begins: the one fact that matters, small, over its name, and the page's own tools at the right. */
@Composable fun Title(text: String, facts: String = "", modifier: Modifier = Modifier, end: @Composable RowScope.() -> Unit = {}) {
    val l = LocalLook.current
    Row(modifier.fillMaxWidth().padding(start = 20.dp, end = 8.dp, top = 10.dp, bottom = 10.dp), verticalAlignment = Alignment.Bottom) {
        Column(Modifier.weight(1f).padding(bottom = 6.dp)) {
            if (facts.isNotEmpty()) Text(facts, color = l.accent, style = MaterialTheme.typography.labelLarge, maxLines = if (large()) 3 else 1, overflow = TextOverflow.Ellipsis)
            Text(l.title(text), style = MaterialTheme.typography.headlineLarge, modifier = Modifier.semantics { heading() }, maxLines = if (large()) 2 else 1, overflow = TextOverflow.Ellipsis)
        }
        end()
    }
}
/** True beside the side bar of a tablet: what is in it needs no way in, and no way out, on the page. */
val LocalSide = staticCompositionLocalOf { false }
/** The way out of a page; none where the side bar leads here. */
@Composable fun Leave(n: Nexus) { val p = n.path.lastOrNull(); if (!LocalSide.current || n.path.size > 1 || p !in listOf(Place.Grades, Place.Projects, Place.Inbox, Place.Focus(), Place.Settings)) IcoButton(Ic.Close, "Close") { n.back() } }
/** A page that speaks first: the day small, then one honest sentence. */
@Composable fun Opening(date: String, sentence: String, end: @Composable RowScope.() -> Unit = {}) {
    val l = LocalLook.current
    Column(Modifier.fillMaxWidth().padding(start = 20.dp, end = 8.dp, top = 4.dp, bottom = 12.dp)) {
        Row(Modifier.heightIn(min = 44.dp), verticalAlignment = Alignment.CenterVertically) { Text(date, Modifier.weight(1f).semantics { heading() }, color = l.accent, style = MaterialTheme.typography.labelLarge); end() }
        Text(l.title(sentence), Modifier.padding(end = 12.dp).semantics { heading() }, style = MaterialTheme.typography.headlineLarge)
    }
}
/** One of a few, in a trough with the chosen one lifted. */
@Composable fun Tabs(all: List<Pair<String, String>>, on: String, modifier: Modifier = Modifier, set: (String) -> Unit) {
    val l = LocalLook.current; if (large()) { Chips(all, on, set = set); return }      // whole words that scroll, instead of cut ones
    Row(modifier.clip(l.pill).background(l.raised).padding(3.dp)) { for ((id, name) in all) { val s = id == on
        Box(Modifier.weight(1f).heightIn(min = 36.dp).then(if (s && !l.dark) Modifier.shadow(1.dp, l.pill) else Modifier).clip(l.pill).background(if (!s) Color.Transparent else if (l.dark) lerp(l.raised, l.ink, .18f) else l.panel).selectable(s, role = Role.Tab) { set(id) }.padding(horizontal = 6.dp), contentAlignment = Alignment.Center) { Text(name, color = if (s) l.ink else l.quiet, style = MaterialTheme.typography.labelLarge, maxLines = 1, overflow = TextOverflow.Ellipsis) } } }
}
/** Work as cards, each with the edge of its course. */
@Composable fun Works(all: List<J>, n: Nexus, showsCourse: Boolean = true) = Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(8.dp * LocalLook.current.space)) { for (w in all) key(w.text("ref")) { WorkRow(w, n, showsCourse, card = true) } }
@Composable fun IcoButton(i: Ic, label: String, modifier: Modifier = Modifier, tint: Color = LocalLook.current.ink, onClick: () -> Unit) = IconButton(onClick, modifier) { Box(if (tint == Color.White) Modifier.size(36.dp).background(Color.Black.copy(alpha = .38f), androidx.compose.foundation.shape.CircleShape) else Modifier, contentAlignment = Alignment.Center) { Ico(i, label, Modifier.size(22.dp), tint) } }      // white only over a picture

@Composable fun Head(text: String, count: Int? = null, modifier: Modifier = Modifier, danger: Boolean = false) {
    val l = LocalLook.current
    Row(modifier.padding(start = 20.dp, end = 20.dp, top = 18.dp, bottom = 8.dp).semantics(mergeDescendants = true) { heading() }, verticalAlignment = Alignment.CenterVertically) {
        Text(l.title(text), style = MaterialTheme.typography.titleMedium, color = if (danger) l.danger else l.ink)
        if (count != null) Text("$count", Modifier.padding(start = 8.dp), color = l.quiet, style = MaterialTheme.typography.bodyMedium)
    }
}
@Composable fun Panel(modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) = Column(modifier.fillMaxWidth().padding(horizontal = 16.dp).panel(LocalLook.current).padding(vertical = 4.dp), content = content)

/** Ticked with a press that can be felt; the ring has the course's colour. */
@Composable fun Tick(done: Boolean, color: Color, label: String, onClick: () -> Unit) {
    val l = LocalLook.current; val h = LocalHapticFeedback.current; val c = androidx.compose.ui.platform.LocalContext.current; var at by remember { mutableStateOf(androidx.compose.ui.geometry.Offset.Zero) }; val f by animateFloatAsState(if (done) 1f else 0f, label = "tick"); val fill by animateColorAsState(if (done) l.quiet else color, label = "ring")
    Box(Modifier.size(48.dp).onGloballyPositioned { at = it.localToRoot(androidx.compose.ui.geometry.Offset(it.size.width / 2f, it.size.height / 2f)) }.clip(CircleShape).toggleable(done, label) { if (!done) { h.performHapticFeedback(HapticFeedbackType.Confirm); Confetti.from(c, at, color) }; onClick() }, contentAlignment = Alignment.Center) {
        Canvas(Modifier.size(22.dp)) {
            drawCircle(fill, style = androidx.compose.ui.graphics.drawscope.Stroke(1.8.dp.toPx())); if (f > 0) { drawCircle(fill, radius = size.minDimension / 2 * f)
                val p = androidx.compose.ui.graphics.Path().apply { moveTo(size.width * .29f, size.height * .52f); lineTo(size.width * .44f, size.height * .67f); lineTo(size.width * .72f, size.height * .36f) }; drawPath(p, l.panel, alpha = f, style = androidx.compose.ui.graphics.drawscope.Stroke(2.dp.toPx(), cap = StrokeCap.Round)) }
        }
    }
}
private fun Modifier.toggleable(on: Boolean, label: String, onClick: () -> Unit) = clickable(role = Role.Checkbox, onClickLabel = label, onClick = onClick).semantics { contentDescription = label; toggleableState = if (on) androidx.compose.ui.state.ToggleableState.On else androidx.compose.ui.state.ToggleableState.Off }

@Composable private fun Due(w: J, modifier: Modifier = Modifier) { val l = LocalLook.current; Text(w.text("due"), modifier, color = if (w.flag("late")) l.danger else l.quiet, style = MaterialTheme.typography.bodyMedium, maxLines = 1) }
@OptIn(ExperimentalFoundationApi::class)
@Composable fun WorkRow(w: J, n: Nexus, showsCourse: Boolean = true, card: Boolean = false) {
    val l = LocalLook.current; val done = w.flag("done"); val ref = w.text("ref"); val color = if (w.has("color")) hex(w.text("color")) else l.accent; var menu by remember { mutableStateOf(false) }
    Row((if (card) Modifier.panel(l).clip(l.shape).drawBehind { drawRect(color.copy(alpha = if (done) .4f else 1f), size = androidx.compose.ui.geometry.Size(5.dp.toPx(), size.height)) } else Modifier).fillMaxWidth().combinedClickable(onClick = { n.open(Place.Work(ref)) }, onLongClick = { menu = true }, onLongClickLabel = "More").padding(start = if (card) 8.dp else 4.dp, end = 16.dp).heightIn(min = 58.dp * l.space), verticalAlignment = Alignment.CenterVertically) {
        Tick(done, color, (if (done) "Mark not done: " else "Mark done: ") + w.text("title")) { n.act("done", "ref" to ref, "done" to !done) }
        Column(Modifier.weight(1f).padding(vertical = 8.dp)) {
            Text(w.text("title"), style = MaterialTheme.typography.bodyLarge, color = if (done) l.quiet else l.ink, textDecoration = if (done) TextDecoration.LineThrough else null, maxLines = if (large()) 6 else 2, overflow = TextOverflow.Ellipsis)
            if (w.has("due") && large()) Due(w)
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                if (w.flag("starred")) Ico(Ic.Starred, "Prioritized", Modifier.size(13.dp), l.warning)
                if (w.flag("missing")) Small("Missing", l.danger, true); if (w.flag("test")) Small("Test", l.ink, true); if (w.flag("high")) Small("High", l.danger, true)
                if (showsCourse && w.has("course")) Small(w.text("course"), if (w.has("inkText") && !done) hex(w.text("inkText")) else l.quiet, true) else if (showsCourse && w.flag("mine")) Small("My task")
            }
        }
        if (w.has("due") && !large()) Due(w, Modifier.padding(start = 10.dp))
        Box { WorkMenu(w, n, menu) { menu = false } }
    }
}
@Composable fun Small(t: String, color: Color = LocalLook.current.quiet, strong: Boolean = false) = Text(t, color = color, style = MaterialTheme.typography.bodySmall, fontWeight = if (strong) FontWeight.SemiBold else null, maxLines = 1, overflow = TextOverflow.Ellipsis)

@Composable fun WorkMenu(w: J, n: Nexus, open: Boolean, close: () -> Unit) {
    val ref = w.text("ref"); val today = n.today
    DropdownMenu(open, close) {
        fun go(what: String, vararg a: Pair<String, Any?>) { close(); n.act(what, "ref" to ref, *a) }
        Choice(if (w.flag("starred")) "Remove from Prioritized" else "Prioritize", Ic.Star) { go("star", "on" to !w.flag("starred")) }
        if (w.flag("mine")) {
            Choice("Move to today", Ic.Calendar) { go("move", "day" to today.toString()) }; Choice("Move to tomorrow", Ic.Next) { go("move", "day" to today.plusDays(1).toString()) }; Choice("Edit", Ic.Edit) { close(); n.sheet = Sheet.Task(ref) }
            Choice("Delete", Ic.Trash, LocalLook.current.danger) { go("delete") }
        }
    }
}
@Composable fun Choice(t: String, i: Ic?, color: Color = LocalLook.current.ink, onClick: () -> Unit) = DropdownMenuItem({ Text(t, color = color) }, onClick, leadingIcon = i?.let { { Ico(it, null, Modifier.size(20.dp), color) } })

/** One line of settings: a name, what it is now, and what a touch does. */
@Composable fun Line(title: String, sub: String? = null, icon: Ic? = null, onClick: (() -> Unit)? = null, color: Color = LocalLook.current.ink, tint: Color? = null, end: @Composable () -> Unit = {}) {
    val l = LocalLook.current
    Row(Modifier.fillMaxWidth().then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier).padding(horizontal = 16.dp, vertical = 8.dp).heightIn(min = 44.dp), verticalAlignment = Alignment.CenterVertically) {
        if (icon != null) Ico(icon, null, Modifier.padding(end = 16.dp).size(22.dp), tint ?: if (color == l.ink) l.quiet else color)
        Column(Modifier.weight(1f)) { Text(title, color = color, style = MaterialTheme.typography.bodyLarge); if (!sub.isNullOrEmpty()) Text(sub, color = l.quiet, style = MaterialTheme.typography.bodyMedium) }
        end()
    }
}
@Composable fun SwitchLine(title: String, on: Boolean, sub: String? = null, set: (Boolean) -> Unit) = Row(Modifier.fillMaxWidth().clickable(role = Role.Switch) { set(!on) }.semantics(mergeDescendants = true) {}.padding(horizontal = 16.dp).heightIn(min = 56.dp), verticalAlignment = Alignment.CenterVertically) {
    Column(Modifier.weight(1f).padding(vertical = 8.dp).padding(end = 16.dp)) { Text(title, style = MaterialTheme.typography.bodyLarge); if (sub != null) Text(sub, color = LocalLook.current.quiet, style = MaterialTheme.typography.bodyMedium) }; Switch(on, null)
}
/** Choices in a row that slides. */
@Composable fun Chips(all: List<Pair<String, String>>, on: String, modifier: Modifier = Modifier, set: (String) -> Unit) = Row(modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
    val l = LocalLook.current
    for ((id, name) in all) { val s = id == on; Box(Modifier.heightIn(min = 36.dp).clip(l.pill).background(if (s) l.ink else l.raised).selectable(s, role = Role.Tab) { set(id) }.padding(horizontal = 14.dp, vertical = 8.dp), contentAlignment = Alignment.Center) { Text(name, color = if (s) l.ground else l.ink, style = MaterialTheme.typography.labelLarge, maxLines = 1) } }
}
@Composable private fun Modifier.selectable(on: Boolean, role: Role, f: () -> Unit) = clickable(remember { MutableInteractionSource() }, ripple(), role = role, onClick = f).semantics { selected = on }
@Composable fun Nothing(title: String, sub: String = "", modifier: Modifier = Modifier, action: @Composable () -> Unit = {}) = Column(modifier.fillMaxWidth().padding(horizontal = 32.dp, vertical = 48.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
    if (title.isNotEmpty()) Text(title, style = MaterialTheme.typography.titleLarge); if (sub.isNotEmpty()) Text(sub, color = LocalLook.current.quiet, textAlign = androidx.compose.ui.text.style.TextAlign.Center); action()
}
