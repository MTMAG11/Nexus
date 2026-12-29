package app.nexus.student

import android.content.Intent
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.test.core.app.ActivityScenario
import androidx.test.core.app.ApplicationProvider
import app.nexus.student.core.Core
import app.nexus.student.core.J
import org.junit.*
import org.junit.Assert.*

/** What a student plans with: days off, class times, focus, projects, notes. Pressed on the screen, asked of the core. */
@OptIn(ExperimentalTestApi::class)
class ToolFlowTests {
    @get:Rule val rule = createEmptyComposeRule()
    private val c = ApplicationProvider.getApplicationContext<android.app.Application>()
    private fun core(what: String, vararg a: Pair<String, Any?>): J = Core.now(c, what, *a)
    private fun open(place: String) = ActivityScenario.launch<MainActivity>(Intent(c, MainActivity::class.java).putExtra("sample", true).putExtra("open", place))
    private fun wait(text: String) = rule.waitUntilAtLeastOneExists(hasText(text), 8000)
    private fun press(m: SemanticsMatcher) { rule.waitUntilAtLeastOneExists(m, 8000); rule.onAllNodes(m).onFirst().performClick() }
    private fun ahead() = core("daysoff").list("ahead").map { it.text("name") }
    @Before fun clean() { for (a in core("settings").list("accounts")) core("account.remove", "id" to a.text("id")) }

    @Test fun aDayOffIsAddedAndDeleted() {
        open("daysoff").use { wait("Days off"); press(hasContentDescription("Add")); wait("Special day"); rule.onNode(hasSetTextAction() and hasText("Name")).performTextInput("Snow day"); press(hasText("Add") and hasClickAction())
            rule.waitUntil(8000) { ahead() == listOf("Snow day") }; press(hasContentDescription("Delete Snow day")); rule.waitUntil(8000) { ahead().isEmpty() } }
    }
    @Test fun aFocusSessionStartsPausesAndEnds() {
        fun on() = core("focus").obj("focus")?.obj("on")
        open("focus").use { press(hasText("Start") and hasClickAction()); rule.waitUntil(8000) { on() != null }; press(hasText("Pause")); rule.waitUntil(8000) { on()?.flag("paused") == true }; press(hasText("Stop")); rule.waitUntil(8000) { on() == null } }
    }
    @Test fun aProjectHasStepsThatAreTickedOff() {
        core("account.sample"); core("project.save", "name" to "Science fair", "day" to "2026-12-04"); val id = core("projects").list("projects").first { it.text("name") == "Science fair" }.text("id")
        open("projects").use { press(hasText("Science fair") and hasClickAction()); wait("Add a step, such as Draft friday"); core("step.add", "id" to id, "text" to "Build the tank friday"); val s = core("project", "id" to id).list("steps").single(); assertEquals("Build the tank", s.text("title")); assertTrue(s.has("due"))
            core("step.done", "id" to id, "step" to s.text("id"), "done" to true); assertTrue(core("project", "id" to id).list("steps").single().flag("done")) }
    }
    @Test fun classTimesAreShownAndCopied() {
        core("account.sample"); val days = core("timetable").obj("table")!!.list("days"); assertTrue(days.size > 1); core("timetable.block.delete", "id" to days[1].list("blocks").last().text("id"))
        core("timetable.copy", "from" to days[0].text("id"), "day" to days[1].text("id")); val now = core("timetable").obj("table")!!.list("days"); assertEquals(now[0].list("blocks").map { it.text("times") }, now[1].list("blocks").map { it.text("times") })
        open("times").use { wait("Class times"); wait("Biology 2") }
    }
    @Test fun triedGradesChangeTheSumAndNothingElse() {
        core("account.sample"); val before = core("gpa"); val x = before.list("courses").first { it.has("letter") }; val tried = core("gpa", "tried" to mapOf(x.text("id") to "F")); assertNotEquals(before.text("unweighted"), tried.text("unweighted")); assertEquals(before.text("unweighted"), core("gpa").text("unweighted"))
        open("grades").use { wait(before.text("unweighted")) }
    }
    @Test fun aReportShowsAllItWouldSendAndNamesNothing() {
        open("report").use { rule.waitUntil(8000) { rule.onAllNodesWithTag("facts").fetchSemanticsNodes().isNotEmpty() }; val t = rule.onNodeWithTag("facts").fetchSemanticsNode().config[androidx.compose.ui.semantics.SemanticsProperties.Text].joinToString(); assertTrue(t, t.contains("Nexus for Android") && t.contains("assignments"))
            for (x in core("courses").list("courses").map { it.text("name") } + listOf("schoology.com", "Cell respiration")) assertFalse(x, t.contains(x)) }
        val w = app.nexus.student.system.Trouble.words(IllegalStateException("the essay about my grandmother")); assertFalse(w.contains("grandmother")); assertTrue(w.contains("ToolFlowTests.kt"))
    }
}
