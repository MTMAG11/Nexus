package app.nexus.student

import android.app.Activity
import android.content.Intent
import android.view.View
import android.view.ViewGroup
import android.webkit.WebView
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.test.core.app.ActivityScenario
import androidx.test.core.app.ApplicationProvider
import app.nexus.student.core.Core
import app.nexus.student.core.J
import app.nexus.student.school.SchoolWeb
import org.junit.*
import org.junit.Assert.*
import java.net.URL
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/** Signing in to a school and reading it, through the real screens and the real WebView, at an invented school on the computer (NexusMobile/lab/server.py; scripts/android-app.sh test starts it). */
@OptIn(ExperimentalTestApi::class)
class SchoolFlowTests {
    @get:Rule val rule = createEmptyComposeRule()
    private val c = ApplicationProvider.getApplicationContext<android.app.Application>()
    private fun core(what: String, vararg a: Pair<String, Any?>): J = Core.now(c, what, *a)
    private fun lab(path: String): String = URL("http://127.0.0.1:8765/lab/$path").openConnection().run { connectTimeout = 4000; readTimeout = 8000; getInputStream().use { it.readBytes().decodeToString() } }
    private fun open(place: String? = "signin") = ActivityScenario.launch<MainActivity>(Intent(c, MainActivity::class.java).apply { place?.let { putExtra("open", it) } })
    private fun seen() = try { rule.onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsProperties.Text)).fetchSemanticsNodes().take(30).joinToString(" | ") { n -> n.config[SemanticsProperties.Text].joinToString() } } catch (x: Throwable) { "$x" }
    private fun wait(text: String, sub: Boolean = false, ms: Long = 20_000) { try { rule.waitUntilAtLeastOneExists(hasText(text, substring = sub), ms) } catch (e: ComposeTimeoutException) { throw AssertionError("“$text” did not come. On the screen: ${seen()}", e) } }
    private fun school() = core("state").obj("school")!!
    /** The rule's own waiting: it keeps the screen drawing, a plain sleep would stop it. */
    private fun until(what: String, ms: Long = 30_000, ok: () -> Boolean) { try { rule.waitUntil(ms) { Thread.sleep(60); ok() } } catch (e: ComposeTimeoutException) { throw AssertionError("$what. The school: ${school().o}. On the screen: ${seen()}", e) } }

    private fun webs(v: View, all: MutableList<WebView> = mutableListOf()): List<WebView> { if (v is WebView) all += v else if (v is ViewGroup) for (i in 0 until v.childCount) webs(v.getChildAt(i), all); return all }
    private fun js(s: ActivityScenario<MainActivity>, code: String): String? { var out: String? = null; val l = CountDownLatch(1); s.onActivity { a: Activity -> val w = webs(a.window.decorView).lastOrNull(); if (w == null) l.countDown() else w.evaluateJavascript(code) { out = it; l.countDown() } }; l.await(5, TimeUnit.SECONDS); return out }
    /** Types into the school's own form as a person does, and sends it. */
    private fun fill(s: ActivityScenario<MainActivity>, user: String) { until("No form came", 20_000) { js(s, "!!document.querySelector('input[name=user]')") == "true" }; js(s, "document.querySelector('input[name=user]').value='$user';document.querySelector('input[name=pass]').value='x';document.querySelector('form').submit();0") }
    private fun pick() { wait("Sign in to Schoology"); rule.waitUntilAtLeastOneExists(hasSetTextAction(), 8000); rule.onNode(hasSetTextAction()).performTextInput("Alder"); wait("Alder High School"); rule.onNodeWithText("Alder High School").performClick() }
    private fun signIn(user: String, form: Boolean = true) = open().also { s -> pick(); if (form) fill(s, user); wait("You’re signed in"); rule.onNodeWithText("Continue").performClick(); until("It never read") { school().let { it.flag("signedIn") && !it.flag("reading") && it.has("last") } } }

    @Before fun clean() { SchoolWeb.testing = true; lab("reset"); for (a in core("settings").list("accounts")) core("account.remove", "id" to a.text("id")) }
    @After fun after() { runCatching { lab("reset") }; SchoolWeb.testing = false }

    @Test fun theSchoolsOwnFormLeadsToTheStudentsWork() {
        signIn("alice").use { s ->
            assertEquals("4242", school().text("user")); assertTrue(core("courses").list("courses").isNotEmpty()); assertTrue(core("tasks", "filter" to "all").list("sections").isNotEmpty()); assertEquals("0", lab("posts").let { if (it == "1") "0" else it })
            val course = core("courses").list("courses").first { it.text("name").contains("World History") }
            rule.onNodeWithTag("tab-Courses").performClick(); wait("World History", true); rule.onAllNodesWithText("World History", substring = true).onFirst().performClick(); wait("Materials"); rule.onNodeWithText("Materials").performClick()
            until("No materials") { core("school.page", "kind" to "materials", "course" to course.text("id")).obj("page")?.list("items")?.isNotEmpty() == true }
            rule.onNodeWithText("Grades").performClick(); rule.onNodeWithText("Updates").performClick(); rule.onNodeWithText("People").performScrollTo().performClick(); wait("Teacher", true)
            s.recreate(); assertTrue(school().flag("signedIn"))
        }
    }
    @Test fun anotherSiteThatKnowsThePersonIsEnough() { lab("set?sso=silent"); signIn("alice").use { assertEquals("4242", school().text("user")); lab("expire?alice"); core("school.read"); until("It did not sign in again by itself") { !school().flag("reading") }; assertFalse(school().o.toString(), school().flag("signedOut")) } }
    @Test fun aSiteThatAsksIsAnsweredByThePersonOnly() { lab("set?sso=ask"); signIn("alice").use { lab("expire?alice"); runCatching { core("school.read") }; until("It should say so") { school().flag("signedOut") }; assertTrue(core("courses").list("courses").isNotEmpty()); assertTrue(core("tasks", "filter" to "all").list("sections").isNotEmpty()) } }
    @Test fun anEndedSessionIsSaidAndMended() {
        signIn("alice").use { s ->
            val had = core("tasks", "filter" to "all").list("sections").sumOf { it.int("count") }; lab("expire?alice"); runCatching { core("school.read") }; until("It should say so") { school().flag("signedOut") }; assertEquals(had, core("tasks", "filter" to "all").list("sections").sumOf { it.int("count") })
            s.recreate(); wait("Sign in"); rule.onNodeWithText("Sign in").performClick(); fill(s, "alice"); until("Not mended") { school().let { !it.flag("signedOut") && !it.flag("reading") && !it.has("problem") } }; assertEquals(1, core("settings").list("accounts").size)
        }
    }
    @Test fun someoneElseSigningInGetsAnAccountOfTheirOwn() {
        signIn("alice").use { s ->
            val first = core("state").obj("account")!!.text("id"); core("capture", "text" to "Only for Alice"); lab("expire?alice"); runCatching { core("school.read") }; s.recreate(); wait("Sign in"); rule.onNodeWithText("Sign in").performClick(); fill(s, "bob")
            wait("That is a different account"); rule.onNodeWithText("Open it as another account").performClick(); until("No second account") { school().let { it.maybe("user") == "5353" && !it.flag("reading") } }; assertEquals(2, core("settings").list("accounts").size)
            assertFalse(core("tasks", "filter" to "all").o.toString().contains("Only for Alice")); core("account.use", "id" to first); assertEquals("4242", school().text("user")); assertTrue(core("tasks", "filter" to "all").o.toString().contains("Only for Alice"))
        }
    }
    @Test fun withoutAConnectionEverythingStaysAndIsSaid() { signIn("alice").use { val had = core("courses").list("courses").size; lab("set?down=on"); runCatching { core("school.read") }; until("Not said") { school().has("problem") && !school().flag("reading") }; assertFalse(school().flag("signedOut")); assertEquals(had, core("courses").list("courses").size); lab("set?down=off"); core("school.read"); until("Still wrong") { !school().has("problem") && !school().flag("reading") } } }
    @Test fun signingOutEndsTheSessionAndKeepsTheWork() { signIn("alice").use { val had = core("courses").list("courses").size; core("school.signout"); assertFalse(school().flag("signedIn")); assertEquals(had, core("courses").list("courses").size); val before = lab("asked"); runCatching { core("school.read") }; assertEquals("It asked the school again", before, lab("asked")); assertFalse(school().flag("signedIn")) } }
    /** Not a check: pictures of every screen for a person to look at (-e shots yes). They land in the app's own folder. */
    @Test fun pictures() {
        val a = androidx.test.platform.app.InstrumentationRegistry.getArguments(); Assume.assumeTrue(a.getString("shots") != null); val dark = a.getString("shots") == "dark"; val to = java.io.File(c.getExternalFilesDir(null), "shots").apply { deleteRecursively(); mkdirs() }; var k = 0
        fun shot(name: String) { rule.waitForIdle(); Thread.sleep(500); rule.waitForIdle(); Thread.sleep(350); androidx.test.platform.app.InstrumentationRegistry.getInstrumentation().uiAutomation.takeScreenshot().compress(android.graphics.Bitmap.CompressFormat.PNG, 100, java.io.File(to, "%02d-$name.png".format(k++)).outputStream()) }
        fun tap(t: String, sub: Boolean = false) { wait(t, sub); rule.onAllNodesWithText(t, substring = sub).onFirst().performClick() }; fun icon(t: String) = rule.onAllNodesWithContentDescription(t).onFirst().performClick()
        fun part(name: String, body: () -> Unit) = try { body() } catch (e: Throwable) { println("$name: $e"); android.util.Log.w("shots", "$name: ${e.message?.take(300)}"); shot("$name-wrong") }
        open(null).use { shot("welcome") }
        open().use { s -> pick(); until("form") { js(s, "!!document.querySelector('input[name=user]')") == "true" }; shot("school-page"); fill(s, "alice"); wait("You’re signed in"); shot("signed-in"); rule.onNodeWithText("Continue").performClick(); until("read") { school().let { it.has("last") && !it.flag("reading") } }
            if (dark) core("wear", "theme" to "neon-alley"); shot("today") }
        val course = core("courses").list("courses").first { it.text("name").contains("World History") }.text("id")
        core("timetable.new", "kind" to "rotation", "cycle" to 3, "count" to 5, "first" to 500, "length" to 50, "gap" to 5); core("project.save", "name" to "Science fair", "day" to "2026-12-18", "color" to "#2AA39A")
        core("projects").list("projects").first().text("id").let { p -> for (x in listOf("Question", "Experiment friday", "Poster")) core("step.add", "id" to p, "text" to x); core("note.save", "title" to "Ideas", "body" to "Plants and music", "project" to p); core("capture", "text" to "Buy seeds tomorrow", "project" to p) }
        for (x in listOf("today", "tasks", "courses", "calendar", "inbox", "grades", "projects", "times", "daysoff", "focus", "settings", "appearance", "sharing", "report", "search")) part(x) { open(x).use { Thread.sleep(900); shot(x)
            when (x) { "inbox" -> for (t in listOf("Messages", "Notifications")) { tap(t); Thread.sleep(700); shot("inbox-$t") }; "projects" -> { tap("Science fair"); shot("project") }; "focus" -> { tap("Start"); shot("focus-running"); tap("Stop") }; "times" -> { tap("Add to this day"); shot("times-add") }; "daysoff" -> { icon("Add"); shot("daysoff-add") }; "grades" -> { rule.onAllNodesWithText("%", substring = true).onFirst().performClick(); shot("grades-open") }; "settings" -> { rule.onAllNodes(hasScrollAction()).onFirst().performTouchInput { swipeUp() }; shot("settings-2") } } } }
        part("course") { open("course/$course").use { Thread.sleep(700); shot("course"); for (t in listOf("Materials", "Updates", "Grades")) { tap(t); Thread.sleep(900); shot("course-$t") }; part("whatif") { tap("What if"); shot("course-whatif") }; rule.onNodeWithText("People").performScrollTo().performClick(); Thread.sleep(700); shot("course-people") } }
        part("work") { val w = core("tasks", "filter" to "all").list("sections").flatMap { it.list("items") }.first { it.text("title") == "Read the chapter" }; open("work/${w.text("ref")}").use { Thread.sleep(1500); shot("work"); icon("Set time aside"); shot("plan") } }
        android.util.Log.w("shots", "done $k")
    }
    @Test fun leavingBeforeTheEndLeavesNothing() { open().use { s -> pick(); until("No form came") { js(s, "!!document.querySelector('input[name=user]')") == "true" }; rule.onNodeWithContentDescription("Back").performClick(); wait("Pick it on Schoology’s own page"); assertTrue(core("settings").list("accounts").isEmpty()) } }
}
