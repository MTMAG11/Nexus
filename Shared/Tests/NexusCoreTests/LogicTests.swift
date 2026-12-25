import XCTest
@testable import NexusCore

final class LogicTests: XCTestCase {
    func capture(_ s: String) -> QuickCapture { QuickCaptureParser.parse(s, now: T.day(15, 12), calendar: T.calendar) } // Tuesday

    func testQuickCaptureDates() {
        XCTAssertEqual(capture("Finish English essay Thursday."), QuickCapture(title: "Finish English essay", due: T.allDay(17)))
        XCTAssertEqual(capture("Prepare for math test next week."), QuickCapture(title: "Prepare for math test", due: T.allDay(22)))
        XCTAssertEqual(capture("Review rocket sensor logs."), QuickCapture(title: "Review rocket sensor logs"))
        XCTAssertEqual(capture("Call mom tomorrow at 5pm").due, T.day(16, 17))
        XCTAssertEqual(capture("Submit form on dec 20").due, T.allDay(20))
        XCTAssertEqual(capture("Renew pass 1/5").due, T.allDay(5, month: 1, year: 2027))
        XCTAssertEqual(capture("Water plants in 3 days").due, T.allDay(18))
        XCTAssertEqual(capture("Standup at 9am").due, T.day(16, 9), "A time already past means tomorrow")
        XCTAssertEqual(capture("Ship it next wed").due, T.allDay(23))
    }

    func testQuickCaptureRepeats() {
        func c(_ s: String) -> (String, Date?, RecurrenceRule.Frequency?, Int?) { let r = capture(s); return (r.title, r.due, r.repeats?.frequency, r.repeats?.interval) }
        XCTAssertTrue(c("Practice piano every day at 7pm") == ("Practice piano", T.day(15, 19), .daily, 1)); XCTAssertTrue(c("Vitamins every day at 8am") == ("Vitamins", T.day(16, 8), .daily, 1), "eight is over for today")
        XCTAssertTrue(c("Trash every thursday") == ("Trash", T.allDay(17), .weekly, 1)); XCTAssertTrue(c("Club every tuesday") == ("Club", T.allDay(15), .weekly, 1), "today is one"); XCTAssertTrue(c("Club every tuesday at 9am") == ("Club", T.day(22, 9), .weekly, 1))
        XCTAssertTrue(c("Vocab every weekday") == ("Vocab", T.allDay(15), .weekdays, 1)); XCTAssertTrue(c("Water plants every 3 days") == ("Water plants", T.allDay(15), .daily, 3)); XCTAssertTrue(c("Laundry every other week friday") == ("Laundry", T.allDay(18), .weekly, 2))
        XCTAssertTrue(c("Review notes weekly") == ("Review notes", T.allDay(15), .weekly, 1)); XCTAssertNil(capture("Daily journal friday").repeats, "a journal's name"); XCTAssertNil(capture("Run every monday and friday").repeats); XCTAssertNil(capture("Read everyday use").repeats)
    }
    func testQuickCaptureKnowsCourses() {
        var d = AppData(); d.courses = ["Biology 2", "World History", "US History", "English Literature", "Studio Art"].map { Course(name: $0, colorHex: "#888888") }
        func c(_ s: String) -> String? { QuickCaptureParser.course(of: capture(s), in: d)?.name }
        XCTAssertEqual(c("bio lab friday"), "Biology 2"); XCTAssertEqual(c("Finish English essay"), "English Literature"); XCTAssertEqual(c("art project"), "Studio Art"); XCTAssertNil(c("history reading"), "two have it"); XCTAssertEqual(c("reading @world"), "World History"); XCTAssertEqual(c("poster @wor"), "World History")
        XCTAssertNil(c("Call mom")); XCTAssertNil(c("read world news")); XCTAssertNil(c("page 2")); XCTAssertEqual(capture("Poster @bio friday").title, "Poster")
        let id = QuickCaptureParser.add("bio reading every monday", to: &d, now: T.day(15, 12), calendar: T.calendar), t = d.tasks.first { $0.id == id }!; XCTAssertEqual(t.courseID, d.courses[0].id); XCTAssertEqual(t.recurrence?.frequency, .weekly); XCTAssertEqual(t.dueDate, T.allDay(21))
    }
    func testQuickCaptureLeavesOrdinaryWordsAlone() {
        XCTAssertNil(capture("I sat in the sun and may march").due)
        XCTAssertNil(capture("Read chapters 3-4").due)
        XCTAssertNil(capture("Score 13/45 review").due)
        let c = capture("Fix valve !high #Rocket-Build friday")
        XCTAssertEqual(c.title, "Fix valve")
        XCTAssertEqual(c.priority, .high)
        XCTAssertEqual(c.projectName, "Rocket Build")
        XCTAssertEqual(capture("tomorrow").title, "tomorrow")
    }

