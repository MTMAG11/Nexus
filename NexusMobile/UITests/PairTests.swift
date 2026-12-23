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
