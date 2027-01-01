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
    private fun shot(name: String) { rule.waitForIdle(); Thread.sleep(800); androidx.test.platform.app.InstrumentationRegistry.getInstrumentation().uiAutomation.takeScreenshot()?.let { b -> java.io.File(c.getExternalFilesDir(null), "$name.png").outputStream().use { b.compress(android.graphics.Bitmap.CompressFormat.PNG, 90, it) } } }
    private fun press(text: String) {
        val it = hasText(text) and hasClickAction(); val end = System.currentTimeMillis() + 15000
        while (rule.onAllNodes(it).fetchSemanticsNodes().isEmpty() && System.currentTimeMillis() < end) { runCatching { rule.onAllNodes(hasScrollToNodeAction()).onFirst().performScrollToNode(it) }; Thread.sleep(150) }
        runCatching { rule.onAllNodes(it).onLast().performScrollTo() }; rule.onAllNodes(it).onLast().performClick()      // below the edge a press would meet nothing
    }

    @Test fun theFirstDeviceAndTheWayBackWithTheCode() {
        Assume.assumeTrue("only with the stand-in", androidx.test.platform.app.InstrumentationRegistry.getArguments().containsKey("google")); Google.stand = "http://localhost:8899"; Google.testing(); core("drive.offer", "client" to "test", "system" to true)
        for (a in core("settings").list("accounts")) core("account.remove", "id" to a.text("id")); core("account.local")
        ActivityScenario.launch<MainActivity>(Intent(c, MainActivity::class.java).putExtra("open", "sharing")).use {
            press("Google Drive"); press("Sign in with Google"); rule.waitUntilAtLeastOneExists(hasText("Your recovery code"), 20000)
            val code = rule.onNode(hasText("-", substring = true) and SemanticsMatcher("a code") { n -> n.config.getOrElse(androidx.compose.ui.semantics.SemanticsProperties.Text) { emptyList() }.any { it.text.count { x -> x == '-' } > 6 } }).fetchSemanticsNode().config[androidx.compose.ui.semantics.SemanticsProperties.Text].first().text
            press("I have saved it"); rule.waitUntilAtLeastOneExists(hasText("This device"), 15000); assertTrue(core("drive").flag("in"))
            // Another device wants in, when Cloud/test/another.mjs runs beside this: the question is over whatever is open, and one press lets it in.
            if (androidx.test.platform.app.InstrumentationRegistry.getArguments().containsKey("another")) { rule.waitUntilAtLeastOneExists(hasText("Is this you?"), 40000); shot("knock"); press("Yes, let it in"); rule.waitUntil(20000) { core("drive", "full" to true).list("members").size == 2 } }
            // Forgotten here as if the phone were new: the same Drive, and only the code is left.
            press("Stop on this device"); press("Stop"); press("Sign in with Google")
            rule.waitUntil(15000) { rule.onAllNodes(hasText("already sync", substring = true)).fetchSemanticsNodes().isNotEmpty() || core("drive").flag("in") }
            if (!core("drive").flag("in")) { press("I don’t have another device"); rule.onNodeWithTag("recovery").performTextInput(code); press("Use this code"); rule.waitUntil(20000) { core("drive").flag("in") } }
        }
    }

    /** Google Calendar: a sign-in of its own, its events beside the school's, and gone again. */
    @Test fun googleCalendarBesideTheSchool() { val stopped = Core.stoppedAt; Core.stoppedAt = null; try { calendar() } finally { Core.stoppedAt = stopped } }      // Google reads around the real day
    private fun calendar() {
        Assume.assumeTrue("only with the stand-in", androidx.test.platform.app.InstrumentationRegistry.getArguments().containsKey("google")); Google.stand = "http://localhost:8899"; Google.testing(); core("drive.offer", "client" to "test", "system" to true)
        fun say(what: String, args: String) = (java.net.URL(Google.stand + "/~do").openConnection() as java.net.HttpURLConnection).run { requestMethod = "POST"; doOutput = true; outputStream.use { it.write("""{"what":"$what","args":$args}""".toByteArray()) }; assertEquals(200, responseCode); disconnect() }
        val today = java.time.LocalDate.now(); fun event(where: String, id: String, title: String) = say("event", """["$where",{"id":"$id","summary":"$title","start":{"date":"$today"},"end":{"date":"${today.plusDays(1)}"}}]""")
        say("calendar", """["team",{"summary":"Team","selected":true,"backgroundColor":"#0b8043"}]"""); event("team", "t1", "Away match"); event("", "m1", "Family visit")
        for (a in core("settings").list("accounts")) core("account.remove", "id" to a.text("id")); core("account.local")
        ActivityScenario.launch<MainActivity>(Intent(c, MainActivity::class.java).putExtra("open", "settings")).use {
            press("Google Calendar"); press("Show my Google Calendar"); rule.waitUntilAtLeastOneExists(hasText("Team"), 20000); shot("days-settings"); assertTrue(core("calendar.google").flag("on"))
            // The other way, with a sign-in of its own.
            core("capture", "text" to "Bring the atlas tomorrow"); press("Add my schoolwork to Google Calendar"); rule.waitUntil(20000) { core("calendar.export").flag("on") }; press("My classes"); rule.waitUntil(5000) { core("calendar.export").list("kinds").any { it.text("id") == "classes" && it.flag("on") } }; shot("export-settings")
            assertEquals("", core("calendar.export").text("words")); press("Stop adding to Google Calendar"); press("Take it out"); rule.waitUntil(10000) { !core("calendar.export").flag("on") }
        }
        ActivityScenario.launch<MainActivity>(Intent(c, MainActivity::class.java).putExtra("open", "calendar")).use {
            fun shown(t: String) = hasText(t, substring = true) or hasContentDescription(t, substring = true)
            try { rule.waitUntilAtLeastOneExists(shown("Family visit"), 15000) } finally { shot("days-calendar") }; rule.onAllNodes(shown("Away match")).onFirst().assertExists()
        }
        core("calendar.google.leave"); assertFalse(core("calendar.google").flag("on"))
    }
}
