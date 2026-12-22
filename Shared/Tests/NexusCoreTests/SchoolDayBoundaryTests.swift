import XCTest
@testable import NexusCore

/// The Today screen counts every deadline on the school's calendar. Whatever the Mac's own zone, each open deadline falls in exactly one of
/// overdue, today, tomorrow or later: no gaps and no overlaps, including either side of the school's midnight.
final class SchoolDayBoundaryTests: XCTestCase {
    enum Bucket: Equatable { case overdue, today, tomorrow, later }

    func school(_ id: String) -> Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: id)!; return c }
    func instant(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }

    /// The same rules the Today screen applies, written once here with the school's calendar.
    func bucket(due: Date, hasTime: Bool, now: Date, zone: String) -> Bucket {
        let cal = school(zone), today = cal.startOfDay(for: now)
        if DueDate.isOverdue(due, hasTime: hasTime, completed: false, now: now, calendar: cal) { return .overdue }
        if cal.isDate(due, inSameDayAs: today) { return .today }
        if LocalDate(due, zone: cal.timeZone) == LocalDate(now, zone: cal.timeZone).adding(days: 1) { return .tomorrow }
        return .later
    }

    func testSchoolDayDecidesTheBucketWhateverTheMacZone() {
        // School: Los Angeles. 2026-12-19 02:00 in Auckland is 2026-12-18 05:00 in Los Angeles.
        let now = instant("2026-12-18T13:00:00Z")      // 05:00 school time, Friday 18th (Auckland: Saturday 19th 02:00)
        XCTAssertEqual(bucket(due: instant("2026-12-19T07:59:00Z"), hasTime: true, now: now, zone: "America/Los_Angeles"), .today)      // 23:59 Friday school time
        XCTAssertEqual(bucket(due: instant("2026-12-19T08:00:00Z"), hasTime: true, now: now, zone: "America/Los_Angeles"), .tomorrow)   // 00:00 Saturday school time
        XCTAssertEqual(bucket(due: instant("2026-12-18T12:59:00Z"), hasTime: true, now: now, zone: "America/Los_Angeles"), .overdue)
        XCTAssertEqual(bucket(due: instant("2026-12-20T08:00:00Z"), hasTime: true, now: now, zone: "America/Los_Angeles"), .later)
    }

    func testEveryMinuteAroundSchoolMidnightLandsInExactlyOneBucketInEitherDirection() {
        for zone in ["America/Los_Angeles", "Pacific/Auckland", "Europe/London"] {
            let cal = school(zone)
            let midnight = cal.startOfDay(for: instant("2026-12-18T20:00:00Z")).addingTimeInterval(86400)      // the school's next midnight
            for offset in stride(from: -180, through: 180, by: 15) {
                let now = midnight.addingTimeInterval(Double(offset) * 60)
                for dueOffset in stride(from: -2 * 1440, through: 3 * 1440, by: 90) {
                    let due = midnight.addingTimeInterval(Double(dueOffset) * 60)
                    let b = bucket(due: due, hasTime: true, now: now, zone: zone)
                    let day = LocalDate(now, zone: cal.timeZone), dueDay = LocalDate(due, zone: cal.timeZone)
                    let expected: Bucket = due < now ? .overdue : dueDay == day ? .today : dueDay == day.adding(days: 1) ? .tomorrow : .later
                    XCTAssertEqual(b, expected, "\(zone) now \(offset) min from midnight, due \(dueOffset)")
                }
            }
        }
    }

    func testAllDayDeadlinesAreLateOnlyAfterTheirSchoolDayEnds() {
        let due = instant("2026-12-18T12:00:00Z")      // an all-day "Friday" as imports store it
        XCTAssertEqual(bucket(due: due, hasTime: false, now: instant("2026-12-19T07:00:00Z"), zone: "America/Los_Angeles"), .today)     // Friday 23:00 there
        XCTAssertEqual(bucket(due: due, hasTime: false, now: instant("2026-12-19T08:00:00Z"), zone: "America/Los_Angeles"), .overdue)   // Saturday 00:00 there
    }

    func testADateWithNoTimeKeepsTheDayThatWasPickedWhateverTheSchoolZone() {
        var auckland = Calendar(identifier: .gregorian); auckland.timeZone = TimeZone(identifier: "Pacific/Auckland")!
        let picked = auckland.date(from: DateComponents(year: 2026, month: 12, day: 18))!      // midnight on the Mac, still the 17th in Los Angeles
        let la = school("America/Los_Angeles")
        XCTAssertEqual(DueDate.day(picked, hasTime: false, calendar: la, device: auckland), LocalDate(year: 2026, month: 12, day: 18))
        XCTAssertFalse(DueDate.isOverdue(picked, hasTime: false, completed: false, now: instant("2026-12-19T07:00:00Z"), calendar: la, device: auckland))
        XCTAssertTrue(DueDate.isOverdue(picked, hasTime: false, completed: false, now: instant("2026-12-19T08:00:00Z"), calendar: la, device: auckland))
    }
}
