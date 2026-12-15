import XCTest
@testable import NexusCore

final class TimeZoneTests: XCTestCase {
    let school = TimeZone(identifier: "America/Los_Angeles")!

    func utc(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }
    func mac(_ identifier: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: identifier)!
        return calendar
    }
    func payload(_ due: String, dueLocal: String? = nil, id: String = "7000001") -> ImportPayload {
        ImportPayload(format: "nexusdesk-import", formatVersion: 1, parserVersion: "1", complete: true, warnings: nil,
                      assignments: [.init(schoologyId: id, title: "Essay", courseName: "English", due: due, dueLocal: dueLocal,
                                          dueText: "Due at 1:00 pm", description: nil, url: nil, resources: nil)])
    }
    @discardableResult
    func apply(_ payload: ImportPayload, _ data: inout AppData, mac zone: String = "Asia/Kolkata", day: Int = 14) -> SyncRun {
        ExtensionImport.apply(payload, to: &data, now: T.day(day), calendar: mac(zone))
    }

    func testSchoolZoneDecidesNotTheMac() {
        for device in ["Asia/Kolkata", "America/Los_Angeles", "Pacific/Auckland"] {
            var data = AppData()
            data.preferences.schoolTimeZone = school.identifier
            apply(payload("2026-12-16T13:00"), &data, mac: device)
            XCTAssertEqual(data.assignments[0].dueDate, utc("2026-12-16T21:00:00Z"), device)
            XCTAssertTrue(data.assignments[0].hasTime)
            XCTAssertEqual(data.assignments[0].sources["browserExtension"]?.dueText, "Due at 1:00 pm")
        }
    }

    func testDaylightSavingTransitions() {
        func due(_ text: String) -> Date? { SchoolTime.parse(text, zone: school)?.due.date }
        XCTAssertEqual(due("2027-03-13T13:00"), utc("2027-03-13T21:00:00Z"))   // Standard time
        XCTAssertEqual(due("2027-03-15T13:00"), utc("2027-03-15T20:00:00Z"))   // Daylight time
        XCTAssertEqual(due("2027-03-14T02:30"), utc("2027-03-14T10:30:00Z"))   // Skipped hour moves forward
        XCTAssertEqual(due("2027-11-07T01:30"), utc("2027-11-07T08:30:00Z"))   // Repeated hour: first one
    }

    func testMidnightEdges() {
        func due(_ text: String) -> Date? { SchoolTime.parse(text, zone: school)?.due.date }
        XCTAssertEqual(due("2026-12-31T23:59"), utc("2027-01-01T07:59:00Z"))
        XCTAssertEqual(due("2027-01-01T00:00"), utc("2027-01-01T08:00:00Z"))
    }

    func testAllDayStaysOnItsDayEverywhere() {
        let value = SchoolTime.parse("2026-12-16", zone: school)!.due
        XCTAssertFalse(value.hasTime)
        for device in ["Pacific/Honolulu", "America/Los_Angeles", "Europe/London", "Asia/Kolkata", "Asia/Tokyo"] {
            XCTAssertEqual(mac(device).component(.day, from: value.date), 16, device)
        }
    }

    func testMissingZoneKeepsTheDayAndAsksThenAppliesIt() {
        var data = AppData()
        let run = apply(payload("2026-12-16T13:00"), &data)
        XCTAssertTrue(run.message.contains("time zone"))
        XCTAssertFalse(data.assignments[0].hasTime, "No time may be invented from the Mac's zone")
        XCTAssertEqual(mac("Asia/Kolkata").component(.day, from: data.assignments[0].dueDate!), 16)
        XCTAssertEqual(Attention.warnings(data, feedConnected: false).needsTimeZone, 1)

        SchoolTime.setZone(school.identifier, in: &data, calendar: mac("Asia/Kolkata"))
        XCTAssertEqual(data.assignments[0].dueDate, utc("2026-12-16T21:00:00Z"))
        XCTAssertTrue(data.assignments[0].hasTime)
        XCTAssertTrue(data.assignments[0].conflicts.isEmpty)
        XCTAssertEqual(Attention.warnings(data, feedConnected: false).needsTimeZone, 0)
    }

    func testRepeatedImportsAcrossZoneChangesDoNotLookLikeNewDeadlines() {
        var data = AppData()
        apply(payload("2026-12-16T13:00"), &data)
        SchoolTime.setZone(school.identifier, in: &data)
        apply(payload("2026-12-16T13:00"), &data, mac: "Europe/London", day: 15)
        SchoolTime.setZone("America/New_York", in: &data)
        apply(payload("2026-12-16T13:00"), &data, mac: "Asia/Tokyo", day: 16)
        XCTAssertEqual(data.assignments.count, 1)
        XCTAssertEqual(data.assignments[0].dueDate, utc("2026-12-16T18:00:00Z"))
        XCTAssertNil(data.assignments[0].sources["browserExtension"]?.dueChangedAt)
        XCTAssertTrue(data.assignments[0].conflicts.isEmpty)
    }

    func testExactTimestampIsUnaffectedByZoneSettings() {
        var data = AppData()
        apply(payload("2026-12-16T21:00:00Z", dueLocal: "2026-12-16T13:00"), &data)
        SchoolTime.setZone("America/New_York", in: &data)
        XCTAssertEqual(data.assignments[0].dueDate, utc("2026-12-16T21:00:00Z"))
        // The same page read as text, with no zone configured, is not a change either.
        SchoolTime.setZone(nil, in: &data)
        apply(payload("2026-12-16T13:00"), &data, day: 15)
        XCTAssertEqual(data.assignments[0].dueDate, utc("2026-12-16T21:00:00Z"))
        XCTAssertNil(data.assignments[0].sources["browserExtension"]?.dueChangedAt)
    }

    func testExactTimeWithNothingWrittenSurvivesAnUnzonedReading() {
        var data = AppData()
        apply(payload("2026-12-16T21:00:00Z"), &data)
        apply(payload("2026-12-16T13:00"), &data, day: 15)
        XCTAssertEqual(data.assignments[0].dueDate, utc("2026-12-16T21:00:00Z"))
        XCTAssertNil(data.assignments[0].sources["browserExtension"]?.dueChangedAt)
    }

    func testRealDeadlineChangeIsStillSeen() {
        var data = AppData()
        apply(payload("2026-12-16T21:00:00Z", dueLocal: "2026-12-16T13:00"), &data)
        apply(payload("2026-12-17T13:00"), &data, day: 15)
        XCTAssertEqual(mac("Asia/Kolkata").component(.day, from: data.assignments[0].dueDate!), 17)
        XCTAssertNotNil(data.assignments[0].sources["browserExtension"]?.dueChangedAt)
    }

    func testFloatingFeedTimeUsesSchoolZone() throws {
        let text = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//t//EN", "BEGIN:VEVENT", "UID:f", "SUMMARY:Essay",
                    "DTSTART:20261216T130000", "DESCRIPTION:http://x.schoology.com/assignment/7000001", "END:VEVENT",
                    "END:VCALENDAR"].joined(separator: "\r\n")
        let feed = try ICalParser.parse(text, now: T.day(14), localZone: TimeZone(identifier: "Asia/Kolkata")!)
        var unset = AppData()
        FeedImporter.apply(feed, to: &unset, now: T.day(14), calendar: mac("Asia/Kolkata"))
        XCTAssertFalse(unset.assignments[0].hasTime)
        var set = AppData()
        set.preferences.schoolTimeZone = school.identifier
        FeedImporter.apply(feed, to: &set, now: T.day(14), calendar: mac("Asia/Kolkata"))
        XCTAssertEqual(set.assignments[0].dueDate, utc("2026-12-16T21:00:00Z"))
    }
}
