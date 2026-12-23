import XCTest
@testable import NexusCore

/// Schedule and Calendar read the same data; these check that nothing is duplicated or moved by anything else.
final class ScheduleIntegrationTests: XCTestCase {
    private let la = TimeZone(identifier: "America/Los_Angeles")!
    private lazy var cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = la; return c }()
    private func d(_ s: String) -> LocalDate { LocalDate(s)! }
    private func at(_ y: Int, _ m: Int, _ day: Int, _ h: Int, _ min: Int = 0) -> Date { cal.date(from: DateComponents(year: y, month: m, day: day, hour: h, minute: min))! }

    private func data() -> AppData {
        var t = Timetable.starter(.rotation, name: "Year", start: d("2026-08-24"), rotationLength: 3, periods: 3)
        t.anchors = [RotationAnchor(date: d("2026-12-14"), position: 0)]
        t.classes = [SchoolClass(name: "Biology", colorHex: "#00AA00")]
        t.templates[0].blocks[0].classID = t.classes[0].id
        var data = AppData()
        data.preferences.schoolTimeZone = la.identifier
        data.timetables = [t]
        return data
    }
    private func range(_ a: Date, _ b: Date, _ data: AppData, external: [ExternalEvent] = []) -> [AgendaItem] {
        Agenda.items(data, external: external, from: a, to: b, calendar: cal)
    }

    func testClassesAppearInTheCalendarFromTheTimetableAndAreNotStored() {
        let data = data()
        let items = range(at(2026, 12, 14, 0), at(2026, 12, 15, 0), data)
        let classes = items.filter { $0.category == .school }
        XCTAssertEqual(classes.count, 3)
        XCTAssertEqual(classes[0].title, "Biology")
        XCTAssertEqual(classes[0].start, at(2026, 12, 14, 8))
        XCTAssertFalse(classes[0].isDeadline)
        XCTAssertTrue(data.events.isEmpty, "no event records were created for classes")
        XCTAssertEqual(Set(classes.map(\.id)).count, 3)
    }

    func testRemovingASchoolDayRemovesItsClassesEverywhereAtOnce() {
        var data = data()
        XCTAssertEqual(range(at(2026, 12, 14, 0), at(2026, 12, 15, 0), data).filter { $0.category == .school }.count, 3)
        data.timetables[0] = data.timetables[0].closing(from: d("2026-12-14"), name: "Holiday", rotation: .pause)
        XCTAssertTrue(range(at(2026, 12, 14, 0), at(2026, 12, 15, 0), data).filter { $0.category == .school }.isEmpty)
        // Tuesday is now Day 1, so it has the first day's classes.
        XCTAssertEqual(range(at(2026, 12, 15, 0), at(2026, 12, 16, 0), data).first { $0.category == .school }?.title, "Biology")
    }

    func testTimetableChangesNeverTouchDeadlinesPersonalEventsOrExternalEvents() {
        var data = data()
        var a = Assignment(title: "Essay", dueDate: at(2026, 12, 15, 9), hasTime: true)
        a.schoologyID = "8000001"
        data.assignments = [a]
        data.events = [EventItem(title: "Soccer", start: at(2026, 12, 15, 17), end: at(2026, 12, 15, 18, 30))]
        data.projects = [Project(name: "Robot")]
        data.workSessions = [WorkSession(start: at(2026, 12, 15, 19), end: at(2026, 12, 15, 20))]
        let external = [ExternalEvent(id: "x1", title: "Dentist", start: at(2026, 12, 15, 15), end: at(2026, 12, 15, 16), allDay: false)]
        let before = Dictionary(grouping: range(at(2026, 12, 15, 0), at(2026, 12, 16, 0), data, external: external).filter { $0.category != .school }, by: \.category)
        let beforeAssignments = data.assignments, beforeEvents = data.events, beforeProjects = data.projects, beforeSessions = data.workSessions
        data.timetables[0] = data.timetables[0].closing(from: d("2026-12-14"), to: d("2026-12-31"), name: "Closed", rotation: .keep).reanchoring(d("2026-12-16"), position: 2)
        let after = Dictionary(grouping: range(at(2026, 12, 15, 0), at(2026, 12, 16, 0), data, external: external).filter { $0.category != .school }, by: \.category)
        XCTAssertEqual(before, after)
        XCTAssertEqual([data.assignments, beforeAssignments].map(\.count), [1, 1])
        XCTAssertEqual(data.assignments, beforeAssignments); XCTAssertEqual(data.events, beforeEvents)
        XCTAssertEqual(data.projects, beforeProjects); XCTAssertEqual(data.workSessions, beforeSessions)
    }

    func testPersonalEventsAppearOnceAndExternalDuplicatesAreNotRepeated() {
        var data = data()
        data.events = [EventItem(title: "Soccer", start: at(2026, 12, 15, 17), end: at(2026, 12, 15, 18))]
        let same = ExternalEvent(id: "x", title: "Soccer", start: at(2026, 12, 15, 17), end: at(2026, 12, 15, 18), allDay: false)
        let items = range(at(2026, 12, 15, 0), at(2026, 12, 16, 0), data, external: [same])
        XCTAssertEqual(items.filter { $0.title == "Soccer" }.count, 1)
        XCTAssertEqual(items.first { $0.title == "Soccer" }?.category, .personal)
    }

    func testCategoriesCanBeToldApartForFiltering() {
        var data = data()
        data.assignments = [Assignment(title: "A", dueDate: at(2026, 12, 14, 12), hasTime: true)]
        data.events = [EventItem(title: "E", start: at(2026, 12, 14, 17), end: at(2026, 12, 14, 18))]
        data.workSessions = [WorkSession(start: at(2026, 12, 14, 19), end: at(2026, 12, 14, 20))]
        let items = range(at(2026, 12, 14, 0), at(2026, 12, 15, 0), data)
        XCTAssertEqual(Set(items.map(\.category)), [.school, .deadlines, .personal, .workSessions])
        let hidden: Set<CalendarCategory> = [.school, .workSessions]
        XCTAssertEqual(Set(items.filter { !hidden.contains($0.category) }.map(\.category)), [.deadlines, .personal])
    }

    func testAClassBeyondTheTermOrOnAWeekendHasNoOccurrences() {
        let data = data()
        XCTAssertTrue(range(at(2026, 12, 19, 0), at(2026, 12, 21, 0), data).filter { $0.category == .school }.isEmpty)
        XCTAssertTrue(range(at(2026, 7, 1, 0), at(2026, 8, 1, 0), data).filter { $0.category == .school }.isEmpty)
    }

    func testRenamingAClassChangesItEverywhere() {
        var data = data()
        data.timetables[0].classes[0].name = "AP Biology"
        data.timetables[0].classes[0].colorHex = "#FF0000"
        let item = range(at(2026, 12, 14, 0), at(2026, 12, 15, 0), data).first { $0.category == .school }!
        XCTAssertEqual(item.title, "AP Biology"); XCTAssertEqual(item.colorHex, "#FF0000")
    }

    // MARK: Personal recurrence

    private func weekly(_ rule: RecurrenceRule) -> EventItem {
        var e = EventItem(title: "Practice", start: at(2026, 12, 14, 17), end: at(2026, 12, 14, 18, 30))  // a Monday
        e.recurrence = rule
        return e
    }
    private func starts(_ e: EventItem, to: Date = Date(timeIntervalSince1970: 1_830_000_000)) -> [Date] {
        var data = AppData(); data.events = [e]
        return Agenda.items(data, from: at(2026, 12, 1, 0), to: to, calendar: cal).filter { $0.category == .personal }.map(\.start)
    }

    func testSelectedWeekdaysAndEndDates() {
        var rule = RecurrenceRule(frequency: .weekly); rule.weekdays = [2, 4, 6]; rule.until = at(2026, 12, 25, 23)
        let days = starts(weekly(rule)).map { cal.component(.weekday, from: $0) }
        XCTAssertEqual(days, [2, 4, 6, 2, 4, 6])
        XCTAssertEqual(starts(weekly(rule)).last, at(2026, 12, 25, 17), "the last one before the end date")
    }

    func testEveryOtherWeekAndMonthlyAndDaily() {
        var rule = RecurrenceRule(frequency: .weekly, interval: 2); rule.until = at(2027, 1, 30, 0)
        XCTAssertEqual(starts(weekly(rule)).count, 4)
        var monthly = RecurrenceRule(frequency: .monthly); monthly.until = at(2027, 3, 1, 0)
        XCTAssertEqual(starts(weekly(monthly)), [at(2026, 12, 14, 17), at(2027, 1, 14, 17), at(2027, 2, 14, 17)])
        var daily = RecurrenceRule(frequency: .daily); daily.until = at(2026, 12, 17, 23)
        XCTAssertEqual(starts(weekly(daily)).count, 4)
    }

    func testEditingOneOccurrenceDoesNotChangeTheRest() {
        var rule = RecurrenceRule(frequency: .weekly); rule.until = at(2027, 1, 20, 0)
        var data = AppData(); data.preferences.schoolTimeZone = cal.timeZone.identifier; let series = weekly(rule); data.events = [series]
        let copy = EventSeries.change(series.id, occurrence: WallTime("2026-12-21T17:00")!, scope: .this, in: &data) { $0.title = "Practice (moved)"; $0.start = at(2026, 12, 21, 18); $0.end = at(2026, 12, 21, 19) }
        XCTAssertNotNil(copy)
        let all = Agenda.items(data, from: at(2026, 12, 1, 0), to: at(2027, 2, 1, 0), calendar: cal).filter { $0.category == .personal }
        XCTAssertEqual(all.filter { $0.title == "Practice" }.count, 5, "one of six occurrences was taken out")
        XCTAssertEqual(all.filter { $0.title == "Practice (moved)" }.map(\.start), [at(2026, 12, 21, 18)])
    }

    func testEditingFutureOccurrencesSplitsTheSeries() {
        var rule = RecurrenceRule(frequency: .weekly); rule.until = at(2027, 1, 20, 0)
        var data = AppData(); data.preferences.schoolTimeZone = cal.timeZone.identifier; let series = weekly(rule); data.events = [series]
        EventSeries.change(series.id, occurrence: WallTime("2026-12-28T17:00")!, scope: .following, in: &data) { $0.title = "New time" }
        let all = Agenda.items(data, from: at(2026, 12, 1, 0), to: at(2027, 2, 1, 0), calendar: cal).filter { $0.category == .personal }
        XCTAssertEqual(all.filter { $0.title == "Practice" }.count, 2, "14 and 21 December stay as they were")
        XCTAssertEqual(all.filter { $0.title == "New time" }.count, 4)
        XCTAssertEqual(all.count, 6, "nothing was duplicated or lost")
    }

    func testRecurrenceIsIndependentOfTheSchoolRotation() {
        var rule = RecurrenceRule(frequency: .weekly); rule.until = at(2027, 1, 20, 0)
        var data = data(); data.events = [weekly(rule)]
        let before = Agenda.items(data, from: at(2026, 12, 1, 0), to: at(2027, 2, 1, 0), calendar: cal).filter { $0.category == .personal }.map(\.start)
        data.timetables[0] = data.timetables[0].closing(from: d("2026-12-14"), to: d("2027-01-10"), name: "Break", rotation: .pause)
        XCTAssertEqual(Agenda.items(data, from: at(2026, 12, 1, 0), to: at(2027, 2, 1, 0), calendar: cal).filter { $0.category == .personal }.map(\.start), before)
    }

    // MARK: Completion counts

    func testOnlyWorkYouTickedOffCountsAsFinishedToday() {
        var data = AppData()
        let now = at(2026, 12, 15, 12)
        var imported = (0..<76).map { i -> Assignment in var a = Assignment(title: "Old \(i)"); a.completedAt = now; a.completionOrigin = .imported; return a }
        var bulk = Assignment(title: "Cleaned up"); bulk.completedAt = now; bulk.completionOrigin = .bulk
        var mine = Assignment(title: "Mine"); mine.completedAt = now; mine.completionOrigin = .you
        var legacy = Assignment(title: "Before 1.4"); legacy.completedAt = now
        imported += [bulk, mine, legacy]
        data.assignments = imported
        XCTAssertEqual(Activity.finishedToday(data, now: now, calendar: cal), 1)
    }

    func testBulkCompletionsAreNotActivityButASingleTickIs() {
        var data = AppData()
        let a = Assignment(title: "A"), b = Assignment(title: "B"), c = Assignment(title: "C")
        data.assignments = [a, b, c]
        AssignmentActions.apply(.complete, to: [a.id], in: &data, now: Date())
        AssignmentActions.apply(.complete, to: [b.id, c.id], in: &data, now: Date())
        XCTAssertEqual(data.assignments.map(\.completionOrigin), [.you, .bulk, .bulk])
        XCTAssertEqual(Activity.finishedToday(data, now: Date(), calendar: .current), 1)
    }

    func testAnImportedSubmissionIsRecordedAsImported() {
        var data = AppData()
        data.preferences.completeWhenSubmitted = true
        var payload = ImportPayload(format: ImportPayload.formatName, formatVersion: 1, courses: nil, assignments: [])
        var item = ImportPayload.Item(title: "Essay"); item.schoologyId = "8000009"; item.submission = "submitted"; item.url = "https://s.schoology.com/assignment/8000009"
        item.due = "2027-01-04T12:00"; item.courseId = "7100"; item.host = "s.schoology.com"
        payload.assignments = [item]
        ExtensionImport.apply(payload, to: &data, now: Date(), calendar: .current)
        var first = item; first.submission = nil
        var fresh = AppData(); fresh.preferences.completeWhenSubmitted = true
        payload.assignments = [first]
        ExtensionImport.apply(payload, to: &fresh, now: Date(), calendar: .current)
        payload.assignments = [item]
        ExtensionImport.apply(payload, to: &fresh, now: Date(), calendar: .current)
        XCTAssertEqual(fresh.assignments.first?.completionOrigin, .imported)
        XCTAssertEqual(Activity.finishedToday(fresh, now: Date(), calendar: .current), 0)
    }

    // MARK: Migration and backup

    func testV13DataSurvivesTheMigration() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("v13-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: url) }
        let old = try Store(url: url, migrations: Array(Migration.all.dropLast()))
        var session = WorkSession(start: at(2026, 12, 16, 16), end: at(2026, 12, 16, 17)); session.notes = "chapter"
        var a = Assignment(title: "Essay"); a.estimatedMinutes = 90
        try old.mutate { $0.workSessions = [session]; $0.assignments = [a]; $0.events = [EventItem(title: "Soccer", start: at(2026, 12, 16, 17), end: at(2026, 12, 16, 18))] }
        let reopened = try Store(url: url)
        XCTAssertEqual(reopened.data.workSessions.map(\.notes), ["chapter"])
        XCTAssertEqual(reopened.data.assignments.first?.estimatedMinutes, 90)
        XCTAssertEqual(reopened.data.events.count, 1)
        XCTAssertTrue(reopened.data.timetables.isEmpty)
        XCTAssertEqual(Store.currentSchemaVersion, 7)
        try reopened.mutate { $0.timetables = [Timetable.starter(.fixedDaily, name: "Year", start: LocalDate("2026-08-24")!)] }
        XCTAssertEqual(try Store(url: url).data.timetables.count, 1)
    }

    func testTimetablesAreBackedUpAndRestored() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("tt-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = try Store(url: dir.appendingPathComponent("a.sqlite"))
        var t = Timetable.starter(.rotation, name: "Year", start: LocalDate("2026-08-24")!)
        t = t.closing(from: LocalDate("2026-12-14")!, name: "Holiday", rotation: .keep).reanchoring(LocalDate("2027-01-04")!, position: 1)
        try store.mutate { $0.timetables = [t] }
        let file = dir.appendingPathComponent("b.nexusbackup")
        try Backup.export(store, to: file, password: "correct horse battery")
        try store.mutate { $0.timetables = [] }
        XCTAssertTrue(store.data.timetables.isEmpty)
        _ = try Backup.restore(file, into: store, password: "correct horse battery", safetyDirectory: dir.appendingPathComponent("safety"))
        XCTAssertEqual(store.data.timetables, [t])
        XCTAssertEqual(Recovery.inspect(file, password: "correct horse battery").valid, true)
    }

    func testABackupWithAnImpossibleTimetableIsRefused() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("tt-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = try Store(url: dir.appendingPathComponent("a.sqlite"))
        var t = Timetable.starter(.fixedDaily, name: "Year", start: LocalDate("2026-08-24")!)
        t.templates[0].blocks[0].endMinute = 99_999
        try store.mutate { $0.timetables = [t] }
        let file = dir.appendingPathComponent("b.nexusbackup")
        try Backup.export(store, to: file)
        XCTAssertThrowsError(try Backup.read(file))
    }

    func testChangingTheRotationIsOneUndoableChange() {
        let before = data()
        var after = before
        after.timetables[0] = before.timetables[0].closing(from: d("2026-12-14"), to: d("2027-01-01"), name: "Break", rotation: .pause)
        let change = UndoChange(before: before, after: after)
        XCTAssertFalse(change.isEmpty)
        var current = after
        change.revert(&current)
        XCTAssertEqual(current.timetables, before.timetables)
        XCTAssertTrue(current.timetables[0].exceptions.isEmpty)
    }

    func testStoredTimetablesRoundTripExactly() throws {
        var t = Timetable.starter(.alternatingWeeks, name: "Alt", start: d("2026-08-24"))
        t.exceptions = [ScheduleException(start: d("2026-12-21"), end: d("2027-01-01"), name: "Break", kind: .closed, rotation: .keep)]
        t.anchors = [RotationAnchor(date: d("2026-08-24"), position: 0)]
        let decoded = try JSONDecoder().decode(Timetable.self, from: JSONEncoder().encode(t))
        XCTAssertEqual(decoded, t)
    }
}

