import XCTest

/// Invented data only. The day, the hour and the phone's zone are given at launch, so a test means the same on any Mac, on any day.
class PhoneCase: XCTestCase {
    let app = XCUIApplication()
    static let lab = "http://127.0.0.1:" + (ProcessInfo.processInfo.environment["LABPORT"] ?? "8765")
    override func setUp() { continueAfterFailure = false; XCUIDevice.shared.orientation = .portrait }
    /// Wednesday, 10:20 in the morning at the school.
    static let wednesday = "2026-12-16T18:20:00Z", saturday = "2026-12-19T18:20:00Z"

    func launch(_ sample: String? = "busy", reset: Bool = true, zone: String = "America/Los_Angeles", now: String = PhoneCase.wednesday, args extra: [String] = []) {
        app.terminate()
        app.launchArguments = (reset ? ["-reset"] : []) + (sample.map { ["-sample", $0] } ?? []) + ["-zone", zone, "-now", now, "-labport", String(Self.lab.suffix(4))] + extra; app.launch()
    }
    func again(zone: String = "America/Los_Angeles", now: String = PhoneCase.wednesday, _ extra: [String] = []) { launch(nil, reset: false, zone: zone, now: now, args: extra) }
    func shot(_ n: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = n; a.lifetime = .keepAlways; add(a) }
    func el(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }
    @discardableResult func see(_ id: String, _ seconds: TimeInterval = 8, _ why: String = "", file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let e = el(id); XCTAssertTrue(e.waitForExistence(timeout: seconds), "\(id) is not there. \(why)", file: file, line: line); return e
    }
    func gone(_ id: String, _ why: String = "", file: StaticString = #filePath, line: UInt = #line) { XCTAssertTrue(el(id).waitForNonExistence(timeout: 6), "\(id) is still there. \(why)", file: file, line: line) }
    func text(_ part: String, _ seconds: TimeInterval = 8, file: StaticString = #filePath, line: UInt = #line) { XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch.waitForExistence(timeout: seconds), "nothing says “\(part)”", file: file, line: line) }
    func expect(_ why: String, file: StaticString = #filePath, line: UInt = #line, _ ok: () -> Bool) { let end = Date() + 6; while !ok(), Date() < end { usleep(200_000) }; XCTAssertTrue(ok(), why, file: file, line: line) }
    func says(_ id: String, _ part: String, _ why: String = "", file: StaticString = #filePath, line: UInt = #line) {
        let e = see(id, file: file, line: line), p = NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", part, part)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation(for: p, evaluatedWith: e)], timeout: 15), .completed, "\(id) says “\(e.label)” / “\(e.value ?? "")”, expected “\(part)”. \(why)", file: file, line: line)
    }
    func tab(_ n: String) { let b = app.tabBars.buttons[n]; XCTAssertTrue(b.waitForExistence(timeout: 8), "tab \(n)"); b.tap() }
    /// Types a new task into the add sheet, once the keyboard has settled.
    func addTask(_ t: String) { let f = see("new-task"); _ = app.keyboards.firstMatch.waitForExistence(timeout: 4); f.typeText(t) }
    func addNow(file: StaticString = #filePath, line: UInt = #line) { still(app.buttons["add-now"], file: file, line: line).tap(); gone("add-now", "the sheet closes", file: file, line: line) }
    /// Waits until it has stopped moving: a touch that lands while a sheet follows the keyboard is dropped, as it would be for a person.
    @discardableResult func still(_ e: XCUIElement, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        XCTAssertTrue(e.waitForExistence(timeout: 8), file: file, line: line); var last = CGRect.null, same = 0
        for _ in 0..<40 { let f = e.frame; same = f == last ? same + 1 : 0; last = f; if same >= 3 { return e }; usleep(200_000) }
        XCTFail("it never stopped moving", file: file, line: line); return e
    }
    /// Touches a field until it is the one being typed into.
    func focus(_ e: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let p = NSPredicate(format: "hasKeyboardFocus == true")
        for _ in 0..<4 { still(e, file: file, line: line).tap(); if XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: p, object: e)], timeout: 4) == .completed { return } }
        XCTFail("the field never took the keyboard", file: file, line: line)
    }
    /// Scrolls until it can be touched, then touches it.
    func press(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        // A row that is only just sliding in has no place to be touched yet.
        let e = still(find(id, file: file, line: line), file: file, line: line); for _ in 0..<6 where !reachable(e) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(e.isHittable, "\(id) cannot be reached", file: file, line: line); e.tap()
    }
    /// In Appearance: finds a theme by a word of its name, looks at it large, and puts it on.
    func wear(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let part = app.segmentedControls.buttons["Themes"]; if part.waitForExistence(timeout: 6) { part.tap() }
        let f = app.searchFields.firstMatch, word = id.replacingOccurrences(of: "-", with: " "); focus(f, file: file, line: line); if app.buttons["Clear text"].exists { app.buttons["Clear text"].tap() }; f.typeText(word)
        still(el("theme-" + id), file: file, line: line).tap(); still(app.buttons["apply"], file: file, line: line).tap(); gone("stage-name", file: file, line: line)
        let e = el("theme-" + id), p = NSPredicate(format: "isSelected == true"); XCTAssertEqual(XCTWaiter.wait(for: [expectation(for: p, evaluatedWith: e)], timeout: 6), .completed, "\(id) is worn", file: file, line: line)
    }
    /// Lists make their rows as they come into view, so look by scrolling.
    @discardableResult func find(_ id: String, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let e = el(id); if e.waitForExistence(timeout: 5) { return e }
        for _ in 0..<8 where !e.exists { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(e.exists, "\(id) is not there, even after scrolling", file: file, line: line); return e
    }
    private func reachable(_ e: XCUIElement) -> Bool { e.isHittable && e.frame.maxY < app.frame.height - 100 }
}
extension XCUIElement { func tapIfThere() { if waitForExistence(timeout: 2) { tap() } } }
