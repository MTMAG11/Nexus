import XCTest

/// Themes and schools from others, against the service on this computer with its invented things: `make community` in one window, then
/// `TEST_RUNNER_NEXUS_SERVICE=http://localhost:8787 scripts/sim-test.sh only CommunityTests`. Skipped without it.
final class CommunityTests: PhoneCase {
    private func begin() throws {
        guard let s = ProcessInfo.processInfo.environment["NEXUS_SERVICE"], !s.isEmpty else { throw XCTSkip("Needs the service on this computer.") }; app.launchEnvironment["NEXUS_SERVICE"] = s
    }
    private func button(_ part: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", part)).firstMatch }
    func testAThemeIsFoundWornAndPublished() throws {
        try begin(); launch(); app.buttons["settings"].tap(); press("appearance"); let others = button("Themes others made"); for _ in 0..<4 where !(others.exists && others.isHittable) { app.swipeUp() }; still(others).tap()
        text("Picked by Nexus"); sleep(1); shot("community-shelf")
        let f = see("community-search"); focus(f); f.typeText("harbor"); let t = button("Harbor at dusk"); still(t).tap(); see("community-use"); sleep(1); shot("community-theme"); app.buttons["community-use"].tap(); gone("community-use")
        press("community-mine"); text("Nothing yet"); shot("community-nothing"); app.buttons["Done"].firstMatch.tap(); again(); sleep(1); shot("community-worn")
        // One made from somebody else's says whose it was, before it is sent.
        app.buttons["settings"].tap(); press("appearance"); app.segmentedControls.buttons["Mine"].tap(); let own = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'theme-t_'")).firstMatch; still(own).tap(); still(el("publish")).tap()
        text("It was made from “Harbor at dusk”"); shot("community-publish"); XCTAssertFalse(app.buttons["theme-send"].isEnabled, "only what is one's own")
        let mine = app.switches.matching(NSPredicate(format: "label BEGINSWITH 'I made this myself'")).firstMatch; for _ in 0..<3 where !mine.isHittable { app.swipeUp() }; (mine.switches.firstMatch.exists ? mine.switches.firstMatch : mine).tap(); press("theme-send"); text("looks exactly like this one"); shot("community-twin")
    }
    func testFeedbackTakesWordsAndSendsNoMoreThanItSays() throws {
        try begin(); launch(); app.buttons["settings"].tap(); let open = app.descendants(matching: .any)["feedback"]; for _ in 0..<6 where !(open.exists && open.isHittable) { app.swipeUp() }; open.tap()
        let f = see("feedback-text"); XCTAssertFalse(app.buttons["feedback-send"].isEnabled); XCTAssertEqual(app.switches["feedback-facts"].value as? String, "0", "nothing more goes along unless it is ticked"); sleep(1); shot("feedback-empty")
        focus(f); f.typeText("The calendar jumps when I turn the phone"); still(app.buttons["feedback-send"]).tap(); see("feedback-thanks"); text("What you sent"); sleep(1); shot("feedback-sent"); app.buttons["Take back"].firstMatch.tap(); XCTAssertTrue(app.buttons["Take back"].waitForNonExistence(timeout: 10))
    }
    func testASchoolIsLookedAtAndTaken() throws {
        try begin(); launch("empty"); app.buttons["settings"].tap(); press("class-times"); still(button("Find your school")).tap(); let f = see("school-search"); focus(f); f.typeText("lakeside"); still(button("Lakeside Example High")).tap()
        text("Day 1"); sleep(1); shot("community-school"); see("school-use").tap(); gone("school-use"); sleep(1); shot("community-times")
    }
}
