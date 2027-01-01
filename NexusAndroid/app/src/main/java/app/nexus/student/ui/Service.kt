package app.nexus.student.ui

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import app.nexus.student.BuildConfig
import app.nexus.student.core.J
import app.nexus.student.core.Refused
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

// The optional Nexus service: the account, feedback, and what others made. Nothing of it shows before there is a service to ask.

/** An answer that needs the service, or why there is none. Asked again when something changed here, and when `again` does. */
@Composable private fun Nexus.reach(what: String, vararg a: Pair<String, Any?>, again: Int = 0): Pair<J?, String?> {
    var r by remember(what) { mutableStateOf<Pair<J?, String?>>(null to null) }
    LaunchedEffect(what, a.toList(), again) { r = try { ask(what, *a) to null } catch (e: Refused) { r.first to (e.message ?: "") } }; return r
}
@Composable private fun Trouble(words: String, again: () -> Unit) = Panel { Line(words, icon = Ic.Devices) { TextButton(again) { Text("Try again") } } }
internal fun copy(c: android.content.Context, t: String) = c.getSystemService(android.content.ClipboardManager::class.java).setPrimaryClip(android.content.ClipData.newPlainText("Nexus", t).apply { description.extras = android.os.PersistableBundle().apply { putBoolean("android.content.extra.IS_SENSITIVE", true) } })
@Composable private fun Quiet(t: String) = Text(t, Modifier.padding(20.dp, 10.dp), color = LocalLook.current.quiet, style = MaterialTheme.typography.bodyMedium)

/** What everybody should know now, such as sync being slow for an hour. Nothing nearly always. */
@Composable private fun Notices(n: Nexus) { val (a, _) = n.reach("notices"); for (x in a?.list("notices").orEmpty()) Panel(Modifier.padding(bottom = 12.dp)) { Line(x.text("title"), x.text("text").ifEmpty { null }, Ic.Devices) } }

