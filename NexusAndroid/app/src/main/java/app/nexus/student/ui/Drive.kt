package app.nexus.student.ui

import androidx.activity.compose.LocalActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.IntentSenderRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.nexus.student.core.J
import app.nexus.student.core.Refused
import app.nexus.student.system.Google
import app.nexus.student.system.Want
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.json.JSONObject

// Syncing through the student's own Google Drive (docs/device-ring.md), and what was deleted lately. The core does the work; nothing of it shows before there is a Google Cloud project.

@Composable private fun Words(t: String) = Text(t, Modifier.padding(20.dp, 10.dp), color = LocalLook.current.quiet, style = MaterialTheme.typography.bodyMedium)
@Composable private fun Card(content: @Composable ColumnScope.() -> Unit) = Panel(Modifier.padding(bottom = 12.dp)) { Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp), content = content) }

@Composable private fun Digits(d: String) = Text(d, Modifier.fillMaxWidth().testTag("digits").semantics { contentDescription = d.filter { it.isDigit() }.toList().joinToString(" ") }, fontSize = 40.sp, fontWeight = FontWeight.SemiBold, textAlign = androidx.compose.ui.text.style.TextAlign.Center)

/** A new device wants in: asked on every screen. One press, and nothing is given before it. */
@Composable fun Knock(n: Nexus) {
    val a = n.knock ?: return; val name = a.text("name"); val digits = a.text("digits"); val scope = rememberCoroutineScope(); var busy by remember(digits) { mutableStateOf(false) }
    AlertDialog({}, { Button({ busy = true; scope.launch { try { n.ask("drive.yes", "digits" to digits); n.say("$name can now sync with your devices."); n.refresh() } catch (e: Refused) { n.say(e.message ?: "", bad = true) } finally { n.knock = null } } }, enabled = !busy) { Text(if (busy) "Letting it in…" else "Yes, let it in") } },
        dismissButton = { TextButton({ n.knock = null; n.say("Nothing was shared. If that wasn’t you, somebody might be in your Google account, so check it.", bad = true); scope.launch { try { n.ask("drive.no", "digits" to digits) } catch (_: Refused) { } } }, enabled = !busy) { Text("No") } },
        title = { Text("Is this you?") }, text = { Column(verticalArrangement = Arrangement.spacedBy(12.dp)) { Text("$name wants to sync with your devices. It has to show this number:"); Digits(digits) } })
}

