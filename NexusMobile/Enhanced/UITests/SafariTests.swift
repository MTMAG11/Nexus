import XCTest

/// The same extension in Safari, then on a page kept on the Home Screen. Drives Settings and Safari on a simulator, on the invented school only.
final class SafariTests: XCTestCase {
    let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari"), settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences"), board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    override func setUp() { continueAfterFailure = false }
    func shot(_ n: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = n; a.lifetime = .keepAlways; add(a) }
    func tree(_ a: XCUIApplication, _ n: String) { let t = XCTAttachment(string: a.debugDescription); t.name = n; t.lifetime = .keepAlways; add(t) }
    func tap(_ a: XCUIApplication, _ t: String, scroll: Bool = true) {
        let e = a.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND elementType IN %@", t, [XCUIElement.ElementType.cell.rawValue, XCUIElement.ElementType.button.rawValue, XCUIElement.ElementType.staticText.rawValue])).firstMatch
        for _ in 0..<8 where !(e.exists && e.isHittable) { if scroll { a.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.7)).press(forDuration: 0.05, thenDragTo: a.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.25))); sleep(1) } else { sleep(1) } }
        if !e.isHittable { shot("stuck"); tree(a, "stuck-tree"); XCTFail("no “\(t)”") }; e.tap()
    }
    func testInSafari() {
        XCUIApplication().launch(); sleep(3)     // the app has to have been there for Safari to list its extension
        settings.terminate(); settings.launch(); tap(settings, "Apps"); tap(settings, "Safari"); tap(settings, "Extensions"); sleep(1); shot("extensions"); tree(settings, "extensions-tree")
        settings.cells.matching(NSPredicate(format: "label CONTAINS 'Nexus'")).firstMatch.tap(); sleep(1); shot("extension-off"); tree(settings, "extension-tree")
        let on = settings.switches["Allow Extension"].firstMatch; if on.exists, on.value as? String == "0" { on.switches.firstMatch.exists ? on.switches.firstMatch.tap() : on.tap() }; sleep(1); shot("extension-on")
        settings.swipeUp(); sleep(1); shot("sites"); tree(settings, "sites-tree")
        for site in ["127.0.0.1", "schoology.com"] {
            let row = settings.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ AND elementType IN %@", site, [XCUIElement.ElementType.cell.rawValue, XCUIElement.ElementType.button.rawValue])).firstMatch
            if site == "127.0.0.1", row.waitForExistence(timeout: 3) { row.tap(); sleep(1); shot("site"); tree(settings, "site-tree"); let allow = settings.descendants(matching: .any).matching(NSPredicate(format: "label == 'Allow'")).firstMatch; if allow.exists { allow.tap() }; sleep(1) }
        }
        safari.launch(); safari.open(URL(string: "http://127.0.0.1:\(AppTests.port)/home")!)
        signIn(safari); sleep(3); shot("safari-signed-in"); tree(safari, "safari-tree")
        let later = board.buttons["Not Now"].exists ? board.buttons["Not Now"] : safari.buttons["Not Now"]; if later.waitForExistence(timeout: 3) { later.tap() }
        let agree = safari.webViews.buttons["Agree and continue"]; if agree.waitForExistence(timeout: 6) { agree.tap(); sleep(1) }      // since 1.4.14 nothing is read before this
        let skip = safari.webViews.buttons["Skip"]; if skip.waitForExistence(timeout: 6) { skip.tap(); sleep(1) }      // Safari remembers an extension's data, and the sign-in, from an earlier run
        let open = safari.webViews.buttons.matching(NSPredicate(format: "label CONTAINS 'Nexus'")).firstMatch; XCTAssertTrue(open.waitForExistence(timeout: 10), "Nexus is on the page in Safari"); open.tap(); safari.webViews.buttons["Open Nexus"].tap(); sleep(10); shot("safari-workspace"); let bar = safari.webViews.links.matching(NSPredicate(format: "label == 'Courses'")).firstMatch; XCTAssertTrue(bar.exists); XCTAssertGreaterThan(bar.frame.minY, safari.frame.height * 0.7, "the bar is at the bottom, \(bar.frame)"); bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); sleep(3); shot("safari-courses"); XCTAssertTrue(safari.webViews.staticTexts["World History"].firstMatch.exists, "and it works"); tree(safari, "workspace-tree")
        safari.open(URL(string: "http://127.0.0.1:\(AppTests.port)/home")!); XCTAssertTrue(open.waitForExistence(timeout: 10)); sleep(1)
        // Kept on the Home Screen, it runs outside Safari: does the extension come along?
        safari.buttons.matching(NSPredicate(format: "label IN {'More', 'Page Menu', 'Share'}")).firstMatch.tap(); sleep(1); shot("menu"); tree(safari, "menu-tree")
        let share = safari.buttons["Share"].firstMatch; if share.exists, share.isHittable { share.tap(); sleep(2) }
        shot("share"); tree(safari, "share-tree")
        let all = safari.buttons["View More"].firstMatch.exists ? safari.buttons["View More"].firstMatch : safari.cells["View More"].firstMatch; if all.exists { all.tap(); sleep(1) }      // a larger phone folds the list
        tap(safari, "Add to Home Screen"); sleep(2); shot("add"); tree(safari, "add-tree")
        let add = safari.buttons["Add"].firstMatch; for _ in 0..<10 where !add.isEnabled { sleep(1) }; add.tap(); sleep(3); shot("board"); tree(board, "board-tree")
        let icons = board.icons.matching(NSPredicate(format: "label CONTAINS[c] 'home' OR label CONTAINS '127.0.0.1' OR label CONTAINS 'School kept'")); XCTAssertTrue(icons.firstMatch.waitForExistence(timeout: 5)); let icon = icons.element(boundBy: icons.count - 1); icon.tap()      // the newest: an earlier run's icon holds a session that has ended; sleep(5); shot("kept")
        let kept = XCUIApplication(bundleIdentifier: "com.apple.webapp"); tree(kept, "kept-tree")
        // As things are in iOS 27.3. The day this fails, Apple has changed it, and the Home Screen becomes an option.
        XCTAssertTrue(kept.webViews.staticTexts["Home of alice"].waitForExistence(timeout: 5), "the page itself opens there"); XCTAssertFalse(kept.webViews.buttons.matching(NSPredicate(format: "label CONTAINS 'Nexus'")).firstMatch.exists, "extensions do not run on a page kept on the Home Screen")
    }
    private func signIn(_ a: XCUIApplication) {
        let u = a.webViews.textFields["Username"]; guard u.waitForExistence(timeout: 6) else { shot("no-form"); tree(a, "no-form-tree"); return }
        for _ in 0..<4 where !a.keyboards.firstMatch.exists { u.tap(); _ = a.keyboards.firstMatch.waitForExistence(timeout: 4) }
        u.typeText("alice"); let p = a.webViews.secureTextFields["Password"]; p.tap(); sleep(1); p.typeText("invented\n")
    }
}
