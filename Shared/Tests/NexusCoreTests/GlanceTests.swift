import XCTest
@testable import NexusCore

/// What widgets are told, the focus timer, and addresses into the app.
final class GlanceTests: XCTestCase {
    private let la = TimeZone(identifier: "America/Los_Angeles")!
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = la; return c }
    private func day(_ s: String) -> LocalDate { LocalDate(s)! }
    private func at(_ s: String, _ m: Int) -> Date { day(s).instant(minute: m, in: la) }
    private func year() -> AppData {
        var d = AppData(); d.preferences.schoolTimeZone = la.identifier
        var y = Timetable.starter(.alternatingDays, name: "Year", start: day("2026-08-24"), periods: 6); y.end = day("2027-06-11"); d.timetables = [y]; return d
    }
    private func work(_ t: String, _ due: Date?, time: Bool = true) -> Assignment { var a = Assignment(title: t); a.dueDate = due; a.hasTime = time; return a }

    func testAWidgetSeesTheDayAsTheAppDoesWithoutTheApp() {
        var d = year(); d.assignments = [work("Essay", at("2026-10-05", 1439)), work("Old", at("2026-10-01", 600)), work("Lab", DueDate.dateOnly(day("2026-10-06")), time: false), work("Far", at("2026-12-01", 600))]
        let morning = at("2026-10-05", 420), g = Glance.make(d, now: morning, calendar: cal)
        for m in [420, 485, 532, 700, 900] {                                                             // made once, asked all day
            let now = at("2026-10-05", m), own = DaySnapshot.make(d, now: now, calendar: cal), w = g.moment(now)
            XCTAssertEqual(w.current?.id, own.current?.id, "\(m)"); XCTAssertEqual(w.next?.id, own.next?.id, "\(m)"); XCTAssertEqual(w.nextIsToday, own.nextIsToday, "\(m)") }
        let m = g.moment(morning); XCTAssertEqual(m.late.map(\.title), ["Old"]); XCTAssertEqual(m.due.map(\.title), ["Essay", "Lab"]); XCTAssertEqual(m.dueToday, 1)
        let night = g.moment(at("2026-10-06", 5)); XCTAssertEqual(night.late.map(\.title), ["Old", "Essay"]); XCTAssertEqual(night.dueToday, 1, "the Lab is not late on its day")
        XCTAssertTrue(g.moment(at("2026-10-07", 1)).late.contains { $0.title == "Lab" })
        XCTAssertEqual(g.week(morning).map(\.due.count), [1, 1, 0, 0, 0, 0, 0])
        XCTAssertFalse(g.moment(at("2026-10-20", 600)).isKnown, "it says so instead of showing an old plan")
    }
    /// Work read from Schoology whose deadline passed without a word is "Check status" in every list: no widget and no shortcut calls it late.
    func testWhatNobodyKnowsIsNotCalledLate() {
        func read(_ t: String, _ due: Date, late: Bool = false) -> Assignment { var a = work(t, due); a.school = SchoologyInfo(); var s = SourceState(firstSeen: at("2026-10-01", 0)); s.outstanding = late ? true : nil; a.sources["browserExtension"] = s; return a }
        var d = year(); d.assignments = [read("Unknown", at("2026-10-01", 600)), read("Known", at("2026-10-01", 600), late: true), read("At three", at("2026-10-05", 900))]
        let g = Glance.make(d, now: at("2026-10-05", 420), calendar: cal), m = g.moment(at("2026-10-05", 420)), after = g.moment(at("2026-10-05", 901))
        XCTAssertEqual(m.late.map(\.title), ["Known"]); XCTAssertEqual(m.due.map(\.title), ["At three"]); XCTAssertEqual(after.late.map(\.title), ["Known"]); XCTAssertEqual(after.due, [])
        XCTAssertEqual(WorkList.groups(WorkList.items(d, now: at("2026-10-05", 901), calendar: cal), now: at("2026-10-05", 901), calendar: cal).first { $0.kind == .past }?.items.count, 2)
        d.assignments[0].priorityDay = at("2026-10-05", 420); XCTAssertEqual(Glance.make(d, now: at("2026-10-05", 420), calendar: cal).moment(at("2026-10-05", 420)).due.map(\.title), ["Unknown", "At three"], "picked for today it stays")
    }
    func testBreaksAndCancelledClassesReachWidgetsAndDeadlinesStay() {
        var d = year(); d.assignments = [work("Essay", at("2026-12-28", 1439))]
        SchoolDays.close("Winter break", from: day("2026-12-21"), to: day("2027-01-08"), in: &d, zone: la)
        let now = at("2026-12-21", 540), g = Glance.make(d, now: now, calendar: cal), m = g.moment(now)
        XCTAssertEqual(m.closed, "Winter break"); XCTAssertNil(m.current); XCTAssertEqual(m.next.map { LocalDate($0.start, zone: la) }, day("2027-01-11")); XCTAssertEqual(m.due.map(\.title), ["Essay"])
        let first = Glance.make(d, now: at("2026-12-18", 420), calendar: cal).moment(at("2026-12-18", 420)).ahead[0]
        SchoolDays.cancel([TimetableEngine.day(day("2026-12-18"), in: d.timetables, zone: la).blocks[0].block.id], on: day("2026-12-18"), in: &d, zone: la)
        XCTAssertFalse(Glance.make(d, now: at("2026-12-18", 420), calendar: cal).stops.contains { $0.id == first.id })
    }
    func testAWidgetWakesOnlyWhenSomethingChanges() throws {
        var d = year(); d.assignments = [work("Essay", at("2026-10-05", 1000))]; let now = at("2026-10-05", 420), g = Glance.make(d, now: now, calendar: cal), c = g.changes(after: now)
        XCTAssertEqual(c, c.sorted()); XCTAssertEqual(c.count, Set(c).count); XCTAssertLessThan(c.count, 40); XCTAssertTrue(c.contains(at("2026-10-05", 1000))); XCTAssertTrue(c.contains(at("2026-10-06", 0)))
        XCTAssertTrue(c.allSatisfy { $0 > now }); XCTAssertTrue(Glance.make(AppData(), now: now, calendar: cal).stops.isEmpty)
        let f = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString); defer { try? FileManager.default.removeItem(at: f) }
        XCTAssertTrue(g.write(f)); XCTAssertFalse(Glance.make(d, now: now, calendar: cal).write(f), "the same again is not news"); XCTAssertEqual(Glance.read(f), g); Glance.clear(f); XCTAssertNil(Glance.read(f))
    }
    func testNothingPrivateGoesToAWidget() throws {
        var d = year(); var a = work("Essay", at("2026-10-05", 1439)); a.notes = "secret note"; a.details = "long text"; a.url = "https://school.example/1"; d.assignments = [a]
        let s = String(decoding: try JSONEncoder().encode(Glance.make(d, now: at("2026-10-05", 420), calendar: cal)), as: UTF8.self); for w in ["secret", "long text", "school.example"] { XCTAssertFalse(s.contains(w)) }
    }

    func testATimerIsRightAfterAPauseANightAndARestart() throws {
        let t0 = Date(timeIntervalSince1970: 1_790_000_000); var t = FocusTimer(title: "Reading", minutes: 25, now: t0)
        XCTAssertEqual(t.left(t0.addingTimeInterval(600)), 900); t.pause(t0.addingTimeInterval(600)); XCTAssertEqual(t.left(t0.addingTimeInterval(90_000)), 900); XCTAssertFalse(t.isOver(t0.addingTimeInterval(90_000)))
        let back = try JSONDecoder().decode(FocusTimer.self, from: JSONEncoder().encode(t)); XCTAssertEqual(back, t)
        t.resume(t0.addingTimeInterval(1200)); XCTAssertEqual(t.end, t0.addingTimeInterval(2100)); XCTAssertTrue(t.isOver(t0.addingTimeInterval(2100)))
        XCTAssertEqual(t.session(t0.addingTimeInterval(80_000))?.actualMinutes, 25, "a night asleep is not work"); XCTAssertEqual(t.session(t0.addingTimeInterval(80_000))?.completedAt, t.end)
        XCTAssertNil(t.rest(t0).session(t0.addingTimeInterval(200))); XCTAssertNil(FocusTimer(now: t0).session(t0.addingTimeInterval(59)))
        t.pause(t0.addingTimeInterval(99_999)); XCTAssertFalse(t.isPaused, "what is over cannot be paused")
        XCTAssertEqual(FocusTimer(minutes: 9999, now: t0).minutes, 180); XCTAssertEqual(FocusTimer(minutes: -4, now: t0).minutes, 5)
    }
    func testWorkedTimeCountsOnceTowardsTheWork() {
        var d = year(); var a = work("Essay", at("2026-10-07", 1439)); a.estimatedMinutes = 60; d.assignments = [a]; let t0 = at("2026-10-05", 960)
        let t = FocusTimer.on(.assignment(a.id), in: d, minutes: 25, now: t0), end = t0.addingTimeInterval(1500); XCTAssertEqual(t.title, "Essay")
        XCTAssertEqual(t.record(in: &d, now: end), 25); t.record(in: &d, now: end); XCTAssertEqual(d.workSessions.count, 1)
        XCTAssertEqual(Workload.items(d, now: end, calendar: cal).first { $0.id == a.id }?.remainingMinutes, 35); XCTAssertEqual(FocusTimer.worked(on: end, in: d, calendar: cal), 25)
    }
    func testAddressesComeBackAndNoneChangesAnything() {
        let i = UUID(); let all: [DeepLink] = [.today, .tasks, .calendar(nil), .calendar(day("2026-10-05")), .courses, .course(i), .assignment(i), .task(i), .focus(nil, minutes: nil), .focus(.task(i), minutes: 45), .focus(.assignment(i), minutes: nil), .add("Read ch. 4 & notes?"), .add(nil), .search("böse"), .appearance, .reminders]
        for l in all { XCTAssertEqual(DeepLink(l.url), l, "\(l.url)") }
        for bad in ["https://today", "nexus://assignment/x", "nexus://delete/\(i)", "nexus://done/\(i)"] { XCTAssertNil(DeepLink(URL(string: bad)!), bad) }
        XCTAssertEqual(DeepLink(URL(string: "nexus://focus?minutes=99999")!), .focus(nil, minutes: nil))
    }
    /// A Mac's widget cannot open the data: it leaves a note, which counts once, and only when it names work.
    func testATickOnAMacsWidgetIsTakenOnce() throws {
        let f = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true); try FileManager.default.createDirectory(at: f, withIntermediateDirectories: true); defer { try? FileManager.default.removeItem(at: f) }
        let a = "assignment/\(UUID())", t = "task/\(UUID())"
        try Glance.leaveTick(a, f); try Glance.leaveTick(a, f); try Glance.leaveTick(t, f); try Glance.leaveTick("../../x", f); try Glance.leaveTick("course/\(UUID())", f)
        try Data(repeating: 65, count: 5000).write(to: f.appendingPathComponent("big.tick")); try Data("assignment/../../etc".utf8).write(to: f.appendingPathComponent("odd.tick"))
        XCTAssertEqual(Glance.ticks(f), [a, t])
        var g = Glance(zone: "GMT", until: .distantFuture); g.due = [a, "assignment/\(UUID())"].map { Glance.Due(id: $0, title: "", course: "", colorHex: "", due: nil, day: nil, hasTime: false, isTest: false, isStarred: false, isMissing: false, late: nil) }
        XCTAssertEqual(g.without(Glance.ticks(f)).due.count, 1, "gone from the widget before the app has filed it")
        XCTAssertEqual(Glance.takeTicks(f), [a, t]); XCTAssertEqual(Glance.takeTicks(f), []); XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: f.path), [])
    }
}
