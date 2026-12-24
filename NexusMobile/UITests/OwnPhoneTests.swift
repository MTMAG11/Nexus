import XCTest

/// For the owner's own phone, with whatever is in the app: nothing is reset, only this test's own tasks are touched, and the look is put back.
/// `scripts/device.sh own`. Tried first in a simulator with `sim-test.sh only`; not part of its usual run.
final class OwnPhoneTests: PhoneCase {
    private let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    private func settings() { tab("Today"); app.buttons["settings"].tap() }
    private func mine() -> XCUIElementQuery { app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'row-Nexus check'")) }
    override func setUp() { super.setUp(); app.launchArguments = []
        #if targetEnvironment(simulator)
        app.launchArguments = ["-reset", "-sample", "busy"]; app.launch(); app.terminate(); app.launchArguments = []      // the simulator has nobody's data, so it starts with the sample
        #endif
        app.launch()
    }

    func testLook() {
        settings(); press("appearance"); let was = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'theme-' AND isSelected == true")).firstMatch; XCTAssertTrue(was.waitForExistence(timeout: 6)); let id = was.identifier
        press("theme-paper"); XCTAssertTrue(app.buttons["theme-paper"].isSelected); app.terminate(); app.launch(); settings(); press("appearance"); XCTAssertTrue(see("theme-paper").isSelected, "kept after closing the app")
        press(id); XCTAssertTrue(app.buttons[id].isSelected, "as it was")
    }
    func testReminder() {
        settings(); press("reminders"); let on = app.switches.firstMatch; XCTAssertTrue(on.waitForExistence(timeout: 6)); let was = on.value as? String
        if was != "1" { on.switches.firstMatch.exists ? on.switches.firstMatch.tap() : on.tap() }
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
        for _ in 0..<2 { let r = mine().firstMatch; if r.waitForExistence(timeout: 5) { r.press(forDuration: 1); app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Delete'")).firstMatch.tap(); sleep(2) } }
        XCTAssertFalse(mine().firstMatch.exists, "its own tasks are gone"); XCTAssertTrue(came, "the reminder came")
        if was != "1" { settings(); press("reminders"); let s = app.switches.firstMatch; s.switches.firstMatch.exists ? s.switches.firstMatch.tap() : s.tap(); sleep(1) }
    }
    /// Puts airplane mode off, should it have been left on. Turning it ON from a test cuts the Mac's link to the phone, so a test cannot do that: the person does.
    func testAirplaneOff() throws {
        let phone = XCUIApplication(bundleIdentifier: "com.apple.Preferences"); phone.terminate(); phone.launch()
        let s = phone.switches.matching(NSPredicate(format: "identifier CONTAINS[c] 'airplane' OR label CONTAINS[c] 'airplane'")).firstMatch
        guard s.waitForExistence(timeout: 10) else { throw XCTSkip("the switch was not found") }
        let was = s.value as? String ?? "?"; if was == "1" { s.switches.firstMatch.exists ? s.switches.firstMatch.tap() : s.tap(); sleep(3) }
        XCTContext.runActivity(named: "airplane mode was \(was), is \(s.value as? String ?? "?")") { _ in }; XCTAssertEqual(s.value as? String, "0")
    }
}
