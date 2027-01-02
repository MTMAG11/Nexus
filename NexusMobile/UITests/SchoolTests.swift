import XCTest
import NexusCore

/// Signing in and reading, against the invented school in lab/server.py. This shows that the parts work together, not that any real school's sign-in does.
final class SchoolTests: PhoneCase {
    private func lab(_ path: String) { let e = expectation(description: path); URLSession.shared.dataTask(with: URL(string: Self.lab + path)!) { _, r, _ in if (r as? HTTPURLResponse)?.statusCode == 200 { e.fulfill() } }.resume(); wait(for: [e], timeout: 10) }
    override func setUp() { super.setUp(); lab("/lab/reset") }
    private let schools = ["-schoolsearch", PhoneCase.lab]
    private func begin() { launch(nil, args: schools); app.buttons["Sign in to Schoology"].tap() }
    private func look(_ words: String) { let f = see("school-search"); if !app.keyboards.firstMatch.exists { f.tap() }; f.typeText(words) }
    private func choose(_ words: String = "alder", _ school: String = "Alder High School") { look(words); see("school-" + school).tap() }
    private func signIn(_ who: String) { let u = app.webViews.textFields.firstMatch; XCTAssertTrue(u.waitForExistence(timeout: 15), "the school's own page"); focus(u); u.typeText(who); XCTAssertEqual(XCTWaiter.wait(for: [expectation(for: NSPredicate(format: "value == %@", who), evaluatedWith: u)], timeout: 8), .completed, "typed: \(u.value ?? "")"); app.webViews.buttons["Sign in"].tap() }
    private func readNow() { tab("Today"); app.buttons["settings"].tap(); app.buttons["Read Schoology now"].tap(); let ready = app.buttons.matching(NSPredicate(format: "label == 'Read Schoology now' AND enabled == YES")).firstMatch, out = el("sign-in-again"), end = Date() + 40; while !(out.exists || ready.exists), Date() < end { usleep(300_000) }; XCTAssertTrue(out.exists || ready.exists, "the reading is over") }
    private func done() { app.buttons["Done"].tap() }

