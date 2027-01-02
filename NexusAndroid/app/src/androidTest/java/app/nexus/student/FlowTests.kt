package app.nexus.student

import android.content.Intent
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.test.core.app.ActivityScenario
import androidx.test.core.app.ApplicationProvider
import app.nexus.student.core.Core
import app.nexus.student.core.J
import app.nexus.student.core.Refused
import org.junit.*
import org.junit.Assert.*
import java.io.File

/** Stops the clock before anything else in the process runs: just after a start of the device, Android's own message wakes the core before the first test does. */
class StoppedClockRunner : androidx.test.runner.AndroidJUnitRunner() {
    override fun onCreate(arguments: android.os.Bundle) { if (!arguments.containsKey("meet")) Core.stoppedAt = 1794939600.0; super.onCreate(arguments) }
}

/** A student's ways through the real app, on the real core, with an invented student. The clock stands on a Tuesday in a lesson. */
@OptIn(ExperimentalTestApi::class)
class FlowTests {
    @get:Rule val rule = createEmptyComposeRule()
    private val c = ApplicationProvider.getApplicationContext<android.app.Application>()
    private fun core(what: String, vararg a: Pair<String, Any?>): J = Core.now(c, what, *a)
    private fun open(sample: Boolean = true, place: String? = null) = ActivityScenario.launch<MainActivity>(Intent(c, MainActivity::class.java).putExtra("sample", sample).apply { place?.let { putExtra("open", it) } })
    /** Says what stood there instead when it does not come. */
    private fun wait(text: String, sub: Boolean = false) {
        try { rule.waitUntilAtLeastOneExists(hasText(text, substring = sub), 8000) } catch (e: ComposeTimeoutException) {
            val seen = try { rule.onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsProperties.Text)).fetchSemanticsNodes().take(25).joinToString(" | ") { n -> n.config[SemanticsProperties.Text].joinToString() } } catch (x: Throwable) { "$x" }
            throw AssertionError("“$text” did not come. On the screen: $seen", e)
        }
    }
    private fun titles(filter: String = "all") = core("tasks", "filter" to filter).list("sections").flatMap { it.list("items") }.map { it.text("title") }

    @Before fun clean() { for (a in core("settings").list("accounts")) core("account.remove", "id" to a.text("id")) }

    @Test fun aNewStudentIsWelcomedAndCanLookAround() { open(false).use { wait("Sign in to Schoology"); rule.onNodeWithText("See a sample").performClick(); wait("Tuesday", true); wait("Algebra 2") } }

    @Test fun doneIsKeptAndCanBeUndone() {
        open().use {
            wait("Tuesday", true); rule.onNodeWithTag("tab-Tasks").performClick(); wait("Reflection journal")
            rule.onNode(hasContentDescription("Reflection journal", substring = true) and isToggleable()).performClick(); wait("Undo")
            assertTrue("Reflection journal" !in titles()); assertTrue("Reflection journal" in titles("done"))
            rule.onNodeWithText("Undo").performClick(); rule.waitUntil(8000) { "Reflection journal" in titles() }
        }
    }
    @Test fun aTaskInOnesOwnWordsSurvivesARestartOfTheScreen() {
        open(place = "add").use { s ->
            rule.waitUntilAtLeastOneExists(hasSetTextAction(), 8000); rule.onNode(hasSetTextAction()).performTextInput("Return library book tomorrow 4pm !high"); wait("High"); rule.onNodeWithText("Add").performClick()
            rule.waitUntil(8000) { "Return library book" in titles() }; s.recreate(); rule.waitUntilAtLeastOneExists(hasTestTag("tab-Tasks"), 8000); rule.onNodeWithTag("tab-Tasks").performClick(); wait("Return library book")
        }
    }
    @Test fun aThemeIsTriedAndWorn() {
        open(place = "appearance").use { wait("After Hours"); rule.onNodeWithTag("library").performScrollToNode(hasText("Neon Alley")); wait("Neon Alley"); rule.onNode(hasText("Neon Alley") and hasClickAction()).performClick(); wait("Use this theme"); rule.onNodeWithText("Use this theme").performClick(); rule.waitUntil(8000) { core("state").obj("look")!!.text("chosen") == "neon-alley" || core("state").obj("look")!!.text("name") == "Neon Alley" } }
    }
    /** The page wears what is tried, Cancel gives it back, Done keeps it. */
    @Test fun studioTriesAndKeepsOnlyWithDone() {
        fun worn() = core("state").obj("look")!!.text("id")
        open().use {
            wait("Tuesday", true); val was = worn(); rule.waitUntilAtLeastOneExists(hasContentDescription("Customize"), 8000); rule.onNodeWithContentDescription("Customize").performClick(); rule.waitUntilAtLeastOneExists(hasTestTag("try-after-hours"), 8000); rule.onNodeWithTag("try-after-hours").performClick()
            rule.waitUntil(8000) { worn() == "after-hours" }; rule.onNodeWithTag("studio-cancel").performClick(); rule.waitUntil(8000) { worn() == was }
            rule.waitUntilAtLeastOneExists(hasContentDescription("Customize"), 8000); rule.onNodeWithContentDescription("Customize").performClick(); rule.waitUntilAtLeastOneExists(hasTestTag("try-after-hours"), 8000); rule.onNodeWithTag("try-after-hours").performClick(); rule.waitUntil(8000) { worn() == "after-hours" }
            rule.onNodeWithTag("studio-done").performClick(); rule.waitUntilDoesNotExist(hasTestTag("studio-done"), 8000); assertEquals("after-hours", worn()); assertFalse(core("state").has("studio"))
        }
    }
    @Test fun accountsKnowNothingOfEachOther() {
        core("account.sample"); val sample = core("state").obj("account")!!.text("id"); core("capture", "text" to "Only for the sample")
        core("account.local", "name" to "Second"); assertFalse("Only for the sample" in titles()); core("capture", "text" to "Only for the second"); val second = core("state").obj("account")!!.text("id")
        core("account.use", "id" to sample); assertTrue("Only for the sample" in titles()); assertFalse("Only for the second" in titles())
        core("account.remove", "id" to sample); core("account.use", "id" to second); assertEquals(listOf("Only for the second"), titles())
    }
    @Test fun aBackupGivesEverythingBackAndAWrongPasswordNothing() {
        core("account.sample"); core("capture", "text" to "Kept in the backup"); core("wear", "theme" to "neon-alley"); val f = File(c.cacheDir, "t.nexusbackup"); core("backup", "path" to f.path, "password" to "a long one"); assertTrue(core("backup.locked", "path" to f.path).flag("locked"))
        assertFalse(String(f.readBytes(), Charsets.ISO_8859_1).contains("Kept in the backup"))
        core("account.local", "name" to "New"); assertThrows(Refused::class.java) { core("restore", "path" to f.path, "password" to "another") }; assertEquals(emptyList<String>(), titles())
        core("restore", "path" to f.path, "password" to "a long one"); assertTrue("Kept in the backup" in titles()); assertEquals("Neon Alley", core("state").obj("look")!!.text("name")); f.delete()
    }
    @Test fun remindersAreSetInAndroidAndGoWithTheWork() {
        // Without leave to notify the app rightly plans nothing, and a cleared app has lost it.
        if (android.os.Build.VERSION.SDK_INT >= 33) androidx.test.platform.app.InstrumentationRegistry.getInstrumentation().uiAutomation.grantRuntimePermission(c.packageName, android.Manifest.permission.POST_NOTIFICATIONS)
        core("account.sample"); core("setting", "key" to "notifications", "value" to true); val n = core("reminders").list("reminders"); assertTrue(n.isNotEmpty()); app.nexus.student.system.Reminders.plan(c)
        val kept = c.getSharedPreferences("reminders", 0); assertEquals(n.size, kept.getStringSet("ids", null)!!.size); core("setting", "key" to "notifications", "value" to false); app.nexus.student.system.Reminders.plan(c); assertTrue(kept.getStringSet("ids", null)!!.isEmpty())
    }
    /** The other half of SharingTests.testAnotherMachineOnAnotherSystem: a computer elsewhere, a server between them, and this phone (scripts/meet.sh). */
    @Test fun meetsAComputerThroughAServer() {
        val a = androidx.test.platform.app.InstrumentationRegistry.getArguments(); val at = a.getString("meet"); Assume.assumeTrue(at != null)
        core("sharing.join", "code" to a.getString("code")); if (!a.getString("code")!!.contains("NEXUS-AT:")) core("sharing.begin", "folder" to at, "user" to "ada", "password" to "p:w ü", "name" to "Server")
        fun until(what: String, ok: () -> Boolean) { for (i in 0 until 120) { if (ok()) return; try { core("sharing.round") } catch (_: Refused) { }; if (!core("sharing").flag("joining")) core("sharing.now"); Thread.sleep(400) }; fail(what) }
        fun ref(t: String) = core("tasks").list("sections").flatMap { it.list("items") }.firstOrNull { it.text("title") == t }?.text("ref")
        until("joined") { ref("Read chapter 4") != null }; assertEquals("Größe, 日本語, 👩‍🔬", core("work", "ref" to ref("Read chapter 4")).obj("work")!!.text("notes"))
        core("done", "ref" to ref("Read chapter 4"), "done" to true); core("delete", "ref" to ref("To be deleted")); core("task.save", "id" to ref("Name to be changed")!!.drop(2), "title" to "Changed on the phone"); core("capture", "text" to "Written on the phone"); core("sharing.now")
        until("the computer's answer") { ref("Answered by the computer") != null }; assertNull(ref("Written on the phone")); core("capture", "text" to "Seen on the phone"); core("sharing.now")
    }
    @Test fun secretsAreSealedByAndroidsKeystore() {
        val h = app.nexus.student.core.Host(c); h.ask("secret.set".toByteArray(), "test".toByteArray(), "quiet words".toByteArray()); assertEquals("quiet words", String(h.ask("secret.get".toByteArray(), "test".toByteArray(), ByteArray(0))!!))
        val raw = File(c.dataDir, "shared_prefs").walk().filter { it.isFile }.joinToString { it.readText() }; assertFalse(raw.contains("quiet words")); assertFalse(raw.contains(android.util.Base64.encodeToString("quiet words".toByteArray(), 2)))
        h.ask("secret.set".toByteArray(), "test".toByteArray(), ByteArray(0))
    }
    @Test fun everyTouchTargetIsLargeEnoughAndNamed() {
        open().use {
            wait("Tuesday", true); val small = mutableListOf<String>()
            for (n in rule.onAllNodes(hasClickAction()).fetchSemanticsNodes()) {
                val name = (n.config.getOrNull(SemanticsProperties.ContentDescription) ?: emptyList()) + (n.config.getOrNull(SemanticsProperties.Text)?.map { it.text } ?: emptyList()); assertTrue("unnamed: ${n.config}", name.isNotEmpty())
                val d = n.layoutInfo.density.density; val b = n.touchBoundsInRoot; val whole = n.boundsInRoot.height >= n.size.height - 1 && n.boundsInRoot.width >= n.size.width - 1       // what is half scrolled away is not judged
                if (whole && (b.width / d < 47 || b.height / d < 47)) small += "$name ${b.width / d}x${b.height / d}"
            }
            assertEquals(emptyList<String>(), small)
        }
    }
}
