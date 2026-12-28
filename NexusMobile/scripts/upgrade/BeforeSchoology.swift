import XCTest

/// The same for Enhanced Schoology, which had one school then.
final class BeforeSchoology: XCTestCase {
    func testFill() {
        continueAfterFailure = false; let app = XCUIApplication(); app.launchArguments = ["-reset", "-lab"]; app.launch()
        let u = app.webViews.textFields["Username"]; XCTAssertTrue(u.waitForExistence(timeout: 20)); for _ in 0..<4 where !app.keyboards.firstMatch.exists { u.tap(); _ = app.keyboards.firstMatch.waitForExistence(timeout: 4) }; u.typeText("alice"); let p = app.webViews.secureTextFields["Password"]; p.tap(); sleep(1); p.typeText("invented\n")
        let agree = app.webViews.buttons["Agree and continue"], skip = app.webViews.buttons["Skip"]; if agree.waitForExistence(timeout: 20) { agree.tap() }      // since 1.4.14
        XCTAssertTrue(skip.waitForExistence(timeout: 20)); skip.tap(); sleep(12); app.buttons["tab-Courses"].tap(); XCTAssertTrue(app.webViews.staticTexts["World History"].firstMatch.waitForExistence(timeout: 20)); sleep(3); app.terminate()
    }
}