@Composable fun AccountScreen(n: Nexus) {
    var again by remember { mutableIntStateOf(0) }; val (a, wrong) = n.reach("nexus", again = again); val l = LocalLook.current; val c = LocalContext.current
    var make by remember { mutableStateOf(false) }; var enter by remember { mutableStateOf(false) }; var key by rememberSaveable { mutableStateOf<String?>(null) }; var link by remember { mutableStateOf<String?>(null) }; var device by remember { mutableStateOf<J?>(null) }; var sure by remember { mutableStateOf("") }; var down by remember { mutableStateOf<J?>(null) }
    // What the service only does for somebody who has the recovery code: it is asked for when it is needed.
    var prove by remember { mutableStateOf<((String) -> Unit)?>(null) }
    fun act(what: String, vararg q: Pair<String, Any?>, then: (J) -> Unit = {}) { n.act(what, *q) { r -> if (r.flag("prove")) prove = { c -> n.act(what, *q, "recovery" to c) { then(it); again++ } } else { then(r); again++ } } }
    fun code(t: String) { act("nexus.enter", "code" to t) }
    val scan = rememberLauncherForActivityResult(com.journeyapps.barcodescanner.ScanContract()) { r -> r.contents?.let(::code) }
    LazyColumn(Modifier.statusBarsPadding()) {
        item { Title("Nexus account") { IcoButton(Ic.Close, "Close") { n.back() } } }; item { Notices(n) }
        if (wrong != null) item { Trouble(wrong) { again++ } }
        a?.maybe("problem")?.let { item { Text(it, Modifier.padding(20.dp, 6.dp), color = l.danger) } }
        if (a == null) { if (wrong == null) item { Box(Modifier.fillMaxWidth().padding(40.dp), androidx.compose.ui.Alignment.Center) { CircularProgressIndicator() } } }
        else if (!a.flag("on")) { if (a.has("first")) item { Quiet(a.text("first")) } else item { Panel { Line("Make an account", "Keeps your devices the same. No name or email needed.", Ic.Person, { make = true }); Line("Scan a link code", "From Nexus on a device that is in the account", Ic.Search, { runCatching { scan.launch(com.journeyapps.barcodescanner.ScanOptions().setDesiredBarcodeFormats(com.journeyapps.barcodescanner.ScanOptions.QR_CODE).setPrompt("On the other device: Nexus account, Add a device").setBeepEnabled(false).setOrientationLocked(false)) }.onFailure { n.say("The camera is not available. Paste the code instead.", bad = true) } }); Line("Enter a code", "A link code, or your recovery code", Ic.Link, { enter = true }) } } }
        else {
            item { Panel { for (d in a.list("devices")) Line(d.text("name"), if (d.flag("me")) "This device" else "Last here ${d.text("seen")}", Ic.Devices, { device = d }); Line("Add a device", icon = Ic.Plus, onClick = { act("nexus.link") { link = it.text("code") } }) } }
            if (a.has("room")) item { Quiet("${a.text("room")} MB used") }
            if (a.list("published").isNotEmpty()) { item { Head("What you published") }; item { Panel { for (x in a.list("published")) Line(x.text("name"), x.text("state"), if (x.flag("theme")) Ic.Look else Ic.School) { if (!x.flag("down")) TextButton({ down = x }) { Text("Take down") } } } } }
            item { Panel(Modifier.padding(top = 12.dp)) { Line("New recovery code", "The old one stops working", Ic.Shield, { sure = "renew" }); Line("Change the keys", "For a device that was lost or stolen", Ic.Shield, { sure = "keys" }); Line("Leave the account", icon = Ic.Close, onClick = { sure = "leave" }, color = l.danger); Line("Delete the account", icon = Ic.Trash, onClick = { sure = "erase" }, color = l.danger) } }
        }
        item { Quiet("What is shared is sealed on your devices first. The Nexus service cannot read it, and your Schoology password is never in it.") }; item { Spacer(Modifier.navigationBarsPadding().height(32.dp)) }
    }
    val other = a?.maybe("other")?.let { "Your devices share through “$it” now. This device stops using it and uses the account instead." }
    if (make) AlertDialog({ make = false }, { TextButton({ make = false; act("nexus.make") { key = it.text("code") } }) { Text("Make the account") } }, dismissButton = { TextButton({ make = false }) { Text("Cancel") } }, title = { Text("Make a Nexus account") }, text = { Column(verticalArrangement = Arrangement.spacedBy(10.dp)) { Text("Your tasks, class times, looks and what you marked done stay the same on every device. You get a recovery code: keep it, because nobody else has it."); if (other != null) Text(other) } })
    if (enter) { var t by remember { mutableStateOf("") }; AlertDialog({ enter = false }, { TextButton({ code(t.trim()); enter = false }, enabled = t.isNotBlank()) { Text("Continue") } }, dismissButton = { TextButton({ enter = false }) { Text("Cancel") } }, title = { Text("I have an account") }, text = { Column(verticalArrangement = Arrangement.spacedBy(10.dp)) { OutlinedTextField(t, { t = it }, Modifier.fillMaxWidth(), label = { Text("Link code or recovery code") }, maxLines = 4); if (other != null) Text(other) } }) }
    // Closed only by saying so: it is shown once.
    key?.let { k -> AlertDialog({}, { TextButton({ key = null }) { Text("I have saved it") } }, dismissButton = { TextButton({ copy(c, k) }) { Text("Copy") } }, title = { Text("Your recovery code") }, text = { Column(verticalArrangement = Arrangement.spacedBy(12.dp)) { Text("Write it down or save it where you keep passwords. Without a device and without this code, nobody can open your account, not even Nexus."); SelectionContainer { Text(k, Modifier.testTag("recovery"), fontFamily = FontFamily.Monospace) } } }) }
    link?.let { k -> val square = remember(k) { runCatching { com.journeyapps.barcodescanner.BarcodeEncoder().encodeBitmap(k, com.google.zxing.BarcodeFormat.QR_CODE, 720, 720) }.getOrNull() }
        AlertDialog({ link = null; again++ }, { TextButton({ link = null; again++ }) { Text("Done") } }, dismissButton = { TextButton({ copy(c, k) }) { Text("Copy as text") } }, title = { Text("Add a device") }, text = { Column(verticalArrangement = Arrangement.spacedBy(12.dp)) { Text("In Nexus on the other device, choose “I have an account” and scan this, or paste it."); if (square != null) Image(square.asImageBitmap(), "Link code to scan", Modifier.fillMaxWidth().aspectRatio(1f).clip(l.shape).background(Color.White)); Text("For ten minutes, and for one device. Show it to nobody else.", color = l.quiet, style = MaterialTheme.typography.bodySmall) } }) }
    device?.let { d -> var t by remember { mutableStateOf(d.text("name")) }; AlertDialog({ device = null }, { if (d.flag("me")) TextButton({ act("nexus.rename", "name" to t); device = null }) { Text("Save") } else TextButton({ act("nexus.remove", "id" to d.text("id")); device = null }) { Text("Remove", color = l.danger) } }, dismissButton = { TextButton({ device = null }) { Text("Cancel") } }, title = { Text(if (d.flag("me")) "This device" else "Remove “${d.text("name")}”?") },
        text = { if (d.flag("me")) Column(verticalArrangement = Arrangement.spacedBy(8.dp)) { OutlinedTextField(t, { t = it }, Modifier.fillMaxWidth(), label = { Text("Name") }, singleLine = true); Text("The Nexus service can read this name.", color = l.quiet, style = MaterialTheme.typography.bodySmall) } else Text("It keeps what it has and hears nothing new.") }) }
    prove?.let { go -> var t by remember { mutableStateOf("") }; AlertDialog({ prove = null }, { TextButton({ prove = null; go(t.trim()) }, enabled = t.isNotBlank()) { Text("Continue") } }, dismissButton = { TextButton({ prove = null }) { Text("Cancel") } }, title = { Text("Your recovery code") }, text = { Column(verticalArrangement = Arrangement.spacedBy(10.dp)) { Text("Only somebody who has it may do this."); OutlinedTextField(t, { t = it }, Modifier.fillMaxWidth(), label = { Text("Recovery code") }, maxLines = 4) } }) }
    when (sure) { "keys" -> Sure("Change the keys of the account?", "For a device that was lost or stolen. Every other device is taken off and needs a new code. The recovery code stays the same.", "Continue", { sure = "" }) { prove = { c -> act("nexus.keys", "recovery" to c) } }; "renew" -> Sure("Make a new recovery code?", "The old one stops working at once.", "Make a new one", { sure = "" }) { act("nexus.renew") { key = it.text("code") } }; "leave" -> Sure("Leave the account?", "Everything on this device stays. It stops sharing with your other devices.", "Leave", { sure = "" }) { act("nexus.leave") }; "erase" -> Sure("Delete the account?", "What Nexus keeps for it is deleted and cannot be brought back. Your devices keep everything they have.", "Delete", { sure = "" }) { act("nexus.erase") } }
    down?.let { x -> Sure("Take down “${x.text("name")}”?", "Nobody finds it any more. Whoever has it keeps it.", "Take down", { down = null }) { act("nexus.withdraw", "id" to x.text("id"), "theme" to x.flag("theme")) } }
}