final class DaySnapshotTests: XCTestCase {
    private let la = TimeZone(identifier: "America/Los_Angeles")!
    private lazy var cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = la; return c }()
    private func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int = 0) -> Date { cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))! }

    private func data() -> AppData {
        var t = Timetable.starter(.rotation, name: "Year", start: LocalDate("2026-08-24")!, rotationLength: 3, periods: 3, firstStartMinute: 8 * 60, periodMinutes: 50, gapMinutes: 10)
        t.anchors = [RotationAnchor(date: LocalDate("2026-12-14")!, position: 0)]
        var data = AppData(); data.preferences.schoolTimeZone = la.identifier; data.timetables = [t]
        return data
    }

    func testCurrentAndNextClassWithTimeRemaining() {
        let s = DaySnapshot.make(data(), now: at(2026, 12, 14, 8, 20), calendar: cal)
        XCTAssertEqual(s.current?.block.label, "Period 1")
        XCTAssertEqual(s.minutesLeft, 30)
        XCTAssertEqual(s.next?.block.label, "Period 2")
        XCTAssertEqual(s.minutesUntilNext, 40)
        XCTAssertEqual(s.rotationLabel, "Day 1")
    }

    func testBetweenClassesThereIsNoCurrentClass() {
        let s = DaySnapshot.make(data(), now: at(2026, 12, 14, 8, 55), calendar: cal)
        XCTAssertNil(s.current)
        XCTAssertEqual(s.next?.block.label, "Period 2")
        XCTAssertEqual(s.minutesUntilNext, 5)
    }

    func testAfterSchoolTheNextClassIsOnTheNextSchoolDay() {
        let s = DaySnapshot.make(data(), now: at(2026, 12, 18, 16), calendar: cal)   // Friday evening
        XCTAssertFalse(s.nextIsToday)
        XCTAssertEqual(s.next?.date.description, "2026-12-21")
    }

    func testHolidaysAndWeekendsHaveNoClasses() {
        var d = data()
        d.timetables[0] = d.timetables[0].closing(from: LocalDate("2026-12-14")!, name: "Holiday")
        let holiday = DaySnapshot.make(d, now: at(2026, 12, 14, 9), calendar: cal)
        XCTAssertEqual(holiday.day.state, .closed)
        XCTAssertNil(holiday.current)
        XCTAssertEqual(holiday.next?.date.description, "2026-12-15")
        XCTAssertEqual(DaySnapshot.make(d, now: at(2026, 12, 19, 9), calendar: cal).day.state, .none)
        XCTAssertNil(DaySnapshot.make(AppData(), now: at(2026, 12, 14, 9), calendar: cal).next, "no timetable set up")
    }

    func testTheSchoolsZoneDecidesNotTheMacs() {
        // 4 pm in Tokyo on the 15th is still 11 pm on the 14th in Los Angeles.
        var tokyo = Calendar(identifier: .gregorian); tokyo.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        let now = tokyo.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 8, minute: 20))!   // 15:20 on the 14th in LA
        let s = DaySnapshot.make(data(), now: now, calendar: tokyo)
        XCTAssertEqual(s.day.date.description, "2026-12-14")
    }

    func testClassNotificationsAreOffByDefaultAndFollowTheTimetable() {
        var d = data()
        d.preferences.notificationsEnabled = true
        let now = at(2026, 12, 13, 12)
        XCTAssertTrue(NotificationPlanner.plan(d, now: now, calendar: cal).filter { $0.id.hasPrefix("class-") }.isEmpty)
        d.preferences.notifyClasses = true
        let on = NotificationPlanner.plan(d, now: now, calendar: cal).filter { $0.id.hasPrefix("class-") }
        XCTAssertEqual(on.count, 9, "three classes on each of three school days")
        XCTAssertEqual(on[0].date, at(2026, 12, 14, 7, 55))
        d.timetables[0] = d.timetables[0].closing(from: LocalDate("2026-12-14")!, name: "Snow")
        let after = NotificationPlanner.plan(d, now: now, calendar: cal).filter { $0.id.hasPrefix("class-") }
        XCTAssertFalse(after.contains { $0.date < at(2026, 12, 15, 0) }, "no alerts for a class that is no longer on")
        XCTAssertEqual(Set(after.map(\.id)).count, after.count)
    }
}
