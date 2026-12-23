import XCTest

/// Class times, GPA and reminders.
final class MoreTests: PhoneCase {
    private func settings(_ id: String) { app.buttons["settings"].tap(); press(id) }
    private func leave() { app.navigationBars.buttons.firstMatch.tap(); app.buttons["Done"].tap() }
    func testClassTimesFromNothing() {
        launch(nil); press("start-local"); settings("class-times"); press("make-times"); see("day-times-Every day"); shot("class-times"); press("no-school"); let f = see("closed-name"); f.tap(); f.typeText("Snow day"); app.buttons["add-closed"].tap(); text("Snow day")
        leave(); again(); settings("class-times"); text("Snow day")
    }
    func testChangeAClass() {
        launch(); settings("class-times"); shot("class-times-sample"); press("day-times-A day"); see("class-Period 1"); shot("day-times"); app.navigationBars.buttons.firstMatch.tap(); app.staticTexts["Spanish 3"].firstMatch.tap(); let r = see("room"); r.tap(); r.typeText(" B"); app.buttons["save-class"].tap(); text("Room 131 B")
    }
    func testGPAAndWhatIf() {
        launch(); tab("Courses"); app.buttons["open-gpa"].tap(); let g = see("gpa").label; XCTAssertNotNil(Double(g), g); shot("gpa"); press("try-Algebra 2"); app.buttons["F"].firstMatch.tap(); text("What if"); XCTAssertLessThan(Double(see("gpa").label)!, Double(g)!); shot("gpa-what-if")
        app.buttons["Back to my grades"].tap(); XCTAssertEqual(see("gpa").label, g)
    }
}
