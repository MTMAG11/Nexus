import XCTest

/// What the app does when things are missing, slow or wrong. Whatever was read stays readable.
final class StateTests: PhoneCase {
    func testOffline() {
        launch(args: ["-school", "offline"]); text("You’re offline"); shot("offline"); tab("Tasks"); press("tick-Reflection journal"); gone("row-Reflection journal", "changes work offline"); again(["-school", "offline"]); tab("Tasks"); see("row-Chapter 12 reading questions"); XCTAssertFalse(el("row-Reflection journal").exists)
    }
    func testExpiredAndOtherAccount() {
        launch(args: ["-school", "expired"]); text("Signed out of Schoology"); shot("expired"); see("day-line")
        again(["-school", "other"]); text("Signed in as someone else"); shot("other-account"); tab("Tasks"); see("row-Reflection journal", 8, "nothing was replaced")
    }
    func testSlowThenDone() {
        launch(args: ["-school", "slow"]); text("Reading Schoology"); shot("reading"); let l = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Reading Schoology'")).firstMatch; XCTAssertTrue(l.waitForNonExistence(timeout: 12)); XCTAssertFalse(app.staticTexts["Schoology could not be read"].exists)
    }
    func testWithoutSchoology() {
        launch(nil); press("start-local"); text("Nothing here yet"); shot("fresh"); press("add-task"); addTask("First thing tomorrow"); addNow(); see("row-First thing")
        tab("Courses"); text("No courses yet"); shot("no-courses"); tab("Calendar"); app.segmentedControls.buttons["List"].tap(); see("agenda-First thing"); again(); see("row-First thing", 8, "kept")
    }
    func testBackupAndRemove() {
        launch(); app.buttons["settings"].tap(); press("backups"); press("export"); text("Save “Nexus 2026-12-16"); app.navigationBars.buttons.firstMatch.tap(); press("remove-account"); shot("remove"); app.buttons["Remove everything"].tap(); see("start-local"); again(); see("start-local", 8, "gone for good")
    }
}
