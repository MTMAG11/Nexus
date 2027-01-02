package app.nexus.student.ui

import android.Manifest
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import app.nexus.student.BuildConfig
import app.nexus.student.core.J
import app.nexus.student.system.AppIcons
import kotlinx.coroutines.delay
import java.io.File

/** What a new student sees: one picture, one sentence, three ways in. */
@Composable fun Welcome(n: Nexus) {
    var code by remember { mutableStateOf(false) }; val l = LocalLook.current
    val art = remember { J(org.json.JSONObject("""{"kind":"art","file":"hanami","color":"#20222a"}""")) }
    Box(Modifier.fillMaxSize()) {
        Art(art, Modifier.fillMaxSize(), wide = true, width = 1100); Box(Modifier.fillMaxSize().background(Brush.verticalGradient(.2f to Color.Transparent, .75f to Color.Black.copy(alpha = .85f))))
        Column(Modifier.align(Alignment.BottomCenter).navigationBarsPadding().widthIn(max = 520.dp).padding(24.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text("Nexus", color = Color.White, style = MaterialTheme.typography.displayMedium); Text("Your school day, your way.", color = Color.White, style = MaterialTheme.typography.titleLarge, modifier = Modifier.padding(bottom = 12.dp))
            Button({ n.open(Place.SignIn(false)) }, Modifier.fillMaxWidth().heightIn(min = 52.dp), shape = l.controlShape, colors = ButtonDefaults.buttonColors(Color.White, Color(0xff20222a))) { Text("Sign in to Schoology") }
            FilledTonalButton({ code = true }, Modifier.fillMaxWidth().heightIn(min = 52.dp), shape = l.controlShape, colors = ButtonDefaults.buttonColors(Color.White.copy(alpha = .22f), Color.White)) { Text("I have Nexus on another device") }
            if (n.answer("drive")?.flag("could") == true) FilledTonalButton({ n.act("account.local") { n.open(Place.Drive) } }, Modifier.fillMaxWidth().heightIn(min = 52.dp), shape = l.controlShape, colors = ButtonDefaults.buttonColors(Color.White.copy(alpha = .22f), Color.White)) { Text("I have Nexus in Google Drive") }
            TextButton({ n.act("account.local") }, Modifier.align(Alignment.CenterHorizontally)) { Text("Start without Schoology", color = Color.White) }
            TextButton({ n.act("account.sample") }, Modifier.align(Alignment.CenterHorizontally)) { Text("See a sample", color = Color.White) }
        }
    }
    if (code) CodeDialog(n) { code = false }
}
@Composable private fun CodeDialog(n: Nexus, close: () -> Unit) {
    var t by remember { mutableStateOf("") }
    AlertDialog(close, { TextButton({ n.act("sharing.join", "code" to t) { n.go(Tab.Today); n.open(Place.Sharing) }; close() }, enabled = t.isNotBlank()) { Text("Join") } }, dismissButton = { TextButton(close) { Text("Cancel") } }, title = { Text("Setup code") },
        text = { Column(verticalArrangement = Arrangement.spacedBy(10.dp)) { Text("On the other device: Settings, Devices, Add a device. Then paste its code here."); OutlinedTextField(t, { t = it }, Modifier.fillMaxWidth(), maxLines = 4) } })
}

@Composable fun SharingScreen(n: Nexus) {
    val drive = n.answer("drive"); val byDrive = drive?.flag("on") == true; val nexus = n.answer("service"); val mine = nexus?.flag("account") == true
    val c = LocalContext.current; val s = n.answer("sharing") ?: return; val l = LocalLook.current; var code by remember { mutableStateOf<String?>(null) }; var enter by remember { mutableStateOf(false) }; var stop by remember { mutableStateOf(false) }; var alone by remember { mutableStateOf(false) }; var server by remember { mutableStateOf(false) }
    val pick = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocumentTree()) { u -> if (u != null) { c.contentResolver.takePersistableUriPermission(u, Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION); n.act("sharing.begin", "folder" to "host:$u", "name" to (DocumentsContract.getTreeDocumentId(u).substringAfterLast('/').substringAfterLast(':').ifEmpty { "Folder" })) { if (!s.flag("joining")) n.act("sharing.now") } } }
    // While a code is on a screen, or an answer is awaited, the folder is looked at every few seconds.
    LaunchedEffect(code != null, s.flag("joining"), s.flag("on")) { while (s.flag("on") && (code != null || s.flag("joining"))) { try { val r = n.ask("sharing.round"); (r.maybe("joined") ?: r.maybe("gave"))?.let { n.say("Connected with $it"); code = null; n.refresh() } } catch (e: app.nexus.student.core.Refused) { n.say(e.message ?: "", bad = true); n.refresh() }; delay(4000) } }
    val scan = rememberLauncherForActivityResult(com.journeyapps.barcodescanner.ScanContract()) { r -> r.contents?.let { t -> n.act("sharing.join", "code" to t) { n.go(Tab.Today); n.open(Place.Sharing) } } }
    LazyColumn(Modifier.statusBarsPadding()) {
        item { Title("Devices") { IcoButton(Ic.Close, "Close") { n.back() } } }
        // Each way is as good as the others; the folder and the server are for those who have one.
        item { Panel(Modifier.padding(bottom = 12.dp)) { if (drive?.flag("offered") == true && !mine) Line("Google Drive", if (byDrive) s.maybe("problem") ?: if (s.has("last")) "Last exchange ${s.text("last")}" else "Nothing exchanged yet" else "Your devices sync through a hidden folder in your own Google Drive", Ic.Devices, { n.open(Place.Drive) }); if ((nexus?.flag("open") == true || mine) && !byDrive) Line("Nexus Cloud", if (mine) "On" else "Your devices sync through our server", Ic.Person, { n.open(Place.Account) }); Line("Recently deleted", icon = Ic.Trash, onClick = { n.open(Place.Deleted) }) } }
        if (!byDrive) if (s.flag("on") || s.flag("wantsFolder") || n.account?.text("kind") == "school" || s.has("problem") || s.texts("devices").isNotEmpty()) item { Panel {
            if (s.flag("on")) { Line(s.text("folder"), if (s.has("last")) "Last exchange ${s.text("last")}" else if (s.flag("joining")) "Waiting for the other device" else "Nothing exchanged yet", Ic.Folder) { if (s.flag("running")) CircularProgressIndicator(Modifier.size(22.dp), strokeWidth = 2.dp) else TextButton({ n.act("sharing.now") }) { Text("Now") } } }
            else if (s.flag("wantsFolder") || n.account?.text("kind") == "school") { Line("Choose a folder", if (s.flag("wantsFolder") && s.has("folder")) "The one your other device calls “${s.text("folder")}”" else "In Google Drive, OneDrive, Nextcloud or on this device", Ic.Folder, { pick.launch(null) }); Line("Use a server of mine", "WebDAV: Nextcloud, a NAS or a computer at home", Ic.Link, { server = true }) }
            if (s.has("problem")) Text(s.text("problem"), Modifier.padding(16.dp, 4.dp), color = l.danger)
            for (d in s.texts("devices")) Line(d.ifEmpty { "A device" }, icon = Ic.Devices)
        } }
        if (!mine && !byDrive) item { Panel(Modifier.padding(top = 12.dp)) { Line("Scan a code", "From Nexus on your computer or iPhone", Ic.Search, { runCatching { scan.launch(com.journeyapps.barcodescanner.ScanOptions().setDesiredBarcodeFormats(com.journeyapps.barcodescanner.ScanOptions.QR_CODE).setPrompt("On the other device: Settings, Devices, Add a device").setBeepEnabled(false).setOrientationLocked(false)) }.onFailure { n.say("The camera is not available. Paste the code instead.", bad = true) } }); Line("Paste a code", icon = Ic.Link, onClick = { enter = true }); if (s.flag("on") && !s.flag("joining")) Line("Add a device", icon = Ic.Plus, onClick = { n.act("sharing.code") { code = it.text("code") } }) } }
        if (s.flag("on")) { item { Head("Grades") }; item { Panel { SwitchLine("Show grades from my other devices", s.flag("takes")) { n.act("sharing.grades", "take" to it) }; SwitchLine("Give grades to my other devices", s.flag("gives")) { n.act("sharing.grades", "give" to it) } } }
            if (!byDrive) item { Panel(Modifier.padding(top = 12.dp)) { Line("Remove all other devices", icon = Ic.Shield, onClick = { alone = true }, color = l.danger); Line("Stop sharing", icon = Ic.Close, onClick = { stop = true }, color = l.danger) } } }
        item { Text("The folder holds sealed files. Whoever runs it cannot read them, and your Schoology password is never in them.", Modifier.padding(20.dp, 14.dp), color = l.quiet, style = MaterialTheme.typography.bodyMedium) }
    }
    if (enter) CodeDialog(n) { enter = false }
    if (server) ServerDialog(n) { server = false }
    code?.let { t -> AlertDialog({ code = null }, { TextButton({ code = null }) { Text("Close") } }, dismissButton = { TextButton({ c.getSystemService(android.content.ClipboardManager::class.java).setPrimaryClip(android.content.ClipData.newPlainText("Nexus", t).apply { description.extras = android.os.PersistableBundle().apply { putBoolean("android.content.extra.IS_SENSITIVE", true) } }) }) { Text("Copy") } }, title = { Text("Setup code") }, text = { Column(verticalArrangement = Arrangement.spacedBy(10.dp)) { Text("Paste it on the other device within ten minutes, and keep this open."); SelectionContainer { Text(t, fontFamily = FontFamily.Monospace, style = MaterialTheme.typography.bodySmall) } } }) }
    if (stop) Sure("Stop sharing?", "What is here stays here. The other devices keep what they have.", "Stop", { stop = false }) { n.act("sharing.stop") }
    if (alone) Sure("Remove all other devices?", "They keep what they have and hear nothing new. To connect one again, add it here.", "Remove", { alone = false }) { n.act("sharing.alone") }
}
@Composable private fun ServerDialog(n: Nexus, close: () -> Unit) {
    var at by remember { mutableStateOf("https://") }; var name by remember { mutableStateOf("") }; var word by remember { mutableStateOf("") }; val l = LocalLook.current
    AlertDialog(close, { TextButton({ n.act("sharing.begin", "folder" to at.trim(), "user" to name, "password" to word, "name" to (Uri.parse(at.trim()).host ?: "Server")) { n.act("sharing.now") }; close() }, enabled = at.length > 10) { Text("Connect") } }, dismissButton = { TextButton(close) { Text("Cancel") } }, title = { Text("A server of yours") },
        text = { Column(verticalArrangement = Arrangement.spacedBy(10.dp)) { OutlinedTextField(at, { at = it }, Modifier.fillMaxWidth(), label = { Text("Address of the folder") }, singleLine = true, shape = l.controlShape); OutlinedTextField(name, { name = it }, Modifier.fillMaxWidth(), label = { Text("Name") }, singleLine = true, shape = l.controlShape); Password(word, "Password") { word = it }; Text("The password is kept in this device’s keystore.", style = MaterialTheme.typography.bodySmall, color = l.quiet) } })
}
@Composable fun Sure(title: String, text: String, yes: String, close: () -> Unit, go: () -> Unit) = AlertDialog(close, { TextButton({ close(); go() }) { Text(yes, color = LocalLook.current.danger) } }, dismissButton = { TextButton(close) { Text("Cancel") } }, title = { Text(title) }, text = { Text(text) })

