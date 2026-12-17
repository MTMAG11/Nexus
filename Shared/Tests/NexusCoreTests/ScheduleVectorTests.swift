import XCTest
@testable import NexusCore

/// Cases that Nexus Desk and the Chrome extension must answer identically. The fixtures and their answers live in
/// Contracts/schedule-vectors.json; set NEXUS_WRITE_VECTORS=1 to regenerate the answers from this engine.
final class ScheduleVectorTests: XCTestCase {
    private func d(_ s: String) -> LocalDate { LocalDate(s)! }
    private static var path: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Contracts/schedule-vectors.json") }

    private func block(_ label: String, _ a: Int, _ b: Int, period: String? = nil, kind: BlockKind = .classPeriod, classID: UUID? = nil) -> TimetableBlock {
        var x = TimetableBlock(label: label, kind: kind, classID: classID, startMinute: a, endMinute: b); x.period = period; return x
    }
    private func template(_ name: String, _ periods: [String], start: Int = 8 * 60) -> DayTemplate {
        DayTemplate(name: name, blocks: periods.enumerated().map { i, p in block("Period \(p)", start + i * 55, start + i * 55 + 50, period: p) })
    }

    /// Fixed ids and times, so the written file never changes unless the fixtures do.
    private func fixtures() -> [(name: String, timetables: [Timetable], from: String, to: String)] {
        func fix(_ t: inout Timetable, _ n: Int) { t.id = UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))!; t.createdAt = Date(timeIntervalSinceReferenceDate: Double(n) * 1000); t.modifiedAt = t.createdAt }
        func ids(_ t: inout Timetable, _ base: Int) {
            for i in t.classes.indices { t.classes[i].id = UUID(uuidString: String(format: "00000000-0000-0001-%04d-%012d", base, i))! }
            for i in t.templates.indices { t.templates[i].id = UUID(uuidString: String(format: "00000000-0000-0002-%04d-%012d", base, i))!
                for j in t.templates[i].blocks.indices { t.templates[i].blocks[j].id = UUID(uuidString: String(format: "00000000-0000-0003-%04d-%04d%08d", base, i, j))! } }
            for i in t.rotationDays.indices { t.rotationDays[i].id = UUID(uuidString: String(format: "00000000-0000-0004-%04d-%012d", base, i))!; t.rotationDays[i].templateID = t.templates.indices.contains(i) ? t.templates[i].id : nil }
            for i in t.exceptions.indices { t.exceptions[i].id = UUID(uuidString: String(format: "00000000-0000-0005-%04d-%012d", base, i))!; t.exceptions[i].createdAt = Date(timeIntervalSinceReferenceDate: 5000) }
            for i in t.anchors.indices { t.anchors[i].id = UUID(uuidString: String(format: "00000000-0000-0006-%04d-%012d", base, i))! }
        }
        var out: [(String, [Timetable], String, String)] = []

        // 1. A/B days with a holiday that pauses, a closure that keeps the rotation, an early dismissal and a corrected day.
        var ab = Timetable.starter(.alternatingDays, name: "A/B year", start: d("2026-09-01"), periods: 4)
        ab.end = d("2027-06-15"); fix(&ab, 1); ids(&ab, 1)
        ab.anchors = [RotationAnchor(date: d("2026-09-01"), position: 0)]
        ab = ab.closing(from: d("2026-09-10"), name: "Holiday", rotation: .pause)
        ab = ab.closing(from: d("2026-09-15"), to: d("2026-09-16"), name: "Snow days", rotation: .keep)
        let early = DayTemplate(name: "Early dismissal", blocks: [block("Period 1", 480, 520, period: "1"), block("Period 2", 525, 565, period: "2")])
        ab.templates.append(early)
        ab = ab.special(from: d("2026-09-22"), name: "Early dismissal", templateID: early.id, rotation: .pause)
        ab = ab.special(from: d("2026-09-23"), name: "Assembly", templateID: early.id, rotation: .keep)
        ab = ab.overriding(d("2026-09-29"), position: 1)
        for i in ab.exceptions.indices { ab.exceptions[i].id = UUID(uuidString: String(format: "00000000-0000-0005-0001-%012d", i))!; ab.exceptions[i].createdAt = Date(timeIntervalSinceReferenceDate: 5000) }
        out.append(("A/B days with a holiday, a closure that keeps the rotation, special days and a correction", [ab], "2026-08-30", "2026-10-06"))
        out.append(("The rotation counted backwards from its anchor", [ab], "2026-08-31", "2026-08-31"))

        // 2. Three-day rotation, weekdays Mon-Sat, re-anchored.
        var r3 = Timetable.starter(.rotation, name: "Rotation", start: d("2026-09-01"), rotationLength: 3, periods: 3, schoolWeekdays: [2, 3, 4, 5, 6, 7])
        r3.end = d("2027-01-31"); fix(&r3, 2); ids(&r3, 2)
        r3.anchors = [RotationAnchor(date: d("2026-09-01"), position: 0), RotationAnchor(date: d("2026-10-05"), position: 2)]
        r3 = r3.closing(from: d("2026-11-23"), to: d("2026-11-27"), name: "Thanksgiving", rotation: .pause)
        for i in r3.exceptions.indices { r3.exceptions[i].id = UUID(uuidString: String(format: "00000000-0000-0005-0002-%012d", i))!; r3.exceptions[i].createdAt = Date(timeIntervalSinceReferenceDate: 5000) }
        out.append(("A three-day rotation, six-day week, re-anchored, a week closed", [r3], "2026-09-28", "2026-12-06"))

        // 3. Alternating weeks.
        var aw = Timetable.starter(.alternatingWeeks, name: "Weeks", start: d("2026-09-02"), periods: 2)
        aw.end = d("2026-12-18"); fix(&aw, 3); ids(&aw, 3)
        for (i, key) in aw.weeklyTemplates.keys.sorted().enumerated() { aw.templates[i].id = UUID(uuidString: String(format: "00000000-0000-0002-0003-%012d", i))!; aw.weeklyTemplates[key] = aw.templates[i].id }
        out.append(("Alternating weeks that start midweek", [aw], "2026-08-30", "2026-09-27"))

        // 4. Terms: a year, a semester inheriting with its own classes, a quarter inside, an archived one, overlapping terms.
        var year = Timetable.starter(.alternatingDays, name: "Year", start: d("2026-09-01"), periods: 3)
        year.end = d("2027-06-15"); fix(&year, 10); ids(&year, 10)
        year.periods = [PeriodDef(label: "1", classID: year.classes.first?.id), PeriodDef(label: "2"), PeriodDef(label: "3")]
        var math = SchoolClass(name: "Math", colorHex: "#2255AA"); math.id = UUID(uuidString: "00000000-0000-0001-0010-0000000000AA")!
        year.classes = [math]; year.periods[0].classID = math.id
        year.anchors = [RotationAnchor(date: d("2026-09-01"), position: 0)]
        var s2 = year.subperiod(name: "Semester 2", kind: "Semester", start: d("2027-01-18"), end: d("2027-06-15"), restartRotation: true); fix(&s2, 11)
        var art = SchoolClass(name: "Art", colorHex: "#CC6644"); art.id = UUID(uuidString: "00000000-0000-0001-0011-0000000000BB")!
        s2.classes = [art]; s2.periods = [PeriodDef(label: "1", classID: art.id)]
        s2 = s2.closing(from: d("2027-02-15"), name: "Presidents Day", rotation: .pause)
        s2.exceptions[0].id = UUID(uuidString: "00000000-0000-0005-0011-000000000000")!; s2.exceptions[0].createdAt = Date(timeIntervalSinceReferenceDate: 5000)
        var q4 = s2.subperiod(name: "Quarter 4", kind: "Quarter", start: d("2027-04-05"), end: d("2027-06-15")); fix(&q4, 12)
        q4.ownDays = true; q4.pattern = .rotation; q4.schoolWeekdays = [2, 3, 4, 5]; q4.rotationDays = [RotationDay(label: "Short day", templateID: nil)]
        q4.templates = [template("Short", ["1", "2"])]; q4.templates[0].id = UUID(uuidString: "00000000-0000-0002-0012-000000000000")!
        for j in q4.templates[0].blocks.indices { q4.templates[0].blocks[j].id = UUID(uuidString: String(format: "00000000-0000-0003-0012-0000%08d", j))! }
        q4.rotationDays[0].id = UUID(uuidString: "00000000-0000-0004-0012-000000000000")!; q4.rotationDays[0].templateID = q4.templates[0].id
        var old = Timetable(name: "Old", start: d("2026-09-01"), end: d("2027-06-15")); fix(&old, 9); old.archivedAt = Date(timeIntervalSinceReferenceDate: 1)
        out.append(("Terms: a year, a semester that restarts the rotation with its own class, a quarter with its own days, an archived term", [year, s2, q4, old], "2027-01-11", "2027-01-26"))
        out.append(("Term boundaries and the quarter's own week", [year, s2, q4, old], "2027-04-01", "2027-04-09"))
        out.append(("A closure inside a semester", [year, s2, q4, old], "2027-02-12", "2027-02-18"))
        out.append(("Before and after the year", [year, s2, q4, old], "2026-08-28", "2026-09-03"))
        return out.map { (name: $0.0, timetables: $0.1, from: $0.2, to: $0.3) }
    }

    private func summary(_ day: ResolvedDay) -> [String: Any] {
        var o: [String: Any] = ["date": day.date.description, "state": "\(day.state)"]
        o["label"] = day.label ?? NSNull(); o["rotationIndex"] = day.rotationIndex ?? NSNull(); o["exception"] = day.exceptionName ?? NSNull()
        o["template"] = day.templateName ?? NSNull(); o["timetable"] = day.timetableID?.uuidString ?? NSNull()
        o["blocks"] = day.blocks.map { b in [b.title, "\(b.block.kind.rawValue)", b.block.startMinute, b.block.endMinute, b.schoolClass?.name ?? "", b.periodName ?? "", b.block.label] as [Any] }
        return o
    }

    func testBothLanguagesAnswerTheSharedCases() throws {
        let enc = JSONEncoder(); enc.outputFormatting = [.sortedKeys]
        var cases: [[String: Any]] = []
        for f in fixtures() {
            var days: [[String: Any]] = []
            for n in d(f.from).dayNumber...d(f.to).dayNumber { days.append(summary(TimetableEngine.day(LocalDate(dayNumber: n), in: f.timetables, zone: TimeZone(identifier: "UTC")!))) }
            let tables = try f.timetables.map { try JSONSerialization.jsonObject(with: enc.encode($0)) }
            cases.append(["name": f.name, "timetables": tables, "from": f.from, "to": f.to, "days": days])
        }
        let doc: [String: Any] = ["about": "Shared schedule cases. Generated by NexusDesk ScheduleVectorTests; both products must answer the same.", "cases": cases]
        let bytes = try JSONSerialization.data(withJSONObject: doc, options: [.prettyPrinted, .sortedKeys])
        if ProcessInfo.processInfo.environment["NEXUS_WRITE_VECTORS"] == "1" { try bytes.write(to: Self.path); return }
        // Otherwise the file must still say what this engine says.
        let stored = try JSONSerialization.jsonObject(with: Data(contentsOf: Self.path)) as! [String: Any]
        let fresh = try JSONSerialization.jsonObject(with: bytes) as! [String: Any]
        XCTAssertEqual((stored["cases"] as! [[String: Any]]).count, (fresh["cases"] as! [[String: Any]]).count)
        for (a, b) in zip(stored["cases"] as! [[String: Any]], fresh["cases"] as! [[String: Any]]) {
            XCTAssertTrue((a["days"] as! NSArray).isEqual(b["days"] as! NSArray), "Swift no longer gives the answers in \(a["name"] ?? "?")")
        }
    }

    // MARK: Events

    private static var eventsPath: URL { path.deletingLastPathComponent().appendingPathComponent("event-vectors.json") }

    func testBothLanguagesExpandEventsTheSameWay() throws {
        let zone = TimeZone(identifier: "America/Los_Angeles")!
        func calendar(weekStart: Int) -> Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = zone; c.firstWeekday = weekStart; return c }
        func parse(_ s: String) -> Date {
            let c = calendar(weekStart: 1)
            let p = s.split(whereSeparator: { "-T:".contains($0) }).map { Int($0)! }
            return c.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: p.count > 3 ? p[3] : 0, minute: p.count > 4 ? p[4] : 0))!
        }
        func text(_ d: Date, allDay: Bool) -> String {
            let f = DateFormatter(); f.calendar = calendar(weekStart: 1); f.timeZone = zone; f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = allDay ? "yyyy-MM-dd" : "yyyy-MM-dd'T'HH:mm"; return f.string(from: d)
        }
        struct Case { var name: String; var event: [String: Any]; var from: String; var to: String }
        func ev(_ start: String, _ end: String, allDay: Bool = false, rule: [String: Any]? = nil, skipped: [String] = []) -> [String: Any] {
            var e: [String: Any] = ["id": "e1", "title": "Event", "start": start, "end": end, "allDay": allDay, "notes": "", "location": "", "category": "personal", "skipped": skipped]
            if let rule { e["recurrence"] = rule }
            return e
        }
        let cases: [Case] = [
            Case(name: "Every third day at 09:00 across the spring clock change", event: ev("2027-03-01T09:00", "2027-03-01T10:00", rule: ["frequency": "daily", "interval": 3]), from: "2027-03-01", to: "2027-03-31"),
            Case(name: "Every weekday across the autumn clock change", event: ev("2027-10-29T08:00", "2027-10-29T08:45", rule: ["frequency": "weekdays", "interval": 1]), from: "2027-10-25", to: "2027-11-12"),
            Case(name: "Weekly on Monday, Wednesday and Friday", event: ev("2027-01-06T16:00", "2027-01-06T17:30", rule: ["frequency": "weekly", "interval": 1, "weekdays": [2, 4, 6]]), from: "2027-01-01", to: "2027-02-10"),
            Case(name: "Every other week on Tuesday and Thursday, weeks starting Sunday", event: ev("2027-01-03T12:00", "2027-01-03T13:00", rule: ["frequency": "weekly", "interval": 2, "weekdays": [3, 5], "weekStart": 1]), from: "2027-01-01", to: "2027-03-01"),
            Case(name: "Every other week on Tuesday and Thursday, weeks starting Monday", event: ev("2027-01-03T12:00", "2027-01-03T13:00", rule: ["frequency": "weekly", "interval": 2, "weekdays": [3, 5], "weekStart": 2]), from: "2027-01-01", to: "2027-03-01"),
            Case(name: "Monthly on the 31st", event: ev("2027-01-31T18:00", "2027-01-31T19:00", rule: ["frequency": "monthly", "interval": 1]), from: "2027-01-01", to: "2027-07-01"),
            Case(name: "Yearly on 29 February", event: ev("2028-02-29T10:00", "2028-02-29T11:00", rule: ["frequency": "yearly", "interval": 1]), from: "2028-01-01", to: "2033-01-01"),
            Case(name: "Weekly with an end date and a skipped repeat", event: ev("2027-02-01T07:30", "2027-02-01T08:30", rule: ["frequency": "weekly", "interval": 1, "until": "2027-03-01"], skipped: ["2027-02-15T07:30"]), from: "2027-01-25", to: "2027-04-01"),
            Case(name: "A timed event that spans the weekend, weekly", event: ev("2027-01-08T22:00", "2027-01-11T06:00", rule: ["frequency": "weekly", "interval": 1]), from: "2027-01-09", to: "2027-01-12"),
            Case(name: "A multi-day all-day event, weekly", event: ev("2027-02-05", "2027-02-07", allDay: true, rule: ["frequency": "weekly", "interval": 1]), from: "2027-02-01", to: "2027-03-01"),
            Case(name: "A single event only inside its own window", event: ev("2027-05-05T13:00", "2027-05-05T14:00"), from: "2027-05-05", to: "2027-05-06"),
            Case(name: "A single event outside the window", event: ev("2027-05-05T13:00", "2027-05-05T14:00"), from: "2027-05-06", to: "2027-05-07"),
        ]
        var out: [[String: Any]] = []
        for c in cases {
            let allDay = c.event["allDay"] as! Bool
            var e = EventItem(title: "Event", start: parse(c.event["start"] as! String), end: parse(c.event["end"] as! String), allDay: allDay)
            var cal = calendar(weekStart: 1)
            if let r = c.event["recurrence"] as? [String: Any] {
                var rule = RecurrenceRule(frequency: RecurrenceRule.Frequency(rawValue: r["frequency"] as! String)!, interval: r["interval"] as! Int)
                rule.weekdays = r["weekdays"] as? [Int]
                if let until = r["until"] as? String { rule.until = Calendar.current.date(bySettingHour: 23, minute: 59, second: 0, of: parse(until)).map { _ in calendar(weekStart: 1).date(bySettingHour: 23, minute: 59, second: 0, of: parse(until))! } }
                e.recurrence = rule
                cal = calendar(weekStart: (r["weekStart"] as? Int) ?? 1)
            }
            e.skipped = (c.event["skipped"] as? [String])?.map(parse)
            let found = Agenda.occurrences(e, from: parse(c.from), to: parse(c.to), calendar: cal)
            out.append(["name": c.name, "event": c.event, "from": c.from, "to": c.to, "occurrences": found.map { [text($0.0, allDay: allDay), text($0.1, allDay: allDay)] }])
        }
        let doc: [String: Any] = ["about": "Shared event expansion cases, generated by NexusDesk ScheduleVectorTests (America/Los_Angeles). Floating wall-clock times.", "cases": out]
        let bytes = try JSONSerialization.data(withJSONObject: doc, options: [.prettyPrinted, .sortedKeys])
        if ProcessInfo.processInfo.environment["NEXUS_WRITE_VECTORS"] == "1" { try bytes.write(to: Self.eventsPath); return }
        let stored = try JSONSerialization.jsonObject(with: Data(contentsOf: Self.eventsPath)) as! [String: Any]
        let fresh = try JSONSerialization.jsonObject(with: bytes) as! [String: Any]
        XCTAssertTrue((stored["cases"] as! NSArray).isEqual(fresh["cases"] as! NSArray), "Desk's event expansion changed: regenerate Contracts/event-vectors.json on purpose")
    }
}
