import XCTest

/// The app's own web view with the real extension, on the invented school.
final class AppTests: XCTestCase {
    let app = XCUIApplication()
    static let port = ProcessInfo.processInfo.environment["LABPORT"] ?? "8765"
    override func setUp() { continueAfterFailure = false; lab("reset") }
    @discardableResult func lab(_ p: String) -> String { let e = expectation(description: p); var t = ""; URLSession.shared.dataTask(with: URL(string: "http://127.0.0.1:\(Self.port)/lab/\(p)")!) { d, _, _ in t = d.map { String(decoding: $0, as: UTF8.self) } ?? ""; e.fulfill() }.resume(); wait(for: [e], timeout: 10); return t }
    func start(_ a: [String]) { app.terminate(); app.launchArguments = a + ["-labport", Self.port, "-schoolsearch", "http://127.0.0.1:\(Self.port)"]; app.launch() }
    func id(_ s: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: s).firstMatch }
    func more(_ n: String) { app.buttons["More"].tap(); let b = app.buttons[n]; XCTAssertTrue(b.waitForExistence(timeout: 5), n); b.tap() }
    /// The welcome asks for an agreement first (1.4.14); only then can the rest be skipped.
    func skip() { let y = app.webViews.buttons["Agree and continue"], s = app.webViews.buttons["Skip"]; if y.waitForExistence(timeout: 20) { y.tap(); if s.waitForExistence(timeout: 6) { s.tap(); sleep(1) } } }
    func shot(_ n: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = n; a.lifetime = .keepAlways; add(a) }
    func says(_ t: String, _ s: TimeInterval = 15, file: StaticString = #filePath, line: UInt = #line) { let f = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", t)).firstMatch; if !f.waitForExistence(timeout: s) { shot("missing"); XCTFail("nothing says “\(t)”", file: file, line: line) } }
    func signIn(_ who: String = "alice") {
        let u = app.webViews.textFields["Username"]; XCTAssertTrue(u.waitForExistence(timeout: 20)); for _ in 0..<4 where !app.keyboards.firstMatch.exists { u.tap(); _ = app.keyboards.firstMatch.waitForExistence(timeout: 4) }; u.typeText(who); let p = app.webViews.secureTextFields["Password"]; p.tap(); sleep(1); p.typeText("invented\n")
        if app.webViews.buttons["Sign in"].waitForExistence(timeout: 2) { app.webViews.buttons["Sign in"].tap() }
    }
    func testNexusRunsInTheApp() {
        start(["-reset", "-lab"]); signIn()
        XCTAssertFalse(app.staticTexts["extension-problem"].waitForExistence(timeout: 1), app.staticTexts["extension-problem"].label)
        let agree = app.webViews.buttons["Agree and continue"]; XCTAssertTrue(agree.waitForExistence(timeout: 20), "the extension's welcome")
        // The first real sign-in, 2026-12-24: the page and the welcome came shrunk to a third, and the school's own page stayed.
        XCTAssertGreaterThan(agree.frame.height, 34, "drawn for a phone, not shrunk"); shot("welcome"); skip()
        XCTAssertTrue(app.buttons["tab-Today"].isSelected, "Today opens after signing in"); sleep(12); shot("today"); XCTAssertFalse(app.webViews.staticTexts["This is the Nexus workspace. Your Schoology pages stay Enhanced."].exists, "the app's own bar says where you are")
        app.buttons["tab-Courses"].tap(); says("World History"); XCTAssertFalse(app.webViews.staticTexts["Home of alice"].exists, "Schoology's own page is not under Nexus"); shot("courses")
        app.buttons["tab-Calendar"].tap(); sleep(3); shot("calendar")
        app.buttons["tab-Grades"].tap(); sleep(6); shot("grades")
        app.buttons["More"].tap(); app.buttons["Schoology home"].tap(); let side = app.webViews.staticTexts["Upcoming Events"]; XCTAssertTrue(side.waitForExistence(timeout: 10)); sleep(1); shot("original")
        XCTAssertLessThan(side.frame.minX, app.frame.width / 2, "the side column comes under the page"); XCTAssertGreaterThan(app.webViews.staticTexts["Home of alice"].frame.height, 24)
        start(["-lab"]); XCTAssertTrue(app.buttons["tab-Today"].waitForExistence(timeout: 15)); app.buttons["tab-Courses"].tap(); says("World History", 20); XCTAssertFalse(app.webViews.buttons["Skip"].exists, "what the extension kept is still there"); shot("again")
    }

    /// Nexus Mobile on the same phone, with the same person (installed beforehand: scripts/sim-test.sh). Two apps, two sign-ins, one set of marks.
    func testSharesWithNexus() throws {
        let nexus = XCUIApplication(bundleIdentifier: "com.nexusdesk.mobile"); guard nexus.state != .unknown, ProcessInfo.processInfo.environment["BESIDE"] == "1" else { throw XCTSkip("Nexus is not here") }
        func it(_ i: String) -> XCUIElement { nexus.descendants(matching: .any).matching(identifier: i).firstMatch }
        nexus.launchArguments = ["-reset", "-labport", Self.port, "-schoolsearch", "http://127.0.0.1:\(Self.port)"]; nexus.launch(); nexus.buttons["Sign in to Schoology"].tap(); let f = it("school-search"); XCTAssertTrue(f.waitForExistence(timeout: 8)); if !nexus.keyboards.firstMatch.exists { f.tap() }; f.typeText("alder"); let s = it("school-Alder High School"); XCTAssertTrue(s.waitForExistence(timeout: 8)); s.tap()
        let u = nexus.webViews.textFields.firstMatch; XCTAssertTrue(u.waitForExistence(timeout: 15)); for _ in 0..<4 where !nexus.keyboards.firstMatch.exists { u.tap(); _ = nexus.keyboards.firstMatch.waitForExistence(timeout: 4) }; u.typeText("alice"); nexus.webViews.buttons["Sign in"].tap()
        XCTAssertTrue(it("read-now").waitForExistence(timeout: 15)); it("read-now").tap(); nexus.tabBars.buttons["Tasks"].tap(); let row = it("row-Outline"); XCTAssertTrue(it("row-Map quiz prep").waitForExistence(timeout: 40)); XCUIDevice.shared.press(.home); sleep(2)
        start(["-reset", "-lab"]); signIn(); let mark = app.webViews.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Mark \"Outline\" done")).firstMatch
        XCTAssertTrue(mark.waitForExistence(timeout: 40)); XCTAssertFalse(app.webViews.buttons["Skip"].exists, "Nexus has welcomed them already"); for _ in 0..<5 where mark.frame.maxY > app.frame.height * 0.7 { app.swipeUp(velocity: .slow) }; sleep(2); mark.tap(); XCTAssertTrue(mark.waitForNonExistence(timeout: 8)); shot("ticked"); sleep(4)
        nexus.activate(); XCTAssertTrue(row.waitForNonExistence(timeout: 15), "done here, done in Nexus"); nexus.segmentedControls.buttons["Done"].tap(); XCTAssertTrue(it("tick-Outline").waitForExistence(timeout: 8)); it("tick-Outline").tap(); XCTAssertTrue(row.waitForNonExistence(timeout: 8)); XCUIDevice.shared.press(.home); sleep(2)
        app.terminate(); start(["-lab"]); XCTAssertTrue(mark.waitForExistence(timeout: 40), "taken back in Nexus, open again here"); shot("taken-back")
    }

    /// Schoology's own pages on a phone: the header and its menus fit, nothing slides sideways, forms are readable, and there is a way back.
    func testSchoologysOwnPages() {
        start(["-reset", "-lab"]); signIn(); skip(); XCTAssertFalse(app.webViews.descendants(matching: .any).matching(NSPredicate(format: "label == 'Alice Invented'")).firstMatch.exists, "one bar is enough over Nexus"); more("Schoology home")
        let me = app.webViews.descendants(matching: .any).matching(NSPredicate(format: "label == 'Alice Invented'")).firstMatch; XCTAssertTrue(me.waitForExistence(timeout: 10)); sleep(1); XCTAssertLessThanOrEqual(me.frame.maxX, app.frame.width + 1, "the account button is on the screen"); me.tap()
        let out = app.webViews.links["Logout"].exists ? app.webViews.links["Logout"] : app.webViews.descendants(matching: .any).matching(NSPredicate(format: "label == 'Logout'")).firstMatch; XCTAssertTrue(out.waitForExistence(timeout: 5)); sleep(1); shot("account-menu"); XCTAssertGreaterThanOrEqual(out.frame.minX, 0); XCTAssertLessThanOrEqual(out.frame.maxX, app.frame.width + 1, "the account menu is not cut off")
        more("Messages"); says("Messages"); XCTAssertTrue(id("page-back").waitForExistence(timeout: 5)); shot("messages"); id("page-back").tap(); says("Home of alice")
        start(["-lab", "-at", "discussion"]); let reply = app.webViews.textViews["Reply"]; XCTAssertTrue(reply.waitForExistence(timeout: 15)); sleep(1); shot("discussion"); XCTAssertLessThanOrEqual(reply.frame.maxX, app.frame.width + 1, "the page is as wide as the phone")
        let bar = app.buttons["tab-Today"].frame.minY; reply.tap(); XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5)); reply.typeText("Invented"); sleep(1); shot("typing"); XCTAssertLessThan(reply.frame.minY, app.keyboards.firstMatch.frame.minY, "what is typed is seen"); XCTAssertEqual(app.buttons["tab-Today"].frame.minY, bar, accuracy: 2, "the bar does not ride on the keyboard")
        lab("set?down=on"); let post = app.webViews.buttons["Post"]; if !post.isHittable { app.webViews.firstMatch.swipeUp(velocity: .slow) }; post.tap(); says("Look whether it arrived"); shot("not-sent"); lab("set?down=off"); sleep(3); XCTAssertEqual(lab("posts"), "1", "the sign-in only: the app never sends a form again by itself"); app.buttons["Close"].tap()
        start(["-lab", "-at", "discussion"]); let submit = app.webViews.buttons["Submit Assignment"]; XCTAssertTrue(submit.waitForExistence(timeout: 15)); submit.tap(); let hand = app.webViews.textViews["Comment"]; XCTAssertTrue(hand.waitForExistence(timeout: 5)); sleep(1); shot("handing-in"); XCTAssertGreaterThanOrEqual(hand.frame.minX, 0); XCTAssertLessThanOrEqual(hand.frame.maxX, app.frame.width + 1, "the box for handing in fits")
        start(["-lab", "-at", "assignment/8000001"]); let file = app.webViews.links.matching(NSPredicate(format: "label CONTAINS 'Map handout'")).firstMatch; XCTAssertTrue(file.waitForExistence(timeout: 15)); for _ in 0..<4 where !file.isHittable { app.webViews.firstMatch.swipeUp(velocity: .slow) }; file.tap(); XCTAssertTrue(app.navigationBars.matching(NSPredicate(format: "identifier CONTAINS 'Map'")).firstMatch.waitForExistence(timeout: 15)); shot("file")
    }
    /// Without the one app's menu both of a course's buttons are on its page: below the name, not over it.
    func testACoursesTop() {
        start(["-reset", "-lab"]); signIn(); skip(); start(["-lab", "-at", "course/7100/materials"]); let all = app.webViews.links.matching(NSPredicate(format: "label CONTAINS 'Notifications'")), t = app.webViews.links.matching(NSPredicate(format: "label BEGINSWITH 'World History: Section 1'")).firstMatch
        XCTAssertTrue(t.waitForExistence(timeout: 20)); sleep(1); shot("course-top"); let n = all.allElementsBoundByIndex.max { $0.frame.minY < $1.frame.minY }!       // after the header's own
        XCTAssertGreaterThanOrEqual(n.frame.minY, t.frame.maxY - 1, "below the name"); XCTAssertLessThanOrEqual(n.frame.maxX, app.frame.width - 8); XCTAssertFalse(app.webViews.buttons["Change course"].exists)
    }
    /// Two people on one phone, a sign-in that ends, no connection, and leaving.
    func testAccountsAndConnection() {
        start(["-reset"]); let f = id("school-search"); XCTAssertTrue(f.waitForExistence(timeout: 10)); shot("choose-school"); f.tap(); f.typeText("alder"); let s = id("school-Alder High School"); XCTAssertTrue(s.waitForExistence(timeout: 10)); s.tap()
        XCTAssertTrue(app.webViews.textFields["Username"].waitForExistence(timeout: 20)); XCTAssertFalse(app.buttons["tab-Today"].exists, "nothing to go to before signing in"); shot("sign-in"); signIn(); skip(); XCTAssertTrue(app.buttons["tab-Today"].waitForExistence(timeout: 10))
        more("Accounts"); app.buttons["Add an account"].tap(); let again = id("school-Alder High School"); XCTAssertTrue(again.waitForExistence(timeout: 5), "used before"); again.tap(); signIn("bob"); XCTAssertTrue(app.webViews.buttons["Agree and continue"].waitForExistence(timeout: 20), "bob's Nexus is new, alice's settings are not in it"); skip(); app.buttons["tab-Courses"].tap(); says("Art History", 30); shot("second-person")
        more("Accounts"); shot("accounts"); id("place-4242").tap(); XCTAssertTrue(app.buttons["tab-Courses"].waitForExistence(timeout: 15)); app.buttons["tab-Courses"].tap(); says("World History", 20); XCTAssertFalse(app.webViews.buttons["Skip"].exists); XCTAssertFalse(app.webViews.staticTexts["Art History"].exists)
        lab("set?down=on"); more("Schoology home"); XCTAssertTrue(app.buttons["Try again"].waitForExistence(timeout: 15)); shot("offline"); says("World History"); lab("set?down=off"); app.buttons["Try again"].tap(); says("Home of alice")
        lab("expire?alice"); more("Reload"); XCTAssertTrue(app.webViews.textFields["Username"].waitForExistence(timeout: 15)); shot("expired"); signIn("bob"); XCTAssertTrue(app.alerts["That is a different account"].waitForExistence(timeout: 20)); shot("stranger"); app.alerts.buttons["Sign in as Alice Invented"].tap(); XCTAssertTrue(app.webViews.textFields["Username"].waitForExistence(timeout: 15)); sleep(1); signIn(); XCTAssertTrue(app.buttons["tab-Today"].waitForExistence(timeout: 20))
        more("Accounts"); app.buttons["Add an account"].tap(); id("school-Alder High School").tap(); signIn("bob"); XCTAssertTrue(app.alerts["You already use this account here"].waitForExistence(timeout: 20)); app.alerts.buttons["Open it"].tap(); app.buttons["tab-Courses"].tap(); says("Art History", 20)
        more("Accounts"); XCTAssertEqual(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'place-'")).count, 2, "not a third"); app.buttons["Remove from this iPhone"].tap(); app.alerts.buttons["Remove"].tap(); sleep(2); app.buttons["tab-Courses"].tap(); says("World History", 20)
        more("Accounts"); app.buttons["Sign out"].firstMatch.tap(); app.alerts.buttons["Sign out"].tap(); XCTAssertTrue(app.webViews.textFields["Username"].waitForExistence(timeout: 15)); signIn(); XCTAssertTrue(app.buttons["tab-Courses"].waitForExistence(timeout: 20)); app.buttons["tab-Courses"].tap(); says("World History", 20); XCTAssertFalse(app.webViews.buttons["Skip"].exists, "what was recorded is still there after signing out")
    }
}
