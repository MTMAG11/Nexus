import XCTest

/// Opens what an older version left behind. Only for scripts/upgrade-check.sh, which fills that version first.
final class UpgradeTests: PhoneCase {
    func testAfterAnUpdate() {
        again(); tab("Courses"); text("Art History"); tab("Tasks"); see("row-Map quiz prep", 8, "bob's, not ticked")
        tab("Today"); app.buttons["settings"].tap(); says("account", "lab"); app.buttons["Accounts on this phone"].tap(); app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'account-'")).element(boundBy: 0).tap(); app.buttons["settings"].tap(); if !el("appearance").waitForExistence(timeout: 3) { app.buttons["settings"].tap() };       // another account closes the settings; a touch while they slide away counts for nothing
        press("appearance"); XCTAssertTrue(see("theme-paper").isSelected, "alice's look"); app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Read Schoology now"].tap(); XCTAssertTrue(app.buttons["Read Schoology now"].wait(for: \.isEnabled, toEqual: true, timeout: 40)); XCTAssertFalse(el("account").label.contains("Signed out"), "still signed in after the update"); app.buttons["Done"].tap()
        tab("Courses"); text("World History"); tab("Tasks"); see("row-Kept across versions"); XCTAssertFalse(el("row-Map quiz prep").exists, "alice's mark is kept")
        // The combined app over Nexus Mobile: its Schoology tab knows the student already.
        if app.tabBars.buttons["Schoology"].exists { tab("Schoology"); XCTAssertTrue(app.webViews.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'World History'")).firstMatch.waitForExistence(timeout: 30)); XCTAssertFalse(app.webViews.textFields["Username"].exists, "nobody signs in again") }
        app.terminate()
    }
}