@Composable fun FeedbackScreen(n: Nexus) {
    val facts = arrayOf<Pair<String, Any?>>("version" to BuildConfig.VERSION_NAME, "system" to "Android ${android.os.Build.VERSION.RELEASE}"); var again by remember { mutableIntStateOf(0) }; val (a, wrong) = n.reach("feedback", *facts, again = again); val l = LocalLook.current; val c = LocalContext.current; val scope = rememberCoroutineScope()
    var kind by rememberSaveable { mutableStateOf("bug") }; var said by rememberSaveable { mutableStateOf("") }; var reach by rememberSaveable { mutableStateOf("") }; var along by rememberSaveable { mutableStateOf(true) }; val shots = remember { mutableStateListOf<String>() }; var busy by remember { mutableStateOf(false) }
    val pick = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { u -> if (u != null) scope.launch { val d = withContext(Dispatchers.IO) { runCatching { small(c, u) }.getOrNull() }; if (d == null) n.say("That picture cannot be used.", bad = true) else shots.add(d) } }
    LazyColumn(Modifier.statusBarsPadding().imePadding()) {
        item { Title("Send feedback") { IcoButton(Ic.Close, "Close") { n.back() } } }; item { Notices(n) }; if (wrong != null) item { Trouble(wrong) { again++ } }; if (a == null) return@LazyColumn
        item { Chips(a.list("kinds").map { it.text("id") to it.text("name") }, kind, Modifier.padding(bottom = 10.dp)) { kind = it } }
        item { Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            OutlinedTextField(said, { said = it }, Modifier.fillMaxWidth().testTag("said"), label = { Text("What happened, or what would you like?") }, minLines = 5, shape = l.controlShape); OutlinedTextField(reach, { reach = it }, Modifier.fillMaxWidth(), label = { Text("How to reach you (optional)") }, singleLine = true, shape = l.controlShape)
            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(10.dp)) { for (x in shots.toList()) Column { val b = remember(x) { android.util.Base64.decode(x, 0).let { android.graphics.BitmapFactory.decodeByteArray(it, 0, it.size) } }; Image(b.asImageBitmap(), "The picture that is sent", Modifier.height(130.dp).clip(l.shape)); TextButton({ shots.remove(x) }) { Text("Remove") } } }
            if (shots.size < 3) OutlinedButton({ pick.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) }, shape = l.controlShape) { Text("Add a picture") }
        } }
        item { Quiet(a.text("warning")) }; item { Panel { SwitchLine("Add this", along) { along = it }; if (along) Text(a.texts("facts").joinToString("\n"), Modifier.padding(start = 16.dp, end = 16.dp, bottom = 14.dp).testTag("facts"), color = l.quiet, style = MaterialTheme.typography.bodySmall) } }; item { Quiet(a.text("promise")) }
        item { Button({ busy = true; scope.launch { try { n.ask("feedback.send", *facts, "kind" to kind, "text" to said, "contact" to reach, "pictures" to shots.toList(), "facts" to along); said = ""; shots.clear(); again++; n.say("Sent. Thank you.") } catch (e: Refused) { n.say(e.message ?: "", bad = true) } finally { busy = false } } }, Modifier.fillMaxWidth().padding(horizontal = 16.dp).heightIn(min = 48.dp), enabled = said.isNotBlank() && !busy, shape = l.controlShape) { Text("Send") } }
        if (a.list("sent").isNotEmpty()) { item { Head("What you sent") }; item { Panel { for (x in a.list("sent")) Line(x.text("text"), listOf(x.text("state"), x.text("reply")).filter { it.isNotEmpty() }.joinToString(". "), Ic.File) { if (!x.flag("gone")) TextButton({ n.act("feedback.back", "id" to x.text("id")) { again++ } }) { Text("Take back") } } } } }
        item { TestService(n) }; item { Spacer(Modifier.navigationBarsPadding().height(32.dp)) }
    }
}
/** There is no public service yet; a tester can be given the address of one. */
@Composable fun TestService(n: Nexus) {
    val s = n.answer("service") ?: return; var open by remember { mutableStateOf(false) }; val now = s.text("address"); TextButton({ open = true }, Modifier.padding(horizontal = 8.dp, vertical = 12.dp)) { Text("Test service") }; if (!open) return
    var t by remember { mutableStateOf(now.ifEmpty { "https://" }) }; AlertDialog({ open = false }, { TextButton({ n.act("service.try", "address" to if (t == "https://") "" else t.trim()); open = false }) { Text("Use") } }, dismissButton = { if (now.isNotEmpty()) TextButton({ n.act("service.try", "address" to ""); open = false }) { Text("Stop using it") } else TextButton({ open = false }) { Text("Cancel") } }, title = { Text("Test service") }, text = { Column(verticalArrangement = Arrangement.spacedBy(10.dp)) { Text("There is no public Nexus service yet. This is for trying one."); OutlinedTextField(t, { t = it }, Modifier.fillMaxWidth(), label = { Text("Address") }, singleLine = true) } })
}

