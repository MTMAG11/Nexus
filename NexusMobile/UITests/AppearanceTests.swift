import XCTest

final class AppearanceTests: PhoneCase {
    func testThemeIsKept() {
        launch(); app.buttons["settings"].tap(); press("appearance"); wear("nexus-dark"); shot("dark-appearance"); again(); shot("dark-today")
        app.buttons["settings"].tap(); says("appearance", "Nexus Dark"); press("appearance"); wear("terminal"); again(); shot("terminal-today"); tab("Courses"); shot("terminal-courses")
        app.buttons["Today"].firstMatch.tap(); app.buttons["settings"].tap(); press("appearance"); wear("retro"); again(); shot("retro-today"); tab("Calendar"); shot("retro-calendar")
    }
    /// Looking through the themes changes nothing; Apply puts the one on the screen on, with its pictures on the courses that had none of their own.
    func testATriedThemeIsOnlyKeptWhenApplied() {
        launch(); app.buttons["settings"].tap(); press("appearance"); shot("library-themes"); let first = still(el("theme-neon-alley")); first.tap(); says("stage-name", "Neon Alley"); sleep(2); shot("stage-neon")
        app.swipeLeft(); says("stage-name", "Mainframe", "sideways is the next one"); sleep(1); shot("stage-next"); app.buttons["Close"].tap(); gone("stage-name"); XCTAssertFalse(el("theme-data-core").isSelected, "looking is not choosing")
        wear("hanami"); again(); sleep(2); shot("hanami-today"); tab("Courses"); sleep(2); shot("hanami-courses"); tab("Tasks"); shot("hanami-tasks"); tab("Calendar"); shot("hanami-calendar")
    }
    func testArtworkGoesOnACourseAndBehindThePages() {
        launch(); app.buttons["settings"].tap(); press("appearance"); app.segmentedControls.buttons["Artwork"].tap(); sleep(2); shot("library-artwork"); let f = app.searchFields.firstMatch; focus(f); f.typeText("horizon"); still(el("art-event-horizon")).tap()
        XCTAssertFalse(still(app.buttons["apply"]).isEnabled, "nothing is chosen yet"); let shown = el("stage-art").label; app.buttons["Next picture"].tap(); XCTAssertNotEqual(el("stage-art").label, shown, "the next one, without going back"); app.buttons["Previous picture"].tap(); XCTAssertEqual(el("stage-art").label, shown); press("put-Algebra 2"); press("put-pages"); app.buttons["Star"].tap(); sleep(2); shot("art-stage"); app.buttons["apply"].tap(); gone("stage-art")
        app.segmentedControls.buttons["Mine"].tap(); see("art-event-horizon", 8, "the star keeps it"); shot("library-mine"); app.segmentedControls.buttons["Artwork"].tap(); let q = app.searchFields.firstMatch; if q.exists, let v = q.value as? String, v == "horizon" { focus(q); q.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 8) + "\n") }; press("chip-starred"); see("art-event-horizon", 8, "favorites has it"); XCTAssertFalse(el("art-neon-alley").exists, "and nothing that has no star"); shot("library-favorites"); app.segmentedControls.buttons["Mine"].tap(); again(); shot("own-back"); tab("Courses"); sleep(1); shot("own-back-courses")
        press("course-Algebra 2"); app.buttons["course-options"].tap(); app.buttons["Customize"].tap(); press("choose-art"); XCTAssertTrue(see("live-popup-harbour").exists); let g = app.searchFields.firstMatch; focus(g); g.typeText("horizon"); XCTAssertTrue(still(el("art-event-horizon")).isSelected, "the course has the picture")
    }
    /// Studio: the page wears what is tried, Cancel gives all of it back, Done keeps it.
    func testStudioTriesAndKeeps() {
        launch(); shot("studio-before"); app.buttons["customize"].tap(); still(el("try-system")); sleep(1); shot("studio-open"); press("studio-Today"); let s = app.switches["show-courses"].firstMatch; see("show-courses"); (s.switches.firstMatch.exists ? s.switches.firstMatch : s).tap(); gone("today-course-Biology 2"); shot("studio-today")
        app.buttons["studio-cancel"].tap(); see("today-course-Biology 2", 8, "Cancel gives it back")
        app.buttons["customize"].tap(); let dark = app.buttons["Dark"].firstMatch; XCTAssertTrue(dark.waitForExistence(timeout: 6)); dark.tap(); still(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'try-'")).firstMatch).tap(); sleep(2); shot("studio-dark")
        press("studio-Covers"); sleep(2); shot("studio-covers"); app.buttons["studio-done"].tap(); gone("studio-done"); again(); sleep(2); shot("studio-kept")
        XCTAssertTrue(el("headline").exists); app.buttons["settings"].tap(); XCTAssertFalse(see("appearance").label.contains("Automatic"), "the theme was kept")
    }
    func testCourseIsMine() {
        launch(); tab("Courses"); press("course-Algebra 2"); app.buttons["course-options"].tap(); app.buttons["Customize"].tap(); let f = see("nickname"); f.tap(); f.typeText("Maths")
        f.typeText("\n"); XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 4), "Done puts the keyboard away")
        choose("snow-fox", "fox"); app.buttons["save"].tap(); text("Maths")
        again(); tab("Courses"); text("Maths"); shot("own-course"); tab("Tasks"); says("row-Quadratics problem set 4", "Maths", "everywhere it is named")
    }
    private func choose(_ scene: String, _ word: String) {
        press("choose-art"); let f = app.searchFields.firstMatch; focus(f); f.typeText(word); still(el("scene-" + scene)).tap(); see("nickname")
    }
    func testHideAndPin() {
        launch(); tab("Courses"); see("course-Studio Art").press(forDuration: 1); app.buttons["Hide"].tap(); gone("course-Studio Art"); text("1 hidden"); see("course-Spanish 3").press(forDuration: 1); app.buttons["Pin first"].tap(); again(); tab("Courses"); see("course-Spanish 3"); XCTAssertFalse(el("course-Studio Art").exists)
        XCTAssertLessThan(el("course-Spanish 3").frame.minY, el("course-Algebra 2").frame.minY, "pinned comes first")
    }
    /// Down through the artwork and part of the way back; its parts must still be in reach. (All the way back would pull the sheet closed.)
    func testTheWholeLibraryScrolls() {
        launch(); app.buttons["settings"].tap(); press("appearance"); app.segmentedControls.buttons["Artwork"].tap(); sleep(1)
        for _ in 0..<7 { app.swipeUp(velocity: .fast) }; for _ in 0..<4 { app.swipeDown(velocity: .fast) }
        app.segmentedControls.buttons["Mine"].tap(); XCTAssertTrue(app.segmentedControls.buttons["Mine"].isSelected, "the three parts stay in reach"); app.segmentedControls.buttons["Artwork"].tap(); app.swipeUp(); sleep(1); shot("library-deep")
    }
    /// A picture from the old scenes, taken when one was chosen before.
    func testAnyPictureCanBeChosen() {
        launch(); tab("Courses"); press("course-Algebra 2"); app.buttons["course-options"].tap(); app.buttons["Customize"].tap(); see("nickname")
        for (id, word) in [("snow-fox", "fox"), ("aurora", "aurora"), ("balloons", "balloons")] {
            choose(id, word); XCTAssertTrue(app.buttons["save"].isEnabled); press("choose-art"); let f = app.searchFields.firstMatch; focus(f); f.typeText(word); XCTAssertTrue(still(el("scene-" + id)).isSelected, "\(id) is chosen"); app.navigationBars.buttons.firstMatch.tap(); app.navigationBars.buttons.firstMatch.tapIfThere(); see("nickname")
        }
    }
}