    func testRecurringTaskSpawnsOnceAndUndoes() {
        var data = AppData()
        var task = TaskItem(title: "Trash", dueDate: T.day(8))
        task.recurrence = RecurrenceRule(frequency: .weekly)
        data.tasks = [task]
        TaskActions.setCompleted(true, task: task.id, in: &data, now: T.day(16), calendar: T.calendar)
        XCTAssertEqual(data.tasks.count, 2)
        XCTAssertEqual(data.tasks[1].dueDate, T.allDay(22))
        TaskActions.setCompleted(false, task: task.id, in: &data, now: T.day(16), calendar: T.calendar)
        XCTAssertEqual(data.tasks.count, 1)
        TaskActions.setCompleted(true, task: task.id, in: &data, now: T.day(16), calendar: T.calendar)
        XCTAssertEqual(data.tasks.count, 2)
    }

    func testOverdueDistinguishesDateOnly() {
        let now = T.day(15, 12)
        XCTAssertFalse(TaskItem(title: "a", dueDate: T.allDay(15)).isOverdue(now: now, calendar: T.calendar))
        // A value saved before day anchors (local midnight) still reads right on a Mac in the zone that saved it.
        XCTAssertFalse(DueDate.isOverdue(T.day(15), hasTime: false, completed: false, now: now, calendar: T.calendar, device: T.calendar))
        XCTAssertTrue(TaskItem(title: "a", dueDate: T.day(15, 9), hasTime: true).isOverdue(now: now, calendar: T.calendar))
        XCTAssertTrue(TaskItem(title: "a", dueDate: T.allDay(14)).isOverdue(now: now, calendar: T.calendar))
    }

    func testAgendaRemovesCrossSourceCopiesAndExpandsRecurrence() {
        var data = AppData()
        data.assignments = [Assignment(title: "Essay", dueDate: T.day(18, 23), hasTime: true)]
        var club = EventItem(title: "Club", start: T.day(1, 15), end: T.day(1, 16))
        club.recurrence = RecurrenceRule(frequency: .weekly)
        data.events = [club]
        let external = [ExternalEvent(id: "1", title: "Essay", start: T.day(18, 23), end: T.day(18, 23), allDay: false),
                        ExternalEvent(id: "2", title: "Club", start: T.day(15, 15), end: T.day(15, 16), allDay: false),
                        ExternalEvent(id: "3", title: "Dentist", start: T.day(16, 8), end: T.day(16, 9), allDay: false)]
        let items = Agenda.items(data, external: external, from: T.day(14), to: T.day(21), calendar: T.calendar)
        XCTAssertEqual(items.map(\.title), ["Club", "Dentist", "Essay"])
        XCTAssertEqual(items.filter(\.isDeadline).map(\.title), ["Essay"])
    }

    func testSearchCoversAllKindsAndRanksTitles() {
        var data = AppData()
        data.tasks = [TaskItem(title: "Sensor logs")]
        var note = Note(title: "Meeting"); note.body = "check the sensor wiring"
        data.notes = [note]
        data.projects = [Project(name: "Rocket sensor")]
        XCTAssertEqual(Search.run("SENSOR", in: data).map(\.title), ["Sensor logs", "Rocket sensor", "Meeting"])
        XCTAssertEqual(Search.run("sensor wiring", in: data).map(\.title), ["Meeting"])
        XCTAssertTrue(Search.run("  ", in: data).isEmpty)
    }