@Composable fun SettingsScreen(n: Nexus) {
    val c = LocalContext.current; val s = n.answer("settings") ?: return; val l = LocalLook.current
    var zone by remember { mutableStateOf(false) }; var save by remember { mutableStateOf(false) }; var restore by remember { mutableStateOf<File?>(null) }; var gone by remember { mutableStateOf<J?>(null) }; var icon by remember { mutableStateOf(false) }; var feed by remember { mutableStateOf(false) }; var signOut by remember { mutableStateOf(false) }; var noGrades by remember { mutableStateOf(false) }; var password by remember { mutableStateOf("") }
    val widgets = android.appwidget.AppWidgetManager.getInstance(c)
    fun set(k: String, v: Any?) = n.act("setting", "key" to k, "value" to v)
    val may = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { ok -> if (ok) set("notifications", true) else n.say("Android does not let Nexus notify. It can be changed in the system’s settings.", bad = true) }
    val out = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/octet-stream")) { u -> if (u != null) { val f = File(c.cacheDir, "out.nexusbackup"); n.act("backup", "path" to f.path, "password" to password) { runCatching { c.contentResolver.openOutputStream(u, "wt")!!.use { o -> f.inputStream().use { it.copyTo(o) } } }.onSuccess { n.say("Backup saved") }.onFailure { n.say("The backup could not be written there.", bad = true) }; f.delete(); password = "" } } }
    val open = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { u -> if (u != null) { val f = File(c.cacheDir, "in.nexusbackup"); runCatching { c.contentResolver.openInputStream(u)!!.use { i -> f.outputStream().use { i.copyTo(it) } } }.onSuccess { restore = f }.onFailure { n.say("The file could not be read.", bad = true) } } }
    val newer = n.answer("updates", "build" to BuildConfig.VERSION_CODE)
    LazyColumn(Modifier.statusBarsPadding()) {
        item { Title("Settings") { IcoButton(Ic.Close, "Close") { n.back() } } }
        item { Panel { Line("Customize", l.name, Ic.Look, { n.openStudio() }); Line("All themes and artwork", icon = Ic.File, onClick = { n.open(Place.Appearance) }); Line("App icon", icon = Ic.Star, onClick = { icon = true }); if (widgets.isRequestPinAppWidgetSupported) Line("Home screen widget", icon = Ic.Today, onClick = { widgets.requestPinAppWidget(android.content.ComponentName(c, app.nexus.student.system.TodayWidget::class.java), null, null) }); Line("Devices", icon = Ic.Devices, onClick = { n.open(Place.Sharing) }) } }
        item { Head("Schoology") }
        item { Panel { val x = n.school; if (x?.flag("signedIn") == true) { Line(x.text("host"), x.maybe("last") ?: "Not read yet", Ic.School) { if (x.flag("reading")) CircularProgressIndicator(Modifier.size(22.dp), strokeWidth = 2.dp) else TextButton({ n.readSchool() }) { Text("Read now") } }; SwitchLine("Read my grades", x.flag("grades")) { if (it) n.act("school.grades", "on" to true) { n.readSchool() } else noGrades = true }; Line("Sign out", icon = Ic.Close, onClick = { signOut = true }) }
            else if (x?.flag("canSignIn") == true) Line(if (x.has("host")) "Sign in again" else "Sign in to Schoology", x.maybe("host"), Ic.School, { n.open(Place.SignIn(x.has("host"))) })
            Line("Calendar link", if (x?.flag("feed") == true) "In use" else "Due dates without signing in", Ic.Link, { feed = true }) } }
        item { Head("Reminders") }
        item { Panel { val on = s.flag("notifications"); SwitchLine("Remind me", on) { if (it && android.os.Build.VERSION.SDK_INT >= 33) may.launch(Manifest.permission.POST_NOTIFICATIONS) else set("notifications", it) }
            if (on) { SwitchLine("Schoolwork", s.flag("notifyAssignments"), "${s.int("leadHours")} hours before") { set("notifyAssignments", it) }; SwitchLine("My tasks", s.flag("notifyTasks")) { set("notifyTasks", it) }; SwitchLine("Events", s.flag("notifyEvents"), "${s.int("eventLeadMinutes")} minutes before") { set("notifyEvents", it) }; SwitchLine("Classes", s.flag("notifyClasses")) { set("notifyClasses", it) }; Row(Modifier.padding(16.dp, 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) { TimeField("Quiet from", if (s.has("quietFrom")) s.int("quietFrom") else null, true) { n.act("setting", "key" to "quiet", "from" to it, "until" to if (it == null) null else if (s.has("quietUntil")) s.int("quietUntil") else 420) }; if (s.has("quietFrom")) TimeField("Until", s.int("quietUntil")) { n.act("setting", "key" to "quiet", "from" to s.int("quietFrom"), "until" to it) } } } } }
        item { Head("School") }
        item { Panel { Line("Time zone", s.text("zoneName"), Ic.Clock, { zone = true }); Line("Class times", icon = Ic.Today, onClick = { n.open(Place.Times) }); Line("Days off", s.list("daysOff").firstOrNull()?.let { "${it.text("name")}, ${it.text("words")}" }, Ic.Calendar, { n.open(Place.DaysOff) }); n.answer("calendar.google")?.let { g -> if (g.flag("offered")) Line("Google Calendar", if (g.flag("on")) g.text("email") else "Your own events beside your classes", Ic.Calendar, { n.open(Place.GoogleDays) }) }; SwitchLine("Handed in means done", s.flag("completeWhenSubmitted")) { set("completeWhenSubmitted", it) }; SwitchLine("Progress on Today", s.flag("progress")) { set("progress", it) } } }
        item { Head("Backup") }
        item { Panel { Line("Save a backup", icon = Ic.File, onClick = { save = true }); Line("Restore a backup", icon = Ic.Repeat, onClick = { open.launch(arrayOf("*/*")) }) } }
        item { Head("Accounts") }
        item { Panel { for (a in s.list("accounts")) Line(a.text("name"), when (a.text("kind")) { "sample" -> "Invented, to look around"; else -> a.maybe("school") }, Ic.Person, { n.act("account.use", "id" to a.text("id")) { n.go(Tab.Today) } }) { if (a.flag("current")) Ico(Ic.Check, "Open now", Modifier.size(20.dp), l.accent) else IcoButton(Ic.Trash, "Remove", tint = l.quiet) { gone = a } }; Line("Add an account", icon = Ic.Plus, onClick = { n.open(Place.SignIn(false)) }); if (s.list("accounts").none { it.text("kind") == "sample" }) Line("Look around with a sample student", icon = Ic.Search, onClick = { n.act("account.sample") { n.go(Tab.Today) } })
            s.list("accounts").firstOrNull { it.flag("current") }?.let { a -> Line("Remove this account from this device", icon = Ic.Trash, onClick = { gone = a }, color = l.danger) } } }
        item { Panel(Modifier.padding(top = 20.dp)) { Line(if (n.answer("service")?.flag("open") == true) "Send feedback" else "Report a problem", icon = Ic.Bug, onClick = { n.open(Place.Report) }) } }
        if (newer != null && newer.flag("open") && newer.has("version")) newer.let { u ->
            item { Panel(Modifier.padding(top = 12.dp)) { Line("Nexus ${u.text("version")} is here", u.texts("notes").joinToString("\n").ifEmpty { null }, Ic.Repeat, { runCatching { c.startActivity(android.content.Intent(android.content.Intent.ACTION_VIEW, android.net.Uri.parse(u.text("url")))) } }) } }
        }
        item { Text("Nexus for Android ${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})", Modifier.navigationBarsPadding().padding(20.dp), color = l.quiet, style = MaterialTheme.typography.bodySmall) }
    }
    if (zone) ZoneDialog(n) { zone = false }
    if (icon) AlertDialog({ icon = false }, { TextButton({ icon = false }) { Text("Close") } }, title = { Text("App icon") }, text = { Column { for (i in AppIcons.all) Line(i.label, onClick = { AppIcons.wear(c, i); icon = false }) { Box(Modifier.size(40.dp).clip(l.controlShape).background(Color(i.ground)), contentAlignment = Alignment.Center) { Icon(androidx.compose.ui.res.painterResource(i.mark), null, Modifier.requiredSize(58.dp), Color.Unspecified) } } } })
    if (feed) FeedDialog(n) { feed = false }
    if (signOut) Sure("Sign out of Schoology?", "What was read stays on this device. New work arrives again once you sign in.", "Sign out", { signOut = false }) { n.act("school.signout") }
    if (noGrades) AlertDialog({ noGrades = false }, { TextButton({ noGrades = false; n.act("school.grades", "on" to false) }) { Text("Keep what is recorded") } }, dismissButton = { TextButton({ noGrades = false; n.act("school.grades", "on" to false, "erase" to true) }) { Text("Erase it too", color = l.danger) } }, title = { Text("Stop reading grades?") }, text = { Text("Your recorded grades and their history can stay on this device, or be erased. Erased history cannot be read again.") })
    if (save) AlertDialog({ save = false }, { TextButton({ save = false; out.launch("Nexus ${n.today}.nexusbackup") }) { Text("Save") } }, title = { Text("Save a backup") }, text = { Column(verticalArrangement = Arrangement.spacedBy(10.dp)) { Text("With a password, nobody else can open it. Without one, whoever has the file can."); Password(password, "Password (optional)") { password = it } } })
    restore?.let { f -> Restore(f, n) { restore = null } }
    gone?.let { a -> Sure("Remove “${a.text("name")}”?", "Its tasks, notes and settings on this device are deleted. This cannot be undone.", "Remove", { gone = null }) { n.act("account.remove", "id" to a.text("id")) { n.go(Tab.Today) } } }
}
@Composable private fun Password(v: String, label: String, set: (String) -> Unit) = OutlinedTextField(v, set, Modifier.fillMaxWidth(), label = { Text(label) }, singleLine = true, visualTransformation = PasswordVisualTransformation(), keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(keyboardType = androidx.compose.ui.text.input.KeyboardType.Password))
@Composable private fun Restore(f: File, n: Nexus, close: () -> Unit) {
    val a = n.answer("backup.locked", "path" to f.path) ?: return; var p by remember { mutableStateOf("") }; val locked = a.flag("locked"); fun end() { close() }
    AlertDialog({ f.delete(); end() }, { TextButton({ n.act("restore", "path" to f.path, "password" to p) { f.delete(); n.say("Restored"); n.go(Tab.Today) }; end() }, enabled = !locked || p.isNotEmpty()) { Text("Restore") } }, dismissButton = { TextButton({ f.delete(); end() }) { Text("Cancel") } }, title = { Text("Restore this backup?") },
        text = { Column(verticalArrangement = Arrangement.spacedBy(10.dp)) { Text("What is in this account now is replaced. A copy of it is kept first, and recorded grades are only added to."); if (locked) Password(p, "Password") { p = it } } })
}
@Composable private fun ZoneDialog(n: Nexus, close: () -> Unit) { var q by remember { mutableStateOf("") }; val z = n.answer("zones", "text" to q)?.list("zones") ?: emptyList()
    AlertDialog(close, { TextButton(close) { Text("Close") } }, title = { Text("School time zone") }, text = { Column { OutlinedTextField(q, { q = it }, Modifier.fillMaxWidth(), placeholder = { Text("City, country or EST") }, singleLine = true); LazyColumn(Modifier.height(320.dp)) { items(z) { x -> Line(x.text("city"), x.text("detail"), onClick = { n.act("setting", "key" to "zone", "value" to x.text("id")); close() }) } } } }) }
