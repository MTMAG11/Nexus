import XCTest

/// The focus timer, and places opened from outside the app.
final class FocusTests: PhoneCase {
    override func setUp() {
        super.setUp()
        addUIInterruptionMonitor(withDescription: "notifications") { a in let b = a.buttons["Allow"]; if b.exists { b.tap(); return true }; return false }
    }
    private func allow() { let b = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]; if b.waitForExistence(timeout: 4) { b.tap() } }
    func testATimerFromWorkThatGoesOnElsewhere() {
        launch(); see("row-Chapter 12 reading questions"); XCTAssertFalse(el("focus").exists, "Today is not where the timer lives"); el("row-Chapter 12 reading questions").tap(); see("focus-on").tap()
        XCTAssertTrue(see("focus-target").label.contains("Chapter 12"), "for the work it was opened from"); see("focus-45").tap(); shot("Focus, choosing"); see("focus-start").tap(); allow()
        XCTAssertTrue(see("focus-left").label.hasPrefix("44:") || see("focus-left").label.hasPrefix("45:")); shot("Focus, running")
        see("focus-pause").tap(); says("focus-left", "paused"); let held = see("focus-left").label; sleep(2); XCTAssertEqual(see("focus-left").label, held)
        see("focus-close").tap(); let bar = see("focus-bar"); let done = see("done"); XCTAssertTrue(done.isHittable && done.frame.maxY <= bar.frame.minY, "the timer hides none of the work's own buttons"); shot("Focus, beside the work's buttons")
        app.navigationBars.buttons.firstMatch.tap(); let add = see("add-task"); XCTAssertTrue(add.isHittable && add.frame.maxY <= bar.frame.minY, "nor adding a task"); shot("Focus, on Today"); tab("Calendar"); see("focus-bar"); shot("Focus, elsewhere in the app")
        again(); see("focus-bar").tap(); says("focus-left", "paused", "it is still there after the app was closed"); see("focus-stop").tap(); see("focus-start"); see("focus-close").tap(); gone("focus-bar")
    }
    /// Quiet unless a moving scene is asked for, and then it stays.
    func testTheMovingBackgroundIsAChoice() {
        launch(); app.open(URL(string: "nexus://focus")!); see("focus-start"); XCTAssertGreaterThan(see("focus-close").frame.minY, app.frame.height * 0.3, "a small sheet over Today"); shot("Focus, quiet")
        see("focus-options").tap(); app.buttons["Moving Background"].firstMatch.tap(); expect("it fills the screen") { self.el("focus-close").frame.minY < self.app.frame.height * 0.2 }; shot("Focus, with a scene")
        see("focus-close").tap(); gone("focus-close"); again(); app.open(URL(string: "nexus://focus")!); expect("kept") { self.el("focus-close").exists && self.el("focus-close").frame.minY < self.app.frame.height * 0.2 }
        see("focus-options").tap(); app.buttons["Moving Background"].firstMatch.tap(); expect("and off again") { self.el("focus-close").frame.minY > self.app.frame.height * 0.3 }
    }
    func testFindingTheSchoolsTimeZone() {
        launch(); see("settings").tap(); let row = app.buttons.containing(NSPredicate(format: "label BEGINSWITH 'School time zone'")).firstMatch; XCTAssertTrue(row.waitForExistence(timeout: 5)); XCTAssertTrue(row.label.contains("Los Angeles, PST"), row.label); row.tap()
        see("zone-America/Los_Angeles"); XCTAssertTrue(el("zone-America/Los_Angeles").isSelected); XCTAssertFalse(el("zone-Africa/Abidjan").exists, "a short list"); shot("Time zone")
        let f = app.searchFields.firstMatch; f.tap(); f.typeText("cst"); see("zone-America/Chicago"); see("zone-Asia/Shanghai"); XCTAssertFalse(el("zone-America/Los_Angeles").exists); shot("Time zone, CST")
        f.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3) + "gmt+5:30"); see("zone-Asia/Kolkata"); f.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 8) + "boston"); see("zone-America/New_York").tap()
        gone("zone-America/New_York"); expect("shown in the settings") { row.label.contains("New York, EST") }
    }
    func testPlacesOpenedFromOutside() {
        launch(); app.open(URL(string: "nexus://focus?minutes=60")!); XCTAssertTrue(see("focus-start").label.contains("60")); see("focus-close").tap()
        app.open(URL(string: "nexus://add?text=Call%20Sam%20friday")!); says("new-task", "Call Sam friday", "filled in, not added"); app.buttons["Cancel"].tap(); gone("new-task")
        app.open(URL(string: "nexus://calendar/2026-12-24")!); text("December"); app.open(URL(string: "nexus://search?text=reading")!); see("row-Chapter 12 reading questions")
        app.tabBars.buttons["Today"].tap(); app.buttons["settings"].tap(); see("appearance"); app.open(URL(string: "nexus://calendar/2026-12-24")!); gone("appearance", "a link is not opened behind the settings"); text("December")
        app.buttons["settings"].exists ? () : app.tabBars.buttons["Today"].tap(); app.buttons["settings"].tap(); see("appearance"); app.open(URL(string: "nexus://focus?minutes=60")!); see("focus-close").tap(); app.open(URL(string: "nexus://assignment/00000000-0000-0000-0000-000000000000")!); XCTAssertTrue(app.tabBars.firstMatch.exists, "what is not here opens nothing")
    }
    func testQuietHoursAreKept() {
        launch(); see("settings").tap(); app.buttons.containing(NSPredicate(format: "label BEGINSWITH 'Reminders'")).firstMatch.tap(); see("remind").switches.firstMatch.tap(); for _ in 0..<4 where !el("quiet").exists { allow() }
        find("quiet").switches.firstMatch.tap(); find("quiet-until"); shot("Reminders"); again(); see("settings").tap(); app.buttons.containing(NSPredicate(format: "label BEGINSWITH 'Reminders'")).firstMatch.tap(); find("quiet-until")
    }
}
