import XCTest

final class AppearanceTests: PhoneCase {
    func testThemeIsKept() {
        launch(); app.buttons["settings"].tap(); press("appearance"); press("theme-nexus-dark"); shot("dark-appearance"); again(); shot("dark-today")
        app.buttons["settings"].tap(); says("appearance", "Nexus Dark"); press("appearance"); XCTAssertTrue(see("theme-nexus-dark").isSelected); press("theme-terminal"); again(); shot("terminal-today"); tab("Courses"); shot("terminal-courses")
        app.buttons["Today"].firstMatch.tap(); app.buttons["settings"].tap(); press("appearance"); press("theme-retro"); again(); shot("retro-today"); tab("Calendar"); shot("retro-calendar")
    }
    func testCourseIsMine() {
        launch(); tab("Courses"); press("course-Algebra 2"); app.buttons["course-options"].tap(); app.buttons["Customize"].tap(); let f = see("nickname"); f.tap(); f.typeText("Maths")
        app.keyboards.buttons["Done"].firstMatch.tap(); XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 4), "Done puts the keyboard away")
        press("scene-snow-fox"); XCTAssertTrue(el("scene-snow-fox").isSelected, "the picture is chosen"); app.buttons["save"].tap(); text("Maths")
        again(); tab("Courses"); text("Maths"); shot("own-course"); tab("Tasks"); says("row-Quadratics problem set 4", "Maths", "everywhere it is named")
    }
    func testHideAndPin() {
        launch(); tab("Courses"); see("course-Studio Art").press(forDuration: 1); app.buttons["Hide"].tap(); gone("course-Studio Art"); text("1 hidden"); see("course-Spanish 3").press(forDuration: 1); app.buttons["Pin first"].tap(); again(); tab("Courses"); see("course-Spanish 3"); XCTAssertFalse(el("course-Studio Art").exists)
        XCTAssertLessThan(el("course-Spanish 3").frame.minY, el("course-Algebra 2").frame.minY, "pinned comes first")
    }
    /// A picture from far down the list, taken when one was chosen before: the whole list has to answer, not only its top.
    func testAnyPictureCanBeChosen() {
        launch(); tab("Courses"); press("course-Algebra 2"); app.buttons["course-options"].tap(); app.buttons["Customize"].tap(); see("nickname")
        for id in ["snow-fox", "aurora", "balloons"] {
            let e = el("scene-" + id); for _ in 0..<10 where !(e.exists && e.isHittable) { app.swipeUp(velocity: .slow) }; still(e); sleep(1); e.tap()
            XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@ AND isSelected == true", "scene-" + id)).firstMatch.waitForExistence(timeout: 4), "\(id) is chosen"); XCTAssertTrue(app.buttons["save"].isEnabled)
        }
    }
}
