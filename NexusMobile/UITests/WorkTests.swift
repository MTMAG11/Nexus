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
    /// The time is moved on another device while the title is being changed here: both stay.
    func testAChangeThatArrivesWhileEditingStays() {
        launch(args: ["-arrives", "Practice piano, 30 minutes"]); let began = Date(); tab("Tasks"); says("row-Practice piano, 30 minutes", "7:00"); press("row-Practice piano, 30 minutes")
        let title = see("task-title"); title.tap(); title.typeText("Soon: "); XCTAssertLessThan(Date().timeIntervalSince(began), 29, "typed before it arrives")
        Thread.sleep(forTimeInterval: max(0, 34 - Date().timeIntervalSince(began))); app.buttons["save"].tap(); see("done"); app.navigationBars.buttons.firstMatch.tap()
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'row-' AND identifier CONTAINS 'Soon: '")).firstMatch; XCTAssertTrue(row.waitForExistence(timeout: 8), "the new title")
        says(row.identifier, "8:00", "the time that arrived stays")
    }
    func testSearchAndFilter() {
        launch(); tab("Tasks"); let s = app.searchFields.firstMatch; XCTAssertTrue(s.waitForExistence(timeout: 8)); s.tap(); s.typeText("vocab"); see("row-Vocabulario, unidad 6"); gone("row-Reflection journal")
        s.typeText("zzz"); text("No Results"); shot("no-results")
        again(); tab("Tasks"); app.segmentedControls.buttons["My tasks"].tap(); see("row-Print permission slip"); gone("row-Reflection journal"); app.segmentedControls.buttons["Schoolwork"].tap(); see("row-Reflection journal"); gone("row-Print permission slip")
    }
    func testPriorityAndDelete() {
        launch(); tab("Tasks"); let r = see("row-Print permission slip"); r.press(forDuration: 1); app.buttons["Make a priority today"].tap(); app.swipeDown(); XCTAssertTrue(app.staticTexts["Priorities"].waitForExistence(timeout: 6)); shot("priority")
        el("row-Print permission slip").press(forDuration: 1); app.buttons["Delete"].tap(); gone("row-Print permission slip"); press("undo"); see("row-Print permission slip")
    }
    func testSeveralAtOnceAndBack() {
        launch(); tab("Tasks"); app.buttons["Filter by course"].tap(); app.buttons["Choose several"].tap()
        see("choose-Email Ms. Okafor about the lab partner").tap(); see("choose-Practice piano, 30 minutes").tap(); see("choose-Chapter 12 reading questions").tap(); XCTAssertTrue(app.navigationBars["3 chosen"].exists); shot("Several chosen")
        see("several-move").tap(); app.buttons["Tomorrow"].tap(); see("undo"); text("Moved 2"); see("row-Chapter 12 reading questions"); shot("Several moved"); see("undo").tap(); see("tick-Practice piano, 30 minutes")
        app.buttons["Filter by course"].tap(); app.buttons["Choose several"].tap(); see("choose-Practice piano, 30 minutes").tap(); see("choose-Chapter 12 reading questions").tap(); see("several-done").tap(); gone("row-Chapter 12 reading questions"); see("undo").tap(); see("row-Chapter 12 reading questions")
    }
    func testALineKnowsRepeatsAndCourses() {
        launch(); see("add-task").tap(); addTask("Bio flashcards every monday at 5pm"); text("Every week"); XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Biology'")).firstMatch.exists); shot("A line understood"); addNow()
        tab("Tasks"); find("row-Bio flashcards").tap(); text("Weekly"); text("Biology 2")
    }
}
