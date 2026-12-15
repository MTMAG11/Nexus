import XCTest
@testable import NexusCore

final class ImportTests: XCTestCase {
    func ics(_ events: [String]) -> String {
        (["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//test//EN"] + events + ["END:VCALENDAR"]).joined(separator: "\r\n")
    }
    func vevent(_ uid: String, _ summary: String, _ start: String, extra: [String] = []) -> String {
        (["BEGIN:VEVENT", "UID:\(uid)", "SUMMARY:\(summary)", start] + extra + ["END:VEVENT"]).joined(separator: "\r\n")
    }
    func parse(_ text: String) throws -> ParsedFeed {
        try ICalParser.parse(text, now: T.day(14), localZone: T.calendar.timeZone)
    }
    func apply(_ feed: ParsedFeed, to data: inout AppData, at: Date = T.day(14)) -> SyncRun {
        FeedImporter.apply(feed, to: &data, now: at, calendar: T.calendar)
    }
    var assignmentEvent: String {
        vevent("a1", "Lab report", "DTSTART:20261219T045900Z",
               extra: ["DESCRIPTION:Bring data\\, graphs.\\nLink: https://x.schoology.com/assig", " nment/8800123"])
    }

    func testParsesFoldingEscapesAndZones() throws {
        let feed = try parse(ics([assignmentEvent,
                                  vevent("z1", "Concert", "DTSTART;TZID=America/Los_Angeles:20261220T180000"),
                                  vevent("d1", "No school", "DTSTART;VALUE=DATE:20261224")]))
        XCTAssertEqual(feed.items.count, 3)
        XCTAssertEqual(feed.items[0].details, "Bring data, graphs.\nLink: https://x.schoology.com/assignment/8800123")
        XCTAssertEqual(feed.items[0].start, T.day(18, 23, 59))
        XCTAssertEqual(feed.items[1].start, T.day(20, 21))
        XCTAssertTrue(feed.items[2].allDay)
        XCTAssertEqual(feed.items[2].start, T.day(24))
    }

    func testExpandsRecurrenceWithExceptionsAndCancellations() throws {
        let master = vevent("r1", "Club", "DTSTART:20261201T200000Z", extra: ["RRULE:FREQ=WEEKLY;COUNT=4", "EXDATE:20261208T200000Z"])
        let moved = vevent("r1", "Club (moved)", "DTSTART:20261216T200000Z", extra: ["RECURRENCE-ID:20261215T200000Z"])
        let feed = try parse(ics([master, moved]))
        XCTAssertEqual(feed.items.map(\.title), ["Club", "Club (moved)", "Club"])
        XCTAssertEqual(Set(feed.items.map(\.key)).count, 3)
    }

    func testRejectsInvalidAndTruncatedFeeds() {
        XCTAssertThrowsError(try parse("<html>Sign in</html>"))
        XCTAssertThrowsError(try parse("BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nUID:1"))
        XCTAssertThrowsError(try parse("BEGIN:VCALENDAR\r\nnot a line\r\nEND:VCALENDAR"))
    }

    func testClassifiesUpdatesAndIsIdempotent() throws {
        var data = AppData()
        let events = [assignmentEvent, vevent("e1", "Assembly", "DTSTART:20261217T150000Z")]
        var run = apply(try parse(ics(events)), to: &data)
        XCTAssertEqual(run.added, 2)
        XCTAssertEqual(data.assignments.map(\.schoologyID), ["8800123"])
        XCTAssertEqual(data.events.map(\.title), ["Assembly"])
        run = apply(try parse(ics(events)), to: &data)
        XCTAssertEqual([run.added, run.updated, run.unchanged], [0, 0, 2])
        run = apply(try parse(ics([assignmentEvent, vevent("e1", "Assembly (gym)", "DTSTART:20261217T160000Z")])), to: &data)
        XCTAssertEqual(run.updated, 1)
        XCTAssertEqual(data.events.count, 1)
        XCTAssertEqual(data.events[0].title, "Assembly (gym)")
    }

    func testRemovedEntriesAreFlaggedNotDeletedAndEmptyFeedIsSuspicious() throws {
        var data = AppData()
        _ = apply(try parse(ics([assignmentEvent, vevent("e1", "Assembly", "DTSTART:20261217T150000Z")])), to: &data)
        var run = apply(try parse(ics([])), to: &data)
        XCTAssertEqual(run.status, .partial)
        XCTAssertFalse(data.assignments[0].missingFromFeed)
        run = apply(try parse(ics([vevent("other", "Other", "DTSTART:20261222T150000Z")])), to: &data)
        XCTAssertEqual(run.removed, 2)
        XCTAssertTrue(data.assignments[0].missingFromFeed)
        XCTAssertEqual(data.assignments.count, 1)
        XCTAssertTrue(data.events.first { $0.title == "Assembly" }!.missingFromFeed)
        _ = apply(try parse(ics([assignmentEvent])), to: &data)
        XCTAssertFalse(data.assignments[0].missingFromFeed)
    }

    func testPastEntriesDroppingOffAreNotRemovals() throws {
        var data = AppData()
        _ = apply(try parse(ics([assignmentEvent])), to: &data)
        let run = apply(try parse(ics([vevent("n", "New", "DTSTART:20270112T150000Z")])), to: &data, at: T.day(28))
        XCTAssertEqual(run.removed, 0)
    }

