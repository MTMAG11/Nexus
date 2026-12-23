import XCTest
@testable import NexusCore

/// Your own events are written on a clock ("16:00 on the 23rd"). Carrying the Mac to another zone, a clock change, or an exchange that
/// stops halfway must never change what was written. These run through the real store, as the app does.
final class EventTravelTests: XCTestCase {
    private var folder: URL!
    private var original: TimeZone!
    private let zones = ["Asia/Kolkata", "America/Los_Angeles", "Pacific/Auckland", "UTC", "Pacific/Kiritimati", "Australia/Lord_Howe"]
    private let account = SyncAccount(host: "a.schoology.com", userId: "101")

    override func setUp() {
        original = NSTimeZone.default
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("travel-\(UUID().uuidString)")
    }
    override func tearDown() { NSTimeZone.default = original; try? FileManager.default.removeItem(at: folder) }

    private func fly(to id: String) { NSTimeZone.default = TimeZone(identifier: id)! }
    private func open() throws -> Store { try Store(url: folder.appendingPathComponent("nexus.sqlite")) }
    /// A moment on this Mac's clock, as a date picker gives it.
    private func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }
    private func text(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: d)
        return String(format: "%04d-%02d-%02d %02d:%02d", c.year!, c.month!, c.day!, c.hour!, c.minute!)
    }
    private func shown(_ store: Store, _ from: Date, _ to: Date) -> [AgendaItem] {
        Agenda.items(store.data, from: from, to: to, calendar: .current).filter { $0.category == .personal }
    }
    private func wire(_ store: Store, _ field: String, title: String? = nil) -> JSONValue? {
        store.data.sharedValues.filter { $0.field == field }.max { $0.at < $1.at }?.value
    }

    func testATimedEventReadsTheSameWhereverTheMacGoes() throws {
        fly(to: "Asia/Kolkata")
        let first = try open()
        try first.mutate { $0.events = [EventItem(title: "Practice", start: at(2026, 12, 23, 16), end: at(2026, 12, 23, 17))] }
        for zone in zones {
            fly(to: zone)
            let items = try shown(open(), at(2026, 12, 20), at(2026, 12, 27))
            XCTAssertEqual(items.map { text($0.start) }, ["2026-12-23 16:00"], zone)
            XCTAssertEqual(items.map { text($0.end) }, ["2026-12-23 17:00"], zone)
        }
    }

    func testAnAllDayEventStaysOnItsDates() throws {
        fly(to: "Asia/Kolkata")
        try open().mutate { $0.events = [EventItem(title: "Trip", start: at(2026, 12, 25), end: at(2026, 12, 27), allDay: true)] }
        for zone in zones {
            fly(to: zone)
            let store = try open()
            for day in 22...30 {
                let there = !shown(store, at(2026, 12, day), at(2026, 12, day + 1)).isEmpty
                XCTAssertEqual(there, (25...27).contains(day), "\(zone), 2026-12-\(day): the last day is part of the event")
            }
        }
    }

    func testADeletedRepeatStaysDeleted() throws {
        fly(to: "Asia/Kolkata")
        let store = try open()
        var club = EventItem(title: "Club", start: at(2026, 10, 5, 16), end: at(2026, 10, 5, 17)); club.recurrence = RecurrenceRule(frequency: .weekly)
        try store.mutate { $0.events = [club] }
        let gone = try XCTUnwrap(shown(store, at(2026, 12, 28), at(2026, 12, 29)).first)
        try store.mutate { EventSeries.skip(gone.occurrence!, of: club.id, in: &$0) }
        for zone in zones {
            fly(to: zone)
            let items = try shown(open(), at(2026, 12, 20), at(2027, 1, 6))
            XCTAssertEqual(items.map { text($0.start) }, ["2026-12-21 16:00", "2027-01-04 16:00"], zone)
        }
    }

    func testARepeatKeepsItsTimeAcrossTheClockChange() throws {
        fly(to: "America/Los_Angeles")
        let store = try open()
        var club = EventItem(title: "Club", start: at(2027, 3, 7, 16), end: at(2027, 3, 7, 17)); club.recurrence = RecurrenceRule(frequency: .weekly)
        try store.mutate { $0.events = [club] }
        let gone = try XCTUnwrap(shown(store, at(2027, 3, 14), at(2027, 3, 15)).first)          // the day the clocks go forward
        try store.mutate { EventSeries.skip(gone.occurrence!, of: club.id, in: &$0) }
        for zone in zones {
            fly(to: zone)
            XCTAssertEqual(try shown(open(), at(2027, 3, 1), at(2027, 3, 29)).map { text($0.start) }, ["2027-03-07 16:00", "2027-03-21 16:00", "2027-03-28 16:00"], zone)
        }
    }

    func testMovingOrRenamingAwaySendsWhatWasWritten() throws {
        fly(to: "Asia/Kolkata")
        var id = UUID()
        do {
            let store = try open()
            try store.mutate { $0.syncLink = SyncLink(account: self.account, now: Date()) }
            let e = EventItem(title: "Practice", start: at(2026, 12, 23, 16), end: at(2026, 12, 23, 17)); id = e.id
            try store.mutate { $0.events = [e] }
            XCTAssertEqual(wire(store, "start"), .string("2026-12-23T16:00"))
        }
        fly(to: "America/Los_Angeles")
        let store = try open()
        try store.mutate { $0.events[0].title = "Practice (gym)" }
        XCTAssertEqual(wire(store, "start"), .string("2026-12-23T16:00"), "renaming sends no time")
        let item = try XCTUnwrap(shown(store, at(2026, 12, 20), at(2026, 12, 27)).first)
        try store.mutate { EventSeries.move(id, occurrence: item.occurrence!, days: 1, minutes: 0, in: &$0) }
        XCTAssertEqual(wire(store, "start"), .string("2026-12-24T16:00"))
        XCTAssertEqual(wire(store, "end"), .string("2026-12-24T17:00"))
    }

    func testAFeedEventIsAMomentAndDoesMoveWithTheClock() throws {
        fly(to: "Asia/Kolkata")
        let moment = Date(timeIntervalSince1970: 1_797_984_000)          // 2026-12-23 00:00 UTC
        var feed = EventItem(title: "Webinar", start: moment, end: moment.addingTimeInterval(3600)); feed.source = .ical; feed.externalKey = "uid-1"
        try open().mutate { $0.events = [feed] }
        for zone in zones {
            fly(to: zone)
            XCTAssertEqual(try open().data.events[0].start, moment, zone)
        }
    }
}
