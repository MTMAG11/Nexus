import XCTest
import NexusCore

/// The course as a place to work in: materials as the school arranges them, grades in full, and everything else a course has.
final class CourseTests: PhoneCase {
    private func lab(_ path: String) { let e = expectation(description: path); URLSession.shared.dataTask(with: URL(string: Self.lab + path)!) { _, r, _ in if (r as? HTTPURLResponse)?.statusCode == 200 { e.fulfill() } }.resume(); wait(for: [e], timeout: 5) }

    func testMaterialsGradesAndSections() {
        launch(); tab("Courses"); press("course-Biology 2"); see("folder-Unit 5"); shot("course-materials"); press("folder-Unit 5"); see("material-Notes, week 1.pdf"); shot("folder"); press("folder-Labs"); see("material-Lab safety.pdf"); back(); back()
        press("section-grades"); see("grade"); press("graded-Lab: enzymes"); back(); shot("course-grades"); text("Label every axis"); app.swipeDown(); app.swipeDown(); press("what-if"); press("graded-Cell respiration lab report")
        let s = see("try-score"); s.tap(); s.typeText("10"); app.buttons["try"].tap(); let w = see("would-be"); XCTAssertTrue(w.label.contains("%"), w.label); app.swipeDown(); shot("what-if"); press("what-if"); see("grade")
        // Pinned beside the first two, the same in another course, and kept.
        app.buttons["section-more"].tap(); app.buttons["Arrange…"].tap(); press("pin-members"); shot("arrange"); app.buttons["Done"].tap(); see("section-members"); back(); press("course-Algebra 2"); see("section-members"); again(); tab("Courses"); press("course-Biology 2"); see("section-members")
        app.buttons["section-more"].tap(); XCTAssertTrue(app.buttons["Updates (2)"].waitForExistence(timeout: 4)); app.buttons["Updates (2)"].tap(); text("Lab groups are posted"); shot("updates")
    }
    /// A class on Today, a row or a link opens a course while another is open. It showed the first one's folders under the second one's name (2026-12-27).
    func testOneCourseOverAnother() {
        launch(); tab("Courses"); press("course-Biology 2"); see("folder-Unit 5"); press("section-grades"); press("what-if")
        tab("Tasks"); see("row-Chapter 12 reading questions").press(forDuration: 0.9); app.buttons["Open course"].tap()
        see("section-materials"); expect("a course opens at its materials") { !self.el("what-if").exists }
        see("folder-Chapter 3"); gone("folder-Unit 5")
    }
    private func back() { app.navigationBars.buttons.element(boundBy: 0).tap() }

    /// Against the invented school, so through the page readers and a real web session.
    func testReadingACourse() {
        lab("/lab/reset"); chooseSchool()
        let u = app.webViews.textFields.firstMatch; XCTAssertTrue(u.waitForExistence(timeout: 15)); u.tap(); u.typeText("alice"); let p = app.webViews.secureTextFields.firstMatch; p.tap(); p.typeText("invented\n"); press("read-now"); tab("Tasks"); see("row-Map quiz prep", 40)
        tab("Courses"); press("course-World History"); see("folder-Unit 2: Rivers"); see("material-River notes.pdf"); see("material-Map quiz prep"); press("unread"); shot("unread"); app.buttons["Close"].firstMatch.tap()
        app.swipeDown(); app.swipeDown(); press("folder-Unit 2: Rivers"); see("material-Field trip photos"); press("folder-Primary sources"); see("material-Letter from 1874.pdf"); press("folder-Letters"); see("material-Reading a letter"); shot("deep"); back(); back(); back()
        press("section-grades"); text("Strong thesis", 15); shot("real-grades")
        app.buttons["section-more"].tap(); app.buttons["Updates (3)"].tap(); text("Bring your river map", 15); app.buttons["Read all"].tap(); press2("Earlier updates"); text("Welcome to World History"); text("Old atlas"); see("post-pictures"); shot("real-updates")       // what a teacher writes is often only a link or a picture (seen on 2026-12-27)
        app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast); app.buttons["section-more"].tap(); app.buttons["Members"].tap(); text("Dana Okafor", 15); XCTAssertTrue(app.buttons["Message Dana Okafor"].exists); shot("members")
        app.buttons["section-more"].tap(); app.buttons["Drawing Board"].tap(); XCTAssertTrue(app.webViews.firstMatch.waitForExistence(timeout: 15), "a tool opens inside Nexus"); shot("tool"); app.buttons["Close"].firstMatch.tap()
        // The work itself: all of its text, what was handed in, and the way to hand in, which opens the school's own page.
        app.buttons["section-more"].tap(); app.buttons["Assignments"].tap(); XCTAssertTrue(app.buttons["Arrange…"].waitForNonExistence(timeout: 4)); sleep(1); press("row-Read the chapter"); text("Answer the questions"); text("On time", 15); see("hand-in").tap(); XCTAssertTrue(app.webViews.staticTexts["Hand in"].waitForExistence(timeout: 15)); shot("hand-in"); app.buttons["Close"].firstMatch.tap(); shot("work")
        // Without a signal the pages that were read are still here, and it says so.
        lab("/lab/set?down=on"); again(["-schoolsearch", Self.lab]); tab("Courses"); press("course-World History"); see("folder-Unit 2: Rivers"); press("folder-Unit 2: Rivers"); see("material-Field trip photos"); lab("/lab/set?down=off")
    }
    private func press2(_ label: String) { let b = app.buttons[label]; for _ in 0..<6 where !b.isHittable { app.swipeUp(velocity: .slow) }; b.tap() }
}
