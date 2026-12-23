import XCTest

/// Invented data only. The day, the hour and the phone's zone are given at launch, so a test means the same on any Mac, on any day.
class PhoneCase: XCTestCase {
    let app = XCUIApplication()
    override func setUp() { continueAfterFailure = false; XCUIDevice.shared.orientation = .portrait }
    /// Wednesday, 10:20 in the morning at the school.
    static let wednesday = "2026-12-16T18:20:00Z", saturday = "2026-12-19T18:20:00Z"

    func launch(_ sample: String? = "busy", reset: Bool = true, zone: String = "America/Los_Angeles", now: String = PhoneCase.wednesday, args extra: [String] = []) {
        app.terminate()
        app.launchArguments = (reset ? ["-reset"] : []) + (sample.map { ["-sample", $0] } ?? []) + ["-zone", zone, "-now", now] + extra; app.launch()
    }
    func again(zone: String = "America/Los_Angeles", now: String = PhoneCase.wednesday, _ extra: [String] = []) { launch(nil, reset: false, zone: zone, now: now, args: extra) }
    func shot(_ n: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = n; a.lifetime = .keepAlways; add(a) }
    func el(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }
    @discardableResult func see(_ id: String, _ seconds: TimeInterval = 8, _ why: String = "", file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let e = el(id); XCTAssertTrue(e.waitForExistence(timeout: seconds), "\(id) is not there. \(why)", file: file, line: line); return e
    }
    func gone(_ id: String, _ why: String = "", file: StaticString = #filePath, line: UInt = #line) { XCTAssertTrue(el(id).waitForNonExistence(timeout: 6), "\(id) is still there. \(why)", file: file, line: line) }
    func text(_ part: String, _ seconds: TimeInterval = 8, file: StaticString = #filePath, line: UInt = #line) { XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch.waitForExistence(timeout: seconds), "nothing says “\(part)”", file: file, line: line) }
    func says(_ id: String, _ part: String, _ why: String = "", file: StaticString = #filePath, line: UInt = #line) {
        let e = see(id, file: file, line: line), p = NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", part, part)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation(for: p, evaluatedWith: e)], timeout: 6), .completed, "\(id) says “\(e.label)” / “\(e.value ?? "")”, expected “\(part)”. \(why)", file: file, line: line)
    }
    func tab(_ n: String) { let b = app.tabBars.buttons[n]; XCTAssertTrue(b.waitForExistence(timeout: 8), "tab \(n)"); b.tap() }
    /// Types a new task into the add sheet, once the keyboard has settled.
    func addTask(_ t: String) { let f = see("new-task"); _ = app.keyboards.firstMatch.waitForExistence(timeout: 4); f.typeText(t) }
    func addNow(file: StaticString = #filePath, line: UInt = #line) { app.buttons["add-now"].tap(); gone("add-now", "the sheet closes", file: file, line: line) }
    /// Scrolls until it can be touched, then touches it.
    func press(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let e = find(id, file: file, line: line); for _ in 0..<6 where !reachable(e) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(e.isHittable, "\(id) cannot be reached", file: file, line: line); e.tap()
    }
    /// Lists make their rows as they come into view, so look by scrolling.
    @discardableResult func find(_ id: String, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let e = el(id); if e.waitForExistence(timeout: 5) { return e }
        for _ in 0..<8 where !e.exists { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(e.exists, "\(id) is not there, even after scrolling", file: file, line: line); return e
    }
    private func reachable(_ e: XCUIElement) -> Bool { e.isHittable && e.frame.maxY < app.frame.height - 100 }
}
