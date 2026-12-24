import XCTest

/// The app's own web view with the real extension, on the invented school.
final class AppTests: XCTestCase {
    let app = XCUIApplication()
    override func setUp() { continueAfterFailure = false }
    func shot(_ n: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = n; a.lifetime = .keepAlways; add(a) }
    func says(_ t: String, _ s: TimeInterval = 15, file: StaticString = #filePath, line: UInt = #line) { let f = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", t)).firstMatch; if !f.waitForExistence(timeout: s) { shot("missing"); XCTFail("nothing says “\(t)”", file: file, line: line) } }
    func signIn() {
        let u = app.webViews.textFields["Username"]; XCTAssertTrue(u.waitForExistence(timeout: 20)); for _ in 0..<4 where !app.keyboards.firstMatch.exists { u.tap(); _ = app.keyboards.firstMatch.waitForExistence(timeout: 4) }; u.typeText("alice"); let p = app.webViews.secureTextFields["Password"]; p.tap(); sleep(1); p.typeText("invented\n")
        if app.webViews.buttons["Sign in"].waitForExistence(timeout: 2) { app.webViews.buttons["Sign in"].tap() }
    }
    func testNexusRunsInTheApp() {
        app.launchArguments = ["-reset", "-lab"]; app.launch(); signIn()
        XCTAssertFalse(app.staticTexts["extension-problem"].waitForExistence(timeout: 1), app.staticTexts["extension-problem"].label)
        let skip = app.webViews.buttons["Skip"]; XCTAssertTrue(skip.waitForExistence(timeout: 20), "the extension's welcome")
        // The first real sign-in, 2026-12-24: the page and the welcome came shrunk to a third, and the school's own page stayed.
        XCTAssertGreaterThan(skip.frame.height, 34, "drawn for a phone, not shrunk"); shot("welcome"); skip.tap(); sleep(1)
        XCTAssertTrue(app.buttons["tab-Today"].isSelected, "Today opens after signing in"); sleep(12); shot("today"); XCTAssertFalse(app.webViews.staticTexts["This is the Nexus workspace. Your Schoology pages stay Enhanced."].exists, "the app's own bar says where you are")
        app.buttons["tab-Courses"].tap(); says("World History"); shot("courses")
        app.buttons["tab-Calendar"].tap(); sleep(3); shot("calendar")
        app.buttons["tab-Grades"].tap(); sleep(6); shot("grades")
        app.buttons["More"].tap(); app.buttons["Schoology home"].tap(); let side = app.webViews.staticTexts["Upcoming Events"]; XCTAssertTrue(side.waitForExistence(timeout: 10)); sleep(1); shot("original")
        XCTAssertLessThan(side.frame.minX, app.frame.width / 2, "the side column comes under the page"); XCTAssertGreaterThan(app.webViews.staticTexts["Home of alice"].frame.height, 24)
        app.terminate(); app.launchArguments = ["-lab"]; app.launch(); app.buttons["tab-Courses"].tap(); says("World History", 20); XCTAssertFalse(app.webViews.buttons["Skip"].exists, "what the extension kept is still there"); shot("again")
    }
}
