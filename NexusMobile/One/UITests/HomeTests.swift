import XCTest

/// Nexus outside its own window, on the owner's own phone: icon, widget, Dynamic Island, Siri, a real reminder. `scripts/device.sh home`.
/// Resets nothing. What each test changes it puts back, also when it fails: the icons' appearance, the widget, its own task, the timer.
final class HomeTests: PhoneCase {
    private let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    override func setUpWithError() throws {
        continueAfterFailure = true; app.launchArguments = []
        #if targetEnvironment(simulator)
        guard ProcessInfo.processInfo.environment["HOME_TESTS"] == "1" else { throw XCTSkip("for a real phone: scripts/device.sh home") }
        #endif
    }
    private func say(_ t: String) { print("own: \(t)"); XCTContext.runActivity(named: t) { _ in } }
    private func home() { XCUIDevice.shared.press(.home); sleep(1); XCUIDevice.shared.press(.home); sleep(1) }
    /// The icon as iOS draws it, alone: nothing else of the Home Screen is kept.
    private var icon: XCUIElement { board.icons.matching(NSPredicate(format: "label BEGINSWITH 'Nexus One'")).firstMatch }
    private func find() -> Bool { home(); for _ in 0..<6 { if icon.exists, icon.isHittable { return true }; board.swipeLeft(); sleep(1) }; return false }
    private func alone(_ e: XCUIElement, _ n: String) { let a = XCTAttachment(screenshot: e.screenshot()); a.name = n; a.lifetime = .keepAlways; add(a) }
    /// Into the mode where icons shake, by a long press on a free place.
    private func edit() -> Bool {
        for y in [0.79, 0.74, 0.68] { board.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: y)).press(forDuration: 1.6); if board.buttons["Edit"].waitForExistence(timeout: 3) { return true } }
        say("no Edit button: " + board.buttons.allElementsBoundByIndex.prefix(12).map(\.label).filter { $0.count < 14 }.joined(separator: ", ")); return false
    }
    private func done() { let b = board.buttons["Done"]; if b.exists { b.tap() }; XCUIDevice.shared.press(.home); sleep(1) }

    func testIconInEveryAppearance() {
        guard find() else { return XCTFail("the icon is on no page") }
        guard edit() else { return XCTFail("the Home Screen cannot be edited") }; defer { done() }
        board.buttons["Edit"].tap(); let c = board.buttons["Customize"]; XCTAssertTrue(c.waitForExistence(timeout: 4)); guard c.exists else { return }; c.tap(); sleep(2)
        let names = ["Default", "Dark", "Clear", "Tinted"], b = names.map { n in board.buttons.matching(NSPredicate(format: "label == %@", n)).firstMatch }
        say("offered: " + zip(names, b).filter { $0.1.exists }.map(\.0).joined(separator: ", "))
        guard let was = b.firstIndex(where: { $0.exists && $0.isSelected }) else { say("which one is on cannot be told, so nothing is changed"); return XCTFail("no selected appearance") }
        say("was: \(names[was])"); defer { b[was].tap(); sleep(1); XCTAssertTrue(b[was].isSelected, "the owner's own appearance is back"); say("back: \(names[was]) \(b[was].isSelected)") }
        for (n, e) in zip(names, b) where e.exists { e.tap(); sleep(2); if icon.exists, !icon.frame.isEmpty { alone(icon, "icon-\(n)") } else { shot("icon-\(n)-whole") } }
    }
    func testMediumWidget() {
        guard find(), edit() else { return XCTFail("the Home Screen cannot be edited") }; defer { done() }
        board.buttons["Edit"].tap(); let add = board.buttons["Add Widget"]; guard add.waitForExistence(timeout: 4) else { return XCTFail("no Add Widget") }; add.tap()
        let f = board.searchFields.firstMatch; guard f.waitForExistence(timeout: 6) else { return XCTFail("no gallery") }; f.tap(); f.typeText("Nexus One")
        let r = board.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Nexus One' AND (elementType == %d OR elementType == %d)", XCUIElement.ElementType.cell.rawValue, XCUIElement.ElementType.button.rawValue)).firstMatch
        guard r.waitForExistence(timeout: 6) else { shot("gallery"); return XCTFail("Nexus is not in the gallery") }; r.tap(); sleep(2); shot("gallery-1"); for n in 2...4 { board.swipeLeft(); sleep(1); shot("gallery-\(n)") }
        for _ in 0..<3 { board.swipeRight(); usleep(600_000) }; board.swipeLeft(); sleep(1)      // the second one is the medium size
        let put = board.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget'")).firstMatch; guard put.waitForExistence(timeout: 4) else { return XCTFail("cannot be added") }; put.tap(); sleep(2)
        let w = board.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Nexus One' AND NOT (elementType == %d)", XCUIElement.ElementType.other.rawValue)).allElementsBoundByIndex.first { $0.frame.width > 200 }
        guard let w else { shot("widget-missing"); return XCTFail("the widget is not on the Home Screen") }; alone(w, "widget-medium"); say("widget \(Int(w.frame.width)) by \(Int(w.frame.height))")
        // Taken away again.
        let minus = board.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Remove' OR label BEGINSWITH 'Delete'")).allElementsBoundByIndex.min { hypot($0.frame.midX - w.frame.minX, $0.frame.midY - w.frame.minY) < hypot($1.frame.midX - w.frame.minX, $1.frame.midY - w.frame.minY) }
        guard let minus, abs(minus.frame.midX - w.frame.minX) < 40, abs(minus.frame.midY - w.frame.minY) < 40 else { shot("widget-stays"); return XCTFail("the widget has no remove button; it is still there") }; minus.tap()
        let ok = board.alerts.buttons["Remove"]; if ok.waitForExistence(timeout: 4), board.alerts.firstMatch.label.localizedCaseInsensitiveContains("widget") { ok.tap() } else { shot("widget-question"); let no = board.alerts.buttons["Cancel"]; if no.exists { no.tap() }; XCTFail("not the question about a widget; the widget is still there") }; sleep(2)
        XCTAssertFalse(w.exists && w.frame.width > 200, "the widget is gone again")
    }
    func testIslandWhileATimerRuns() {
        app.launch(); sleep(3); app.open(URL(string: "nexus://focus")!); see("focus-start").tap(); see("focus-left", 10); home(); sleep(2)
        let s = XCUIScreen.main.screenshot().image; if let c = s.cgImage?.cropping(to: CGRect(x: 0, y: 0, width: s.size.width * s.scale, height: 64 * s.scale)) { let a = XCTAttachment(image: UIImage(cgImage: c)); a.name = "island"; a.lifetime = .keepAlways; add(a) }
        let i = board.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] 'Nexus' AND NOT (elementType == %d)", XCUIElement.ElementType.icon.rawValue)).allElementsBoundByIndex.filter { $0.frame.minY < 60 && $0.frame.height < 60 }; say("in the island: \(i.count)")
        app.activate(); app.open(URL(string: "nexus://focus")!); let stop = see("focus-stop"); if stop.exists { stop.tap() }; see("focus-start"); el("focus-close").tapIfThere()
    }
    func testSiriAnswers() {
        for q in ["What's my next class in Nexus One Dev", "What's due in Nexus One Dev"] {
            XCUIDevice.shared.siriService.activate(voiceRecognitionText: q); sleep(9); shot("siri"); XCUIDevice.shared.press(.home); sleep(2)
        }
    }
    func testReminderComes() {
        app.launch(); let at = Date().addingTimeInterval(150), f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "h:mma"; f.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        func mine() -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'row-Nexus check'")).firstMatch }
        tab("Today"); press("add-task"); addTask("Nexus check today \(f.string(from: at).lowercased())"); addNow(); home()
        let came = board.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Nexus check'")).firstMatch.waitForExistence(timeout: 190); say("reminder came: \(came), \(Int(Date().timeIntervalSince(at))) s after its time")
        app.activate(); tab("Tasks"); if mine().waitForExistence(timeout: 6) { mine().press(forDuration: 1); let d = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Delete'")).firstMatch; if d.waitForExistence(timeout: 3) { d.tap() }; sleep(2) }
        XCTAssertFalse(mine().exists, "its own task is gone"); XCTAssertTrue(came, "the reminder came")
    }
}
