import XCTest

/// One app, one sign-in: Nexus and Schoology's own pages with the extension on them, each hearing at once what was done in the other. The invented school.
final class OneTests: PhoneCase {
    private func lab(_ path: String) { let e = expectation(description: path); URLSession.shared.dataTask(with: URL(string: Self.lab + path)!) { _, r, _ in if (r as? HTTPURLResponse)?.statusCode == 200 { e.fulfill() } }.resume(); wait(for: [e], timeout: 10) }
    override func setUp() { super.setUp(); lab("/lab/reset") }
    private let schools = ["-schoolsearch", PhoneCase.lab]
    private func signIn(_ who: String) { let u = app.webViews.textFields.firstMatch; XCTAssertTrue(u.waitForExistence(timeout: 15), "the school's own page"); focus(u); u.typeText(who); app.webViews.buttons["Sign in"].tap() }
    private func enter(_ who: String = "alice") { launch(nil, args: schools); app.buttons["Connect Schoology"].tap(); let f = see("school-search"); if !app.keyboards.firstMatch.exists { f.tap() }; f.typeText("alder"); see("school-Alder High School").tap(); signIn(who); see("read-now", 15); press("read-now"); tab("Tasks"); see("row-Map quiz prep", 40) }
    private func web(_ t: String, _ s: TimeInterval = 20, _ why: String = "", file: StaticString = #filePath, line: UInt = #line) { XCTAssertTrue(app.webViews.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", t)).firstMatch.waitForExistence(timeout: s), "“\(t)” is not on the page. \(why)", file: file, line: line) }
    private func more(_ n: String) { press("school-more"); let b = app.buttons[n]; XCTAssertTrue(b.waitForExistence(timeout: 5), n); b.tap() }

    func testOneSignInAndOneSetOfMarks() {
        enter(); tab("Schoology"); XCTAssertFalse(app.webViews.textFields["Username"].waitForExistence(timeout: 4), "nobody is asked to sign in again")
        web("World History", 25); XCTAssertFalse(el("extension-problem").exists, el("extension-problem").label); XCTAssertFalse(app.webViews.buttons["Skip"].exists, "no second welcome"); shot("school")
        let mark = app.webViews.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Mark \"Outline\" done")).firstMatch; XCTAssertTrue(mark.waitForExistence(timeout: 20), "missing work the extension found"); sleep(3)
        // Done in Nexus: the extension hears of it. Taken back: again.
        tab("Tasks"); for _ in 0..<5 where !el("tick-Outline").isHittable { app.swipeUp() }; press("tick-Outline"); gone("row-Outline"); tab("Schoology"); XCTAssertTrue(mark.waitForNonExistence(timeout: 15), "done in Nexus, done in Schoology"); shot("done-in-nexus")
        tab("Tasks"); app.segmentedControls.buttons["Done"].tap(); press("tick-Outline"); gone("row-Outline"); app.segmentedControls.buttons["All"].tap(); see("row-Outline"); tab("Schoology"); XCTAssertTrue(mark.waitForExistence(timeout: 15), "and taken back")
        // Done in the extension: gone in Nexus.
        mark.tap(); XCTAssertTrue(mark.waitForNonExistence(timeout: 8)); tab("Tasks"); XCTAssertTrue(el("row-Outline").waitForNonExistence(timeout: 20), "done in Schoology, done in Nexus"); shot("done-in-school")
    }

    /// A course's name and the theme, in both directions; and all of it is still there after the app was closed.
    func testLooksFollowInBothDirections() {
        enter(); tab("Schoology"); web("World History", 25); sleep(2)
        tab("Courses"); press("course-Biology"); app.buttons["course-options"].tap(); app.buttons["Customize"].tap(); let f = see("nickname"); focus(f); f.typeText("Life"); app.buttons["save"].tap(); tab("Schoology"); web("Life", 20, "a name given in Nexus"); shot("named")
        tab("Today"); app.buttons["settings"].tap(); press("appearance"); let dark = el("theme-nexus-dark"); for _ in 0..<6 where !dark.isHittable { app.swipeUp() }; dark.tap(); app.navigationBars.buttons.firstMatch.tap(); app.buttons["Done"].tap()
        tab("Schoology"); sleep(5); shot("dark"); again(schools); tab("Schoology"); web("Life", 25, "kept"); XCTAssertFalse(app.webViews.textFields["Username"].exists); shot("again")
    }
    /// Another person on the same phone: their own sign-in, their own Schoology, their own marks. Signing out of one leaves the other alone.
    func testTwoPeopleAndSigningOut() {
        enter(); tab("Schoology"); web("World History", 25)
        tab("Today"); app.buttons["settings"].tap(); app.buttons["Accounts on this phone"].tap(); app.buttons["Add a Schoology account"].tap(); see("school-Alder High School").tap(); signIn("bob"); press("read-now")
        if app.buttons["Done"].waitForExistence(timeout: 3) { app.buttons["Done"].tap() }
        tab("Schoology"); web("Art History", 25, "bob's own"); XCTAssertFalse(app.webViews.staticTexts["World History"].exists, "nothing of alice's"); XCTAssertFalse(el("extension-problem").exists); shot("bob")
        tab("Today"); app.buttons["settings"].tap(); press("account"); app.buttons["Sign out of Schoology"].tap(); app.buttons["Sign out"].tap(); says("account", "Signed out"); app.buttons["Done"].firstMatch.tap()
        tab("Schoology"); XCTAssertTrue(app.buttons["Sign in"].waitForExistence(timeout: 8), "signed out in Nexus is signed out here"); XCTAssertFalse(app.webViews.firstMatch.exists); shot("signed-out")
        tab("Today"); app.buttons["settings"].tap(); app.buttons["Accounts on this phone"].tap(); app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'account-' AND NOT (value CONTAINS 'selected')")).firstMatch.tap(); if app.buttons["Done"].waitForExistence(timeout: 2) { app.buttons["Done"].firstMatch.tap() }
        tab("Schoology"); web("World History", 25, "alice is still signed in"); shot("alice")
    }

    /// Safari with the same extension, on the same phone. It cannot reach the app's data; what is done there is there in Nexus when Nexus is opened, and
    /// the other way with the next page. Signing in there is Safari's own: no session passes between the two.
    func testSafariHearsAndTells() {
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari"), settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences"), board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        func go(_ t: String) {
            let e = settings.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND elementType IN %@", t, [XCUIElement.ElementType.cell.rawValue, XCUIElement.ElementType.button.rawValue, XCUIElement.ElementType.staticText.rawValue])).firstMatch
            for _ in 0..<8 where !(e.exists && e.isHittable) { settings.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.7)).press(forDuration: 0.05, thenDragTo: settings.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.25))); sleep(1) }; e.tap()
        }
        func page(_ l: String) -> XCUIElement { safari.webViews.descendants(matching: .any).matching(NSPredicate(format: "label == %@", l)).firstMatch }
        enter(); XCUIDevice.shared.press(.home); sleep(1)
        settings.terminate(); settings.launch(); go("Apps"); go("Safari"); go("Extensions"); let on = settings.switches["Allow Extension"].firstMatch; for _ in 0..<4 where !on.exists { sleep(1); settings.cells.matching(NSPredicate(format: "label CONTAINS 'Nexus'")).firstMatch.tap(); _ = on.waitForExistence(timeout: 3) }
        XCTAssertTrue(on.exists, "the extension is offered in Settings"); if on.value as? String == "0" { on.switches.firstMatch.exists ? on.switches.firstMatch.tap() : on.tap() }; sleep(1); settings.swipeUp(); sleep(1)
        let row = settings.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '127.0.0.1' AND elementType IN %@", [XCUIElement.ElementType.cell.rawValue, XCUIElement.ElementType.button.rawValue])).firstMatch
        if row.waitForExistence(timeout: 3) { row.tap(); sleep(1); let a = settings.descendants(matching: .any).matching(NSPredicate(format: "label == 'Allow'")).firstMatch; if a.exists { a.tap() }; sleep(1) }
        safari.launch(); safari.open(URL(string: Self.lab + "/home")!); let u = safari.webViews.textFields["Username"]
        if u.waitForExistence(timeout: 8) { for _ in 0..<4 where !safari.keyboards.firstMatch.exists { u.tap(); _ = safari.keyboards.firstMatch.waitForExistence(timeout: 4) }; u.typeText("alice"); let p = safari.webViews.secureTextFields["Password"]; p.tap(); sleep(1); p.typeText("invented\n") }
        for a in [board, safari] { let b = a.buttons["Not Now"]; if b.waitForExistence(timeout: 2) { b.tap() } }
        sleep(4); safari.open(URL(string: Self.lab + "/home#nexus/home")!); let mark = page("Mark \"Outline\" done")
        if !mark.waitForExistence(timeout: 12) { let o = safari.webViews.buttons.matching(NSPredicate(format: "label CONTAINS 'Nexus'")).firstMatch; if o.exists { o.tap(); let w = safari.webViews.buttons["Open Nexus"]; if w.waitForExistence(timeout: 3) { w.tap() } } }
        XCTAssertTrue(mark.waitForExistence(timeout: 30), "missing work, in Safari"); shot("safari"); XCTAssertFalse(safari.webViews.buttons["Skip"].exists, "Nexus has welcomed them already")
        for _ in 0..<5 where mark.frame.maxY > safari.frame.height * 0.7 { safari.swipeUp(velocity: .slow) }; mark.tap(); XCTAssertTrue(mark.waitForNonExistence(timeout: 8), "ticked in Safari"); sleep(4)      // the bars at the bottom cover what lies under them
        app.activate(); tab("Tasks"); XCTAssertTrue(el("row-Outline").waitForNonExistence(timeout: 15), "done in Safari, done in Nexus"); shot("after-safari")
        app.segmentedControls.buttons["Done"].tap(); press("tick-Outline"); gone("row-Outline"); sleep(1); XCUIDevice.shared.press(.home); sleep(1)
        safari.activate(); safari.open(URL(string: Self.lab + "/home#nexus/home")!); XCTAssertTrue(mark.waitForExistence(timeout: 30), "taken back in Nexus, open again in Safari"); shot("safari-again")
    }
}
