import XCTest
@testable import NexusCore

/// Breaks, short days, exam weeks and a school's own calendar.
final class SchoolDaysTests: XCTestCase {
    private let la = TimeZone(identifier: "America/Los_Angeles")!
    private func day(_ s: String) -> LocalDate { LocalDate(s)! }
    private func at(_ s: String, _ m: Int) -> Date { day(s).instant(minute: m, in: la) }
    /// A/B days in a year of two semesters that take everything from it. Six classes of 50 minutes from 8:00, five minutes apart: over at 13:25.
    private func year() -> AppData {
        var d = AppData(); d.preferences.schoolTimeZone = la.identifier
        var y = Timetable.starter(.alternatingDays, name: "Year", start: day("2026-08-24"), periods: 6); y.end = day("2027-06-11")
        d.timetables = [y, y.subperiod(name: "Semester 1", kind: "Semester", start: day("2026-08-24"), end: day("2026-12-31"), restartRotation: false), y.subperiod(name: "Semester 2", kind: "Semester", start: day("2027-01-01"), end: day("2027-06-11"), restartRotation: false)]
        return d
    }
    private func on(_ s: String, _ d: AppData) -> ResolvedDay { TimetableEngine.day(day(s), in: d.timetables, zone: la) }

    /// Classes went on being announced all through the winter break of somebody who never opened the page for days off (2026-12-28).
    func testAUsualBreakIsAskedAboutAndNeverAssumed() {
        var d = year(); func asked(_ s: String, _ d: AppData) -> String? { SchoolDays.question(d, today: day(s), zone: la)?.name }
        XCTAssertNil(asked("2026-12-17", d), "too early"); XCTAssertEqual(asked("2026-12-18", d), "Winter break"); XCTAssertEqual(asked("2026-12-27", d), "Winter break"); XCTAssertNil(asked("2027-01-02", d), "over")
        XCTAssertNil(asked("2026-12-27", AppData()), "no classes, no question")
        var due = Assignment(title: "Essay"); due.schoologyID = "7"; due.dueDate = at("2026-12-29", 1439); due.hasTime = true
        var works = d; works.assignments = [due]; XCTAssertNil(asked("2026-12-27", works), "school goes on where work is due"); works.assignments[0].dueDate = at("2026-12-22", 1439); XCTAssertEqual(asked("2026-12-27", works), "Winter break")
        var closed = d; SchoolDays.close("Holidays", from: day("2026-12-24"), to: day("2027-01-08"), in: &closed, zone: la); XCTAssertNil(asked("2026-12-27", closed))
        SchoolDays.refuse(SchoolDays.question(d, today: day("2026-12-27"), zone: la)!, in: &d); XCTAssertNil(asked("2026-12-28", d)); XCTAssertEqual(asked("2027-12-26", d), nil, "the timetable has ended by then")
        let back = try! JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(d.preferences)); XCTAssertEqual(back.breaksRefused, ["Winter break 2026"])
        XCTAssertEqual(asked("2027-03-20", d), "Spring break", "another one is another question")
    }

    func testOneBreakReachesBothSemestersAndTheRotationWaits() {
        var d = year(); let before = on("2026-12-18", d).label, next = on("2026-12-21", d).label; XCTAssertNotEqual(before, next)
        var due = Assignment(title: "Essay"); due.dueDate = at("2026-12-28", 1439); due.hasTime = true; d.assignments = [due]
        SchoolDays.close("Winter break", from: day("2026-12-21"), to: day("2027-01-08"), in: &d, zone: la)
        XCTAssertEqual(on("2026-12-31", d).state, .closed); XCTAssertEqual(on("2027-01-04", d).exceptionName, "Winter break"); XCTAssertEqual(on("2027-01-11", d).label, next, "the day that would have followed")
        XCTAssertEqual(SchoolDays.ahead(d, from: day("2026-12-01"), zone: la).map(\.name), ["Winter break"], "once, though it lies in two semesters")
        // On its first evening the countdown looks over all of it, and what is due in it is still due.
        var cal = Calendar(identifier: .gregorian); cal.timeZone = la; let now = at("2026-12-18", 960)
        let s = DaySnapshot.make(d, now: now, calendar: cal); XCTAssertEqual(s.next?.date, day("2027-01-11")); XCTAssertTrue(WorkList.items(d, now: at("2026-12-28", 600), calendar: cal).contains { $0.title == "Essay" && !$0.isDone })
        d.preferences.notificationsEnabled = true; d.preferences.notifyClasses = true
        let planned = NotificationPlanner.plan(d, now: at("2026-12-22", 300), calendar: cal); XCTAssertFalse(planned.contains { $0.id.hasPrefix("class-") }); XCTAssertTrue(planned.contains { $0.title == "Assignment due soon" }, "no classes, but the essay is still due")
        SchoolDays.remove(SchoolDays.ahead(d, from: day("2026-12-01"), zone: la)[0].exceptions, in: &d); XCTAssertEqual(on("2026-12-21", d).label, next); XCTAssertTrue(d.timetables.allSatisfy { $0.exceptions.isEmpty })
    }
    func testSummerWithoutATimetableIsStillSeen() {
        var d = AppData(); d.preferences.schoolTimeZone = la.identifier; let id = UUID()
        for _ in 0..<2 { SchoolDays.close("Summer break", from: day("2027-06-14"), to: day("2027-08-20"), id: id, in: &d, zone: la) }
        XCTAssertEqual(d.events.count, 1); let a = SchoolDays.ahead(d, from: day("2027-06-01"), zone: la); XCTAssertEqual(a.first?.end, day("2027-08-20")); XCTAssertEqual(SchoolDays.closure(on: day("2027-07-04"), in: d, zone: la)?.name, "Summer break"); XCTAssertNil(SchoolDays.closure(on: day("2027-08-21"), in: d, zone: la))
        SchoolDays.remove([id], in: &d); XCTAssertTrue(SchoolDays.ahead(d, from: day("2027-06-01"), zone: la).isEmpty)
    }
    func testShortDaysKeepTheRotationAndEveryKindOfDay() {
        var d = year(); let monday = on("2026-10-05", d).label, wednesday = on("2026-10-07", d).label
        SchoolDays.change("Conferences", from: day("2026-10-05"), to: day("2026-10-06"), .leaves(at: 720, squeezed: true), in: &d, zone: la)
        let a = on("2026-10-05", d), b = on("2026-10-06", d)
        XCTAssertEqual(a.blocks.count, 6, "every class, each shorter"); XCTAssertEqual(a.blocks.last?.block.endMinute, 720); XCTAssertEqual(a.blocks.first?.block.startMinute, 480); XCTAssertNotEqual(a.templateID, b.templateID, "an A day and a B day stay what they are"); XCTAssertTrue(a.label!.hasPrefix(monday!)); XCTAssertEqual(on("2026-10-07", d).label, wednesday)
        for (x, y) in zip(a.blocks, a.blocks.dropFirst()) { XCTAssertLessThanOrEqual(x.end, y.start) }
        SchoolDays.change("Snow", from: day("2026-10-08"), to: day("2026-10-08"), .begins(at: 600, squeezed: false), in: &d, zone: la); let late = on("2026-10-08", d); XCTAssertEqual(late.blocks.first?.block.startMinute, 600); XCTAssertEqual(late.blocks.count, 4)
        // Over a weekend: no school on Saturday, and one line in the list.
        SchoolDays.change("Exams", from: day("2026-10-15"), to: day("2026-10-20"), .named, in: &d, zone: la); XCTAssertEqual(on("2026-10-17", d).state, .none); XCTAssertEqual(on("2026-10-19", d).exceptionName, "Exams")
        let list = SchoolDays.ahead(d, from: day("2026-10-01"), zone: la); XCTAssertEqual(list.map(\.name), ["Conferences", "Snow", "Exams"]); XCTAssertEqual(list[2].end, day("2026-10-20"))
        for l in list { SchoolDays.remove(l.exceptions, in: &d) }; XCTAssertEqual(on("2026-10-05", d).label, monday); XCTAssertEqual(d.timetables[0].templates.count, 2, "no shapes are left behind")
    }
    func testOneClassIsCancelledAndItsReminderGoes() throws {
        var d = year(); let day5 = day("2026-10-05"), was = on("2026-10-05", d), gone = was.blocks[2]
        SchoolDays.cancel([gone.block.id], on: day5, in: &d, zone: la); let now = on("2026-10-05", d)
        XCTAssertEqual(now.blocks.count, 5); XCTAssertFalse(now.blocks.contains { $0.start == gone.start }); XCTAssertEqual(on("2026-10-06", d).blocks.count, 6); XCTAssertEqual(on("2026-10-07", d).blocks.count, 6)
        SchoolDays.cancel([now.blocks[0].block.id], on: day5, in: &d, zone: la); XCTAssertEqual(on("2026-10-05", d).blocks.count, 4); XCTAssertEqual(SchoolDays.ahead(d, from: day5, zone: la).count, 1)
    }
    func testAWholeDayFollowsAnother() { var d = year(); let b = on("2026-10-06", d); SchoolDays.change("B day", from: day("2026-10-05"), to: day("2026-10-05"), .follows(b.templateID!), in: &d, zone: la); XCTAssertEqual(on("2026-10-05", d).templateID, b.templateID); XCTAssertEqual(on("2026-10-06", d).label, b.label) }

    func testUsualBreaks() {
        let u = SchoolDays.usual(from: day("2026-12-25")); XCTAssertEqual(u.map(\.name), ["Winter break", "Spring break", "Summer break", "Thanksgiving break"]); XCTAssertEqual(u[0].start, day("2026-12-21")); XCTAssertEqual(u[0].end, day("2027-01-01")); XCTAssertEqual(u[3].start, day("2027-11-24"))
    }

    // MARK: A school's calendar

    private func feed(_ events: String) throws -> ParsedFeed { try ICalParser.parse("BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//t//t//EN\r\n" + events + "END:VCALENDAR", now: at("2026-09-01", 0), localZone: la) }
    private func event(_ uid: String, _ title: String, _ start: String, _ more: String = "") -> String { "BEGIN:VEVENT\r\nUID:\(uid)\r\nSUMMARY:\(title)\r\nDTSTART\(start)\r\n\(more)END:VEVENT\r\n" }
    func testWhatASchoolPublishes() throws {
        let f = try feed(event("1", "Winter Break - No School", ";VALUE=DATE:20261221", "DTEND;VALUE=DATE:20270102\r\n") + event("2", "Early Release 12:30pm", ";VALUE=DATE:20261007") + event("3", "Winter Break Concert", ";VALUE=DATE:20261218")
            + event("4", "Teacher Work Day", ";VALUE=DATE:20261012", "RRULE:FREQ=MONTHLY;COUNT=2\r\n") + event("5", "Late Start", ";TZID=America/New_York:20261014T130000", "DTEND;TZID=America/New_York:20261014T140000\r\n") + event("6", "Final Exams", ";VALUE=DATE:20261214", "DTEND;VALUE=DATE:20261218\r\n")
            + event("7", "Varsity Basketball vs. Alder", ":20261211T020000Z") + event("8", "Veterans Day", ";VALUE=DATE:20261111") + event("9", "No School", ";VALUE=DATE:20261013", "STATUS:CANCELLED\r\n") + event("10", "Spring Break begins", ";VALUE=DATE:20270322"))
        let days = SchoolCalendar.days(f, zone: la, from: day("2026-09-01"))
        XCTAssertEqual(days.map(\.name), ["Early Release 12:30pm", "Teacher Work Day", "Late Start", "Veterans Day", "Teacher Work Day", "Final Exams", "Winter Break"])
        XCTAssertEqual(days[0].kind, .leavesEarly(750)); XCTAssertEqual(days[2].kind, .startsLate(600), "one o'clock in New York is ten in Los Angeles"); XCTAssertEqual([days[1].start, days[4].start], [day("2026-10-12"), day("2026-11-12")]); XCTAssertEqual(days[5].kind, .exams); XCTAssertEqual(days[5].end, day("2026-12-17"), "the end of an all-day entry is the day after it")
        XCTAssertEqual(days[6].start, day("2026-12-21")); XCTAssertEqual(days[6].end, day("2027-01-01")); XCTAssertTrue(days[6].isSure); XCTAssertFalse(days[3].isSure, "some schools are open")
        XCTAssertEqual(SchoolCalendar.days(f, zone: la, from: day("2026-09-01")).map(\.id), days.map(\.id))
        var d = year(); var mine = d; SchoolDays.close("Family trip", from: day("2026-11-02"), to: day("2026-11-03"), in: &mine, zone: la); d = mine
        let first = SchoolCalendar.apply(days, in: &d, zone: la), ahead = SchoolDays.ahead(d, from: day("2026-09-01"), zone: la), once = d.timetables.map { $0.exceptions.count }
        XCTAssertEqual(on("2026-10-07", d).blocks.last?.block.endMinute, 750); XCTAssertEqual(on("2026-10-14", d).blocks.first?.block.startMinute, 600); XCTAssertEqual(on("2026-12-15", d).exceptionName, "Final Exams"); XCTAssertEqual(on("2027-01-01", d).state, .closed)
        let second = SchoolCalendar.apply(days, replacing: first, in: &d, zone: la); XCTAssertEqual(SchoolDays.ahead(d, from: day("2026-09-01"), zone: la).map(\.name), ahead.map(\.name)); XCTAssertEqual(d.timetables.map { $0.exceptions.count }, once, "twice is the same as once")
        _ = SchoolCalendar.apply(days.filter { $0.name != "Veterans Day" }, replacing: second, in: &d, zone: la); XCTAssertEqual(on("2026-11-11", d).state, .school, "the school took it back"); XCTAssertEqual(on("2026-11-02", d).exceptionName, "Family trip", "the student's own stays")
    }
    func testTitles() {
        for (t, sure) in [("No School – Labor Day", true), ("Schools Closed: Snow", true), ("Professional Development Day", true), ("Thanksgiving Recess", true), ("Memorial Day", false)] { let r = SchoolCalendar.read(t, ""); XCTAssertEqual(r?.0, .closed, t); XCTAssertEqual(r?.sure, sure, t) }
        for t in ["Holiday Concert", "Classes resume after Winter Break", "Spring Break Camp Registration", "Back to School Night", "Picture Day", "Finals review session", "Thanksgiving Food Drive", "Homecoming Dance", "PTA Meeting"] { XCTAssertNil(SchoolCalendar.read(t, "")?.0, t) }
        XCTAssertEqual(SchoolCalendar.read("Minimum Day", "Students are dismissed at 1:10")?.0, .leavesEarly(790)); XCTAssertEqual(SchoolCalendar.read("2-hour delay", "")?.0, .startsLate(nil)); XCTAssertEqual(SchoolCalendar.time("noon"), 720); XCTAssertNil(SchoolCalendar.time("Room 12"))
    }
}