@Composable fun DriveScreen(n: Nexus) {
    var again by remember { mutableIntStateOf(0) }; var a by remember { mutableStateOf<J?>(null) }; val l = LocalLook.current; val scope = rememberCoroutineScope(); val here = LocalActivity.current
    var key by remember { mutableStateOf<String?>(null) }; var busy by remember { mutableStateOf(false) }; var typing by remember { mutableStateOf(false) }; var said by remember { mutableStateOf<String?>(null) }; var sure by remember { mutableStateOf<Pair<String, J?>?>(null) }; var naming by remember { mutableStateOf<J?>(null) }
    LaunchedEffect(again) { try { a = n.ask("drive", "full" to true) } catch (e: Refused) { n.say(e.message ?: "", bad = true) } }
    fun act(what: String, vararg q: Pair<String, Any?>, then: (J) -> Unit = {}) { busy = true; scope.launch { try { val r = n.ask(what, *q); then(r); n.refresh() } catch (e: Refused) { n.say(e.message ?: "", bad = true) } finally { busy = false; again++ } } }
    fun signed(p: String?) { if (p == null) { busy = false; n.say("You didn’t finish signing in to Google. If Google said that your school blocks Nexus, use a personal account.", bad = true); return }; val o = JSONObject(p); act("drive.google", "pass" to o.getString("pass"), "ends" to o.getDouble("ends")) { r -> key = r.maybe("code"); r.maybe("moveTo")?.let { sure = "move" to r } } }
    val asked = rememberLauncherForActivityResult(ActivityResultContracts.StartIntentSenderForResult()) { r -> here?.let { signed(Google.answer(it, r.data)) } }
    fun google() { val c = here ?: return; busy = true; Google.signIn(c, if (a?.flag("in") == true) a?.text("email").orEmpty() else "", ask = { asked.launch(IntentSenderRequest.Builder(it).build()) }, done = ::signed) }
    // Android's own list of the accounts on this device. Without it Google would quietly go on with the one from before.
    val chosen = rememberLauncherForActivityResult(ActivityResultContracts.StartActivityForResult()) { r -> val email = r.data?.getStringExtra(android.accounts.AccountManager.KEY_ACCOUNT_NAME); val c = here; if (email != null && c != null) { busy = true; Google.signIn(c, email, ask = { asked.launch(IntentSenderRequest.Builder(it).build()) }, done = ::signed) } }
    fun other() { try { chosen.launch(android.accounts.AccountManager.newChooseAccountIntent(null, null, arrayOf("com.google"), null, null, null, null)) } catch (_: android.content.ActivityNotFoundException) { google() } }
    LazyColumn(Modifier.statusBarsPadding().imePadding()) {
        item { Title("Google Drive") { IcoButton(Ic.Close, "Close") { n.back() } } }; val v = a
        said?.let { item { Words(it) } }
        if (v == null) item { Box(Modifier.fillMaxWidth().padding(40.dp), Alignment.Center) { CircularProgressIndicator() } }
        else if (!v.flag("offered")) item { Words("Google Drive isn’t offered yet.") }
        else if (v.flag("in")) item { v.maybe("code")?.let { c -> if (key == null) Panel(Modifier.padding(bottom = 12.dp)) { Line("You have a new recovery code", "The old one doesn’t work any more", Ic.Shield, { key = c }) } }; Inside(n, v, busy, ::google, ::other, { said = it }, { again++ }, { w, d -> sure = w to d }, { naming = it }) { what, q -> act(what, *q) } }
        else if (v.flag("signed")) item { Joining(n, typing, { typing = it }, { again++ }, { sure = "over" to null }) { what, q -> act(what, *q) { typing = false } } }
        else {
            v.maybe("words")?.let { item { Text(it, Modifier.padding(20.dp, 6.dp), color = l.danger) } }
            item { Card { Text("Nexus only gets a hidden folder of its own. It can’t see your files, and Google can’t read what’s in it. Use a personal Google account you’ll keep, because schools often block this. If a parent manages your account, they might have to approve it."); Button(::google, enabled = !busy) { Text(if (busy) "Waiting for Google…" else "Sign in with Google") } } }
        }
        item { Spacer(Modifier.navigationBarsPadding().height(32.dp)) }
    }
    key?.let { k -> val c = androidx.compose.ui.platform.LocalContext.current; AlertDialog({}, { TextButton({ key = null; act("drive.kept") }) { Text("I have saved it") } }, dismissButton = { TextButton({ copy(c, k) }) { Text("Copy") } }, title = { Text("Your recovery code") }, text = { Column(verticalArrangement = Arrangement.spacedBy(12.dp)) { Text("You need it if you lose all your devices. We don’t have it and can’t send it to you again, so keep it somewhere safe."); SelectionContainer { Text(k, fontFamily = FontFamily.Monospace) } } }) }
    naming?.let { m -> var t by remember { mutableStateOf(m.text("name")) }; AlertDialog({ naming = null }, { TextButton({ act("drive.rename", "name" to t); naming = null }, enabled = t.isNotBlank()) { Text("Save") } }, dismissButton = { TextButton({ naming = null }) { Text("Cancel") } }, title = { Text("Name this device") }, text = { OutlinedTextField(t, { t = it }, singleLine = true) }) }
    sure?.let { (w, d) -> val off = { sure = null }; when (w) {
        "remove" -> Sure("Remove ${d!!.text("name")}?", "It gets nothing new from then on, and your other devices keep working. What it already has stays on it. You get a new recovery code, because it might know the old one. If you lost it, also sign it out of your Google account.", "Remove", off) { act("drive.remove", "id" to d.text("id")) { key = it.maybe("code") } }
        "leave" -> Sure("Stop syncing on this device?", "Everything here stays, and your other devices keep syncing.", "Stop", off) { act("drive.leave") }
        "erase" -> Sure("Delete syncing for all your devices?", "This deletes the copy in your Google Drive. Everything already on your devices stays there.", "Delete", off) { act("drive.erase") }
        "code" -> Sure("Make a new recovery code?", "The one you have now stops working.", "Make a new one", off) { act("drive.code") { key = it.maybe("code") } }
        "move" -> { val to = d!!.text("moveTo"); Sure("Move your devices to this account?", "Everything your devices keep goes to $to, and the copy in the old account is deleted. Your other devices ask you to sign in to it once. Your recovery code stays the same.", "Move to $to", off) { act("drive.move") { said = if (it.flag("all")) "Your devices sync through $to now. Sign in to it on the others too." else "This device syncs through $to now. Sign in to it on your others, and they bring what they have." } } }
        "over" -> Sure("Start over?", "This deletes what’s in your Google Drive and starts with this device. Do this only if you don’t have your other devices or the code any more.", "Delete it and start over", off) { act("drive.over") { typing = false; key = it.maybe("code") } }
    } }
}

