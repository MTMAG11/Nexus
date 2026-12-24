import XCTest

/// For the owner's own phone, with whatever is in the app: nothing is reset, only this test's own tasks are touched, and the look is put back.
/// `scripts/device.sh own`. Tried first in a simulator with `sim-test.sh only`; not part of its usual run.
final class OwnPhoneTests: PhoneCase {
    private let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    private func settings() { tab("Today"); app.buttons["settings"].tap() }
    private func mine() -> XCUIElementQuery { app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'row-Nexus check'")) }
    override func setUp() { super.setUp(); app.launchArguments = []
        addTeardownBlock { @MainActor in if (self.testRun?.failureCount ?? 0) > 0 { self.putBack() } }
        #if targetEnvironment(simulator)
        app.launchArguments = ["-reset", "-sample", "busy"]; app.launch(); app.terminate(); app.launchArguments = []      // the simulator has nobody's data, so it starts with the sample
        #endif
        app.launch()
    }

    func testLook() {
        settings(); press("appearance"); let was = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'theme-' AND isSelected == true")).firstMatch; XCTAssertTrue(was.waitForExistence(timeout: 6)); let id = was.identifier
        remember("theme", id); press("theme-paper"); XCTAssertTrue(app.buttons["theme-paper"].isSelected); app.terminate(); app.launch(); settings(); press("appearance"); XCTAssertTrue(see("theme-paper").isSelected, "kept after closing the app")
        press(id); XCTAssertTrue(app.buttons[id].isSelected, "as it was"); kept.removeObject(forKey: "theme")
    }
    func testReminder() {
        settings(); press("reminders"); let on = app.switches.firstMatch; XCTAssertTrue(on.waitForExistence(timeout: 6)); let was = on.value as? String
        if was != "1" { remember("reminders", "off"); flip(on) }
        // iOS asks the person, and only the person answers.
        #if targetEnvironment(simulator)
        let allow = board.buttons["Allow"]; if allow.waitForExistence(timeout: 10) { allow.tap() }
        #endif
        let end = Date().addingTimeInterval(180); while Date() < end, app.switches.count < 3 { sleep(1) }; XCTAssertGreaterThan(app.switches.count, 2, "reminders were not allowed"); app.terminate(); app.launch()
        // The school's clock may not be the phone's: one task for each, and the one that is meant alerts.
        let at = Date().addingTimeInterval(120), f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "h:mma"
        for (i, z) in [TimeZone.current, TimeZone(identifier: "America/Los_Angeles")!].enumerated() { f.timeZone = z; tab("Today"); press("add-task"); addTask("Nexus check \(i + 1) today \(f.string(from: at).lowercased())"); addNow() }
        XCUIDevice.shared.press(.home)
        let alert = board.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Nexus check'")).firstMatch, came = alert.waitForExistence(timeout: 150)
        let late = Int(Date().timeIntervalSince(at)); XCTContext.runActivity(named: "reminder came: \(came), \(late) s after its time") { _ in }
        app.activate(); tab("Tasks")
        XCTAssertTrue(came, "the reminder came"); putBack(); XCTAssertFalse(mine().firstMatch.exists, "its own tasks are gone")
    }
    /// After a run that was cut off before it could tidy up.
    func testPutBack() { putBack(); XCTAssertFalse(mine().firstMatch.exists) }

    // MARK: Leaving things as they were, also when a test fails. What to put back is kept by the test runner, so that a later run can do it.
    private let kept = UserDefaults.standard
    private func remember(_ k: String, _ v: String) { if kept.string(forKey: k) == nil { kept.set(v, forKey: k) } }
    private func flip(_ s: XCUIElement) { s.switches.firstMatch.exists ? s.switches.firstMatch.tap() : s.tap() }
    private func putBack() {
        continueAfterFailure = true; app.terminate(); app.launch()
        if app.tabBars.buttons["Tasks"].waitForExistence(timeout: 10) { app.tabBars.buttons["Tasks"].tap() }
        for _ in 0..<6 { let r = mine().firstMatch; guard r.waitForExistence(timeout: 3) else { break }; r.press(forDuration: 1); let d = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Delete'")).firstMatch; if d.waitForExistence(timeout: 3) { d.tap() }; sleep(2) }
        if let id = kept.string(forKey: "theme") { settings(); press("appearance"); press(id); if app.buttons[id].isSelected { kept.removeObject(forKey: "theme") }; app.terminate(); app.launch() }
        if kept.string(forKey: "reminders") != nil { settings(); press("reminders"); let s = app.switches.firstMatch; if s.waitForExistence(timeout: 6) { if s.value as? String == "1" { flip(s); sleep(1) }; if s.value as? String != "1" { kept.removeObject(forKey: "reminders") } } }
    }
}
