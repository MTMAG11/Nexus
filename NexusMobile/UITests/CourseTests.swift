import XCTest
import NexusCore

/// The course as a place to work in: materials as the school arranges them, grades in full, and everything else a course has.
final class CourseTests: PhoneCase {
    /// Covered everywhere at once, still covered after a restart, and back with one touch: nothing was lost.
    func testGradesAreCoveredEverywhereUntilShownAgain() {
        launch(); tab("Courses"); see("grade-eye").tap(); expect("the eye says what it does next") { self.el("grade-eye").label == "Show grades" }; shot("covered-courses")
        press("course-Biology 2"); press("section-grades"); see("show-grades"); gone("grade"); shot("covered-course")
        again(); tab("Courses"); expect("still covered after a restart") { self.el("grade-eye").label == "Show grades" }
        press("course-Biology 2"); press("section-grades"); press("show-grades"); see("grade")
    }
    /// The star on a row puts it on top, once, and takes it down again.
    func testAStarOnARowPutsItInPrioritized() {
        launch(); tab("Tasks"); let star = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'star-' AND label BEGINSWITH 'Prioritize: '")).firstMatch; XCTAssertTrue(star.waitForExistence(timeout: 8)); let id = star.identifier; star.tap()
        text("Prioritized"); expect("it is there once") { self.app.buttons.matching(identifier: id).count == 1 && self.el(id).label.hasPrefix("Remove") }; shot("prioritized"); el(id).tap(); expect("taken down") { self.el(id).label.hasPrefix("Prioritize: ") }
    }
    private func lab(_ path: String) { let e = expectation(description: path); URLSession.shared.dataTask(with: URL(string: Self.lab + path)!) { _, r, _ in if (r as? HTTPURLResponse)?.statusCode == 200 { e.fulfill() } }.resume(); wait(for: [e], timeout: 5) }