@Composable private fun Joining(n: Nexus, typing: Boolean, type: (Boolean) -> Unit, again: () -> Unit, over: () -> Unit, act: (String, Array<Pair<String, Any?>>) -> Unit) {
    var r by remember { mutableStateOf(J(JSONObject().put("step", "waiting"))) }; var agreed by remember { mutableStateOf("") }; var tries by remember { mutableIntStateOf(0) }; val scope = rememberCoroutineScope()
    fun quietly(w: String, vararg q: Pair<String, Any?>) { scope.launch { try { n.ask(w, *q) } catch (_: Refused) { } } }
    if (!typing) LaunchedEffect(tries) {
        agreed = ""; r = J(JSONObject().put("step", "waiting")); try { n.ask("drive.join") } catch (e: Refused) { n.say(e.message ?: "", bad = true); r = J(JSONObject().put("step", "refused")); return@LaunchedEffect }
        while (true) { delay(2000); if (r.text("step") in setOf("refused", "elsewhere", "over")) return@LaunchedEffect; try { val x = n.ask("drive.step"); if (x.flag("in")) { n.refresh(); again(); return@LaunchedEffect }; if (r.text("step") != "refused") r = x } catch (e: Refused) { n.say(e.message ?: "", bad = true) } }
    }
    Column {
        Words("You already sync through this Google Drive.")
        if (typing) { var t by remember { mutableStateOf("") }; Card { OutlinedTextField(t, { t = it }, Modifier.fillMaxWidth().testTag("recovery"), label = { Text("Recovery code") }); Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) { Button({ act("drive.recover", arrayOf("code" to t.trim())) }, enabled = t.length > 20) { Text("Use this code") }; TextButton({ type(false) }) { Text("Back") } }; TextButton(over) { Text("I don’t have the code either", color = LocalLook.current.danger) } } }
        else when (r.text("step")) {
            "compare", "agreed" -> Card {
                val yes = agreed.isNotEmpty() || r.text("step") == "agreed"; val l = r.list("numbers"); Text(if (yes) "Now press Yes on your other device. It has to show this number." else "Press Yes here if your other device shows the same number, and then there too.")
                for (x in l) { val d = x.text("digits"); if (l.size > 1) Text(x.text("with"), color = LocalLook.current.quiet); Digits(d); if (!yes) Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) { Button({ agreed = d; quietly("drive.agree", "digits" to d) }) { Text("Yes, it’s the same") }; TextButton({ r = J(JSONObject().put("step", "refused")); quietly("drive.stop") }) { Text("It’s different") } } }
            }
            "waiting" -> Card { Text("Open Nexus on a device you already use. It asks you there if this is you.") }
            else -> Card { Text(if (r.text("step") == "over") "That took too long." else "This device was not let in."); Button({ tries++ }) { Text("Try again") } }
        }
        Row(Modifier.padding(horizontal = 8.dp)) { if (!typing) TextButton({ quietly("drive.stop"); type(true) }) { Text("I don’t have another device") }; TextButton({ act("drive.back", arrayOf()) }) { Text("Cancel") } }
    }
}

