import XCTest

/// Opens every screen and keeps a picture of it, for looking at. Fails only if a screen cannot be reached.
final class TourTests: PhoneCase {
    private var look: [String] { ProcessInfo.processInfo.environment["TOUR_THEME"].flatMap { $0.isEmpty ? nil : ["-theme", $0] } ?? [] }

    func testTourToday() {
        launch(args: look); see("day-line"); shot("01-today"); app.swipeUp(); shot("02-today-lower")
        launch("weekend", now: PhoneCase.saturday, args: look); see("today-facts"); shot("03-weekend")
        launch("holiday", args: look); see("today-facts"); shot("04-holiday")
        launch("empty", args: look); see("today-facts"); shot("05-empty")
    }
    func testTourTasks() {
        launch(args: look); tab("Tasks"); see("row-Reflection journal"); shot("10-tasks")
        press("row-Cell respiration lab report"); see("done"); shot("11-assignment"); app.buttons["edit"].tap(); see("has-date"); shot("12-edit"); app.buttons["Cancel"].tap(); back()
        press("row-Print permission slip"); see("task-title"); shot("13-task"); back()
        app.buttons["add"].tap(); see("new-task"); shot("14-new-task")
    }
    /// On an iPad the list stays beside what is open: there is nothing to go back to.
    private func back() { if UIDevice.current.userInterfaceIdiom == .phone { app.navigationBars.buttons.firstMatch.tap() } }
    func testTourCalendar() {
        launch(args: look); tab("Calendar"); see("item-Robotics club"); shot("20-day")
        app.buttons["List"].tap(); see("agenda-Robotics club"); shot("21-list"); app.buttons["Month"].tap(); see("month-2026-12-16"); shot("22-month")
        app.buttons["new-event"].tap(); see("event-title"); shot("23-new-event")
    }
    func testTourCourses() {
        launch(args: look); tab("Courses"); see("course-Biology 2"); shot("30-courses"); press("course-Biology 2"); see("folder-Unit 5"); shot("31-course"); press("section-grades"); see("grade"); shot("32-course-grades")
        app.buttons["course-options"].tap(); app.buttons["Customize"].tap(); see("nickname"); shot("33-customize")
    }
    func testTourSettings() {
        launch(args: look); app.buttons["settings"].tap(); see("account"); shot("40-settings"); press("appearance"); see("theme-neon-alley"); shot("41-appearance"); app.navigationBars.buttons.firstMatch.tap(); press("devices"); see("choose-folder"); shot("42-devices")
        launch(nil); see("start-local"); shot("00-welcome"); app.buttons["Sign in to Schoology"].tap(); see("school-search"); shot("43-connect")
    }
}
