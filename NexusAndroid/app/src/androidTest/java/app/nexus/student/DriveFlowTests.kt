package app.nexus.student

import android.content.Intent
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.test.core.app.ActivityScenario
import androidx.test.core.app.ApplicationProvider
import app.nexus.student.core.Core
import app.nexus.student.core.J
import app.nexus.student.system.Google
import org.junit.*
import org.junit.Assert.*

/** The student's own Google Drive, with the stand-in for Google on the computer beside (Cloud/test/google.mjs; scripts/android-app.sh test starts it). Run with `-e google 1`. */
@OptIn(ExperimentalTestApi::class)
class DriveFlowTests {
    @get:Rule val rule = createEmptyComposeRule()
    private val c = ApplicationProvider.getApplicationContext<android.app.Application>()
    private fun core(what: String, vararg a: Pair<String, Any?>): J = Core.now(c, what, *a)
    private fun press(text: String) {
        val it = hasText(text) and hasClickAction(); val end = System.currentTimeMillis() + 15000
        while (rule.onAllNodes(it).fetchSemanticsNodes().isEmpty() && System.currentTimeMillis() < end) { runCatching { rule.onAllNodes(hasScrollToNodeAction()).onFirst().performScrollToNode(it) }; Thread.sleep(150) }
        rule.onAllNodes(it).onLast().performClick()
    }

    @Test fun theFirstDeviceAndTheWayBackWithTheCode() {
        Assume.assumeTrue("only with the stand-in", androidx.test.platform.app.InstrumentationRegistry.getArguments().containsKey("google")); Google.stand = "http://localhost:8899"; Google.testing(); core("drive.offer", "client" to "test", "system" to true)
        for (a in core("settings").list("accounts")) core("account.remove", "id" to a.text("id")); core("account.local")
        ActivityScenario.launch<MainActivity>(Intent(c, MainActivity::class.java).putExtra("open", "sharing")).use {
            press("Google Drive"); press("Sign in with Google"); rule.waitUntilAtLeastOneExists(hasText("Your recovery code"), 20000)
            val code = rule.onNode(hasText("-", substring = true) and SemanticsMatcher("a code") { n -> n.config.getOrElse(androidx.compose.ui.semantics.SemanticsProperties.Text) { emptyList() }.any { it.text.count { x -> x == '-' } > 6 } }).fetchSemanticsNode().config[androidx.compose.ui.semantics.SemanticsProperties.Text].first().text
            press("I have saved it"); rule.waitUntilAtLeastOneExists(hasText("This device"), 15000); assertTrue(core("drive").flag("in"))
            // Forgotten here as if the phone were new: the same Drive, and only the code is left.
            press("Stop on this device"); press("Stop"); press("Sign in with Google")
            rule.waitUntil(15000) { rule.onAllNodes(hasText("already sync", substring = true)).fetchSemanticsNodes().isNotEmpty() || core("drive").flag("in") }
            if (!core("drive").flag("in")) { press("I don’t have another device"); rule.onNodeWithTag("recovery").performTextInput(code); press("Use this code"); rule.waitUntil(20000) { core("drive").flag("in") } }
        }
    }
}
