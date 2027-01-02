import XCTest

/// What an iPad's width is used for. Skipped on a phone.
final class PadTests: PhoneCase {
    override func setUpWithError() throws { try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .pad, "for an iPad") }
    func testWorkOpensBesideTheList() {
        launch(); shot("iPad, today"); app.buttons["Tasks"].firstMatch.tap(); see("row-Chapter 12 reading questions").tap(); see("done"); XCTAssertTrue(el("row-Practice piano, 30 minutes").isHittable, "the list is still there"); shot("iPad, tasks")
        see("row-Practice piano, 30 minutes").tap(); see("task-title"); see("done").tap(); XCTAssertTrue(el("task-title").exists)
        app.buttons["Calendar"].firstMatch.tap(); XCTAssertTrue(app.segmentedControls.buttons["Week"].exists, "a week says it is one"); let sunday = see("top-Problem set 3").frame, wednesday = see("top-Chapter 12 reading questions").frame; XCTAssertGreaterThan(wednesday.minX, sunday.maxX, "each day carries its own work"); shot("iPad, calendar"); app.buttons["Courses"].firstMatch.tap(); shot("iPad, courses"); press("course-Biology 2"); see("folder-Unit 5"); shot("iPad, course"); app.buttons["Grades"].firstMatch.tap(); see("gpa"); shot("iPad, grades"); app.buttons["Projects"].firstMatch.tap(); shot("iPad, projects"); app.buttons["Inbox"].firstMatch.tap(); shot("iPad, inbox")
        XCUIDevice.shared.orientation = .landscapeLeft; app.typeKey("1", modifierFlags: .command); see("day-line"); sleep(1); shot("iPad, today, wide"); press("side-Algebra 2"); see("course-options"); shot("iPad, course, wide"); press("side-fold"); app.typeKey("1", modifierFlags: .command); shot("iPad, folded"); press("side-fold"); press("customize"); still(el("try-system")); sleep(1); shot("iPad, studio"); app.buttons["studio-cancel"].tap(); gone("studio-cancel"); app.typeKey("n", modifierFlags: .command); see("new-task"); app.buttons["Cancel"].tap()
        app.typeKey("f", modifierFlags: [.command, .shift]); see("focus-start"); shot("iPad, focus")
    }
}
