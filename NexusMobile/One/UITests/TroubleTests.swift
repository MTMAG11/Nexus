import XCTest

/// The whole app when things go wrong around it: no signal, ended in the middle, put aside, told no. The invented school and the phone's own alerts.
final class TroubleTests: PhoneCase {
    private let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    private func lab(_ path: String) { let e = expectation(description: path); URLSession.shared.dataTask(with: URL(string: Self.lab + path)!) { _, r, _ in if (r as? HTTPURLResponse)?.statusCode == 200 { e.fulfill() } }.resume(); wait(for: [e], timeout: 10) }
    override func setUp() { super.setUp(); lab("/lab/reset") }
    override func tearDown() { lab("/lab/reset"); super.tearDown() }
    private let schools = ["-schoolsearch", PhoneCase.lab]
    private func enter() {
        launch(nil, args: schools); app.buttons["Connect Schoology"].tap(); let f = see("school-search"); if !app.keyboards.firstMatch.exists { f.tap() }; f.typeText("alder"); see("school-Alder High School").tap()
        let u = app.webViews.textFields.firstMatch; XCTAssertTrue(u.waitForExistence(timeout: 15)); focus(u); u.typeText("alice"); app.webViews.buttons["Sign in"].tap(); see("read-now", 15); press("read-now")
    }
    private func web(_ t: String, _ s: TimeInterval = 25, _ why: String = "", file: StaticString = #filePath, line: UInt = #line) { XCTAssertTrue(app.webViews.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", t)).firstMatch.waitForExistence(timeout: s), "“\(t)” is not on the page. \(why)", file: file, line: line) }
    private func readBegins() { tab("Today"); app.buttons["settings"].tap(); app.buttons["Read Schoology now"].tap() }
    private func aside(_ s: UInt32) { XCUIDevice.shared.press(.home); sleep(s); app.activate() }

    /// The first reading is cut off by ending the app, twice at different moments; then a touch and the end of the app at once.
    func testEndedInTheMiddle() {
        enter(); usleep(700_000); app.terminate(); again(schools); readBegins(); usleep(1_500_000); app.terminate()
        again(schools); readBegins(); app.buttons["Done"].tap(); tab("Tasks"); see("row-Map quiz prep", 45, "read after being ended twice"); press("tick-Map quiz prep"); app.terminate()
        again(schools); tab("Tasks"); find("row-Outline"); XCTAssertFalse(el("row-Map quiz prep").exists, "a mark is kept though the app was ended at once")
        tab("Schoology"); web("World History"); app.terminate(); again(schools); tab("Schoology"); web("World History", 25, "ended with the school open"); XCTAssertFalse(app.webViews.textFields["Username"].exists)
        tab("Courses"); text("World History")
    }
    /// No signal, in both halves, then a signal again. And put aside while it reads.
    func testNoSignalAndPutAside() {
        enter(); aside(3); tab("Tasks"); see("row-Map quiz prep", 45, "read although it was put aside")
        lab("/lab/set?down=on"); again(schools); tab("Tasks"); see("row-Map quiz prep"); press("tick-Map quiz prep"); gone("row-Map quiz prep", "marks work without a signal")
        tab("Schoology"); sleep(6); shot("school-offline"); text("Schoology did not open"); aside(2)
        tab("Today"); app.buttons["settings"].tap(); app.buttons["Read Schoology now"].tap(); XCTAssertTrue(app.buttons["Read Schoology now"].wait(for: \.isEnabled, toEqual: true, timeout: 60)); shot("read-offline"); app.buttons["Done"].tap(); text("offline")
        lab("/lab/set?down=off"); tab("Schoology"); app.buttons["Try again"].tap()
        web("World History", 30, "back with the signal"); shot("school-back"); tab("Tasks"); XCTAssertFalse(el("row-Map quiz prep").exists)
    }
    /// The school ends the sign-in while its pages are open. One sign-in there is enough for all of the app.
    func testSignedOutInTheMiddle() {
        enter(); tab("Tasks"); see("row-Map quiz prep", 45); tab("Schoology"); web("World History"); lab("/lab/expire?alice"); press("school-more"); app.buttons["Reload"].tap()
        let u = app.webViews.textFields["Username"]; XCTAssertTrue(u.waitForExistence(timeout: 20), "the school's own page asks"); shot("asks-again"); tab("Tasks"); see("row-Map quiz prep", 6, "still readable")
        tab("Schoology"); focus(u); u.typeText("alice"); app.webViews.buttons["Sign in"].tap(); web("World History", 30); tab("Today"); XCTAssertTrue(app.staticTexts["Signed out of Schoology"].waitForNonExistence(timeout: 40))
    }

    // MARK: Reminders. The real clock, and nothing of the school.

    private func fresh() { app.launchArguments = ["-reset"]; app.launch(); press("start-local"); see("add-task") }
    private func remind() { tab("Today"); app.buttons["settings"].tap(); press("reminders"); let s = see("remind"); (s.switches.firstMatch.exists ? s.switches.firstMatch : s).tap() }
    /// Told no: it says so, says where to change it, and does not pretend to be on.
    /// A run of its own: iOS asks once per installation.
    func testToldNotToNotify() throws {
        fresh(); remind(); guard board.alerts.firstMatch.waitForExistence(timeout: 10) else { throw XCTSkip("this installation was answered before") }; let no = board.buttons["Don’t Allow"].exists ? board.buttons["Don’t Allow"] : board.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Don'")).firstMatch; XCTAssertTrue(no.waitForExistence(timeout: 10)); no.tap()
        text("does not allow Nexus to notify"); XCTAssertTrue(app.buttons["Open iPhone Settings"].exists); let s = el("remind"); XCTAssertEqual((s.switches.firstMatch.exists ? s.switches.firstMatch : s).value as? String, "0"); shot("told-no")
        app.navigationBars.buttons.firstMatch.tap(); app.buttons["Done"].tap(); press("add-task"); addTask("Still works today 11:59pm"); addNow(); see("row-Still works")
    }
    /// Two alerts after the app was ended. One is answered with "Mark done" where it stands: the app, which was not running, files it.
    func testAnsweredWhileClosed() {
        fresh(); remind(); let yes = board.buttons["Allow"]; if yes.waitForExistence(timeout: 10) { yes.tap() }; XCTAssertTrue(app.switches.element(boundBy: 2).waitForExistence(timeout: 8)); app.navigationBars.buttons.firstMatch.tap(); app.buttons["Done"].tap()
        let at = Date().addingTimeInterval(100), f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "h:mma"
        press("add-task"); addTask("Water plants today \(f.string(from: at).lowercased())"); addNow(); see("row-Water plants"); sleep(1); app.terminate()
        let alert = board.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Water plants'")).firstMatch; XCTAssertTrue(alert.waitForExistence(timeout: 130), "it comes though the app was ended"); alert.press(forDuration: 1.2)
        let done = board.buttons["Mark done"]; XCTAssertTrue(done.waitForExistence(timeout: 6)); shot("answers"); XCTAssertTrue(board.buttons["In an hour"].exists); done.tap(); sleep(4); XCTAssertNotEqual(app.state, .runningForeground, "it stays where it was")
        app.launchArguments = []; app.launch(); tab("Tasks"); XCTAssertFalse(el("row-Water plants").waitForExistence(timeout: 3)); app.segmentedControls.buttons["Done"].tap(); see("row-Water plants")
    }
}
