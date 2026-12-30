package app.nexus.student.ui

import android.content.Intent
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import app.nexus.student.system.Trouble

/** One's own words, and what Nexus can say about itself, all of it to be read before it goes anywhere. It goes where the student sends it. */
@Composable fun ReportScreen(n: Nexus) {
    val service = n.answer("service") ?: return; if (service.flag("open")) { FeedbackScreen(n); return }
    val c = LocalContext.current; val l = LocalLook.current; var said by rememberSaveable { mutableStateOf("") }; var along by rememberSaveable { mutableStateOf(true) }; val facts by produceState("") { value = runCatching { Trouble.text(c) }.getOrDefault("") }
    LazyColumn(Modifier.statusBarsPadding().imePadding()) {
        item { Title("Report a problem") { IcoButton(Ic.Close, "Close") { n.back() } } }
        item { Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            OutlinedTextField(said, { said = it }, Modifier.fillMaxWidth(), label = { Text("What happened, and what did you expect?") }, minLines = 5, shape = l.controlShape)
            Button({ val t = listOfNotNull(said.trim().ifEmpty { null }, facts.takeIf { along && it.isNotEmpty() }).joinToString("\n\n"); c.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_SUBJECT, "Nexus").putExtra(Intent.EXTRA_TEXT, t), "Send the report")) }, Modifier.fillMaxWidth().heightIn(min = 48.dp), enabled = said.isNotBlank() || along, shape = l.controlShape) { Text("Send with…") }
        } }
        item { Panel(Modifier.padding(top = 16.dp)) { SwitchLine("Add this", along, "Numbers and versions. No names, schoolwork or grades.") { along = it }; if (along) Text(facts, Modifier.padding(start = 16.dp, end = 16.dp, bottom = 14.dp).testTag("facts"), color = l.quiet, style = MaterialTheme.typography.bodySmall) } }
        item { TestService(n) }
        item { Spacer(Modifier.navigationBarsPadding().height(32.dp)) }
    }
}
