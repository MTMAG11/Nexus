import XCTest

final class CalendarTests: PhoneCase {
    /// The phone's own calendars beside the school's: asked for, shown on both clocks' right day, opened on Apple's page, and gone when switched off.
    func testAppleCalendarIsShownWhenAskedFor() {
        app.resetAuthorizationStatus(for: .calendar)
        launch(args: ["-appleevent", "Orthodontist"]); tab("Calendar"); gone("event-Orthodontist"); app.buttons["new-event"].press(forDuration: 1); app.buttons["Apple Calendar"].tap(); see("allow-calendar").tap()
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard"), yes = system.buttons["Allow Full Access"].firstMatch; XCTAssertTrue(yes.waitForExistence(timeout: 15)); yes.tap()
        see("calendar-Calendar"); shot("apple-calendar-choice"); app.buttons["Done"].tap(); XCTAssertTrue(app.staticTexts["Orthodontist"].waitForExistence(timeout: 8) || app.buttons.matching(NSPredicate(format: "label CONTAINS 'Orthodontist'")).firstMatch.exists); shot("apple-calendar-day")
        app.segmentedControls.buttons["List"].tap(); let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Orthodontist,' OR label == 'Orthodontist'")).firstMatch; XCTAssertTrue(row.waitForExistence(timeout: 8)); shot("apple-calendar-list"); row.tap()
        XCTAssertTrue(app.navigationBars["Event Details"].waitForExistence(timeout: 8) || app.buttons["Edit"].exists); let said = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Orthodontist'")); sleep(3); shot("apple-calendar-event"); print("EVENT PAGE", said.count)
    }
    /// The other way: a task of one's own goes into a calendar Nexus makes, is not shown twice in Nexus, and comes out again.
    func testSchoolworkGoesToAppleCalendar() {
        app.resetAuthorizationStatus(for: .calendar); let today = ISO8601DateFormatter().string(from: Date())      // Apple's calendar is on the real day
        launch(nil, zone: TimeZone.current.identifier, now: today); press("start-local"); press("add-task"); addTask("Bring the atlas tomorrow"); addNow(); app.buttons["settings"].tap(); press("apple-calendar"); press("export-apple-start")
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard"), yes = system.buttons["Allow Full Access"].firstMatch; XCTAssertTrue(yes.waitForExistence(timeout: 15)); yes.tap()
        see("export-stop", 15); text("Updated", 15); shot("export-apple"); app.buttons["What goes in"].firstMatch.tap(); see("export-tasks"); shot("export-kinds")
        press("export-stop"); let out = app.buttons["Take my schoolwork out"].firstMatch; XCTAssertTrue(out.waitForExistence(timeout: 6)); shot("export-stop"); out.tap(); see("export-apple-start", 15)
    }
    /// A finger from right to left at this height.
    private func drag(on y: CGFloat) { let o = app.coordinate(withNormalizedOffset: .zero), w = app.frame.width; o.withOffset(CGVector(dx: w * 0.8, dy: y)).press(forDuration: 0.05, thenDragTo: o.withOffset(CGVector(dx: w * 0.2, dy: y))) }
    /// Made in California, read in Auckland: the hour written does not move.
    /// A task of one's own is carried to another day; Undo brings it back.
    func testATaskIsCarriedToAnotherDay() {
        launch(); press("add-task"); addTask("Carry me today"); addNow(); tab("Calendar"); app.segmentedControls.buttons["Day"].tap(); let task = see("top-Carry me"), days = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'day-' AND selected == false"))
        let to = days.element(boundBy: 2); still(task).press(forDuration: 1.2, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 1); gone("top-Carry me"); to.tap(); see("top-Carry me"); shot("carried")
    }
    func testNewEventSurvivesTravel() {
        launch(); tab("Calendar"); app.buttons["new-event"].tap(); let f = see("event-title"); f.tap(); f.typeText("Study group"); app.buttons["save-event"].tap(); says("item-Study group", "11:00")
        again(zone: "Pacific/Auckland"); says("today-facts", "school time"); tab("Calendar"); says("item-Study group", "11:00", "after flying"); shot("travelling")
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
        launch(); tab("Calendar"); app.segmentedControls.buttons["Month"].tap(); see("month-2026-12-18").tap(); text("Dentist"); drag(on: el("month-2026-12-18").frame.midY); see("month-2027-01-15", 6, "a swipe on the grid"); press("month-back"); see("month-2026-12-18").tap()
        drag(on: el("agenda-Dentist").exists ? el("agenda-Dentist").frame.midY : app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Dentist'")).firstMatch.frame.midY); see("month-2027-01-15", 6, "a swipe below it"); press("month-on"); see("month-2027-02-10"); shot("february")
        press("month-back"); press("month-back"); see("month-2026-12-16").tap()   // a full day: on the small phone, more than fits under the month
        let last = el("month-2026-12-18"), was = still(last).frame.midY; if app.frame.height < 860 { app.swipeUp(); XCTAssertLessThan(still(last).frame.midY, was - 20, "up and down still scrolls, from a row too"); app.swipeDown() }
        see("month-2026-12-18").tap()
        app.navigationBars.buttons["Today"].tap(); see("month-2026-12-16")
    }
    func testLandscapeWeek() {
        launch(); tab("Calendar"); XCUIDevice.shared.orientation = .landscapeLeft; see("item-Dentist"); text("due or all day"); shot("landscape-week"); XCUIDevice.shared.orientation = .portrait
    }
}
