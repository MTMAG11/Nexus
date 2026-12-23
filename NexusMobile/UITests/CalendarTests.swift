import XCTest

final class CalendarTests: PhoneCase {
    /// Made in California, read in Auckland: the hour written does not move.
    func testNewEventSurvivesTravel() {
        launch(); tab("Calendar"); app.buttons["new-event"].tap(); let f = see("event-title"); f.tap(); f.typeText("Study group"); app.buttons["save-event"].tap(); says("item-Study group", "11:00")
        again(zone: "Pacific/Auckland"); tab("Calendar"); says("item-Study group", "11:00", "after flying"); shot("travelling")
        press("clock"); app.buttons["Local time"].tap(); see("day-2026-12-17").tap(); says("item-Study group", "8:00", "19:00 UTC on Auckland's clock")
    }
    func testOneRepeatOnly() {
        launch(); tab("Calendar"); press("item-Robotics club"); let f = see("event-title"); f.tap(); f.typeText(" finals"); app.buttons["save-event"].tap()
        XCTAssertTrue(app.buttons["This event"].waitForExistence(timeout: 6)); shot("which"); app.buttons["This event"].tap()
        see("item-Robotics club finals"); app.segmentedControls.buttons["List"].tap(); find("agenda-Robotics club", line: #line)
        again(now: "2026-12-23T18:20:00Z"); tab("Calendar"); app.segmentedControls.buttons["Day"].tap(); press("item-Robotics club"); press("delete-event"); XCTAssertTrue(app.buttons["This event"].waitForExistence(timeout: 6)); app.buttons["This event"].tap(); gone("item-Robotics club")
        again(now: "2026-12-23T18:20:00Z"); tab("Calendar"); see("day-2026-12-23"); XCTAssertFalse(el("item-Robotics club").waitForExistence(timeout: 2), "a deleted repeat stays deleted")
        again(now: "2026-12-30T18:20:00Z"); tab("Calendar"); see("item-Robotics club", 8, "the week after is still there")
    }
    func testMonthAndToday() {
        launch(); tab("Calendar"); app.segmentedControls.buttons["Month"].tap(); see("month-2026-12-18").tap(); text("Dentist"); app.swipeLeft(); XCTAssertTrue(el("month-2027-01-15").waitForExistence(timeout: 6)); shot("january")
        app.navigationBars.buttons["Today"].tap(); see("month-2026-12-16")
    }
    func testLandscapeWeek() {
        launch(); tab("Calendar"); XCUIDevice.shared.orientation = .landscapeLeft; text("Dentist"); shot("landscape-week"); XCUIDevice.shared.orientation = .portrait
    }
}
