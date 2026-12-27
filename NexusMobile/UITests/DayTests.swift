import XCTest

/// Today at the hours a student looks at it.
final class DayTests: PhoneCase {
    func testEachClassSaysWhatIsDueForIt() {
        launch(now: "2026-12-16T15:20:00Z"); see("day-line")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Biology 2' AND label CONTAINS '1 due today'")).firstMatch.waitForExistence(timeout: 5)); shot("morning")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Spanish 3' AND label CONTAINS 'due today'")).firstMatch.exists, "nothing is due for it")
        launch(now: "2026-12-16T18:15:00Z"); shot("in-class"); launch(now: "2026-12-17T05:30:00Z"); text("Nothing more today"); shot("evening")
    }
}
