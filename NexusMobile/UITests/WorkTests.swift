import XCTest

final class WorkTests: PhoneCase {
    func testAddFromTodayAndKeep() {
        launch(); press("add-task"); addTask("Print poem friday 4pm !high")
        text("Fri, Dec 18, 4:00"); shot("typed"); addNow(); shot("added"); tab("Tasks"); find("row-Print poem"); says("row-Print poem", "Fri 4:00")
        again(); tab("Tasks"); find("row-Print poem"); says("row-Print poem", "Fri 4:00", "after a relaunch")
    }
    func testFinishUndoAndKeep() {
        launch(); tab("Tasks"); press("tick-Reflection journal"); gone("row-Reflection journal"); shot("done-notice"); press("undo"); see("row-Reflection journal", 6, "undo brings it back")
        press("tick-Reflection journal"); gone("row-Reflection journal"); again(); tab("Tasks"); see("row-Chapter 12 reading questions"); XCTAssertFalse(el("row-Reflection journal").exists, "stays done after a relaunch")
        app.segmentedControls.buttons["Done"].tap(); see("row-Reflection journal"); press("tick-Reflection journal"); app.segmentedControls.buttons["All"].tap(); see("row-Reflection journal", 6, "and can be reopened")
    }
    /// A repeating task: finishing one makes the next, once.
    func testRepeatingTask() {
        launch(); tab("Tasks"); app.segmentedControls.buttons["My tasks"].tap(); press("tick-Practice piano, 30 minutes"); find("row-Practice piano, 30 minutes"); says("row-Practice piano, 30 minutes", "7:00")
        XCTAssertEqual(app.descendants(matching: .button).matching(identifier: "tick-Practice piano, 30 minutes").count, 1, "one next, not two")
    }
    func testEditDeadlines() {
        launch(); tab("Tasks"); press("row-Print permission slip"); let title = see("task-title"); title.tap(); title.typeText("Soon: ")
        app.swipeUp(velocity: .slow); if !app.switches["Time"].firstMatch.isHittable { app.swipeDown() }
        app.switches["Time"].switches.firstMatch.tap(); app.buttons["save"].tap(); see("done")
        again(); tab("Tasks"); let row = app.descendants(matching: .any).matching(NSPredicate(format: "identifier CONTAINS 'Print permission slip' AND identifier BEGINSWITH 'row-'")).firstMatch; XCTAssertTrue(row.waitForExistence(timeout: 8)); XCTAssertTrue(row.label.contains("M"), "it has a time now: \(row.label)")
        // Schoology's work: the date is the student's own copy, and a new reading does not take it back.
        press("row-Quadratics problem set 4"); app.buttons["edit"].tap(); see("has-date"); app.switches["has-date"].switches.firstMatch.tap(); app.buttons["save"].tap(); text("No due date")
        again(["-school", "ok"]); tab("Tasks"); find("row-Quadratics problem set 4"); press("row-Quadratics problem set 4"); text("No due date")
    }
    func testSearchAndFilter() {
        launch(); tab("Tasks"); let s = app.searchFields.firstMatch; XCTAssertTrue(s.waitForExistence(timeout: 8)); s.tap(); s.typeText("vocab"); see("row-Vocabulario, unidad 6"); gone("row-Reflection journal")
        s.typeText("zzz"); text("No Results"); shot("no-results")
        again(); tab("Tasks"); app.segmentedControls.buttons["My tasks"].tap(); see("row-Print permission slip"); gone("row-Reflection journal"); app.segmentedControls.buttons["Schoolwork"].tap(); see("row-Reflection journal"); gone("row-Print permission slip")
    }
    func testPriorityAndDelete() {
        launch(); tab("Tasks"); let r = see("row-Print permission slip"); r.press(forDuration: 1); app.buttons["Make a priority today"].tap(); XCTAssertTrue(app.staticTexts["Priorities"].waitForExistence(timeout: 6)); shot("priority")
        el("row-Print permission slip").press(forDuration: 1); app.buttons["Delete"].tap(); gone("row-Print permission slip"); press("undo"); see("row-Print permission slip")
    }
}
