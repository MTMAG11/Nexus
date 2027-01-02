package app.nexus.student.ui

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp

/** The side of a tablet: the same places in the same order as on the computers, in the theme's own colours for it. Whole, or only its symbols. */
@Composable fun SideBar(n: Nexus, whole: Boolean, fold: (() -> Unit)?) {
    val l = LocalLook.current; val quiet = l.sideInk.copy(alpha = .72f); val place = n.path.lastOrNull(); var lists by remember { mutableStateOf(prefs(n.getApplication()).getBoolean("side-courses", true)) }
    @Composable fun Item(name: String, icon: Ic, on: Boolean, tag: String = "", count: Int = 0, end: @Composable () -> Unit = {}, go: () -> Unit) = Row(Modifier.fillMaxWidth().heightIn(min = 46.dp).clip(l.controlShape).background(if (on) l.sideOn else androidx.compose.ui.graphics.Color.Transparent).clickable(role = Role.Tab, onClick = go).then(if (tag.isEmpty()) Modifier else Modifier.testTag(tag)).semantics(mergeDescendants = true) { selected = on; if (!whole) contentDescription = name }.padding(horizontal = if (whole) 12.dp else 0.dp), horizontalArrangement = if (whole) Arrangement.Start else Arrangement.Center, verticalAlignment = Alignment.CenterVertically) {
        BadgedBox({ if (!whole && count > 0) Badge(containerColor = l.accent) }) { Ico(icon, null, Modifier.size(22.dp), if (on) l.accent else quiet) }
        if (whole) { Text(name, Modifier.padding(start = 13.dp).weight(1f), color = l.sideInk, fontWeight = if (on) FontWeight.SemiBold else null, style = MaterialTheme.typography.bodyLarge, maxLines = 1, overflow = TextOverflow.Ellipsis); if (count > 0) Text("$count", color = quiet, style = MaterialTheme.typography.labelLarge); end() }
    }
    @Composable fun Group(name: String) = if (whole) Text(name, Modifier.padding(start = 12.dp, top = 16.dp, bottom = 4.dp).semantics { heading() }, color = quiet, style = MaterialTheme.typography.labelMedium) else HorizontalDivider(Modifier.padding(horizontal = 12.dp, vertical = 8.dp), color = l.sideInk.copy(alpha = .16f))
    Row(Modifier.fillMaxHeight().background(l.side)) { Column(Modifier.width(if (whole) 248.dp else 76.dp).fillMaxHeight().systemBarsPadding().padding(horizontal = 10.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Row(Modifier.fillMaxWidth().padding(top = 8.dp).heightIn(min = 48.dp), horizontalArrangement = if (whole) Arrangement.Start else Arrangement.Center, verticalAlignment = Alignment.CenterVertically) { if (whole) { Spacer(Modifier.width(8.dp)); Mark(28.dp); Text("Nexus", Modifier.padding(start = 10.dp).weight(1f), color = l.sideInk, style = MaterialTheme.typography.titleLarge); if (fold != null) IcoButton(Ic.Side, "Only the symbols", tint = quiet, onClick = fold) } else Mark(30.dp) }
        if (!whole && fold != null) IcoButton(Ic.Side, "The whole side bar", tint = quiet, onClick = fold)
        Row(Modifier.padding(vertical = 8.dp).fillMaxWidth().heightIn(min = 48.dp).clip(l.pill).background(l.accent).clickable(role = Role.Button) { n.sheet = Sheet.Add() }.padding(horizontal = if (whole) 14.dp else 0.dp), horizontalArrangement = if (whole) Arrangement.Start else Arrangement.Center, verticalAlignment = Alignment.CenterVertically) { Ico(Ic.Plus, if (whole) null else "New task", Modifier.size(22.dp), l.onAccent); if (whole) Text("New task", Modifier.padding(start = 11.dp), color = l.onAccent, style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.SemiBold) }
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            fun on(t: Tab) = place == null && n.tab == t
            Item("Today", Ic.Today, on(Tab.Today), "tab-Today") { n.go(Tab.Today) }; Item("Calendar", Ic.Calendar, on(Tab.Calendar), "tab-Calendar") { n.go(Tab.Calendar) }
            Group("To do"); Item("Tasks", Ic.Tasks, on(Tab.Tasks), "tab-Tasks", n.due) { n.go(Tab.Tasks) }; Item("Projects", Ic.Folder, place is Place.Projects || place is Place.Project) { n.jump(Place.Projects) }; Item("Focus", Ic.Clock, place is Place.Focus) { n.jump(Place.Focus()) }
            Group("School"); if (n.school?.flag("signedIn") == true) Item("Inbox", Ic.Mail, place is Place.Inbox) { n.jump(Place.Inbox) }; Item("Grades", Ic.Chart, place is Place.Grades) { n.jump(Place.Grades) }
            Item("Courses", Ic.Courses, on(Tab.Courses), "tab-Courses", end = { if (n.courses.isNotEmpty()) IconButton({ lists = !lists; prefs(n.getApplication()).edit().putBoolean("side-courses", lists).apply() }, Modifier.size(40.dp)) { Ico(if (lists) Ic.Down else Ic.Next, if (lists) "Hide courses" else "Show courses", Modifier.size(16.dp), quiet) } }) { n.go(Tab.Courses) }
            if (lists || !whole) for (c in n.courses) { val id = c.text("id"); val here = (place as? Place.Course)?.id == id
                Row(Modifier.fillMaxWidth().heightIn(min = 42.dp).clip(l.controlShape).background(if (here) l.sideOn else androidx.compose.ui.graphics.Color.Transparent).clickable { n.jump(Place.Course(id)) }.semantics(mergeDescendants = true) { selected = here; if (!whole) contentDescription = c.text("name") }.padding(horizontal = if (whole) 9.dp else 0.dp), horizontalArrangement = if (whole) Arrangement.Start else Arrangement.Center, verticalAlignment = Alignment.CenterVertically) { Art(c.obj("cover"), Modifier.size(32.dp, 25.dp).clip(if (l.corner == 0f) androidx.compose.ui.graphics.RectangleShape else androidx.compose.foundation.shape.RoundedCornerShape(6.dp)), width = 120); if (whole) Text(c.text("name"), Modifier.padding(start = 10.dp), color = l.sideInk, fontWeight = if (here) FontWeight.SemiBold else null, style = MaterialTheme.typography.bodyMedium, maxLines = 1, overflow = TextOverflow.Ellipsis) } }
        }
        Column(Modifier.padding(vertical = 8.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) { Item("Customize", Ic.Look, n.studio != null) { if (n.studio == null) n.openStudio() }; Item("Settings", Ic.Settings, place is Place.Settings) { n.jump(Place.Settings) } }
    }; Box(Modifier.width(1.dp).fillMaxHeight().background(l.line)) }
}
