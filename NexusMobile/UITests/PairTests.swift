import XCTest

/// Two phones and one folder, run in turn by scripts/sim-test.sh.
final class PairTests: PhoneCase {
    private let folder = "/tmp/nexus-mobile-pair", code = "/tmp/nexus-mobile-pair-code.txt"
    private func exchange() { app.buttons["settings"].tap(); press("devices"); press("exchange"); see("sync-report") }
    func testFirst() {
        launch(args: ["-folder", folder]); app.buttons["settings"].tap(); press("devices"); press("choose-folder"); says("sync-report", "No other device"); press("show-code"); let t = see("pairing-text").label
        XCTAssertNoThrow(try t.write(toFile: code, atomically: true, encoding: .utf8)); shot("pair-first")
    }
    func testSecond() throws {
        let key = try String(contentsOfFile: code, encoding: .utf8)
        launch("empty", args: ["-folder", folder]); app.buttons["settings"].tap(); press("devices"); let f = see("pairing-code"); f.tap(); f.typeText(String(key.dropLast()) + (key.hasSuffix("A") ? "B" : "A")); press("choose-folder"); text("has a mistake")
        f.tap(); f.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: key.count + 4) + key); press("choose-folder"); says("sync-report", "Read 1 other device"); shot("pair-second"); app.navigationBars.buttons.firstMatch.tap(); app.buttons["Done"].tap()
        tab("Tasks"); see("row-Print permission slip"); press("tick-Print permission slip"); gone("row-Print permission slip"); app.buttons["add"].tap(); addTask("From the second phone tomorrow"); addNow(); find("row-From the second phone")
        tab("Courses"); text("Biology 2"); XCTAssertFalse(el("grade").exists); tab("Today"); exchange()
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
        open(true); let f = see("pairing-code"); f.tap(); f.typeText(try String(contentsOfFile: folder + "-code", encoding: .utf8)); press("choose-folder"); says("sync-report", "Read 1 other device"); leave()
        tab("Tasks"); see("row-Essay draft"); XCTAssertFalse(el("row-Cell lab").exists, "ticked in Chrome"); press("tick-Essay draft"); gone("row-Essay draft")
        app.buttons["add"].tap(); addTask("Made on the phone tomorrow"); addNow(); find("row-Made on the phone")
        tab("Courses"); text("Bio"); text("A-"); shot("three-courses"); tab("Today"); app.buttons["settings"].tap(); press("devices"); press("exchange"); sleep(3); says("sync-report", "Read 1 other device")
    }
    func testAfterWithdrawal() {
        open(false); press("exchange"); sleep(3); says("sync-report", "Read 1 other device"); leave(); tab("Courses"); text("Biology again"); XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'A-'")).firstMatch.exists, "the grade was withdrawn in Chrome")
        tab("Tasks"); XCTAssertFalse(el("row-Cell lab").exists); XCTAssertFalse(el("row-Essay draft").exists); find("row-Made on the phone"); shot("three-after")
    }
}