@Composable private fun Inside(n: Nexus, a: J, busy: Boolean, google: () -> Unit, other: () -> Unit, say: (String?) -> Unit, again: () -> Unit, sure: (String, J?) -> Unit, name: (J) -> Unit, act: (String, Array<Pair<String, Any?>>) -> Unit) {
    val l = LocalLook.current; val trouble = a.text("trouble"); val came = a.texts("joined")
    if (trouble.isEmpty()) LaunchedEffect(came.size) { while (true) { delay(4000); try { if (n.ask("drive").texts("joined").size != came.size) again() } catch (_: Refused) { delay(4000) } } }
    Column {
        a.maybe("words")?.let { Text(it, Modifier.padding(20.dp, 6.dp), color = l.danger) }
        if (trouble == "signIn" || trouble == "school" || trouble == "moved") Button(google, Modifier.padding(16.dp, 8.dp), enabled = !busy) { Text("Sign in with Google") }; if (trouble == "emptied") Button({ act("drive.restore", arrayOf()) }, Modifier.padding(16.dp, 8.dp), enabled = !busy) { Text("Put it back") }
        if (came.isNotEmpty()) Panel(Modifier.padding(bottom = 12.dp)) { Line("${came.joinToString(", ")} can now sync with your devices", icon = Ic.Devices) { TextButton({ act("drive.seen", arrayOf()) }) { Text("OK") } } }
        Panel { for (d in a.list("members")) Line(d.text("name").ifEmpty { "A device" }, if (d.flag("me")) "This device" else d.text("seen").ifEmpty { null }?.let { "Last here $it" }, Ic.Devices, { if (d.flag("me")) name(d) else sure("remove", d) }); Line("Sync now", icon = Ic.Repeat, onClick = { act(if (a.flag("on")) "sharing.now" else "drive.enter", arrayOf()) }) }
        Words("To add a device, open Nexus on it, choose Google Drive and sign in to ${a.maybe("email") ?: "the same Google account"}. This one asks you then if it’s you.")
        Head("Which account is which"); Panel { Line("This device syncs with", a.maybe("email") ?: "Google Drive", Ic.Devices); Line("Schoology", a.maybe("school") ?: "Not connected", Ic.School); Line("Google Calendar", a.maybe("calendar") ?: "Off", Ic.Calendar) }; Words("Your devices all have to use the same Google account to sync. Schoology and your calendar can be different ones.")
        val others = a.list("schools"); if (others.isNotEmpty()) { Head("Your other Schoology accounts"); Panel { for (s in others) Line("Open ${s.text("name")}", icon = Ic.School, onClick = { act("drive.open", arrayOf("id" to s.text("id"))) }) }; Words("Your tasks, notes and grades from there are still yours, even if you left that school.") }
        Panel(Modifier.padding(top = 12.dp)) { Line("Use another Google account", "For when you leave a school", Ic.Devices, other); Line("New recovery code", "The old one stops working", Ic.Shield, { sure("code", null) }); Line("Stop on this device", icon = Ic.Close, onClick = { sure("leave", null) }, color = l.danger); Line("Delete it from Google Drive", icon = Ic.Trash, onClick = { sure("erase", null) }, color = l.danger) }
    }
}

@Composable fun DeletedScreen(n: Nexus) {
    val a = n.answer("deleted"); LazyColumn(Modifier.statusBarsPadding()) {
        item { Title("Recently deleted") { IcoButton(Ic.Close, "Close") { n.back() } } }; val l = a?.list("items").orEmpty()
        if (a != null) item { if (l.isEmpty()) Words("Nothing was deleted lately. What you delete stays here for 60 days.") else Panel { for (x in l) Line(x.text("title"), "Deleted ${x.text("when")}", Ic.Trash) { TextButton({ n.act("deleted.restore", "id" to x.text("id")) }) { Text("Put back") } } } }
        item { Spacer(Modifier.navigationBarsPadding().height(32.dp)) }
    }
}

/** Schoolwork in the student's own Google Calendar: a third sign-in, for a calendar Nexus makes itself. */
@Composable private fun ExportPart(n: Nexus) {
    val a = n.answer("calendar.export"); val l = LocalLook.current; val scope = rememberCoroutineScope(); val here = LocalActivity.current; var busy by remember { mutableStateOf(false) }; var stop by remember { mutableStateOf(false) }; var more by remember { mutableStateOf(false) }
    fun signed(p: String?) { if (p == null) { busy = false; n.say("You didn’t finish signing in to Google. Nexus needs both boxes checked to add your schoolwork.", bad = true); return }; val o = JSONObject(p)
        scope.launch { try { n.ask("calendar.export.pass", "pass" to o.getString("pass"), "ends" to o.getDouble("ends")); n.refresh() } catch (e: Refused) { n.say(e.message ?: "", bad = true) } finally { busy = false } } }
    val asked = rememberLauncherForActivityResult(ActivityResultContracts.StartIntentSenderForResult()) { r -> here?.let { signed(Google.answer(it, r.data, Want.EXPORT)) } }
    fun google() { val c = here ?: return; busy = true; Google.signIn(c, a?.text("email").orEmpty(), Want.EXPORT, ask = { asked.launch(IntentSenderRequest.Builder(it).build()) }, done = ::signed) }
    if (a == null || !a.flag("offered")) return
    Column {
        Head("Nexus to Google Calendar")
        if (!a.flag("on")) Card { Text("Your deadlines show up in your own calendar and move when your teacher moves them. Nexus makes its own calendar for them, and Google only lets it change that one."); Button(::google, enabled = !busy) { Text(if (busy) "Waiting for Google…" else "Add my schoolwork to Google Calendar") } }
        else {
            Words(a.text("email")); a.maybe("words")?.let { Text(it, Modifier.padding(20.dp, 6.dp), color = l.quiet) }
            if (a.flag("again")) Button(::google, Modifier.padding(16.dp, 8.dp), enabled = !busy) { Text("Sign in again") }
            val put = when { a.text("standing") == "other" -> "Add from this device instead"; a.text("standing") == "emptied" -> "Put it back"; a.int("out") > 0 -> "Put back ${a.int("out")} I deleted there"; else -> null }
            if (put != null) Button({ n.act("calendar.export.take") }, Modifier.padding(16.dp, 8.dp)) { Text(put) }
            Panel { for (k in a.list("kinds")) SwitchLine(k.text("label"), k.flag("on")) { n.act("calendar.export.kind", "id" to k.text("id"), "on" to it) }; SwitchLine("Deadlines at the top of the day", a.flag("allDay")) { n.act("calendar.export.allDay", "on" to it) }
                if (a.list("courses").isNotEmpty()) Line("Classes", a.list("courses").let { c -> val on = c.count { it.flag("on") }; if (on == c.size) "All of them" else "$on of ${c.size}" }, Ic.School, { more = !more }); if (more) for (c in a.list("courses")) SwitchLine(c.text("title"), c.flag("on")) { n.act("calendar.export.course", "id" to c.text("id"), "on" to it) }
                Line("Stop adding to Google Calendar", icon = Ic.Close, onClick = { stop = true }, color = l.danger) }
        }
    }
    if (stop) AlertDialog({ stop = false }, { TextButton({ stop = false; n.act("calendar.export.leave", "out" to true) }) { Text("Take it out", color = l.danger) } }, dismissButton = { TextButton({ stop = false; n.act("calendar.export.leave", "out" to false) }) { Text("Leave it there") } }, title = { Text("Stop adding to Google Calendar?") }, text = { Text("Nexus can take your schoolwork out again or leave it there. Your own events stay either way.") })
}

