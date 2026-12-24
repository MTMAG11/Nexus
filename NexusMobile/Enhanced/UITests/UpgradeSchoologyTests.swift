import XCTest

/// Opens what an older version left behind. Only for scripts/upgrade-check.sh.
final class UpgradeSchoologyTests: XCTestCase {
    func testAfterAnUpdate() {
        continueAfterFailure = false; let app = XCUIApplication(); app.launchArguments = ["-labport", AppTests.port]; app.launch(); XCTAssertTrue(app.buttons["tab-Courses"].waitForExistence(timeout: 20), "the school is known, and the sign-in with it"); app.buttons["tab-Courses"].tap()
        XCTAssertTrue(app.webViews.staticTexts["World History"].firstMatch.waitForExistence(timeout: 20)); XCTAssertFalse(app.webViews.buttons["Skip"].exists, "what the extension kept is still there")
    }
}