    func testFindingASchool() {
        begin(); shot("find-school"); look("al"); XCTAssertFalse(el("school-Alder High School").waitForExistence(timeout: 2), "too short to ask"); look("der"); see("school-Alder High School"); see("school-Alder Middle School"); text("Alder, OR 97000")
        text("an address of its own"); XCTAssertFalse(el("school-Alderwood Academy").isEnabled); shot("schools-found")
        look(" zzz"); see("no-schools"); app.buttons["Clear"].tap(); lab("/lab/set?search=off"); look("birch"); see("search-silent"); see("their-page"); shot("search-silent"); lab("/lab/reset")
        app.buttons["Clear"].tap(); look("lab.schoology.com"); see("school-lab").tap(); XCTAssertTrue(app.webViews.textFields.firstMatch.waitForExistence(timeout: 15), "an address where the name goes works too"); app.buttons["Cancel"].tap()
        app.buttons["Sign in to Schoology"].tap(); XCTAssertFalse(app.staticTexts["Used before"].waitForExistence(timeout: 1), "nobody signed in there"); press("type-address"); let f = see("school-address"); f.tap(); f.typeText("example.com"); press("continue"); text("It ends in schoology.com"); shot("address")
    }
    /// Choosing while the next search is still going left its wheel turning behind the sign-in page for as long as the app was open (2026-12-24).
    func testChoosingWhileStillSearching() {
        lab("/lab/set?search=slow"); begin(); look("ald"); let s = see("school-Alder High School"); app.typeText("e"); usleep(700_000); XCTAssertTrue(s.exists, "what was found stays while the next search goes on"); let start = Date(); s.tap()
        XCTAssertTrue(app.webViews.textFields.firstMatch.waitForExistence(timeout: 15)); app.buttons["Cancel"].tap(); XCTAssertLessThan(Date().timeIntervalSince(start), 40, "the app comes to rest")
    }
    func testSignInReadExpireReturn() {
        begin(); choose(); signIn("nobody"); XCTAssertTrue(app.webViews.textFields.firstMatch.waitForExistence(timeout: 8)); XCTAssertFalse(el("read-now").exists, "a refused sign-in is not a sign-in")
        signIn("alice"); see("read-now", 15); shot("signed-in"); press("read-now")
        tab("Tasks"); see("row-Map quiz prep", 40); XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Handed in'")).firstMatch.waitForExistence(timeout: 30), "what Schoology says was handed in is folded away"); shot("read"); tab("Courses"); text("World History"); text("95.4%"); shot("courses-read")
        tab("Tasks"); press("row-Map quiz prep"); text("Study the map"); app.buttons.matching(NSPredicate(format: "label CONTAINS 'Map handout'")).firstMatch.tap(); XCTAssertTrue(app.navigationBars.matching(NSPredicate(format: "identifier CONTAINS 'Map'")).firstMatch.waitForExistence(timeout: 15) || app.otherElements["Map handout"].exists); sleep(2); shot("attachment")
        again(); press("zone-yes"); gone("zone-yes", "asked once"); again(); XCTAssertFalse(el("zone-yes").waitForExistence(timeout: 2), "and not again"); tab("Tasks"); see("row-Map quiz prep", 8, "kept after a relaunch")
        lab("/lab/expire?alice"); readNow(); says("account", "Signed out"); see("sign-in-again"); done(); text("Signed out of Schoology"); shot("expired"); tab("Tasks"); see("row-Map quiz prep", 6, "still readable")
        tab("Today"); app.buttons["Sign in"].firstMatch.tap(); signIn("alice"); XCTAssertTrue(app.staticTexts["Signed out of Schoology"].waitForNonExistence(timeout: 30), "the same person again needs no further question")
        app.buttons["settings"].tap(); press("account"); app.buttons["Sign out of Schoology"].tap(); app.buttons["Sign out"].tap(); says("account", "Signed out"); app.buttons["Sign in again"].tap(); XCTAssertTrue(app.webViews.textFields.firstMatch.waitForExistence(timeout: 15), "the session is gone")
        app.buttons["Cancel"].tap(); done(); app.buttons["settings"].tap(); app.buttons["Accounts on this phone"].tap(); app.buttons["Add a Schoology account"].tap(); text("Used before"); see("school-Alder High School"); shot("used-before")
    }
    /// What lasts when the app is closed. A sign-in the school marks as lasting does, even when the app is ended at once. One it gives only until
    /// the browser closes does not, and that is the school's choice: then a school that signs in elsewhere is asked again by itself, and where it
    /// insists on a person choosing (as Schoology does with Google) that is one touch, not a password.
    func testClosingTheApp() {
        begin(); choose(); signIn("alice"); see("read-now", 15); press("read-now"); tab("Tasks"); see("row-Map quiz prep", 40); again(schools); readNow(); XCTAssertFalse(el("account").label.contains("Signed out"), "a lasting sign-in lasts"); done()
        lab("/lab/set?cookie=session&sso=silent"); lab("/lab/expire?alice"); readNow(); says("account", "Signed out", "nobody is known to the other site yet"); done()
        app.buttons["Sign in"].firstMatch.tap(); signIn("alice"); XCTAssertTrue(app.staticTexts["Signed out of Schoology"].waitForNonExistence(timeout: 30)); again(schools); readNow(); XCTAssertFalse(el("account").label.contains("Signed out"), "signed in again without anyone: \(el("account").label)"); done()
        lab("/lab/set?sso=ask"); again(schools); readNow(); says("account", "Signed out", "a page that asks which account is not passed by the app itself"); done(); shot("after-closing")
        app.buttons["Sign in"].firstMatch.tap(); let me = app.webViews.links["alice"]; XCTAssertTrue(me.waitForExistence(timeout: 15), "the other site still knows who it was"); XCTAssertFalse(app.webViews.secureTextFields.firstMatch.exists); shot("one-touch"); me.tap()
        XCTAssertTrue(app.staticTexts["Signed out of Schoology"].waitForNonExistence(timeout: 30)); tab("Tasks"); see("row-Map quiz prep")
    }
    /// Someone else signs in where alice was. Nothing of alice's is touched, and nothing is filed under the wrong name.
    func testSomeoneElseSignsInAgain() {
        begin(); choose(); signIn("alice"); press("read-now"); tab("Tasks"); see("row-Map quiz prep", 40); press("tick-Map quiz prep"); gone("row-Map quiz prep"); lab("/lab/expire?alice"); readNow(); done()
        app.buttons["Sign in"].firstMatch.tap(); signIn("bob"); text("That is a different account", 15); shot("someone-else"); press("add-person"); tab("Tasks"); see("row-Map quiz prep", 40, "bob's own, not ticked"); tab("Courses"); text("Art History")
        tab("Today"); app.buttons["settings"].tap(); app.buttons["Accounts on this phone"].tap(); app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'account-'")).element(boundBy: 0).tap()
        // Another account is another Today: Settings closes with the one it belonged to.
        see("today-facts"); app.buttons["settings"].tap(); says("account", "Not connected", "the sign-in went with bob"); done(); tab("Courses"); text("World History")
    }
    func testTwoAccountsStayApart() {
        begin(); choose(); signIn("alice"); press("read-now"); tab("Tasks"); see("row-Map quiz prep", 40); press("tick-Map quiz prep"); gone("row-Map quiz prep")
        tab("Today"); app.buttons["settings"].tap(); app.buttons["Accounts on this phone"].tap(); app.buttons["Add a Schoology account"].tap(); see("school-Alder High School").tap(); signIn("bob"); press("read-now")
        if app.buttons["Done"].waitForExistence(timeout: 3) { app.buttons["Done"].tap() }
        tab("Tasks"); see("row-Map quiz prep", 40, "the first account's mark is not this one's"); let s = app.searchFields.firstMatch; s.tap(); s.typeText("the"); gone("row-Read the chapter"); s.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3) + "statue"); see("row-Sketch a statue"); app.buttons["Close"].firstMatch.tapIfThere(); tab("Courses"); text("Art History"); shot("second-account")
        again(); text("Wednesday"); tab("Courses"); text("Art History")
        // Changing accounts closes the settings. Asked for again while they were still closing, they opened, shut by themselves, and no touch opened them until the app was started anew.
        tab("Today"); let open = app.buttons["settings"]
        for n in 0..<8 {
            open.tap(); see("account"); app.buttons["Accounts on this phone"].tap(); let to = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'account-'")).element(boundBy: n % 2); XCTAssertTrue(to.waitForExistence(timeout: 5)); to.tap()
            open.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); if !app.buttons["Accounts on this phone"].waitForExistence(timeout: 3) { open.tap() }       // on the sheet that was leaving
            sleep(1); XCTAssertTrue(app.buttons["Accounts on this phone"].waitForExistence(timeout: 5), "the settings open and stay, change \(n)")
            app.buttons["Done"].firstMatch.tap(); gone("account")
        }
    }
    /// The Mac's code, pasted, as a phone without a camera does it. The wrong person, a cancelled try, the right one, the folder, and the same code again.
    func testSetUpFromTheMac() throws {
        let folder = NSTemporaryDirectory() + "setup-\(UUID())"; try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        let code = SetupCode(account: SyncAccount(host: "lab.schoology.com", userId: "4242"), school: "Alder High School", folder: "Nexus")
        launch(nil, args: schools + ["-folder", folder]); press("from-mac"); shot("setup-start"); let f = see("setup-code")
        func give(_ t: String) { focus(f); if let v = f.value as? String, !v.hasPrefix("Or paste") { f.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: v.count)) }; f.typeText(t); press("setup-go") }
        give("https://example.com"); text("isn’t a Nexus setup code"); give(code.text); signIn("bob"); text("Your Mac uses another Schoology account", 15); XCTAssertFalse(el("add-person").exists); shot("setup-wrong-person"); press("other-person"); XCTAssertTrue(app.webViews.textFields.firstMatch.waitForExistence(timeout: 15), "nothing of bob is left"); app.buttons["Cancel"].tap(); see("start-local")
        press("from-mac"); give(code.text); signIn("alice"); press("read-now"); text("Choose the folder “Nexus”", 20); shot("setup-folder"); press("setup-folder"); says("setup-result", "Waiting for your Mac"); shot("setup-done"); press("setup-done"); tab("Tasks"); see("row-Map quiz prep", 40)
        tab("Today"); app.buttons["settings"].tap(); says("devices", "On")
        // The same code again, from the sync screen of a copy that has it already.
        press("devices"); find("stop-sync"); press("stop-sync"); press("from-mac"); give(code.text); text("was used already"); shot("setup-replayed")
    }
}
