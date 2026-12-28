import XCTest

/// Something bigger kept together, on the phone as on the Mac; and a search that looks everywhere.
final class ProjectTests: PhoneCase {
    func testAProjectWithItsParts() {
        launch(args: ["-still"]); tab("Tasks"); app.buttons["projects"].firstMatch.tap(); XCTAssertTrue(app.staticTexts["No projects yet"].waitForExistence(timeout: 6)); shot("projects-empty")
        app.buttons["New project"].tap(); let f = app.alerts.textFields.firstMatch; XCTAssertTrue(f.waitForExistence(timeout: 5)); f.typeText("Robotics"); app.alerts.buttons["Add"].tap()
        XCTAssertTrue(app.navigationBars["Robotics"].waitForExistence(timeout: 6)); press("project-task"); addTask("Buy screws friday"); addNow(); see("row-Buy screws")
        let s = see("new-step"); s.tap(); s.typeText("Frame friday\n"); see("step-Frame"); press("step-Frame"); XCTAssertTrue(app.buttons["Mark not done: Frame"].waitForExistence(timeout: 5)); shot("project")
        for _ in 0..<3 where !app.buttons["Add a note"].isHittable { app.swipeUp() }; app.buttons["Add a note"].tap(); let t = see("note-title"); t.typeText("Parts"); let b = see("note-body"); b.tap(); b.typeText("M4 bolts"); app.navigationBars.buttons.firstMatch.tap(); find("note-Parts"); shot("project-note")
        again(); tab("Tasks"); app.buttons["projects"].firstMatch.tap(); press("project-Robotics"); see("row-Buy screws"); XCTAssertTrue(app.buttons["Mark not done: Frame"].exists, "kept")
        press("row-Buy screws"); XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Project' AND (label CONTAINS 'Robotics' OR value CONTAINS 'Robotics')")).firstMatch.waitForExistence(timeout: 5), "the task says which project"); app.navigationBars.buttons.firstMatch.tap()
        app.buttons["project-options"].tap(); app.buttons["Delete"].tap(); app.buttons["Delete project"].firstMatch.tap(); gone("project-Robotics"); find("note-Parts"); app.navigationBars.buttons.firstMatch.tap(); find("row-Buy screws")
    }
    func testSearchFindsEverything() {
        launch(); tab("Tasks"); let s = app.searchFields.firstMatch; for _ in 0..<3 where !s.isHittable { app.swipeDown() }; s.tap(); s.typeText("robotics"); see("found-Robotics club"); shot("search"); press("found-Robotics club")
        XCTAssertTrue(app.tabBars.buttons["Calendar"].isSelected); see("item-Robotics club"); shot("search-day")
    }
}