/** The student's Google Calendar beside the school's. Another sign-in than syncing, and only for reading. */
@Composable fun GoogleDaysScreen(n: Nexus) {
    val a = n.answer("calendar.google"); val l = LocalLook.current; val scope = rememberCoroutineScope(); val here = LocalActivity.current; var busy by remember { mutableStateOf(false) }; var stop by remember { mutableStateOf(false) }
    fun signed(p: String?) { if (p == null) { busy = false; n.say("You didn’t finish signing in to Google. Nexus needs both boxes checked to show your calendars.", bad = true); return }; val o = JSONObject(p)
        scope.launch { try { n.ask("calendar.google.pass", "pass" to o.getString("pass"), "ends" to o.getDouble("ends")); n.refresh() } catch (e: Refused) { n.say(e.message ?: "", bad = true) } finally { busy = false } } }
    val asked = rememberLauncherForActivityResult(ActivityResultContracts.StartIntentSenderForResult()) { r -> here?.let { signed(Google.answer(it, r.data, Want.DAYS)) } }
    fun google() { val c = here ?: return; busy = true; Google.signIn(c, a?.text("email").orEmpty(), Want.DAYS, ask = { asked.launch(IntentSenderRequest.Builder(it).build()) }, done = ::signed) }
    LazyColumn(Modifier.statusBarsPadding()) {
        item { Title("Google Calendar") { IcoButton(Ic.Close, "Close") { n.back() } } }; if (a == null) return@LazyColumn
        if (!a.flag("offered")) item { Words("Google Calendar isn’t offered yet.") }
        else if (!a.flag("on")) item { Card { Text("Your Google events beside your classes and deadlines. Nexus can only read them, and it can be a different Google account than the one you sync with."); Button(::google, enabled = !busy) { Text(if (busy) "Waiting for Google…" else "Show my Google Calendar") } } }
        else {
            item { Words(a.text("email")) }; a.maybe("words")?.let { item { Text(it, Modifier.padding(20.dp, 6.dp), color = l.danger) } }; if (a.flag("again")) item { Button(::google, Modifier.padding(16.dp, 8.dp), enabled = !busy) { Text("Sign in again") } }
            item { Panel(Modifier.padding(bottom = 12.dp)) { for (c in a.list("calendars")) SwitchLine(c.text("title"), c.flag("on")) { n.act("calendar.google.show", "id" to c.text("id"), "on" to it) } } }
            item { Panel { Line("Stop showing Google Calendar", icon = Ic.Close, onClick = { stop = true }, color = l.danger) }; Words("Nexus can only read these. They stay on this device, so your other devices have their own switch.") }
        }
        item { ExportPart(n) }
        item { Spacer(Modifier.navigationBarsPadding().height(32.dp)) }
    }
    if (stop) Sure("Stop showing Google Calendar?", "Nothing in your Google Calendar changes.", "Stop showing it", { stop = false }) { n.act("calendar.google.leave") }
}
