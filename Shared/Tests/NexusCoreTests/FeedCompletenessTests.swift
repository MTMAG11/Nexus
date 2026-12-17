import XCTest
@testable import NexusCore

/// Regressions: incomplete feeds must never look like removals, and age must never mean "done".
final class FeedCompletenessTests: XCTestCase {
    func ics(_ events: [String]) -> String {
        (["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//test//EN"] + events + ["END:VCALENDAR"]).joined(separator: "\r\n")
    }
    func work(_ n: Int, _ start: String = "DTSTART:20261222T200000Z") -> String {
        ["BEGIN:VEVENT", "UID:w\(n)", "SUMMARY:Work \(n)", start,
         "DESCRIPTION:Link: http://x.schoology.com/assignment/900000\(n)", "END:VEVENT"].joined(separator: "\r\n")
    }
    let unreadable = "BEGIN:VEVENT\r\nSUMMARY:No identifier\r\nDTSTART:20261222T150000Z\r\nEND:VEVENT"

    @discardableResult
    func sync(_ events: [String], into data: inout AppData, at: Date = T.day(14)) throws -> SyncRun {
        let feed = try ICalParser.parse(ics(events), now: at, localZone: T.calendar.timeZone)
        return FeedImporter.apply(feed, to: &data, now: at, calendar: T.calendar)
    }

    func testCompleteFeedFlagsARemovedAssignment() throws {
        var data = AppData()
        try sync([work(1), work(2)], into: &data)
        let run = try sync([work(1)], into: &data)
        XCTAssertEqual([run.removed, data.assignments.count], [1, 2])
        XCTAssertEqual(run.status, .success)
        XCTAssertEqual(data.assignments.filter(\.missingFromFeed).map(\.title), ["Work 2"])
    }

    func testPartialFeedNeverFlagsAnything() throws {
        var data = AppData()
        try sync([work(1), work(2)], into: &data)
        let run = try sync([work(1), unreadable], into: &data)
        XCTAssertEqual(run.status, .partial)
        XCTAssertEqual(run.removed, 0)
        XCTAssertTrue(run.message.contains("nothing was marked as removed"))
        XCTAssertFalse(data.assignments.contains(where: \.missingFromFeed))
        XCTAssertEqual(Attention.warnings(data, feedConnected: true, now: T.day(14, 1)).feed?.contains("incomplete"), true)
    }

    func testMixedFeedImportsTheGoodEntriesAndKeepsEarlierData() throws {
        var data = AppData()
        try sync([work(1)], into: &data)
        let broken = "BEGIN:VEVENT\r\nUID:w1\r\nSUMMARY:Second copy of one id\r\nDTSTART:20261223T200000Z\r\nEND:VEVENT"
        let run = try sync([work(1), broken, unreadable, work(3)], into: &data)
        XCTAssertEqual([run.added, run.removed], [1, 0])
        XCTAssertEqual(run.status, .partial)
        XCTAssertEqual(data.assignments.map(\.title).sorted(), ["Work 1", "Work 3"])
    }

    func testAnIdenticalRepeatedEntryIsNotIncomplete() throws {
        var data = AppData()
        try sync([work(1), work(2)], into: &data)
        let run = try sync([work(1), work(1)], into: &data)
        XCTAssertEqual([run.removed, data.assignments.count], [1, 2])
        XCTAssertEqual(run.status, .success)
    }

    func testEmptyAndInvalidFeedsChangeNothing() throws {
        var data = AppData()
        try sync([work(1)], into: &data)
        let before = data.assignments
        let run = try sync([], into: &data)
        XCTAssertEqual(run.status, .partial)
        XCTAssertThrowsError(try sync(["garbage"], into: &data))
        XCTAssertEqual(data.assignments, before)
    }

    func testRunawaySeriesCountsAsIncomplete() throws {
        let series = ["BEGIN:VEVENT", "UID:r", "SUMMARY:Every minute", "DTSTART:20260101T000000Z",
                      "RRULE:FREQ=MINUTELY", "END:VEVENT"].joined(separator: "\r\n")
        let feed = try ICalParser.parse(ics([series]), now: T.day(14), localZone: T.calendar.timeZone)
        XCTAssertGreaterThan(feed.skipped, 0)
    }

    func testRepeatedImportsAreIdempotent() throws {
        var data = AppData()
        try sync([work(1), work(2, "DTSTART:20260901T200000Z"), work(3, "DTSTART;VALUE=DATE:20261220")], into: &data)
        let first = data.assignments
        for hour in 1...3 {
            let run = try sync([work(1), work(2, "DTSTART:20260901T200000Z"), work(3, "DTSTART;VALUE=DATE:20261220")],
                               into: &data, at: T.day(14, hour))
            XCTAssertEqual([run.added, run.updated, run.unchanged, run.removed], [0, 0, 3, 0])
        }
        XCTAssertEqual(data.assignments.map(\.dueDate), first.map(\.dueDate))
    }

    func testOldWorkIsHistoricalNotCompletedAndRecentWorkStaysOverdue() throws {
        var data = AppData()
        try sync([work(1, "DTSTART:20260910T150000Z"), work(2, "DTSTART:20261211T150000Z")], into: &data)
        let old = data.assignments[0], recent = data.assignments[1]
        XCTAssertNil(old.completedAt)
        XCTAssertTrue(old.isArchived)
        XCTAssertFalse(old.isOverdue(now: T.day(14), calendar: T.calendar))
        XCTAssertNil(recent.completedAt)
        XCTAssertTrue(recent.isOverdue(now: T.day(14), calendar: T.calendar))
    }

    func testCompletionSurvivesLaterImports() throws {
        var data = AppData()
        try sync([work(1, "DTSTART:20260910T150000Z"), work(2)], into: &data)
        data.assignments[1].completedAt = T.day(14, 9)
        try sync([work(1, "DTSTART:20260910T150000Z"), work(2)], into: &data, at: T.day(15))
        XCTAssertTrue(data.assignments[0].isArchived)
        XCTAssertEqual(data.assignments[1].completedAt, T.day(14, 9))
    }

    func testHistoricalWorkWithANewDeadlineBecomesCurrent() throws {
        var data = AppData()
        try sync([work(1, "DTSTART:20260910T150000Z")], into: &data)
        try sync([work(1, "DTSTART:20261222T150000Z")], into: &data, at: T.day(15))
        XCTAssertTrue(data.assignments[0].isOpen)
    }

    func testFeedLinksAreUpgradedAndOtherLinksNeverIdentify() throws {
        var data = AppData()
        try sync([work(1)], into: &data)
        XCTAssertEqual(data.assignments[0].url, "https://x.schoology.com/assignment/9000001")
        XCTAssertNil(FeedImporter.itemLink(in: "Read https://docs.example.com/assignment/1234567"))
        XCTAssertNil(FeedImporter.itemLink(in: "http://x.schoology.com/assignment/1111111 then http://x.schoology.com/assignment/2222222"))
        XCTAssertNil(TextNormalize.canonicalURL("https://x.schoology.com/course/6000001"))
    }
}