    func testLongPastFeedAssignmentsAreFiledAsCompleted() throws {
        var data = AppData()
        let old = vevent("old", "September quiz", "DTSTART:20260910T150000Z", extra: ["URL:https://x.schoology.com/assignment/5550001"])
        let run = apply(try parse(ics([old, assignmentEvent])), to: &data)
        XCTAssertEqual(data.assignments.filter(\.isCompleted).map(\.title), ["September quiz"])
        XCTAssertTrue(run.message.contains("filed under Completed"))
        data.assignments[0].completedAt = nil
        _ = apply(try parse(ics([old, assignmentEvent])), to: &data)
        XCTAssertFalse(data.assignments[0].isCompleted, "Only applied when first seen")
    }

    func payload(_ items: [ImportPayload.Item], complete: Bool = true) -> ImportPayload {
        ImportPayload(format: "nexusdesk-import", formatVersion: 1, parserVersion: "1", complete: complete, warnings: nil, assignments: items)
    }
    func item(_ title: String, due: String? = "2026-12-18T23:59", id: String? = nil, url: String? = nil, course: String? = "Physics") -> ImportPayload.Item {
        .init(schoologyId: id, title: title, courseName: course, due: due, description: "d", url: url, resources: nil)
    }

    func testExtensionClaimsFeedEventWithoutDuplicating() throws {
        var data = AppData()
        _ = apply(try parse(ics([vevent("e9", "Lab report", "DTSTART:20261219T045900Z")])), to: &data)
        XCTAssertEqual(data.events.count, 1)
        ExtensionImport.apply(payload([item("Lab report", id: "8800123", url: "https://x.schoology.com/assignment/8800123")]),
                              to: &data, now: T.day(15), calendar: T.calendar)
        XCTAssertEqual(data.events.count, 0)
        XCTAssertEqual(data.assignments.count, 1)
        XCTAssertEqual(data.assignments[0].icalUID, "e9")
        let run = apply(try parse(ics([vevent("e9", "Lab report", "DTSTART:20261219T045900Z")])), to: &data, at: T.day(16))
        XCTAssertEqual(run.added, 0)
        XCTAssertEqual(data.assignments.count, 1)
        XCTAssertEqual(data.events.count, 0)
    }

    func testReclassifyIsRemembered() throws {
        var data = AppData()
        let feed = try parse(ics([vevent("e2", "Read chapter 4", "DTSTART;VALUE=DATE:20261218")]))
        _ = apply(feed, to: &data)
        FeedImporter.reclassifyAsAssignment(eventID: data.events[0].id, in: &data, now: T.day(14), calendar: T.calendar)
        _ = apply(feed, to: &data)
        XCTAssertEqual(data.assignments.count, 1)
        XCTAssertEqual(data.events.count, 0)
        FeedImporter.reclassifyAsEvent(assignmentID: data.assignments[0].id, in: &data)
        _ = apply(feed, to: &data)
        XCTAssertEqual(data.assignments.count, 0)
        XCTAssertEqual(data.events.count, 1)
    }

    func testPayloadValidationAndPreview() throws {
        XCTAssertThrowsError(try ExtensionImport.decode(Data("{}".utf8)))
        XCTAssertThrowsError(try ExtensionImport.decode(Data(#"{"format":"nexusdesk-import","formatVersion":9,"assignments":[]}"#.utf8)))
        XCTAssertThrowsError(try ExtensionImport.decode(Data(#"{"format":"nexusdesk-import","formatVersion":1}"#.utf8)))
        XCTAssertNil(ExtensionImport.parseDue("2026-02-31", calendar: T.calendar))
        XCTAssertNil(ExtensionImport.parseDue("Friday", calendar: T.calendar))
        XCTAssertEqual(ExtensionImport.parseDue("2026-12-18", calendar: T.calendar)?.hasTime, false)

        XCTAssertEqual(ExtensionImport.parseDue("2026-12-16T21:00:00Z", calendar: T.calendar)?.date, T.day(16, 16))

        var data = AppData()
        let first = payload([item("A", id: "10001"), item("")])
        XCTAssertEqual(ExtensionImport.preview(first, against: data, now: T.day(14), calendar: T.calendar), ["new", "invalid"])
        XCTAssertTrue(data.assignments.isEmpty)
        var run = ExtensionImport.apply(first, to: &data, now: T.day(14), calendar: T.calendar)
        XCTAssertEqual(run.status, .partial)
        XCTAssertEqual(ExtensionImport.preview(payload([item("A", id: "10001"), item("A", due: "2026-12-19T10:00", id: "10001")]),
                                               against: data, now: T.day(15), calendar: T.calendar), ["synced", "updated"])
        run = ExtensionImport.apply(payload([]), to: &data, now: T.day(15), calendar: T.calendar)
        XCTAssertEqual(run.status, .failed)
        XCTAssertEqual(data.assignments.count, 1)
    }

    func testUnsafeLinksAreDropped() {
        let a = ImportedAssignment(source: .browserExtension, title: "x", url: "javascript:alert(1)",
                                   resources: [ResourceLink(title: "f", url: "file:///etc/passwd")])
        XCTAssertNil(a.url)
        XCTAssertTrue(a.resources.isEmpty)
        XCTAssertNil(FeedFetcher.normalize("http://insecure.example.com/a.ics"))
        XCTAssertEqual(FeedFetcher.normalize("webcal://a.example.com/x.ics")?.scheme, "https")
    }
}