/** Themes others made, as they come from the service. */
@Composable fun rememberOthers(n: Nexus, q: String): Others { val o = remember { Others(n) }; LaunchedEffect(q) { kotlinx.coroutines.delay(300); o.look(q) }; return o }
class Others(private val n: Nexus) {
    var all by mutableStateOf<List<J>>(emptyList()); private set
    var next by mutableStateOf<String?>(null); private set
    var wrong by mutableStateOf<String?>(null); private set
    var isDone by mutableStateOf(false); private set
    suspend fun look(q: String, more: Boolean = false) { try { val a = if (more) n.ask("community.themes", "text" to q, "after" to next) else n.ask("community.themes", "text" to q); all = if (more) all + a.list("themes") else a.list("themes"); next = a.maybe("next"); wrong = null } catch (e: Refused) { wrong = e.message ?: "" }; isDone = true }
}
@Composable fun ReportButton(n: Nexus, id: String, rev: Int) {
    var open by remember { mutableStateOf(false) }; TextButton({ open = true }) { Text("Report") }; if (!open) return; val w = n.answer("community.words"); var why by remember { mutableStateOf("") }
    AlertDialog({ open = false }, { TextButton({ n.act("community.report", "id" to id, "rev" to rev, "reason" to why) { n.say("Reported. Thank you.") }; open = false }, enabled = why.isNotEmpty()) { Text("Report") } }, dismissButton = { TextButton({ open = false }) { Text("Cancel") } }, title = { Text("What is wrong with it?") }, text = { Options(w?.list("reasons") ?: emptyList(), why) { why = it } })
}
@Composable private fun Options(all: List<J>, on: String, set: (String) -> Unit) = Column { for (x in all) Row(Modifier.fillMaxWidth().clickable { set(x.text("id")) }.padding(vertical = 4.dp), verticalAlignment = androidx.compose.ui.Alignment.CenterVertically) { RadioButton(on == x.text("id"), null, Modifier.padding(8.dp)); Text(x.text("name"), style = MaterialTheme.typography.bodyMedium) } }
@Composable fun PublishTheme(id: String, name: String, n: Nexus, close: () -> Unit) {
    val w = n.answer("community.words") ?: return; var by by remember { mutableStateOf("") }; var tags by remember { mutableStateOf("") }; var license by remember { mutableStateOf("CC0") }
    if (!w.flag("account")) { NeedsAccount(n, close); return }
    AlertDialog(close, { TextButton({ n.act("community.publish", "id" to id, "by" to by, "tags" to tags, "license" to license) { n.say("Sent. Somebody looks at it first.") }; close() }) { Text("Publish") } }, dismissButton = { TextButton(close) { Text("Cancel") } }, title = { Text("Publish “$name”") }, text = { Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(10.dp)) { Text("Somebody looks at it before others see it. Publish only what you made."); OutlinedTextField(by, { by = it }, Modifier.fillMaxWidth(), label = { Text("Name to show (optional)") }, singleLine = true); OutlinedTextField(tags, { tags = it }, Modifier.fillMaxWidth(), label = { Text("Words to find it by") }, singleLine = true); Options(w.list("licenses"), license) { license = it } } })
}
@Composable private fun NeedsAccount(n: Nexus, close: () -> Unit) = AlertDialog(close, { TextButton({ close(); n.open(Place.Account) }) { Text("Nexus account") } }, dismissButton = { TextButton(close) { Text("Cancel") } }, title = { Text("An account is needed") }, text = { Text("Sharing something with others needs a Nexus account, so you can change it or take it down later.") })

