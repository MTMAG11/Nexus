import XCTest

/// Signing in and reading, against the invented school in lab/server.py. This shows that the parts work together, not that any real school's sign-in does.
final class SchoolTests: PhoneCase {
    private func lab(_ path: String) { let e = expectation(description: path); URLSession.shared.dataTask(with: URL(string: "http://127.0.0.1:8765" + path)!) { _, r, _ in if (r as? HTTPURLResponse)?.statusCode == 200 { e.fulfill() } }.resume(); wait(for: [e], timeout: 10) }
    override func setUp() { super.setUp(); lab("/lab/revive") }
    private func address(_ a: String) { let f = see("school-address"); f.tap(); if let v = f.value as? String, v != "school.schoology.com" { f.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: v.count)) }; f.typeText(a); press("continue") }
    private func signIn(_ who: String) { let u = app.webViews.textFields.firstMatch; XCTAssertTrue(u.waitForExistence(timeout: 15), "the school's own page"); u.tap(); _ = app.keyboards.firstMatch.waitForExistence(timeout: 3); u.typeText(who); XCTAssertEqual(u.value as? String, who); app.webViews.buttons["Sign in"].tap() }

    func testSignInReadExpireReturn() {
        launch(nil); app.buttons["Connect Schoology"].tap(); address("example.com"); text("It ends in schoology.com"); address("lab"); signIn("nobody"); XCTAssertTrue(app.webViews.textFields.firstMatch.waitForExistence(timeout: 8)); XCTAssertFalse(el("read-now").exists, "a refused sign-in is not a sign-in")
        signIn("alice"); see("read-now", 15); shot("signed-in"); press("read-now")
        tab("Tasks"); see("row-Map quiz prep", 40); XCTAssertTrue(app.staticTexts["Handed in"].waitForExistence(timeout: 5) || app.buttons.matching(NSPredicate(format: "label CONTAINS 'Handed in'")).firstMatch.exists, "what Schoology says was handed in is folded away"); shot("read"); tab("Courses"); text("World History"); shot("courses-read")
        tab("Tasks"); press("row-Map quiz prep"); text("Study the map"); app.buttons.matching(NSPredicate(format: "label CONTAINS 'Map handout'")).firstMatch.tap(); XCTAssertTrue(app.navigationBars.matching(NSPredicate(format: "identifier CONTAINS 'Map'")).firstMatch.waitForExistence(timeout: 15) || app.otherElements["Map handout"].exists); sleep(2); shot("attachment")
        again(); tab("Tasks"); see("row-Map quiz prep", 8, "kept after a relaunch")
        lab("/lab/expire?alice"); tab("Today"); app.buttons["settings"].tap(); app.buttons["Read Schoology now"].tap(); says("account", "Signed out"); app.buttons["Done"].tap(); text("Signed out of Schoology"); shot("expired"); tab("Tasks"); see("row-Map quiz prep", 6, "still readable")
        tab("Today"); app.buttons["Sign in"].firstMatch.tap(); press("continue"); signIn("alice"); press("read-now"); XCTAssertTrue(app.staticTexts["Signed out of Schoology"].waitForNonExistence(timeout: 30))
        app.buttons["settings"].tap(); press("account"); app.buttons["Sign out of Schoology"].tap(); app.buttons["Sign out"].tap(); says("account", "Signed out"); app.buttons["Sign in again"].tap(); press("continue"); XCTAssertTrue(app.webViews.textFields.firstMatch.waitForExistence(timeout: 15), "the session is gone")
    }
    func testTwoAccountsStayApart() {
        launch(nil); app.buttons["Connect Schoology"].tap(); address("lab"); signIn("alice"); press("read-now"); tab("Tasks"); see("row-Map quiz prep", 40); press("tick-Map quiz prep"); gone("row-Map quiz prep")
        tab("Today"); app.buttons["settings"].tap(); app.buttons["Accounts on this phone"].tap(); app.buttons["Add a Schoology account"].tap(); address("lab"); signIn("bob"); press("read-now")
        if app.buttons["Done"].waitForExistence(timeout: 3) { app.buttons["Done"].tap() }
        tab("Tasks"); see("row-Map quiz prep", 40, "the first account's mark is not this one's"); let s = app.searchFields.firstMatch; s.tap(); s.typeText("the"); gone("row-Read the chapter"); s.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3) + "statue"); see("row-Sketch a statue"); app.buttons["Close"].firstMatch.tapIfThere(); tab("Courses"); text("Art History"); shot("second-account")
        again(); text("Wednesday"); tab("Courses"); text("Art History")
    }
}
private extension XCUIElement { func tapIfThere() { if waitForExistence(timeout: 2) { tap() } } }
