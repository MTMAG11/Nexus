import XCTest
@testable import NexusCore

/// The three repeat scopes, against the cases the extension also answers (Contracts/event-edit-vectors.json), in several zones.
final class EventSeriesTests: XCTestCase {
    private var cases: [[String: Any]] {
        let url = URL(fileURLWithPath: here(#filePath)).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Contracts/event-edit-vectors.json")
        return (try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any])["cases"] as! [[String: Any]]
    }
    private func rule(_ any: Any?) -> (RecurrenceRule, LocalDate?)? {
        guard let r = any as? [String: Any] else { return nil }
        var rule = RecurrenceRule(frequency: .init(rawValue: r["frequency"] as! String)!, interval: r["interval"] as! Int)
        rule.weekdays = r["weekdays"] as? [Int]; rule.weekStart = r["weekStart"] as? Int
        return (rule, (r["until"] as? String).flatMap(LocalDate.init))
    }
    private func event(_ o: [String: Any], zone: TimeZone) -> EventItem {
        var e = EventItem(title: o["title"] as! String, start: Date(), end: Date(), allDay: o["allDay"] as! Bool)
        let r = rule(o["recurrence"]), skipped = (o["skipped"] as! [String]).map { WallTime($0)! }
        e.recurrence = r?.0
        e.wall = EventWall(start: WallTime(o["start"] as! String)!, end: WallTime(o["end"] as! String)!, skipped: skipped.isEmpty ? nil : skipped, until: r?.1)
        EventClock.derive(&e, zone: zone)
        return e
    }
    private func describe(_ e: EventItem) -> NSDictionary {
        let f = CalendarSync.fields(e)
        func plain(_ v: JSONValue?) -> Any { try! JSONSerialization.jsonObject(with: JSONEncoder().encode(v ?? .null), options: .fragmentsAllowed) }
        return ["title": e.title, "start": plain(f["start"]), "end": plain(f["end"]), "allDay": e.allDay, "recurrence": plain(f["rule"]),
                "skipped": f.keys.filter { $0.hasPrefix("skip:") }.map { String($0.dropFirst(5)) }.sorted()]
    }

    func testEveryScopeGivesTheSharedResults() throws {
        for id in ["America/Los_Angeles", "Asia/Kolkata", "Pacific/Auckland"] {
            let zone = TimeZone(identifier: id)!
            for c in cases {
                let name = "\(c["name"]!) (\(id))"
                var data = AppData(); data.preferences.schoolTimeZone = id
                let e = event(c["event"] as! [String: Any], zone: zone)
                data.events = [e]
                let at = (c["occurrence"] as? String).map { WallTime($0)! }, scope = RepeatScope(rawValue: c["scope"] as! String)!
                if c["delete"] != nil { EventSeries.delete(e.id, occurrence: at, scope: scope, in: &data) } else {
                    let p = c["patch"] as! [String: Any]
                    let used = EventSeries.change(e.id, occurrence: at, scope: scope, in: &data) { x in
                        if let t = p["title"] as? String { x.title = t }
                        if let all = p["allDay"] as? Bool { x.allDay = all }
                        if let s = p["start"] as? String { x.wall!.start = WallTime(s)!; x.wall!.end = WallTime(p["end"] as! String)! }
                        if p["recurrence"] is NSNull { x.recurrence = nil }
                    }
                    XCTAssertNotNil(used, name)
                    XCTAssertTrue(data.events.contains { $0.id == used }, name)
                }
                let expected = (c["result"] as! [[String: Any]]).map { r -> NSDictionary in
                    var r = r; r["skipped"] = (r["skipped"] as! [String]).sorted(); return r as NSDictionary }
                XCTAssertEqual(data.events.filter { $0.deletedAt == nil }.map(describe), expected, name)
                // The moments always agree with what is written.
                for x in data.events { var y = x; EventClock.derive(&y, zone: zone); XCTAssertEqual(x, y, name) }
            }
        }
    }

    func testAnEventFromAFeedIsNeverChanged() {
        var data = AppData()
        var feed = EventItem(title: "Game", start: Date(), end: Date()); feed.source = .ical; feed.externalKey = "u"
        data.events = [feed]
        XCTAssertNil(EventSeries.change(feed.id, occurrence: nil, scope: .all, in: &data) { $0.title = "x" })
        EventSeries.delete(feed.id, occurrence: nil, scope: .all, in: &data)
        XCTAssertEqual(data.events, [feed])
    }

    func testATimeTheClocksSkipIsKeptAsWritten() {
        var data = AppData(); data.preferences.schoolTimeZone = "America/Los_Angeles"
        let zone = EventClock.zone(data)
        var e = EventItem(title: "Early", start: Date(), end: Date())
        e.wall = EventWall(start: WallTime("2027-03-14T02:30")!, end: WallTime("2027-03-14T03:30")!); EventClock.derive(&e, zone: zone)
        data.events = [e]
        XCTAssertEqual(WallTime(e.start, zone: zone).description, "2027-03-14T03:30", "drawn at the next time that exists")
        EventSeries.move(e.id, occurrence: nil, days: 1, minutes: 0, in: &data)
        XCTAssertEqual(data.events[0].wall?.start.description, "2027-03-15T02:30")
    }
}

/// Moving a to-do from the calendar: a planned time keeps its clock time and length over a clock change; a date stays a date.
final class TaskMoveTests: XCTestCase {
    private let la = TimeZone(identifier: "America/Los_Angeles")!
    private func data(_ task: TaskItem) -> AppData {
        var d = AppData(); d.tasks = [task]
        d.preferences.schoolTimeZone = la.identifier
        return d
    }

