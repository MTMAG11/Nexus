import XCTest

/// Compiled into an OLDER version by scripts/upgrade-check.sh: two accounts, marks, own tasks and a look, as somebody using that version has them.
final class Before: PhoneCase {
    private func signIn(_ who: String) { let u = app.webViews.textFields.firstMatch; XCTAssertTrue(u.waitForExistence(timeout: 15)); focus(u); u.typeText(who); app.webViews.buttons["Sign in"].tap() }
    private func school() { let typed = app.buttons["type-address"]; if typed.waitForExistence(timeout: 3) { typed.tap() }; let f = see("school-address"); f.tap(); if let v = f.value as? String, v != "school.schoology.com" { f.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: v.count)) }; f.typeText("lab"); press("continue") }
    func testFill() {
        launch(nil); app.buttons["Connect Schoology"].tap(); school(); signIn("alice"); press("read-now"); tab("Tasks"); see("row-Map quiz prep", 40); press("tick-Map quiz prep"); gone("row-Map quiz prep")
        tab("Today"); press("add-task"); addTask("Kept across versions tomorrow 5pm"); addNow(); app.buttons["settings"].tap(); press("appearance"); press("theme-paper"); if app.buttons["apply"].waitForExistence(timeout: 3) { still(app.buttons["apply"]).tap(); gone("stage-name") }; app.navigationBars.buttons.firstMatch.tap()
        for _ in 0..<4 where !app.buttons["Accounts on this phone"].isHittable { app.swipeDown(velocity: .slow) }; app.buttons["Accounts on this phone"].tap(); app.buttons["Add a Schoology account"].tap(); school(); signIn("bob"); press("read-now"); if app.buttons["Done"].waitForExistence(timeout: 3) { app.buttons["Done"].tap() }
        tab("Tasks"); see("row-Map quiz prep", 40); app.terminate()
    }
}
