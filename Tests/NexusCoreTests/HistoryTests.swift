import XCTest
@testable import NexusCore

/// Old work must be filed as history however it arrived, without ever touching completion or choices.
final class HistoryTests: XCTestCase {
    let link = "https://x.schoology.com/assignment/7000001"

    func feed(_ start: String, into data: inout AppData, at: Date = T.day(14)) throws {
        let text = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//t//EN", "BEGIN:VEVENT", "UID:w1", "SUMMARY:Essay", "DTSTART:\(start)",
                    "DESCRIPTION:Link: \(link)", "END:VEVENT", "END:VCALENDAR"].joined(separator: "\r\n")
        FeedImporter.apply(try ICalParser.parse(text, now: at, localZone: T.calendar.timeZone), to: &data, now: at, calendar: T.calendar)
    }
    func page(_ due: String?, overdue: Bool = false, into data: inout AppData, at: Date = T.day(14)) {
        let item = ImportPayload.Item(schoologyId: "7000001", title: "Essay", due: due, url: link, overdue: overdue)
        let payload = ImportPayload(format: ImportPayload.formatName, formatVersion: 1, assignments: [item])
        ExtensionImport.apply(payload, to: &data, now: at, calendar: T.calendar)
    }
    let old = "20260901T200000Z"

    func testNewOldWorkIsHistoryFromEitherSource() throws {
        var viaFeed = AppData()
        try feed(old, into: &viaFeed)
        var viaPage = AppData()
        page("2026-09-01T20:00:00Z", into: &viaPage)
        for data in [viaFeed, viaPage] {
            XCTAssertTrue(data.assignments[0].isArchived)
            XCTAssertNil(data.assignments[0].completedAt)
        }
    }

    /// The reported bug: the record already exists, so the feed only updates it.
    func testExistingRecordsAreClassifiedWhenTheFeedReachesThem() throws {
        var data = AppData()
        var manual = Assignment(title: "Essay", dueDate: nil)
        manual.schoologyID = "7000001"
        manual.createdAt = T.day(14)
        data.assignments = [manual]
        try feed(old, into: &data)
        XCTAssertEqual(data.assignments.count, 1)
        XCTAssertTrue(data.assignments[0].isArchived)

        var extensionFirst = AppData()
        page(nil, into: &extensionFirst)
        XCTAssertTrue(extensionFirst.assignments[0].isOpen, "Nothing is known about its date yet")
        try feed(old, into: &extensionFirst)
        XCTAssertTrue(extensionFirst.assignments[0].isArchived)
    }

    func testWorkYouWereTrackingStaysOverdue() throws {
        var data = AppData()
        try feed("20261216T200000Z", into: &data)
        try feed("20261216T200000Z", into: &data, at: T.day(14).addingTimeInterval(60 * 86400))
        XCTAssertTrue(data.assignments[0].isOpen)
        XCTAssertTrue(data.assignments[0].isOverdue(now: T.day(14).addingTimeInterval(60 * 86400), calendar: T.calendar))
    }

    func testCompletionAndChoicesAreKept() throws {
        var data = AppData()
        try feed(old, into: &data)
        let id = data.assignments[0].id
        AssignmentActions.apply(.reopen, to: [id], in: &data)
        try feed(old, into: &data)
        XCTAssertTrue(data.assignments[0].isOpen, "Moved back to Open, so it stays there")
        AssignmentActions.apply(.complete, to: [id], in: &data, now: T.day(14, 9))
        try feed(old, into: &data)
        XCTAssertEqual(data.assignments[0].completedAt, T.day(14, 9))
        XCTAssertFalse(data.assignments[0].isArchived)
    }

    func testAChangedDeadlineBringsWorkBack() throws {
        var data = AppData()
        try feed(old, into: &data)
        try feed("20261222T200000Z", into: &data)
        XCTAssertTrue(data.assignments[0].isOpen)
    }

    func testSchoologyCallingItOverdueKeepsItOpen() throws {
        var data = AppData()
        try feed(old, into: &data)
        page("2026-09-01T20:00:00Z", overdue: true, into: &data)
        XCTAssertTrue(data.assignments[0].isOpen)
        try feed(old, into: &data)
        XCTAssertTrue(data.assignments[0].isOpen)
        AssignmentActions.apply(.moveToEarlier, to: [data.assignments[0].id], in: &data, now: T.day(14))
        page("2026-09-01T20:00:00Z", overdue: true, into: &data)
        XCTAssertTrue(data.assignments[0].isArchived, "Your own decision wins")
    }
}
