import XCTest

/// Class times, GPA and reminders.
final class MoreTests: PhoneCase {
    private func settings(_ id: String) { app.buttons["settings"].tap(); press(id) }
    private func leave() { app.navigationBars.buttons.firstMatch.tap(); app.buttons["Done"].tap() }
    func testClassTimesFromNothing() {
        launch(nil); press("start-local"); settings("class-times"); press("make-times"); see("day-times-Every day"); shot("class-times"); press("days-off"); press("add-off"); let f = see("closed-name"); f.tap(); f.typeText("Snow day"); press("add-days"); see("special-Snow day")
        app.navigationBars.buttons.firstMatch.tap(); leave(); again(); settings("breaks"); see("special-Snow day")
    }
    func testChangeAClass() {
        launch(); settings("class-times"); shot("class-times-sample"); press("day-times-A day"); see("class-Period 1"); shot("day-times"); app.navigationBars.buttons.firstMatch.tap(); app.staticTexts["Spanish 3"].firstMatch.tap(); let r = see("room"); r.tap(); r.typeText(" B"); app.buttons["save-class"].tap(); text("Room 131 B")
    }
    func testGPAAndWhatIf() {
        launch(); tab("Courses"); app.buttons["open-gpa"].tap(); let g = see("gpa").label; XCTAssertNotNil(Double(g), g); shot("gpa"); press("try-Algebra 2"); app.buttons["F"].firstMatch.tap(); text("What if"); XCTAssertLessThan(Double(see("gpa").label)!, Double(g)!); shot("gpa-what-if")
        app.buttons["Back to my grades"].tap(); XCTAssertEqual(see("gpa").label, g)
    }
    /// A whole winter break in three touches, a short day, and what the school publishes. Deadlines in the break stay.
    func testBreaksAndTheSchoolsCalendar() {
        launch(args: ["-schoolcalendar", Self.lab + "/lab/school.ics"]); settings("breaks"); press("usual-Winter break"); press("add-days"); says("special-Winter break", "Dec 21"); shot("days-off")
        press("add-short"); app.segmentedControls.buttons["Starts late"].tap(); shot("short-day"); press("add-days"); says("special-Late start", "Now"); shot("late-start")
        press("import-days"); press("read-calendar"); says("found-Spring Break", "No school"); XCTAssertFalse(el("found-Winter Concert").exists); shot("school-calendar"); press("add-found"); see("special-Teacher Work Day"); leave()
        tab("Calendar"); app.segmentedControls.buttons["Month"].tap(); app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Tuesday, December 22")).firstMatch.tap(); says("closed-day", "Winter break"); shot("month-break")
        launch(nil, reset: false, now: "2026-12-22T18:20:00Z"); text("No school today"); shot("today-break"); XCTAssertFalse(el("now").exists)
        tab("Tasks"); XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'tick-'")).firstMatch.waitForExistence(timeout: 5), "work is still there in a break")
    }
    func testOneClassIsCancelled() {
        launch(); let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Spanish 3, Room'")).firstMatch; XCTAssertTrue(row.waitForExistence(timeout: 5)); row.press(forDuration: 1.2); app.buttons["Cancelled today"].tap(); XCTAssertTrue(row.waitForNonExistence(timeout: 5)); shot("cancelled"); app.buttons["Undo"].tap(); XCTAssertTrue(row.waitForExistence(timeout: 5))
    }
}
