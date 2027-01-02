package app.nexus.student

import android.content.Intent
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.test.core.app.ActivityScenario
import androidx.test.core.app.ApplicationProvider
import androidx.test.platform.app.InstrumentationRegistry
import app.nexus.student.core.Core
import app.nexus.student.core.J
import org.junit.*
import org.junit.Assert.*

/** Themes and schools from others, against the service on this computer with its invented things (`make community`). Skipped without its address. */
@OptIn(ExperimentalTestApi::class)
class CommunityFlowTests {
    @get:Rule val rule = createEmptyComposeRule()
    private val c = ApplicationProvider.getApplicationContext<android.app.Application>()
    private val service = InstrumentationRegistry.getArguments().getString("service")
    private fun core(what: String, vararg a: Pair<String, Any?>): J = Core.now(c, what, *a)
    private fun open(place: String) = ActivityScenario.launch<MainActivity>(Intent(c, MainActivity::class.java).putExtra("sample", true).putExtra("open", place))
    private fun wait(text: String) = rule.waitUntilAtLeastOneExists(hasText(text, substring = true), 12000)
    private fun press(text: String) { val m = hasText(text, substring = true) and hasClickAction(); rule.waitUntilAtLeastOneExists(m, 12000); rule.onAllNodes(m).onFirst().performClick() }
    private fun shot(name: String) { rule.waitForIdle(); Thread.sleep(700); InstrumentationRegistry.getInstrumentation().uiAutomation.executeShellCommand("screencap -p /data/local/tmp/nexus-$name.png").close(); Thread.sleep(900) }
    @Before fun clean() { Assume.assumeNotNull(service); for (a in core("settings").list("accounts")) core("account.remove", "id" to a.text("id")); core("account.sample"); core("service.try", "address" to service) }
    @After fun away() { if (service != null) core("service.try", "address" to "") }

    @Test fun aThemeIsTakenAndNotPublishedAsOnesOwn() {
        open("appearance").use {
            press("Community"); wait("Picked by Nexus"); shot("community"); press("Far side of the moon"); wait("By Orbit"); shot("community-theme"); press("Use this theme")
            rule.waitUntil(12000) { core("themes").list("own").size == 1 }
        }
        val id = core("themes").list("own").single().text("id"); assertTrue(core("community.words", "id" to id).text("from").contains("by Orbit"))
        try { core("community.publish", "id" to id, "own" to true, "license" to "CC BY"); fail("the same look again") } catch (e: app.nexus.student.core.Refused) { assertTrue(e.message!!, e.message!!.contains("exactly like")) }
        open("published").use { wait("Nothing published at the moment"); wait("Your creator code"); shot("published") }
    }
    @Test fun aSchoolIsLookedAtBeforeItIsTaken() {
        open("schools").use { press("Lakeside Example High"); wait("Day 1"); wait("used by 20 or more"); shot("school"); press("Use this schedule") }
        rule.waitUntil(12000) { core("timetable").obj("table")?.list("days")?.any { it.text("name") == "Day 3" } == true }
    }
}
