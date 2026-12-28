import XCTest
@testable import NexusCore

final class CalendarDragTests: XCTestCase {
    func testEveryDragGivesTheSharedResult() throws {
        let url = URL(fileURLWithPath: here(#filePath)).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Contracts/calendar-drag-vectors.json")
        let cases = (try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any])["cases"] as! [[String: Any]]
        XCTAssertGreaterThan(cases.count, 20)
        for c in cases {
            let name = c["name"] as! String, grab = LocalDate(c["grabDay"] as! String)!, day = LocalDate(c["day"] as! String)!
            let from = (c["grabMinute"] as? NSNumber)?.doubleValue, to = (c["minute"] as? NSNumber)?.doubleValue
            let s = (c["start"] as? String).flatMap(WallTime.init), e = (c["end"] as? String).flatMap(WallTime.init), allDay = (c["start"] as? String)?.count == 10
            let got: (start: WallTime, end: WallTime)
            switch c["mode"] as! String {
            case "move": got = CalendarDrag.move(start: s!, end: e!, allDay: allDay, grabbedOn: grab, to: day, minutes: from.flatMap { f in to.map { $0 - f } })
            case "end": got = (s!, CalendarDrag.end(start: s!, on: grab, minute: to!))
            default: got = CalendarDrag.create(on: grab, from: from!, to: to)
            }
            let want = (c["result"] as! [String]).map { WallTime($0)! }
            XCTAssertEqual([got.start, got.end], want, name)
        }
    }

    func testDaysOfAMonthAndAWeek() {
        let feb = CalendarDays.month(LocalDate("2027-02-10")!, weekStart: 2)
        XCTAssertEqual([feb.first, feb.last], [LocalDate("2027-02-01"), LocalDate("2027-02-28")], "28 days starting on a Monday are four weeks")
        XCTAssertEqual(CalendarDays.month(LocalDate("2027-02-10")!, weekStart: 1).count, 35)
        XCTAssertEqual(CalendarDays.month(LocalDate("2026-08-10")!, weekStart: 1).count, 42)
        XCTAssertEqual(CalendarDays.week(LocalDate("2026-12-23")!, weekStart: 1).first?.description, "2026-12-20")
        XCTAssertEqual(CalendarDays.week(LocalDate("2026-12-23")!, weekStart: 2, count: 3).map(\.description), ["2026-12-23", "2026-12-24", "2026-12-25"])
    }

    /// 14 March 2027 has 23 hours and 7 November 2026 25 in most of the USA. The grid draws the clock, so nothing after 2:00 may be an hour off.
    func testTheGridIsRightOnDaysTheClockChanges() {
        let la = TimeZone(identifier: "America/Los_Angeles")!
        for text in ["2027-03-14", "2026-11-01"] {
            let day = LocalDate(text)!, s = day.instant(minute: 600, in: la), e = day.instant(minute: 660, in: la)
            let p = DayTimeline.place([TimelineEntry(id: "a", start: s, end: e)], on: day, zone: la)
            XCTAssertEqual([p[0].startMinute, p[0].endMinute], [600, 660], text)
            XCTAssertEqual(DayTimeline.nowMinute(s, on: day, zone: la), 600)
        }
    }
}
