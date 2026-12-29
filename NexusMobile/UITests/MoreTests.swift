import XCTest

/// Class times, GPA and reminders.
final class MoreTests: PhoneCase {
    private func settings(_ id: String) { app.buttons["settings"].tap(); press(id) }
    private func leave() { app.navigationBars.buttons.firstMatch.tap(); app.buttons["Done"].tap() }
    func testClassTimesFromNothing() {
        launch(nil); press("start-local"); settings("class-times"); press("make-times"); see("day-times-Every day"); press("add-class"); let c = see("class-name"); c.tap(); c.typeText("Pottery"); app.buttons["save-class"].tap(); see("class-row-Pottery"); shot("class-times")
        press("day-times-Every day"); press("class-Period 1"); app.buttons["Pottery"].firstMatch.tap(); says("class-Period 1", "Pottery"); shot("day-with-a-class"); app.navigationBars.buttons.firstMatch.tap(); press("days-off"); press("add-off"); let f = see("closed-name"); f.tap(); f.typeText("Snow day"); press("add-days"); see("special-Snow day")
        app.navigationBars.buttons.firstMatch.tap(); leave(); again(); settings("breaks"); see("special-Snow day")
    }
    /// A school Nexus knows: its days are filled in, and a period is given a course from a list.
    func testClassTimesOfAKnownSchool() {
        launch(nil); press("start-local"); settings("class-times"); let s = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'school-'")).firstMatch; XCTAssertTrue(s.waitForExistence(timeout: 8)); shot("known-schools"); s.tap()
        find("period-1"); shot("periods")
    }
    /// What Nexus says about itself is on the screen before anything is sent, and names nobody.
    func testReportingAProblem() {
        launch(); settings("report"); let f = see("facts").label; XCTAssertTrue(f.contains("iOS")); for w in ["Biology", "Algebra", "http", "Alder"] { XCTAssertFalse(f.contains(w), w) }; see("send-report"); shot("report")
    }
    func testChangeAClass() {
        launch(); settings("class-times"); shot("class-times-sample"); press("day-times-A day"); see("class-Period 1"); shot("day-times"); app.navigationBars.buttons.firstMatch.tap(); press("class-row-Spanish 3"); let r = see("room"); r.tap(); r.typeText(" B"); app.buttons["save-class"].tap(); text("Room 131 B")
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
    /// A computer at home in the folder's place: a wrong password is said and not kept, the right one shares, and it is still there after a restart.
    func testAServerOfOnesOwn() {
        let port = (Int(URL(string: Self.lab)?.port ?? 8765) + 1), at = "http://\(ProcessInfo.processInfo.environment["DAVHOST"] ?? "localhost"):\(port)/nexus-\(UUID().uuidString.prefix(6))"
        launch(); settings("devices"); press("use-server"); func put(_ id: String, _ t: String) { let f = see(id); f.tap(); if let v = f.value as? String, id == "server-address" { f.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: v.count)) }; f.typeText(t) }
        put("server-address", at); put("server-user", "ada"); put("server-password", "wrong"); press("server-use"); says("server-problem", "did not accept"); shot("server-refused")
        see("server-password").tap(); app.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 8) + "p:w ü"); press("server-use"); says("sync-report", "No other device"); text(ProcessInfo.processInfo.environment["DAVHOST"] ?? "localhost"); shot("server")
        for x in [app, XCUIApplication(bundleIdentifier: "com.apple.springboard")] { let no = x.buttons["Not Now"].firstMatch; if no.waitForExistence(timeout: 3) { no.tap(); _ = no.waitForNonExistence(timeout: 5); sleep(1); break } }      // iOS offers to save the password
        leave()
        launch(reset: false); settings("devices"); press("exchange"); says("sync-report", "No other device")
    }
}