    func testMaterialsGradesAndSections() {
        launch(); tab("Courses"); press("course-Biology 2"); see("folder-Unit 5"); shot("course-materials"); press("folder-Unit 5"); see("material-Notes, week 1.pdf"); shot("folder"); press("folder-Labs"); see("material-Lab safety.pdf"); back(); back()
        press("section-grades"); see("grade"); press("graded-Lab: enzymes"); back(); shot("course-grades"); text("Label every axis"); app.swipeDown(); app.swipeDown(); press("what-if"); press("graded-Cell respiration lab report")
        let s = see("try-score"); s.tap(); s.typeText("10"); app.buttons["try"].tap(); let w = see("would-be"); XCTAssertTrue(w.label.contains("%"), w.label); app.swipeDown(); shot("what-if"); press("what-if"); see("grade")
        // Pinned beside the first two, the same in another course, and kept.
        app.buttons["section-more"].tap(); app.buttons["Arrange…"].tap(); press("pin-members"); shot("arrange"); app.buttons["Done"].tap(); see("section-members"); back(); press("course-Algebra 2"); see("section-members"); again(); tab("Courses"); press("course-Biology 2"); see("section-members")
        app.buttons["section-more"].tap(); XCTAssertTrue(app.buttons["Updates (2)"].waitForExistence(timeout: 4)); app.buttons["Updates (2)"].tap(); text("Lab groups are posted"); shot("updates")
    }
    /// A file deep in a course's folders is found from the search, with where it lies, and its folder opens from there.
    func testFindingAFile() {
        launch(); tab("Tasks"); let field = app.searchFields.firstMatch; if !field.waitForExistence(timeout: 3) { app.swipeDown() }
        field.tap(); field.typeText("lab saf"); let hit = see("found-material-Lab safety.pdf"); XCTAssertTrue(hit.label.contains("Unit 5"), hit.label); shot("find-file")
        field.buttons.firstMatch.tap(); field.typeText("labs"); press("found-material-Labs"); see("material-Lab safety.pdf"); shot("found-folder")
        tab("Courses"); see("course-Biology 2"); shot("courses"); app.searchFields.firstMatch.tap(); app.searchFields.firstMatch.typeText("week 1"); see("found-material-Notes, week 1.pdf"); shot("find-in-courses")
    }
    /// The course's picture is seen whole at the top, whatever the phone's own display settings make of the bar above it.
    func testTheCoursePicture() { launch(); tab("Courses"); press("course-Biology 2"); see("folder-Unit 5"); shot("header") }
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
        signIn(); press("read-now"); tab("Tasks"); see("row-Map quiz prep", 40)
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
    /// Words and a file are handed in on the school's own page, inside Nexus, and arrive as they were given. The invented school only.
    func testHandingInWordsAndAFile() {
        lab("/lab/reset"); chooseSchool(); signIn(); press("read-now"); tab("Tasks"); see("row-Read the chapter", 40).tap(); text("Answer the questions"); press("hand-in")
        let web = app.webViews.firstMatch, words = web.textViews["Your text"]; XCTAssertTrue(words.waitForExistence(timeout: 15)); words.tap(); words.typeText("The river floods twice a year.")
        let done = app.toolbars.buttons["Done"]; if done.exists { done.tap() }
        let file = web.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Your file' OR value CONTAINS 'no file' OR label CONTAINS 'no file'")); shot("hand-in-words")
        file.allElementsBoundByIndex.last { $0.isHittable }?.tap(); let library = app.buttons["Photo Library"].firstMatch; XCTAssertTrue(library.waitForExistence(timeout: 8), "the page's file button asks where from"); shot("hand-in-choices"); library.tap()
        let photo = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo'")).firstMatch; XCTAssertTrue(photo.waitForExistence(timeout: 20)); photo.tap()
        for b in ["Add", "Done"] { let x = app.buttons[b].firstMatch; if x.waitForExistence(timeout: 2), x.isHittable { x.tap(); break } }
        let send = web.buttons["Submit work"]; XCTAssertTrue(send.waitForExistence(timeout: 15)); expect("back on the page") { send.isHittable }; shot("hand-in-ready"); send.tap()
        let got = { (t: String) in web.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", t)).firstMatch }
        XCTAssertTrue(got("The river floods twice a year.").waitForExistence(timeout: 20)); XCTAssertTrue(got("bytes").exists, "the file arrived"); shot("handed-in"); app.buttons["Close"].firstMatch.tap(); see("hand-in")
    }
    /// A file and a folder are kept, found again under Courses, still there after a restart, and let go.
    func testBookmarks() {
        launch(); tab("Courses"); press("course-Biology 2"); func mark(_ id: String, _ what: String) { see(id).press(forDuration: 0.9); let b = app.buttons[what]; XCTAssertTrue(b.waitForExistence(timeout: 5)); b.tap(); XCTAssertTrue(b.waitForNonExistence(timeout: 5)) }
        mark("folder-Unit 5", "Bookmark"); press("folder-Unit 5"); mark("material-Notes, week 1.pdf", "Bookmark"); shot("bookmark-on-a-row"); again(); tab("Courses"); press("open-bookmarks"); see("bookmark-Notes, week 1.pdf"); shot("bookmarks")
        press("bookmark-Unit 5"); mark("material-Notes, week 1.pdf", "Remove Bookmark"); back(); gone("bookmark-Notes, week 1.pdf"); see("bookmark-Unit 5")
    }
    /// What people wrote, found where a student looks for it.
    func testInboxDiscussionsAndFeedback() {
        launch(); XCTAssertEqual(see("inbox").value as? String, "1 unread"); shot("today-bell"); el("inbox").tap(); text("Ms. Okafor commented on Lab"); shot("inbox-notifications")
        app.segmentedControls.buttons["Messages"].tap(); text("Robotics on Thursday"); see("compose"); shot("inbox-messages"); app.segmentedControls.buttons["Updates"].tap(); text("The library stays open"); text("Alder High School"); shot("inbox-updates")
        // A notification leads to Nexus's own screen of the thing, where there is one.
        app.segmentedControls.buttons["Notifications"].tap(); app.buttons.matching(NSPredicate(format: "label CONTAINS 'Introduce yourself has'")).firstMatch.tap(); text("We get there in Unit 6"); text("Teacher"); see("reply"); shot("discussion"); back()
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'commented on Lab'")).firstMatch.tap(); text("Good start. Say how"); shot("feedback"); press("rubric-0"); text("Every step, with amounts"); shot("rubric"); app.swipeUp(); text("Do we count the control tube?"); shot("comments"); back(); back()
        tab("Courses"); press("course-Biology 2"); press("material-Introduce yourself"); text("I want to see an enzyme"); back(); back(); find("open-groups")
        // A score that came in yesterday is on Today and leads to the grades, also of a course that is open at something else.
        press("course-Algebra 2"); see("section-materials"); tab("Today"); el("inbox").waitForExistence(timeout: 1) ? () : back(); press("new-grade"); see("grade"); XCTAssertTrue(el("section-grades").isSelected); shot("new-grade")
    }
    /// The same through the page readers, from the invented school.
    func testReadingWhatPeopleWrote() {
        lab("/lab/reset"); chooseSchool()
        signIn(); press("read-now"); tab("Tasks"); see("row-Map quiz prep", 40)
        tab("Courses"); press("course-World History"); see("folder-Unit 2: Rivers", 20); app.buttons["section-more"].tap(); app.buttons["Assignments"].tap(); XCTAssertTrue(app.buttons["Arrange…"].waitForNonExistence(timeout: 4)); sleep(1); press("row-Read the chapter"); text("Say which source page 12", 20); press("rubric-0"); text("Two or more sources"); app.swipeUp(); text("Is page 20 included?"); shot("real-feedback"); back()
        press("section-materials"); press("material-Which river mattered most?"); text("Mohenjo-daro", 15); shot("real-discussion"); back(); press("material-Before you read"); text("Posts appear once you have posted", 15); back()
        tab("Today"); expect("the bell says a message is new") { self.el("inbox").value as? String == "1 unread" }; el("inbox").tap(); text("Chapter 4 reading and two", 15); app.segmentedControls.buttons["Messages"].tap(); text("Could you bring it on Friday?", 15); shot("real-messages")
        app.segmentedControls.buttons["Updates"].tap(); text("Bring your river map", 15)
        press2("Read all"); text("Bring a pencil", 15); press("post-comments"); text("Which Friday?"); shot("real-post")
    }
    /// The school's own form. A touch while its page is still moving takes no keyboard, so each field is touched until it has it.
    private func signIn() { let u = app.webViews.textFields.firstMatch, p = app.webViews.secureTextFields.firstMatch; XCTAssertTrue(u.waitForExistence(timeout: 15)); focus(u); u.typeText("alice"); focus(p); p.typeText("invented\n") }
    private func press2(_ label: String) { let b = app.buttons[label]; for _ in 0..<6 where !b.isHittable { app.swipeUp(velocity: .slow) }; b.tap() }
}