    func testAttentionWarnings() {
        var data = AppData()
        XCTAssertNil(Attention.warnings(data, feedConnected: true, now: T.day(15)).feed)
        data.syncRuns = [SyncRun(date: T.day(15), source: .ical, status: .success)]
        XCTAssertNil(Attention.warnings(data, feedConnected: true, now: T.day(15, 12)).feed)
        XCTAssertNotNil(Attention.warnings(data, feedConnected: true, now: T.day(17)).feed)
        XCTAssertNil(Attention.warnings(data, feedConnected: false, now: T.day(17)).feed)
        data.syncRuns.append(SyncRun(date: T.day(15, 1), source: .ical, status: .failed, message: "HTTP 404"))
        XCTAssertEqual(Attention.warnings(data, feedConnected: true, now: T.day(15, 2)).feed, "HTTP 404")
        var essay = Assignment(title: "Essay")
        essay.conflicts = [FieldConflict(field: .dueDate, values: [:], detectedAt: T.day(15))]
        data.assignments = [essay]
        XCTAssertEqual(Attention.warnings(data, feedConnected: false).needsReview, 1)
    }

    func testNotificationPlan() {
        var data = AppData()
        data.assignments = [Assignment(title: "Essay", dueDate: T.day(18, 23), hasTime: true)]
        data.tasks = (0..<100).map { TaskItem(title: "t\($0)", dueDate: T.day(18, 23).addingTimeInterval(Double($0) * 3600), hasTime: true) }      // all at different times: together they would be one
        XCTAssertTrue(NotificationPlanner.plan(data, now: T.day(15), calendar: T.calendar).isEmpty, "Off until enabled")
        data.preferences.notificationsEnabled = true
        var plan = NotificationPlanner.plan(data, now: T.day(15), calendar: T.calendar)
        XCTAssertEqual(plan.count, 60)
        XCTAssertEqual(plan[0].date, T.day(17, 23))
        data.assignments[0].completedAt = T.day(15)
        data.preferences.notifyTasks = false
        plan = NotificationPlanner.plan(data, now: T.day(15), calendar: T.calendar)
        XCTAssertTrue(plan.isEmpty)
    }

    func record(_ id: String, _ title: String, completed: Bool = false, modified: Date = T.day(15)) -> ReminderRecord {
        ReminderRecord(id: id, listID: "L", fields: ReminderSnapshot(title: title, notes: "", dueDate: nil, hasTime: false, completed: completed), modified: modified)
    }

    func testReminderSyncDoesNotLoop() {
        var data = AppData()
        var plan = ReminderSync.merge([record("r1", "Milk")], listIDs: ["L"], into: &data, now: T.day(15))
        XCTAssertEqual(data.tasks.count, 1)
        XCTAssertEqual(plan, ReminderPlan())
        data.preferences.remindersExportListID = "L"
        plan = ReminderSync.merge([record("r1", "Milk")], listIDs: ["L"], into: &data, now: T.day(15))
        XCTAssertEqual(data.tasks.count, 1)
        XCTAssertEqual(plan, ReminderPlan(), "An imported reminder is never exported back")

        data.tasks[0].title = "Oat milk"
        data.tasks[0].modifiedAt = T.day(16)
        plan = ReminderSync.merge([record("r1", "Milk")], listIDs: ["L"], into: &data)
        XCTAssertEqual(plan.push, [data.tasks[0].id])
        XCTAssertEqual(data.tasks[0].title, "Oat milk")

        data.tasks[0].reminderSnapshot = ReminderSync.snapshot(of: data.tasks[0])
        _ = ReminderSync.merge([record("r1", "Oat milk", completed: true, modified: T.day(17))], listIDs: ["L"], into: &data)
        XCTAssertTrue(data.tasks[0].isCompleted)

        data.tasks[0].deletedAt = T.day(18)
        _ = ReminderSync.merge([record("r1", "Oat milk")], listIDs: ["L"], into: &data)
        XCTAssertEqual(data.tasks.count, 1, "A deleted task is not re-imported")
    }
}