/// The icon on the home screen, which iOS changes and says so.
final class IconTests: PhoneCase {
    private var word: XCUIElement { XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch }
    private func agree() { for a in [word, app.alerts.firstMatch] where a.waitForExistence(timeout: 4) { a.buttons.firstMatch.tap(); return } }
    func testAnIconIsPutOnKeptAndTakenBack() {
        launch(); app.buttons["settings"].tap(); press("appearance"); app.segmentedControls.buttons["Icons"].tap(); see("icon-nexus"); sleep(2); shot("icons")
        if app.buttons["icon-reset"].exists { app.buttons["icon-reset"].tap(); agree() }
        let f = app.searchFields.firstMatch; focus(f); f.typeText("moon"); gone("icon-nexus"); still(el("icon-moon")).tap(); agree(); XCTAssertTrue(el("icon-moon").isSelected); shot("icon-moon")
        again(); app.buttons["settings"].tap(); press("appearance"); app.segmentedControls.buttons["Icons"].tap(); XCTAssertEqual(see("icon-worn").label, "Moon", "after the app was closed")
        el("icon-matches").switches.firstMatch.tap(); agree(); XCTAssertNotEqual(see("icon-worn").label, "Moon", "the one that goes with the theme")
        if app.buttons["icon-reset"].exists { app.buttons["icon-reset"].tap(); agree() }; XCTAssertEqual(see("icon-worn").label, "Nexus"); app.segmentedControls.buttons["Themes"].tap()
    }
}
