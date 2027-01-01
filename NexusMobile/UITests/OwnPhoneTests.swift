import XCTest

/// For the owner's own phone, with whatever is in the app: nothing is reset, only this test's own tasks are touched, and the look is put back.
/// `scripts/device.sh own`. Tried first in a simulator with `sim-test.sh only`; not part of its usual run.
final class OwnPhoneTests: PhoneCase {
    private let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    private func settings() { tab("Today"); app.buttons["settings"].tap() }
    private func mine() -> XCUIElementQuery { app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'row-Nexus check'")) }
    override func setUp() { super.setUp(); app.launchArguments = []
        addTeardownBlock { @MainActor in if (self.testRun?.failureCount ?? 0) > 0 { self.putBack() } }
        #if targetEnvironment(simulator)
        app.launchArguments = ["-reset", "-sample", "busy"]; app.launch(); app.terminate(); app.launchArguments = []      // the simulator has nobody's data, so it starts with the sample
        #endif
        app.launch()
    }

    func testLook() {
        settings(); press("appearance"); let was = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'theme-' AND isSelected == true")).firstMatch; XCTAssertTrue(was.waitForExistence(timeout: 6)); let id = was.identifier
        remember("theme", id); wear("paper"); app.terminate(); app.launch(); settings(); press("appearance"); XCTAssertTrue(see("theme-paper").isSelected, "kept after closing the app")
        wear(String(id.dropFirst(6))); kept.removeObject(forKey: "theme")
    }
    /// The calendars of others and the way into one's own are offered, and nothing is switched on: iOS and Google ask the person, never this.
    func testCalendarsAreOffered() {
        settings(); press("apple-calendar"); let on = el("export-stop").waitForExistence(timeout: 3)
        XCTAssertTrue(on || el("export-apple-start").waitForExistence(timeout: 6)); shot("apple-calendar"); say("schoolwork goes into Apple Calendar: \(on)")
        app.terminate(); app.launch(); tab("Calendar"); XCTAssertTrue(el("new-event").waitForExistence(timeout: 8)); tab("Courses"); XCTAssertTrue(app.tabBars.firstMatch.exists); say("calendar and courses open")
    }
    func testReminder() {
        settings(); press("reminders"); let on = app.switches.firstMatch; XCTAssertTrue(on.waitForExistence(timeout: 6)); let was = on.value as? String
        if was != "1" { remember("reminders", "off"); flip(on) }
        // iOS asks the person, and only the person answers.
        #if targetEnvironment(simulator)
        let allow = board.buttons["Allow"]; if allow.waitForExistence(timeout: 10) { allow.tap() }
        #endif
        let end = Date().addingTimeInterval(180); while Date() < end, app.switches.count < 3 { sleep(1) }; XCTAssertGreaterThan(app.switches.count, 2, "reminders were not allowed"); app.terminate(); app.launch()
        // The school's clock may not be the phone's: one task for each, and the one that is meant alerts.
        let at = Date().addingTimeInterval(120), f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "h:mma"
        for (i, z) in [TimeZone.current, TimeZone(identifier: "America/Los_Angeles")!].enumerated() { f.timeZone = z; tab("Today"); press("add-task"); addTask("Nexus check \(i + 1) today \(f.string(from: at).lowercased())"); addNow() }
        XCUIDevice.shared.press(.home)
        let alert = board.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Nexus check'")).firstMatch, came = alert.waitForExistence(timeout: 150)
        let late = Int(Date().timeIntervalSince(at)); XCTContext.runActivity(named: "reminder came: \(came), \(late) s after its time") { _ in }
        app.activate(); tab("Tasks")
        XCTAssertTrue(came, "the reminder came"); putBack(); XCTAssertFalse(mine().firstMatch.exists, "its own tasks are gone")
    }
    private var again: XCUIElement { app.buttons["Sign in"].firstMatch }
    private func rest(_ s: Double) -> Bool { let end = Date().addingTimeInterval(s); while Date() < end { let r = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Reading Schoology'")).firstMatch.exists; if !r { return true }; sleep(2) }; return false }
    /// A reading that ended is not one that worked: Settings must say that it was read, and just now.
    private func readJustNow(_ what: String) {
        settings(); let l = see("account").label, s = l.range(of: "Read ", options: .backwards).map { String(l[$0.lowerBound...]) } ?? "no reading"      // the name before it is private
        say("\(what): “\(s)”"); shot("status-\(what)")
        XCTAssertTrue(s.hasPrefix("Read ") && ["now", "second", "1 minute"].contains { s.contains($0) }, "\(what) did not end in a fresh reading: “\(s)”")
        app.navigationBars.buttons.firstMatch.tap()
    }
    private func signInAgain() throws {
        tab("Today")
        // It begins a moment after opening, and then takes a while to notice that nobody is signed in.
        let going = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Reading Schoology'")).firstMatch, end = Date().addingTimeInterval(20); while Date() < end, !going.exists, !again.exists { usleep(500_000) }
        XCTAssertTrue(rest(240), "the reading on opening ended"); shot("1-opened")
        if again.exists {
            say("signed out on opening"); again.tap(); sleep(8); shot("2-sign-in")
            let web = app.webViews.firstMatch
            if web.exists {
                guard !web.secureTextFields.firstMatch.exists else { say("a password is wanted"); throw XCTSkip("the owner signs in") }
                let who = web.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '@' AND (elementType == %d OR elementType == %d)", XCUIElement.ElementType.link.rawValue, XCUIElement.ElementType.button.rawValue))
                say("accounts offered: \(who.count)"); guard who.count == 1 else { throw XCTSkip("the owner chooses") }
                who.firstMatch.tap(); say("account chosen: one touch"); sleep(10); shot("3-after-choice")
            }
            XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 30), "back in Nexus"); sleep(3); let t = Date(); XCTAssertTrue(rest(260), "the reading after signing in ended"); say("read after signing in: \(Int(Date().timeIntervalSince(t))) s"); shot("4-read"); XCTAssertFalse(again.exists, "signed in, and read"); readJustNow("after signing in")
        } else { say("still signed in on opening") }
    }
    /// Signs in again with what the school's sign-in service remembers, then reads twice. Types nothing: it stops at a password, and at more than one account.
    func testSignInLasts() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("the real school only")
        #else
        try signInAgain()
        for n in 1...2 { settings(); app.buttons["Read Schoology now"].firstMatch.tap(); let t = Date(); app.navigationBars.buttons.firstMatch.tap(); tab("Today"); sleep(2); XCTAssertTrue(rest(260), "reading \(n) ended"); say("reading \(n): \(Int(Date().timeIntervalSince(t))) s"); shot("5-reading-\(n)"); XCTAssertFalse(again.exists, "reading \(n) is signed in too"); readJustNow("reading \(n)"); if n == 1 { sleep(65) } }
        #endif
    }
    private func say(_ t: String) { print("own: \(t)"); XCTContext.runActivity(named: t) { _ in } }
    /// The real search answers. A common word, so that nothing about the owner's school is written here. Nothing is added.
    func testRealSearch() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("the real search only")
        #else
        settings(); let add = app.buttons["Add a Schoology account"], all = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Accounts' OR label BEGINSWITH 'Add or switch'")).firstMatch
        for _ in 0..<5 where !all.isHittable { app.swipeUp() }; all.tap(); XCTAssertTrue(add.waitForExistence(timeout: 6)); add.tap()
        let f = see("school-search"); f.tap(); let t = Date(); f.typeText("lincoln high"); let found = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'school-Lincoln'"))
        XCTAssertTrue(found.firstMatch.waitForExistence(timeout: 20), "the real search answers"); say("schools shown: \(found.count) after \(Int(Date().timeIntervalSince(t))) s"); shot("search"); app.buttons["Cancel"].firstMatch.tap()
        #endif
    }
    /// Opens the attachment of one assignment. Which one comes from outside (OWN_WORK), so no real title is written here.
    func testAttachment() throws {
        guard let work = ProcessInfo.processInfo.environment["OWN_WORK"], let file = ProcessInfo.processInfo.environment["OWN_FILE"] else { throw XCTSkip("OWN_WORK and OWN_FILE say which") }
        try signInAgain(); tab("Tasks"); let f = app.searchFields.firstMatch; for _ in 0..<3 where !f.isHittable { app.swipeDown() }; f.tap(); f.typeText(work)
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'row-' AND identifier CONTAINS %@", work)).firstMatch; XCTAssertTrue(row.waitForExistence(timeout: 8)); row.tap()
        let link = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", file)).firstMatch; for _ in 0..<6 where !(link.exists && link.isHittable) { app.swipeUp() }; shot("work"); say("name shown once: \(!link.label.contains("_"))"); link.tap()
        sleep(8)
        let who = app.webViews.firstMatch.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '@' AND (elementType == %d OR elementType == %d)", XCUIElement.ElementType.link.rawValue, XCUIElement.ElementType.button.rawValue))
        if who.count == 1 { say("the school asks for the account first"); who.firstMatch.tap(); sleep(12) }; shot("file")
        // Shown, and by the page that shows files: no message that it could not be opened, and its name above it.
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'could not be' OR label CONTAINS 'not found' OR label CONTAINS 'Log in'")).firstMatch.exists, "the file opened"); XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", file, file)).firstMatch.exists, "its name is on the screen that shows it")
    }
    /// The real Schoology in Enhanced Schoology, only looked at: pages are opened and one menu, nothing is typed, sent, handed in or marked.
    func testSchoologyLook() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("the real school only")
        #else
        guard let me = Bundle.main.bundleIdentifier, let r = me.range(of: ".mobile.uitests") else { throw XCTSkip("no such app") }
        let s = XCUIApplication(bundleIdentifier: me[..<r.lowerBound] + ".schoology"), web = s.webViews.firstMatch; s.launch(); sleep(10); shot("a-opened")
        if !s.buttons["tab-Today"].waitForExistence(timeout: 15) || web.links.matching(NSPredicate(format: "label CONTAINS '@'")).firstMatch.exists {
            guard !web.secureTextFields.firstMatch.exists else { say("a password is wanted"); throw XCTSkip("the owner signs in") }
            let who = web.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '@' AND (elementType == %d OR elementType == %d)", XCUIElement.ElementType.link.rawValue, XCUIElement.ElementType.button.rawValue))
            say("accounts offered: \(who.count)"); guard who.count == 1 else { throw XCTSkip("the owner chooses") }; who.firstMatch.tap(); sleep(12); shot("b-after-choice")
        }
        XCTAssertTrue(s.buttons["tab-Today"].waitForExistence(timeout: 20), "signed in"); continueAfterFailure = true
        func wide(_ n: String) { say("\(n): back \(s.descendants(matching: .any).matching(identifier: "page-back").firstMatch.exists), notice \(s.descendants(matching: .any).matching(identifier: "notice").firstMatch.exists)") }
        for t in ["Today", "Courses", "Grades"] { let b = s.buttons["tab-\(t)"]; if b.exists { b.tap(); sleep(6); shot("c-\(t)") } }
        for n in ["Schoology home", "Messages", "Notifications"] {
            s.buttons["More"].tap(); let b = s.buttons[n]; guard b.waitForExistence(timeout: 5) else { say("\(n) is not in the menu"); continue }; b.tap(); sleep(8); shot("d-\(n)"); wide(n)
        }
        s.buttons["More"].tap(); s.buttons["Schoology home"].tap(); sleep(8)
        for n in ["Courses", "Groups"] { let b = web.descendants(matching: .any).matching(NSPredicate(format: "label == %@", n)).firstMatch; if b.exists, b.isHittable { b.tap(); sleep(3); shot("e-menu-\(n)"); b.tap(); sleep(1) } else { say("header has no \(n) to touch") } }
        #endif
    }
    /// Starts sharing through the folder OWN_FOLDER in iCloud Drive and shows a setup code until the Mac that used it has arrived. The code goes into this
    /// app's temporary folder, from where scripts/join-mac.sh takes it. What the phone holds is only added to.
    func testShareWithTheMac() throws {
        guard let folder = ProcessInfo.processInfo.environment["OWN_FOLDER"] else { throw XCTSkip("OWN_FOLDER says which") }
        app.terminate(); app.launchArguments = ["-code-file", "code.txt"]; app.launch(); settings(); press("devices")
        if !el("exchange").waitForExistence(timeout: 4) {
            press("choose-folder"); sleep(3); shot("picker")
            func open(_ n: String) -> Bool { let e = app.descendants(matching: .any).matching(NSPredicate(format: "(label == %@ OR label BEGINSWITH %@) AND (elementType == %d OR elementType == %d OR elementType == %d)", n, n + ",", XCUIElement.ElementType.cell.rawValue, XCUIElement.ElementType.button.rawValue, XCUIElement.ElementType.staticText.rawValue)).firstMatch; guard e.waitForExistence(timeout: 6) else { return false }; e.tap(); sleep(2); return true }
            if !app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", folder)).firstMatch.waitForExistence(timeout: 4) { say("browse: \(open("Browse")), again: \(open("Browse")), iCloud Drive: \(open("iCloud Drive"))") }
            shot("picker-2"); XCTAssertTrue(open(folder), "the folder is there"); shot("picker-3"); let go = app.buttons["Open"].firstMatch; XCTAssertTrue(go.waitForExistence(timeout: 6)); go.tap()
        }
        see("exchange", 20); for _ in 0..<5 where !el("add-device").isHittable { app.swipeUp() }; press("add-device"); see("copy-code", 20); say("the code is shown"); see("device-arrived", 280, "the Mac"); say("the Mac has arrived")
    }
    /// The look goes to the Mac and a change there comes back, over the real folder. Whoever runs it changes the theme on the Mac to THEME while this waits. The one from before is put back.
    func testLookTravels() throws {
        guard let theirs = ProcessInfo.processInfo.environment["OWN_THEME"] else { throw XCTSkip("OWN_THEME says which theme the Mac will choose") }
        settings(); press("appearance"); let was = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'theme-' AND isSelected == true")).firstMatch; XCTAssertTrue(was.waitForExistence(timeout: 6)); let id = was.identifier
        remember("theme", id); wear("paper"); let start = Date(); say("the phone chose a theme")
        let came = NSPredicate(format: "identifier == %@ AND isSelected == true", "theme-" + theirs), e = app.buttons.matching(came).firstMatch, end = start.addingTimeInterval(300)
        while Date() < end, !e.exists { sleep(3) }; XCTAssertTrue(e.exists, "the Mac's theme never came"); say("the Mac's theme came \(Int(Date().timeIntervalSince(start))) s after the phone's")
        wear(String(id.dropFirst(6))); kept.removeObject(forKey: "theme"); sleep(12)
    }
    /// After a run that was cut off before it could tidy up.
    func testPutBack() { putBack(); XCTAssertFalse(mine().firstMatch.exists) }

    // MARK: Leaving things as they were, also when a test fails. What to put back is kept by the test runner, so that a later run can do it.
    private let kept = UserDefaults.standard
    private func remember(_ k: String, _ v: String) { if kept.string(forKey: k) == nil { kept.set(v, forKey: k) } }
    private func flip(_ s: XCUIElement) { s.switches.firstMatch.exists ? s.switches.firstMatch.tap() : s.tap() }
    private func putBack() {
        continueAfterFailure = true; app.terminate(); app.launch()
        if app.tabBars.buttons["Tasks"].waitForExistence(timeout: 10) { app.tabBars.buttons["Tasks"].tap() }
        for _ in 0..<6 { let r = mine().firstMatch; guard r.waitForExistence(timeout: 3) else { break }; r.press(forDuration: 1); let d = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Delete'")).firstMatch; if d.waitForExistence(timeout: 3) { d.tap() }; sleep(2) }
        if let id = kept.string(forKey: "theme") { settings(); press("appearance"); wear(String(id.dropFirst(6))); kept.removeObject(forKey: "theme"); app.terminate(); app.launch() }
        if kept.string(forKey: "reminders") != nil { settings(); press("reminders"); let s = app.switches.firstMatch; if s.waitForExistence(timeout: 6) { if s.value as? String == "1" { flip(s); sleep(1) }; if s.value as? String != "1" { kept.removeObject(forKey: "reminders") } } }
    }
}
