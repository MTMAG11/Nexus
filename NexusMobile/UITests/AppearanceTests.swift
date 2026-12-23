import XCTest

final class AppearanceTests: PhoneCase {
    func testThemeIsKept() {
        launch(); app.buttons["settings"].tap(); press("appearance"); press("theme-nexus-dark"); shot("dark-appearance"); again(); shot("dark-today")
        app.buttons["settings"].tap(); says("appearance", "Nexus Dark"); press("appearance"); XCTAssertTrue(see("theme-nexus-dark").isSelected); press("theme-terminal"); again(); shot("terminal-today"); tab("Courses"); shot("terminal-courses")
        app.buttons["Today"].firstMatch.tap(); app.buttons["settings"].tap(); press("appearance"); press("theme-retro"); again(); shot("retro-today"); tab("Calendar"); shot("retro-calendar")
    }
    func testCourseIsMine() {
        launch(); tab("Courses"); press("course-Algebra 2"); app.buttons["course-options"].tap(); app.buttons["Customize"].tap(); let f = see("nickname"); f.tap(); f.typeText("Maths"); app.swipeUp(velocity: .slow); press("scene-snow-fox"); app.buttons["save"].tap(); text("Maths")
        again(); tab("Courses"); text("Maths"); shot("own-course"); tab("Tasks"); says("row-Quadratics problem set 4", "Maths", "everywhere it is named")
    }
    func testHideAndPin() {
        launch(); tab("Courses"); see("course-Studio Art").press(forDuration: 1); app.buttons["Hide"].tap(); gone("course-Studio Art"); text("1 hidden"); see("course-Spanish 3").press(forDuration: 1); app.buttons["Pin first"].tap(); again(); tab("Courses"); see("course-Spanish 3"); XCTAssertFalse(el("course-Studio Art").exists)
        XCTAssertLessThan(el("course-Spanish 3").frame.minY, el("course-Algebra 2").frame.minY, "pinned comes first")
    }
}
