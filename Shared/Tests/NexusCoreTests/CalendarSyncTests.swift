import XCTest
@testable import NexusCore

final class CalendarSyncTests: XCTestCase {
    private let la = TimeZone(identifier: "America/Los_Angeles")!
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = la; c.firstWeekday = 1; return c }
    private static func doc(_ name: String) throws -> [String: Any] {
        let url = URL(fileURLWithPath: here(#filePath)).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Contracts/\(name)")
        return try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
    }
    private func jv(_ any: Any) -> JSONValue {
        let data = try! JSONSerialization.data(withJSONObject: any, options: [.fragmentsAllowed])
        return try! JSONDecoder().decode(JSONValue.self, from: data)
    }
    private func object(_ any: Any) -> [String: JSONValue] { if case .object(let o) = jv(any) { return o }; return [:] }

    // MARK: Shared cases

    func testEventsBecomeAndComeBackFromTheSharedValues() throws {
        let doc = try Self.doc("calendar-sync-vectors.json")
        for c in doc["events"] as! [[String: Any]] {
            let name = c["name"] as! String, e = c["event"] as! [String: Any]
            let fields = object(c["fields"]!)
            let id = UUID(uuidString: e["id"] as! String)!
            let item = try XCTUnwrap(CalendarSync.event(id: id, from: fields, existing: nil, now: Date(timeIntervalSince1970: 1_000_000), zone: la), name)
            XCTAssertEqual(CalendarSync.fields(item, zone: la), fields, "\(name): Desk's event reads back as the same values")
        }
        for c in doc["incomplete"] as! [[String: Any]] {
            XCTAssertNil(CalendarSync.event(id: UUID(), from: object(c["fields"]!), existing: nil, now: Date(), zone: la), c["name"] as! String)
        }
        for w in doc["refused"] as! [[String: Any]] {
            let wire = WireValue(key: w["key"] as! String, field: w["field"] as! String, value: jv(w["value"]!), at: Stamp(ms: 1, by: "ext-1"))
            XCTAssertFalse(SharedSync.isValid(wire, host: "a.schoology.com", now: Date(timeIntervalSince1970: 100)), "\(wire.key) \(wire.field)")
        }
    }

    /// Found on 2026-12-29: semesters made in the extension carry no "defaultClosure" (they take it from their year), and Desk dropped them silently.
    func testASemesterFromTheExtensionArrivesInsideItsYear() throws {
        let year = UUID(), half = UUID()
        let sent: [String: JSONValue] = ["name": .string("Semester 2"), "start": .string("2027-01-25"), "end": .string("2027-06-09"), "pattern": .string("rotation"), "cycleWeeks": .number(1), "inherits": .bool(true),
                                         "parentID": .string(year.uuidString.lowercased()), "weekdays": .array([]), "rotation": .array([]), "weekly": .object([:]), "anchors": .array([]), "deleted": .bool(false)]
        let t = try XCTUnwrap(CalendarSync.timetable(id: half, from: sent, existing: nil, now: Date()))
        XCTAssertEqual(t.parentID, year); XCTAssertEqual(t.inherits, true); XCTAssertEqual(t.name, "Semester 2")
        // Whatever is left out, only a name and a first day are needed.
        XCTAssertNotNil(CalendarSync.timetable(id: half, from: ["name": .string("Bare"), "start": .string("2027-01-25")], existing: nil, now: Date()))
        // On its days it shows the year's classes, and the year's break still closes school.
        var y = Timetable.starter(.rotation, name: "Year", start: LocalDate("2026-09-02")!, rotationLength: 3, periods: 4, firstStartMinute: 480, periodMinutes: 60, gapMinutes: 5); y.id = year; y.end = LocalDate("2027-06-09")
        XCTAssertEqual(TimetableEngine.active(on: LocalDate("2027-02-01")!, in: [y, t])?.id, half)
        XCTAssertFalse(TimetableEngine.day(LocalDate("2027-02-01")!, in: [y, t], zone: la).blocks.isEmpty)
    }

    func testEveryScheduleSurvivesTheTripThroughSharedValues() throws {
        let doc = try Self.doc("schedule-vectors.json")
        for c in doc["cases"] as! [[String: Any]] {
            let tables = try (c["timetables"] as! [Any]).map { try JSONDecoder().decode(Timetable.self, from: JSONSerialization.data(withJSONObject: $0)) }
            let again: [Timetable] = tables.compactMap { t in
                CalendarSync.timetable(id: t.id, from: CalendarSync.fields(t), existing: t, now: Date())
            }
            XCTAssertEqual(again.count, tables.count, c["name"] as! String)
            let utc = TimeZone(identifier: "UTC")!
            let from = LocalDate(c["from"] as! String)!, to = LocalDate(c["to"] as! String)!
            for n in from.dayNumber...to.dayNumber {
                let day = LocalDate(dayNumber: n)
                let a = TimetableEngine.day(day, in: tables, zone: utc), b = TimetableEngine.day(day, in: again, zone: utc)
                XCTAssertEqual(TimetableEngine.describe(a), TimetableEngine.describe(b), "\(c["name"] as! String) \(day)")
                XCTAssertEqual(a.blocks.map { [$0.title, "\($0.block.startMinute)", "\($0.block.endMinute)"] }, b.blocks.map { [$0.title, "\($0.block.startMinute)", "\($0.block.endMinute)"] }, "\(day)")
            }
            // Passing the values through twice changes nothing: no spurious edits on either side.
            for t in again { XCTAssertEqual(CalendarSync.fields(t), CalendarSync.fields(CalendarSync.timetable(id: t.id, from: CalendarSync.fields(t), existing: t, now: Date())!)) }
        }
    }

    // MARK: Sharing

    private func linked() -> AppData {
        var data = AppData()
        data.syncLink = SyncLink(account: SyncAccount(host: "a.schoology.com", userId: "101"), now: Date(timeIntervalSince1970: 0))
        return data
    }
    private func event(_ title: String, hour: Int = 16) -> EventItem {
        let start = cal.date(from: DateComponents(year: 2027, month: 3, day: 1, hour: hour))!
        return EventItem(title: title, start: start, end: start.addingTimeInterval(3600), allDay: false)
    }
    private func values(_ data: AppData, _ key: String) -> [String: JSONValue] {
        Dictionary(data.sharedValues.filter { $0.key == key }.map { ($0.field, $0.value) }, uniquingKeysWith: { a, _ in a })
    }
    private func capture(_ before: AppData, _ after: inout AppData, at ms: Double = 5_000) {
        SharedSync.capture(before: before, after: &after, replica: "desk-1", now: Date(timeIntervalSince1970: ms))
    }

    func testEditingAnEventStampsOnlyWhatChanged() {
        var data = linked(); var e = event("Practice"); data.events = [e]
        var next = data; capture(linked(), &next); data = next
        let key = CalendarSync.eventKey(e.id)
        XCTAssertEqual(values(data, key)["title"], .string("Practice"), "a new event is stamped")
        let before = data.sharedValues
        e.location = "Gym"; var edited = data; edited.events = [e]; capture(data, &edited, at: 9_000)
        let changed = Set(edited.sharedValues.filter { v in before.first { $0.wire.slot == v.wire.slot }?.at != v.at }.map(\.field))
        XCTAssertEqual(changed, ["location"])
    }

    func testDeletionIsStampedWhetherTheRecordIsMarkedOrRemoved() {
        for hard in [false, true] {
            var data = linked(); var e = event("Dentist"); data.events = [e]
            var first = data; capture(linked(), &first); data = first
            var gone = data
            if hard { gone.events = [] } else { e.deletedAt = Date(); gone.events = [e] }
            capture(data, &gone, at: 9_000)
            XCTAssertEqual(values(gone, CalendarSync.eventKey(e.id))["deleted"], .bool(true), hard ? "removed" : "marked")
        }
    }

    func testNothingIsStampedWithoutALink() {
        var data = AppData(); data.events = [event("Practice")]
        var next = data; capture(AppData(), &next)
        XCTAssertTrue(next.sharedValues.isEmpty)
    }

    func testOnlyEventsMadeByHandAreShared() {
        var data = linked(); var feed = event("Spirit week"); feed.source = .ical; feed.externalKey = "uid-1"
        data.events = [feed, event("Mine")]
        var next = data; capture(linked(), &next)
        XCTAssertEqual(Set(next.sharedValues.map(\.key)), [CalendarSync.eventKey(data.events[1].id)])
    }

    func testReceivedEventsAppearAndADeletionIsNotUndoneByAnEdit() {
        let id = UUID()
        let key = CalendarSync.eventKey(id)
        func wire(_ f: String, _ v: JSONValue, _ ms: Int64) -> WireValue { WireValue(key: key, field: f, value: v, at: Stamp(ms: ms, by: "ext-1")) }
        let first: [WireValue] = [wire("title", .string("Practice"), 10), wire("start", .string("2027-03-01T16:00"), 10), wire("end", .string("2027-03-01T17:00"), 10), wire("allDay", .bool(false), 10)]
        var data = linked()
        let batch = SyncBatch(account: data.syncLink!.account, replica: "ext-1", link: false, values: first)
        XCTAssertTrue(SharedSync.receive(batch, in: &data, replica: "desk-1", now: Date(timeIntervalSince1970: 100)))
        XCTAssertEqual(data.events.map(\.title), ["Practice"])
        XCTAssertEqual(data.events[0].source, .manual)
        // Deleted over there, and an edit made after it: the event stays deleted.
        let later = [wire("deleted", .bool(true), 20), wire("title", .string("Practice (moved)"), 30)]
        XCTAssertTrue(SharedSync.receive(SyncBatch(account: data.syncLink!.account, replica: "ext-1", link: false, values: later), in: &data, replica: "desk-1", now: Date(timeIntervalSince1970: 100)))
        XCTAssertNotNil(data.events[0].deletedAt)
        XCTAssertEqual(data.events[0].title, "Practice (moved)", "the edit is kept so restoring brings it back")
        // Removed outright in Desk, then the same values arrive again: it must not come back.
        data.events = []
        XCTAssertTrue(SharedSync.receive(SyncBatch(account: data.syncLink!.account, replica: "ext-1", link: false, values: first + later), in: &data, replica: "desk-1", now: Date(timeIntervalSince1970: 100)))
        XCTAssertTrue(data.events.isEmpty)
    }

    func testAScheduleBuiltElsewhereAppearsAndWorks() throws {
        var t = Timetable.starter(.alternatingDays, name: "Year", start: LocalDate("2026-09-01")!, periods: 2)
        t.end = LocalDate("2027-06-15")!
        let wires = CalendarSync.fields(t).map { WireValue(key: CalendarSync.scheduleKey(t.id), field: $0.key, value: $0.value, at: Stamp(ms: 10, by: "ext-1")) }
        var data = linked()
        XCTAssertTrue(SharedSync.receive(SyncBatch(account: data.syncLink!.account, replica: "ext-1", link: false, values: wires), in: &data, replica: "desk-1", now: Date(timeIntervalSince1970: 100)))
        XCTAssertEqual(data.timetables.map(\.name), ["Year"])
        XCTAssertEqual(TimetableEngine.day(LocalDate("2026-09-02")!, in: data.timetables, zone: la).label, "B day")
        // A class added in Desk is one stamped value; nothing else is re-stamped.
        var edited = data; edited.timetables[0].classes.append(SchoolClass(name: "Art", colorHex: "#CC6644"))
        capture(data, &edited, at: 9_000)
        let fresh = edited.sharedValues.filter { $0.at.ms == 9_000_000 }.map(\.field)
        XCTAssertEqual(fresh.count, 1); XCTAssertTrue(fresh[0].hasPrefix("class:"))
    }

    func testTheBridgeSendsCalendarValuesOnlyToVersionTwoRequestsThatAskForThem() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cal-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = try Store(url: dir.appendingPathComponent("nexus.sqlite"))
        let account = SyncAccount(host: "a.schoology.com", userId: "101")
        var e = event("Practice")
        try store.mutate(stamping: false) { $0.events = [e]; SharedSync.link(account, in: &$0, replica: "desk-1", now: Date()) }
        e.title = "x"
        func ask(protocol number: Int, calendar: Bool) throws -> BridgeHost.Response {
            let body: [String: Any] = ["type": "sync", "protocol": number, "calendar": calendar, "account": ["host": account.host, "userId": account.userId], "replica": "ext-1", "values": []]
            let reply = BridgeHost.handle(try JSONSerialization.data(withJSONObject: body), database: dir.appendingPathComponent("nexus.sqlite"), inbox: dir.appendingPathComponent("Inbox"))
            return reply
        }
        XCTAssertTrue(try ask(protocol: 2, calendar: true).values?.contains { $0.key.hasPrefix("ev:") } == true)
        XCTAssertTrue(try ask(protocol: 2, calendar: false).values?.contains { $0.key.hasPrefix("ev:") } != true)
        XCTAssertTrue(try ask(protocol: 1, calendar: true).values?.contains { $0.key.hasPrefix("ev:") } != true)
        XCTAssertEqual(try ask(protocol: 1, calendar: false).ok, true, "an older extension is still answered")
    }
}