    func testPlannedTimeKeepsItsClockTimeAcrossTheClockChange() {
        let day = LocalDate(year: 2026, month: 10, day: 30)
        var t = TaskItem(title: "Practice", dueDate: day.instant(minute: 16 * 60, in: la), hasTime: true)
        t.blockEnd = day.instant(minute: 17 * 60, in: la)
        var d = data(t)
        TaskActions.move(t.id, days: 3, minutes: 30, in: &d)
        let to = LocalDate(year: 2026, month: 11, day: 2)
        XCTAssertEqual(d.tasks[0].dueDate, to.instant(minute: 16 * 60 + 30, in: la))
        XCTAssertEqual(d.tasks[0].blockEnd, to.instant(minute: 17 * 60 + 30, in: la))
    }

    func testADateOnlyToDoMovesByDaysAndIgnoresMinutes() {
        let t = TaskItem(title: "Read", dueDate: DueDate.dateOnly(LocalDate(year: 2026, month: 10, day: 31)), hasTime: false)
        var d = data(t)
        TaskActions.move(t.id, days: 2, minutes: 45, in: &d)
        XCTAssertEqual(d.tasks[0].dueDate, DueDate.dateOnly(LocalDate(year: 2026, month: 11, day: 2)))
        XCTAssertFalse(d.tasks[0].hasTime)
    }

    func testWorkDueAtOneMinuteStandsTogetherOnlyWhenThereIsMuchOfIt() {
        func due(_ n: Int, _ at: TimeInterval) -> AgendaItem { AgendaItem(kind: .assignment(UUID()), title: "\(n)", subtitle: "", start: Date(timeIntervalSince1970: at), end: Date(timeIntervalSince1970: at), allDay: false, colorHex: "#000000", completed: false) }
        let two = [due(1, 60), due(2, 60)], four = (3...6).map { due($0, 120) }
        let event = AgendaItem(kind: .event(UUID()), title: "e", subtitle: "", start: Date(timeIntervalSince1970: 120), end: Date(timeIntervalSince1970: 240), allDay: false, colorHex: "#000000", completed: false)
        let r = AgendaItem.dueTogether(two + four + [event])
        XCTAssertEqual(r.shown.count, 4); XCTAssertEqual(Array(r.counts.values), [4])
        XCTAssertTrue(r.shown.contains { $0.id == event.id })
        XCTAssertEqual(AgendaItem.dueTogether(two).shown.map(\.id), two.map(\.id))
    }
}
