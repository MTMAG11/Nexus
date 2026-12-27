import XCTest

/// Two phones and one folder, run in turn by scripts/sim-test.sh.
final class PairTests: PhoneCase {
    private let folder = "/tmp/nexus-mobile-pair", code = "/tmp/nexus-mobile-pair-code.txt"
    private func exchange() { app.buttons["settings"].tap(); press("devices"); press("exchange"); see("sync-report") }
    /// Shows a code and stays until the very phone that used it is connected.
    func testFirst() {
        launch(args: ["-folder", folder, "-code-file", code]); app.buttons["settings"].tap(); press("devices"); press("choose-folder"); says("sync-report", "No other device"); press("add-device"); see("copy-code"); shot("pair-first"); see("device-arrived", 200, "the second phone"); shot("pair-arrived")
        // This phone stays open and is not asked for anything: what the other one does appears by itself.
        for _ in 0..<4 where !app.buttons["Done"].exists { app.navigationBars.buttons.firstMatch.tap() }; app.buttons["Done"].tap(); tab("Tasks"); app.buttons["My tasks"].firstMatch.tap(); see("row-Left at once", 200, "it arrives while the app is open")
    }
    func testSecond() throws {
        let end = Date().addingTimeInterval(150); while Date() < end, !FileManager.default.fileExists(atPath: code) { sleep(1) }
        let c = try String(contentsOfFile: code, encoding: .utf8)
        launch("empty", args: ["-folder", folder]); app.buttons["settings"].tap(); press("devices"); press("from-mac"); let f = see("setup-code"); focus(f); f.typeText(String(c.dropLast()) + (c.hasSuffix("A") ? "B" : "A")); press("setup-go"); text("incomplete"); focus(f)
        f.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: c.count + 4) + c); press("setup-go"); press("setup-folder"); text("are connected", 60); shot("pair-second"); press("setup-done")
        tab("Tasks"); see("row-Print permission slip"); press("tick-Print permission slip"); gone("row-Print permission slip"); app.buttons["add"].tap(); addTask("From the second phone tomorrow"); addNow(); find("row-From the second phone")
        tab("Courses"); text("Biology 2"); press("course-Biology 2"); press("section-grades"); XCTAssertFalse(el("grade").exists); app.navigationBars.buttons.element(boundBy: 0).tap()
        // Left the moment it is made: it is sent all the same.
        tab("Today"); press("add-task"); addTask("Left at once tomorrow"); addNow(); XCUIDevice.shared.press(.home); sleep(6)
    }
    func testFirstAgain() {
        again(["-folder", folder]); exchange(); app.navigationBars.buttons.firstMatch.tap(); app.buttons["Done"].tap(); tab("Tasks"); find("row-From the second phone"); XCTAssertFalse(el("row-Print permission slip").exists, "finished on the other phone"); shot("pair-first-again")
    }
}

/// The phone's part in scripts/three-devices.py: real Chrome with the extension, the real Desk app, and this phone, one invented student.
final class TrioTests: PhoneCase {
    private let folder = "/tmp/nexus-three/folder", now = ISO8601DateFormatter().string(from: Date())
    private func open(_ fresh: Bool) { launch(fresh ? "empty" : nil, reset: fresh, now: now, args: ["-folder", folder]); app.buttons["settings"].tap(); press("devices") }
    private func leave() { app.navigationBars.buttons.firstMatch.tap(); app.buttons["Done"].tap() }
    func testJoin() throws {
        open(true); press("from-mac"); let f = see("setup-code"); focus(f); f.typeText(try String(contentsOfFile: folder + "-code", encoding: .utf8)); press("setup-go"); press("setup-folder"); text("are connected", 60); shot("three-joined"); press("setup-done")
        tab("Tasks"); see("row-Essay draft"); XCTAssertFalse(el("row-Cell lab").exists, "ticked in Chrome"); press("tick-Essay draft"); gone("row-Essay draft")
        app.buttons["add"].tap(); addTask("Made on the phone tomorrow"); addNow(); find("row-Made on the phone")
        tab("Courses"); text("Bio"); text("A-"); shot("three-courses"); tab("Today"); app.buttons["settings"].tap(); press("devices"); press("exchange"); sleep(3); says("sync-report", "Read 1 other device")
    }
    func testAfterWithdrawal() {
        open(false); press("exchange"); sleep(3); says("sync-report", "Read 1 other device"); leave(); tab("Courses"); text("Biology again"); XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'A-'")).firstMatch.exists, "the grade was withdrawn in Chrome")
        tab("Tasks"); XCTAssertFalse(el("row-Cell lab").exists); XCTAssertFalse(el("row-Essay draft").exists); find("row-Made on the phone"); shot("three-after")
    }
    /// Pictures, the theme, the calendar and a mark taken back in Chrome while the phone was closed; then the same things changed here.
    func testLater() {
        open(false); press("exchange"); sleep(3); says("sync-report", "Read 1 other device"); leave(); tab("Tasks"); find("row-Essay draft"); app.buttons["Close"].firstMatch.tapIfThere()
        tab("Calendar"); app.segmentedControls.buttons["List"].tap(); let swim = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Swim practice'")).firstMatch; XCTAssertTrue(swim.waitForExistence(timeout: 6), "an event made in Chrome"); shot("three-calendar")
        tab("Today"); app.buttons["settings"].tap(); press("appearance"); XCTAssertTrue(see("theme-paper").isSelected, "the theme chosen in Chrome"); shot("three-theme"); wear("nexus-dark"); app.buttons["Close"].firstMatch.tapIfThere(); leave()
        tab("Courses"); press("course-AP Biology"); app.buttons["course-options"].tap(); app.buttons["Customize"].tap(); see("nickname")
        // The pictures first: once the keyboard is up it lies over them.
        press("choose-art"); let s = app.searchFields.firstMatch; focus(s); s.typeText("snow fox"); XCTAssertTrue(still(el("scene-snow-fox")).isSelected, "the picture chosen in Chrome"); app.buttons["Clear text"].tap(); s.typeText("aurora"); still(el("scene-aurora")).tap(); see("nickname")
        let f = el("nickname"); for _ in 0..<10 where !(f.exists && f.isHittable) { app.swipeDown(velocity: .slow) }; f.tap(); f.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 20) + "Life"); app.buttons["save"].tap(); shot("three-course")
        tab("Calendar"); app.buttons["new-event"].tap(); let t = see("event-title"); t.tap(); t.typeText("Study group"); app.buttons["save-event"].tap()
        tab("Today"); app.buttons["settings"].tap(); press("devices"); press("exchange"); sleep(5); says("sync-report", "Read 1 other device")
    }
}
