import XCTest
@testable import NexusCore

final class EventMoveTests: XCTestCase {
    private let la = TimeZone(identifier: "America/Los_Angeles")!
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = la; return c }
    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    func testAnEventMovesByDaysAndMinutesAndKeepsItsLength() {
        var data = AppData()
        let e = EventItem(title: "Swim", start: date(2027, 3, 8, 16), end: date(2027, 3, 8, 17, 30))
        data.events = [e]
        XCTAssertTrue(EventSeries.move(e.id, occurrence: e.start, days: 2, minutes: 30, in: &data, calendar: cal))
        XCTAssertEqual(data.events[0].start, date(2027, 3, 10, 16, 30))
        XCTAssertEqual(data.events[0].end, date(2027, 3, 10, 18))
    }

    func testMovingAcrossTheClockChangeKeepsTheWallClockTime() {
        var data = AppData()
        let e = EventItem(title: "Practice", start: date(2027, 3, 13, 16), end: date(2027, 3, 13, 17))   // the clocks change on 14 March
        data.events = [e]
        XCTAssertTrue(EventSeries.move(e.id, occurrence: e.start, days: 2, minutes: 0, in: &data, calendar: cal))
        XCTAssertEqual(cal.dateComponents([.hour, .minute], from: data.events[0].start), DateComponents(hour: 16, minute: 0))
    }

    func testOneRepeatMovesAloneAndTheSeriesKeepsTheRest() {
        var data = AppData()
        var e = EventItem(title: "Club", start: date(2027, 3, 1, 15), end: date(2027, 3, 1, 16))
        e.recurrence = RecurrenceRule(frequency: .weekly, interval: 1)
        data.events = [e]
        let third = date(2027, 3, 15, 15)
        XCTAssertTrue(EventSeries.move(e.id, occurrence: third, days: 1, minutes: 0, in: &data, calendar: cal))
        XCTAssertEqual(data.events.count, 2)
        XCTAssertEqual(data.events[0].skipped, [third])
        XCTAssertEqual(data.events[0].start, e.start, "the series itself is unchanged")
        XCTAssertNil(data.events[1].recurrence)
        XCTAssertEqual(data.events[1].start, date(2027, 3, 16, 15))
        XCTAssertEqual(data.events[1].end, date(2027, 3, 16, 16))
    }

    func testEventsThatBelongToAFeedOrAnotherSourceAreNeverMoved() {
        var data = AppData()
        var feed = EventItem(title: "Game", start: date(2027, 3, 8, 16), end: date(2027, 3, 8, 17))
        feed.source = .ical; feed.externalKey = "uid-1"
        var gone = EventItem(title: "Old", start: date(2027, 3, 8, 16), end: date(2027, 3, 8, 17)); gone.deletedAt = Date()
        data.events = [feed, gone]
        XCTAssertFalse(EventSeries.move(feed.id, occurrence: feed.start, days: 1, minutes: 0, in: &data, calendar: cal))
        XCTAssertFalse(EventSeries.move(gone.id, occurrence: gone.start, days: 1, minutes: 0, in: &data, calendar: cal))
        XCTAssertFalse(EventSeries.move(UUID(), occurrence: Date(), days: 1, minutes: 0, in: &data, calendar: cal))
        XCTAssertEqual(data.events[0].start, feed.start)
        XCTAssertFalse(EventSeries.move(feed.id, occurrence: feed.start, days: 0, minutes: 0, in: &data, calendar: cal), "no change is not a move")
    }
}
