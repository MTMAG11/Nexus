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
    var make by remember { mutableStateOf(false) }; var enter by remember { mutableStateOf(false) }; var key by rememberSaveable { mutableStateOf<String?>(null) }; var link by remember { mutableStateOf<String?>(null) }; var device by remember { mutableStateOf<J?>(null) }; var sure by remember { mutableStateOf("") }; 
    // What the service only does for somebody who has the recovery code: it is asked for when it is needed.
    var prove by remember { mutableStateOf<((String) -> Unit)?>(null) }
    fun act(what: String, vararg q: Pair<String, Any?>, then: (J) -> Unit = {}) { n.act(what, *q) { r -> if (r.flag("prove")) prove = { c -> n.act(what, *q, "recovery" to c) { then(it); again++ } } else { then(r); again++ } } }
    fun code(t: String) { act("nexus.enter", "code" to t) }
    val scan = rememberLauncherForActivityResult(com.journeyapps.barcodescanner.ScanContract()) { r -> r.contents?.let(::code) }
    LazyColumn(Modifier.statusBarsPadding()) {
        item { Title("Nexus account") { Leave(n) } }; item { Notices(n) }
        if (wrong != null) item { Trouble(wrong) { again++ } }
        a?.maybe("problem")?.let { item { Text(it, Modifier.padding(20.dp, 6.dp), color = l.danger) } }
        if (a == null) { if (wrong == null) item { Box(Modifier.fillMaxWidth().padding(40.dp), androidx.compose.ui.Alignment.Center) { CircularProgressIndicator() } } }
        else if (!a.flag("on")) { if (a.has("first")) item { Quiet(a.text("first")) } else item { Panel { Line("Make an account", "Keeps your devices the same. No name or email needed.", Ic.Person, { make = true }); Line("Scan a link code", "From Nexus on a device that is in the account", Ic.Search, { runCatching { scan.launch(com.journeyapps.barcodescanner.ScanOptions().setDesiredBarcodeFormats(com.journeyapps.barcodescanner.ScanOptions.QR_CODE).setPrompt("On the other device: Nexus account, Add a device").setBeepEnabled(false).setOrientationLocked(false)) }.onFailure { n.say("The camera is not available. Paste the code instead.", bad = true) } }); Line("Enter a code", "A link code, or your recovery code", Ic.Link, { enter = true }) } } }
        else {
            item { Panel { for (d in a.list("devices")) Line(d.text("name"), if (d.flag("me")) "This device" else "Last here ${d.text("seen")}", Ic.Devices, { device = d }); Line("Add a device", icon = Ic.Plus, onClick = { act("nexus.link") { link = it.text("code") } }) } }
            if (a.has("room")) item { Quiet("${a.text("room")} MB used") }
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
}

@Composable fun FeedbackScreen(n: Nexus) {
    val facts = arrayOf<Pair<String, Any?>>("version" to BuildConfig.VERSION_NAME, "system" to "Android ${android.os.Build.VERSION.RELEASE}"); var again by remember { mutableIntStateOf(0) }; val (a, wrong) = n.reach("feedback", *facts, again = again); val l = LocalLook.current; val c = LocalContext.current; val scope = rememberCoroutineScope()
    var kind by rememberSaveable { mutableStateOf("bug") }; var said by rememberSaveable { mutableStateOf("") }; var reach by rememberSaveable { mutableStateOf("") }; var along by rememberSaveable { mutableStateOf(true) }; val shots = remember { mutableStateListOf<String>() }; var busy by remember { mutableStateOf(false) }
    val pick = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { u -> if (u != null) scope.launch { val d = withContext(Dispatchers.IO) { runCatching { small(c, u) }.getOrNull() }; if (d == null) n.say("That picture cannot be used.", bad = true) else shots.add(d) } }
    LazyColumn(Modifier.statusBarsPadding().imePadding()) {
        item { Title("Send feedback") { Leave(n) } }; item { Notices(n) }; if (wrong != null) item { Trouble(wrong) { again++ } }; if (a == null) return@LazyColumn
        item { Chips(a.list("kinds").map { it.text("id") to it.text("name") }, kind, Modifier.padding(bottom = 10.dp)) { kind = it } }
        item { Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            OutlinedTextField(said, { said = it }, Modifier.fillMaxWidth().testTag("said"), label = { Text("What happened, or what would you like?") }, minLines = 5, shape = l.controlShape); OutlinedTextField(reach, { reach = it }, Modifier.fillMaxWidth(), label = { Text("How to reach you (optional)") }, singleLine = true, shape = l.controlShape)
            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(10.dp)) { for (x in shots.toList()) Column { val b = remember(x) { android.util.Base64.decode(x, 0).let { android.graphics.BitmapFactory.decodeByteArray(it, 0, it.size) } }; Image(b.asImageBitmap(), "The picture that is sent", Modifier.height(130.dp).clip(l.shape)); TextButton({ shots.remove(x) }) { Text("Remove") } } }
            if (shots.size < 3) OutlinedButton({ pick.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) }, shape = l.pill) { Text("Add a picture") }
        } }
        item { Quiet(a.text("warning")) }; item { Panel { SwitchLine("Add this", along) { along = it }; if (along) Text(a.texts("facts").joinToString("\n"), Modifier.padding(start = 16.dp, end = 16.dp, bottom = 14.dp).testTag("facts"), color = l.quiet, style = MaterialTheme.typography.bodySmall) } }; item { Quiet(a.text("promise")) }
        item { Button({ busy = true; scope.launch { try { n.ask("feedback.send", *facts, "kind" to kind, "text" to said, "contact" to reach, "pictures" to shots.toList(), "facts" to along); said = ""; shots.clear(); again++; n.say("Sent. Thank you.") } catch (e: Refused) { n.say(e.message ?: "", bad = true) } finally { busy = false } } }, Modifier.fillMaxWidth().padding(horizontal = 16.dp).heightIn(min = 48.dp), enabled = said.isNotBlank() && !busy, shape = l.pill) { Text("Send") } }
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
@Composable fun rememberOthers(n: Nexus, q: String, tag: String, base: String): Others { val o = remember { Others(n) }; LaunchedEffect(q, tag, base) { kotlinx.coroutines.delay(300); o.look(q, tag, base) }; return o }
class Others(private val n: Nexus) {
    var all by mutableStateOf<List<J>>(emptyList()); private set
    var next by mutableStateOf<String?>(null); private set
    var wrong by mutableStateOf<String?>(null); private set
    var isDone by mutableStateOf(false); private set
    suspend fun look(q: String, tag: String, base: String, more: Boolean = false) { try { val f = arrayOf<Pair<String, Any?>>("text" to q, "tag" to tag, "base" to base); val a = if (more) n.ask("community.themes", *f, "after" to next) else n.ask("community.themes", *f); all = if (more) all + a.list("themes") else a.list("themes"); next = a.maybe("next"); wrong = null } catch (e: Refused) { wrong = e.message ?: "" }; isDone = true }
}
@Composable fun ReportButton(n: Nexus, id: String, rev: Int) {
    var open by remember { mutableStateOf(false) }; TextButton({ open = true }) { Text("Report") }; if (!open) return; val w = n.answer("community.words"); var why by remember { mutableStateOf("") }; var contact by remember { mutableStateOf("") }
    AlertDialog({ open = false }, { TextButton({ n.act("community.report", "id" to id, "rev" to rev, "reason" to why, "contact" to contact) { n.say("Thanks, I’ll look at it.") }; open = false }, enabled = why.isNotEmpty()) { Text("Report") } }, dismissButton = { TextButton({ open = false }) { Text("Cancel") } }, title = { Text("What is wrong with it?") }, text = { Column(Modifier.verticalScroll(rememberScrollState())) { Options(w?.list("reasons") ?: emptyList(), why) { why = it }; if (why == "copied") OutlinedTextField(contact, { contact = it }, Modifier.fillMaxWidth(), label = { Text("If it’s your work, your email") }, singleLine = true) } })
}
@Composable private fun Options(all: List<J>, on: String, set: (String) -> Unit) = Column { for (x in all) Row(Modifier.fillMaxWidth().clickable { set(x.text("id")) }.padding(vertical = 4.dp), verticalAlignment = androidx.compose.ui.Alignment.CenterVertically) { RadioButton(on == x.text("id"), null, Modifier.padding(8.dp)); Text(x.text("name"), style = MaterialTheme.typography.bodyMedium) } }
private const val FREELY = "I look at everything first. You don’t need an account, and you can take it back whenever."; private const val SENT = "Sent! I look at it first, then it shows up for others."
internal fun cap(t: String) = t.replaceFirstChar { it.uppercase() }
/** Something new, or a newer version of one's own; choosing one fills the form with what was sent last. */
@Composable private fun SendAs(n: Nexus, mine: List<J>, again: String, set: (String) -> Unit, filled: (J) -> Unit) {
    if (mine.isEmpty()) return; Text("Send it as"); val no = remember { J(org.json.JSONObject().put("id", "").put("name", "Something new")) }
    Options(listOf(no) + mine.map { J(org.json.JSONObject().put("id", it.text("id")).put("name", "A new version of “${it.text("name")}”")) }, again, set)
    LaunchedEffect(again) { if (again.isNotEmpty()) try { filled(n.ask("community.entry", "id" to again)) } catch (e: Refused) { n.say(e.message ?: "", bad = true); set("") } }
}
@OptIn(ExperimentalLayoutApi::class)
@Composable fun PublishTheme(id: String, name: String, n: Nexus, close: () -> Unit) {
    val w = n.answer("community.words", "id" to id) ?: return; var by by remember { mutableStateOf(w.text("name")) }; val tags = remember { mutableStateListOf<String>() }; var license by remember { mutableStateOf(w.text("license").ifEmpty { "CC BY" }) }; var own by remember { mutableStateOf(false) }; var again by remember { mutableStateOf(w.text("again")) }
    AlertDialog(close, { TextButton({ n.act("community.publish", "id" to id, "by" to by, "tags" to tags.toList(), "license" to license, "again" to again, "own" to own) { n.say(SENT) }; close() }, enabled = own) { Text("Send it in") } }, dismissButton = { TextButton(close) { Text("Cancel") } }, title = { Text("Publish “$name”") }, text = { Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        SendAs(n, w.list("mine"), again, { again = it }) { e -> tags.clear(); tags.addAll(e.texts("tags")); e.maybe("license")?.let { if (it.isNotEmpty()) license = it } }
        w.maybe("from")?.let { Text(it) }; Text("Pick up to 4 that fit"); FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) { for (t in w.texts("tags")) FilterChip(t in tags, { if (!tags.remove(t)) tags.add(t) }, { Text(cap(t)) }, enabled = t in tags || tags.size < 4) }
        OutlinedTextField(by, { by = it }, Modifier.fillMaxWidth(), label = { Text("Your creator name (optional)") }, supportingText = { Text("Others see it, so don’t use your real name.") }, singleLine = true); Text("What can others do with it?"); Options(w.list("licenses"), license) { license = it }
        Row(Modifier.fillMaxWidth().clickable { own = !own }, verticalAlignment = androidx.compose.ui.Alignment.CenterVertically) { Checkbox(own, { own = it }); Text("I made this myself, or I’m allowed to share it") }; Text(FREELY, style = MaterialTheme.typography.bodySmall) } })
}
/** What was published from here and what became of it, the name on it, and the code that lets somebody back in on another device. */
@Composable fun PublishedScreen(n: Nexus) {
    var again by remember { mutableIntStateOf(0) }; val (a, wrong) = n.reach("community.me", again = again); val l = LocalLook.current; val c = LocalContext.current; var ask by remember { mutableStateOf("") }; var one by remember { mutableStateOf<J?>(null) }; fun act(w: String, vararg q: Pair<String, Any?>) = n.act(w, *q) { again++ }
    LazyColumn(Modifier.statusBarsPadding()) {
        item { Title("What you published") { Leave(n) } }; if (wrong != null) item { Trouble(wrong) { again++ } }; val x = a ?: return@LazyColumn; val items = x.list("items"); val has = x.flag("has")
        x.maybe("problem")?.let { item { Quiet(it) } }
        if (items.isEmpty()) item { Quiet(if (has) "Nothing published at the moment." else "Nothing yet. Publish one of your own themes, or your school’s schedule.") }
        else item { Panel { for (m in items) Line(m.text("name"), listOf(m.text("state"), m.text("why"), if (m.flag("asked")) "You asked me to look again" else "").filter { it.isNotEmpty() }.joinToString(". ") { it.trimEnd('.') }, if (m.flag("theme")) Ic.Look else Ic.School) { if (!m.flag("down")) TextButton({ one = m; ask = "back" }) { Text("Take back") } else if (!m.flag("asked")) TextButton({ one = m; ask = "again" }) { Text("That’s a mistake") } } } }
        item { Panel(Modifier.padding(top = 12.dp)) {
            if (has) { Line("Your creator name", x.text("name").ifEmpty { if (x.flag("denied")) "I didn’t let that one through, so try another" else "None" } + if (x.flag("waits")) ", I still have to look at it" else "", Ic.Person, { ask = "name" }); val b = x.texts("badges"); if (b.isNotEmpty()) SwitchLine("Show badges on my themes", !x.flag("quiet"), b.joinToString(", ")) { act("community.quiet", "on" to !it) }; Line("Your creator code", "To change your stuff from another device", Ic.Shield, { ask = "code" }) }
            Line(if (has) "Use another creator code" else "I published from another device", icon = Ic.Link, onClick = { ask = "use" }); if (has) Line("Delete all of it", icon = Ic.Trash, onClick = { ask = "leave" }, color = l.danger) } }
        item { Spacer(Modifier.navigationBarsPadding().height(32.dp)) }
    }
    val x = a ?: return; val close = { ask = "" }
    when (ask) {
        "back" -> one?.let { m -> Sure("Take “${m.text("name")}” back?", "Nobody can find it anymore, but people who already have it keep it.", "Take back", close) { act("community.back", "id" to m.text("id"), "theme" to m.flag("theme")) } }
        "again" -> one?.let { m -> Asked("Why should it come back?", null, "A few words", "", "Send", close) { act("community.again", "id" to m.text("id"), "theme" to m.flag("theme"), "text" to it) } }
        "name" -> Asked("Your creator name", "Others see it, so don’t use your real one. I look at it before it shows up. Empty means no name.", "Name", x.text("name"), "Save", close) { act("community.name", "name" to it) }
        "use" -> Asked("Use a creator code", if (x.list("items").isEmpty()) null else "Save your own code first, or you can’t change what you published here anymore.", "Creator code", "", "Use it", close) { act("community.restore", "code" to it.trim()) }
        "code" -> AlertDialog(close, { TextButton(close) { Text("Done") } }, dismissButton = { TextButton({ copy(c, x.text("code")) }) { Text("Copy") } }, title = { Text("Your creator code") }, text = { Column(verticalArrangement = Arrangement.spacedBy(12.dp)) { Text("There’s no account, so this code is the only way to change your stuff from another device. Save it somewhere and don’t show anyone."); SelectionContainer { Text(x.text("code"), fontFamily = FontFamily.Monospace) } } })
        "leave" -> Sure("Delete everything you published, and your creator name?", "This can’t be undone. People who already use a theme of yours keep it.", "Delete all of it", close) { act("community.leave") }
    }
}
@Composable private fun Asked(title: String, words: String?, label: String, now: String, go: String, close: () -> Unit, done: (String) -> Unit) { var t by remember { mutableStateOf(now) }; AlertDialog(close, { TextButton({ done(t); close() }) { Text(go) } }, dismissButton = { TextButton(close) { Text("Cancel") } }, title = { Text(title) }, text = { Column(verticalArrangement = Arrangement.spacedBy(10.dp)) { if (words != null) Text(words); OutlinedTextField(t, { t = it }, Modifier.fillMaxWidth(), label = { Text(label) }, maxLines = 4) } }) }