@Composable fun SchoolsScreen(n: Nexus) {
    var q by rememberSaveable { mutableStateOf("") }; var asked by rememberSaveable { mutableStateOf("") }; var again by remember { mutableIntStateOf(0) }; val (a, wrong) = n.reach("community.schools", "text" to asked, again = again); var use by remember { mutableStateOf<J?>(null) }; val l = LocalLook.current
    LazyColumn(Modifier.statusBarsPadding()) {
        item { Title("Find your school") { IcoButton(Ic.Close, "Close") { n.back() } } }
        item { OutlinedTextField(q, { q = it }, Modifier.fillMaxWidth().padding(16.dp, 0.dp, 16.dp, 14.dp), placeholder = { Text("School or city") }, singleLine = true, shape = l.controlShape, keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search), keyboardActions = KeyboardActions { asked = q }) }
        if (wrong != null) item { Trouble(wrong) { again++ } }
        val s = a?.list("schools") ?: return@LazyColumn; if (s.isEmpty()) item { Nothing("Nobody has shared this school yet", "Add your class times here, then share the schedule with others.") } else item { Panel { for (x in s) Line(x.text("name"), "${x.text("place")} · ${x.text("year")} · ${x.text("days")}", Ic.School, { use = x }) } }; item { Spacer(Modifier.navigationBarsPadding().height(32.dp)) }
    }
    use?.let { x -> AlertDialog({ use = null }, { TextButton({ n.act("community.school", "id" to x.text("id")) { n.back() }; use = null }) { Text("Use this schedule") } }, dismissButton = { TextButton({ use = null }) { Text("Cancel") } }, title = { Text(x.text("name")) }, text = { Column { Text("${x.text("place")} · ${x.text("year")}"); Text(x.text("days"), color = l.quiet); Text("You add your own classes and rooms next.", Modifier.padding(top = 8.dp), color = l.quiet); ReportButton(n, x.text("id"), x.int("rev")) } }) }
}
@Composable private fun Word(v: String, t: String, set: (String) -> Unit) = OutlinedTextField(v, set, Modifier.fillMaxWidth(), label = { Text(t) }, singleLine = true, shape = LocalLook.current.controlShape)
@Composable fun ShareSchoolScreen(n: Nexus) {
    val a = n.answer("community.offer") ?: return; val l = LocalLook.current; var name by rememberSaveable { mutableStateOf("") }; var part by rememberSaveable { mutableStateOf("") }; var city by rememberSaveable { mutableStateOf("") }; var region by rememberSaveable { mutableStateOf("") }; var source by rememberSaveable { mutableStateOf("") }; val off = remember(a.list("off").size) { mutableStateMapOf<String, Boolean>().apply { for (d in a.list("off")) put(d.text("id"), d.flag("on")) } }
    if (!a.flag("account")) { NeedsAccount(n) { n.back() }; return }
    LazyColumn(Modifier.statusBarsPadding().imePadding()) {
        item { Title("Share your school’s schedule") { IcoButton(Ic.Close, "Close") { n.back() } } }; item { Quiet("Only the bells, the order of days and the days off below. Never your classes, rooms or teachers. Somebody checks it before others see it.") }
        item { Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) { Word(name, "School") { name = it }; Word(part, "Part of the school, such as grades 9 to 12 (optional)") { part = it }; Word(city, "City") { city = it }; Word(region, "State or country") { region = it }; Word(source, "Web page to check it against") { source = it } } }
        if (a.list("off").isNotEmpty()) { item { Head("Days off for everybody") }; item { Panel { for (d in a.list("off")) SwitchLine(d.text("name"), off[d.text("id")] == true, d.text("when")) { off[d.text("id")] = it } } } }
        item { Button({ n.act("community.share", "name" to name, "part" to part, "city" to city, "region" to region, "source" to source, "off" to off.filter { it.value }.keys.toList()) { n.back(); n.say("Sent. Somebody checks it first.") } }, Modifier.fillMaxWidth().padding(16.dp).heightIn(min = 48.dp), enabled = name.isNotBlank() && city.isNotBlank(), shape = l.controlShape) { Text("Share") } }; item { Spacer(Modifier.navigationBarsPadding().height(32.dp)) }
    }
}