@Composable fun SchoolsScreen(n: Nexus) {
    var q by rememberSaveable { mutableStateOf("") }; var asked by rememberSaveable { mutableStateOf("") }; var again by remember { mutableIntStateOf(0) }; val (a, wrong) = n.reach("community.schools", "text" to asked, again = again); var use by remember { mutableStateOf<J?>(null) }; val l = LocalLook.current
    LazyColumn(Modifier.statusBarsPadding()) {
        item { Title("Find your school") { Leave(n) } }
        item { OutlinedTextField(q, { q = it }, Modifier.fillMaxWidth().padding(16.dp, 0.dp, 16.dp, 14.dp), placeholder = { Text("School or city") }, singleLine = true, shape = l.controlShape, keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search), keyboardActions = KeyboardActions { asked = q }) }
        if (wrong != null) item { Trouble(wrong) { again++ } }
        val s = a?.list("schools") ?: return@LazyColumn; if (s.isEmpty()) item { Nothing("Nobody added that school yet", "Set yours up, then you can share it so others don’t have to.") } else item { Panel { for (x in s) Line(x.text("name"), "${x.text("place")} · ${x.text("year")} · ${x.text("days")}", Ic.School, { use = x }) } }; item { Spacer(Modifier.navigationBarsPadding().height(32.dp)) }
    }
    var apart by remember(use) { mutableStateOf(false) }
    use?.let { x -> AlertDialog({ use = null }, { TextButton({ n.act("community.school", "id" to x.text("id"), "beside" to apart) { n.back() }; use = null }) { Text("Use this schedule") } }, dismissButton = { TextButton({ use = null }) { Text("Cancel") } }, title = { Text(x.text("name")) }, text = { Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) { Text("${x.text("place")} · ${x.text("year")}" + (x.maybe("updated")?.let { " · last changed $it" } ?: "") + if (x.int("used") > 0) " · used by ${x.int("used")} or more" else "", color = l.quiet); if (x.flag("over")) Text("This is from last school year. You get the days and bell times, but check the dates.")
        for (d in x.list("plan")) Column { Text(d.text("day"), style = MaterialTheme.typography.titleSmall); for (b in d.list("blocks")) Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) { Text(b.text("name"), style = MaterialTheme.typography.bodySmall); Text(b.text("time"), color = l.quiet, style = MaterialTheme.typography.bodySmall) } }
        if (x.text("off").isNotEmpty()) Text("Days off: " + x.text("off"), style = MaterialTheme.typography.bodySmall); Text("Another student typed this in, so compare it with what your school says.", color = l.quiet, style = MaterialTheme.typography.bodySmall)
        x.maybe("into")?.let { Text("This replaces the days, bell times and dates in “$it”. Your classes and your own days off stay."); Row(Modifier.fillMaxWidth().clickable { apart = !apart }, verticalAlignment = androidx.compose.ui.Alignment.CenterVertically) { Checkbox(apart, { apart = it }); Text("Add it separately instead") } }; ReportButton(n, x.text("id"), x.int("rev")) } }) }
}
@Composable private fun Word(v: String, t: String, set: (String) -> Unit) = OutlinedTextField(v, set, Modifier.fillMaxWidth(), label = { Text(t) }, singleLine = true, shape = LocalLook.current.controlShape)
@Composable fun ShareSchoolScreen(n: Nexus) {
    val a = n.answer("community.offer") ?: return; val l = LocalLook.current; var name by rememberSaveable { mutableStateOf("") }; var part by rememberSaveable { mutableStateOf("") }; var city by rememberSaveable { mutableStateOf("") }; var region by rememberSaveable { mutableStateOf("") }; var source by rememberSaveable { mutableStateOf("") }; var again by rememberSaveable { mutableStateOf(a.text("again")) }; val off = remember(a.list("off").size) { mutableStateMapOf<String, Boolean>().apply { for (d in a.list("off")) put(d.text("id"), d.flag("on")) } }
    LazyColumn(Modifier.statusBarsPadding().imePadding()) {
        item { Title("Share your school’s schedule") { Leave(n) } }; item { Quiet("Only the day types, bell times and dates get shared. Your classes, rooms and teachers stay here, and nobody sees who sent it.") }
        item { Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) { SendAs(n, a.list("mine"), again, { again = it }) { e -> if (name.isEmpty() || e.text("name") != name) { name = e.text("name"); part = e.text("part"); city = e.text("city"); region = e.text("region"); source = e.text("source") } }; Word(name, "School") { name = it }; Word(part, "Part of the school, like Upper School (optional)") { part = it }; Word(city, "City") { city = it }; Word(region, "State") { region = it }; Word(source, "Page with your school’s bell times (optional)") { source = it } } }
        if (a.list("off").isNotEmpty()) { item { Head("Days the whole school is off") }; item { Panel { for (d in a.list("off")) SwitchLine(d.text("name"), off[d.text("id")] == true, d.text("when")) { off[d.text("id")] = it } } } }
        item { Button({ n.act("community.share", "name" to name, "part" to part, "city" to city, "region" to region, "source" to source, "again" to again, "off" to off.filter { it.value }.keys.toList()) { n.back(); n.say(SENT) } }, Modifier.fillMaxWidth().padding(16.dp).heightIn(min = 48.dp), enabled = name.isNotBlank() && city.isNotBlank(), shape = l.pill) { Text("Send it in") }; Quiet(FREELY) }; item { Spacer(Modifier.navigationBarsPadding().height(32.dp)) }
    }
}
