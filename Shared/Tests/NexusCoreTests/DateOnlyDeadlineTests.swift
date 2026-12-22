import XCTest
@testable import NexusCore

/// A deadline with no time is one calendar date: the same date wherever the Mac is, however it was entered. Everything here goes
/// through the functions the app uses (the editor's picker values, quick capture, the importers, grouping, workload, the agenda,
/// notifications, Reminders and backups). The "Mac" zone is passed in, so the results do not depend on where the tests run.
final class DateOnlyDeadlineTests: XCTestCase {
    private func cal(_ zone: String) -> Calendar {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: zone)!; return c
    }
    private func at(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }
    private let christmas = LocalDate(year: 2026, month: 12, day: 25)
    private var india: Calendar { cal("Asia/Kolkata") }
    private var seattle: Calendar { cal("America/Los_Angeles") }
    private var auckland: Calendar { cal("Pacific/Auckland") }       // UTC+13 in December: noon UTC is already the next morning
    private var everywhere: [Calendar] {
        ["Pacific/Pago_Pago", "America/Los_Angeles", "UTC", "Asia/Kolkata", "Pacific/Auckland", "Pacific/Kiritimati"].map(cal)
    }

    private func shown(_ due: Date, on mac: Calendar) -> LocalDate {
        LocalDate(DueDate.pickerDate(due, device: mac), zone: mac.timeZone)
    }

    func testCreatedInIndiaReopensAsTheSameDateInSeattle() {
        // The editor: a new due date, then the 25th chosen in the picker.
        let new = DueDate.dateOnly(picked: at("2026-12-01T03:00:00Z"), device: india)
        let picked = christmas.instant(minute: 0, in: india.timeZone)
        let stored = DueDate.repicked(new, picked: picked, device: india)
        XCTAssertEqual(stored, at("2026-12-25T12:00:00Z"), "the same day anchor imports use")
        for mac in everywhere {
            XCTAssertEqual(shown(stored, on: mac), christmas, mac.timeZone.identifier)
            XCTAssertEqual(DueDate.day(stored, hasTime: false, calendar: seattle, device: mac), christmas, mac.timeZone.identifier)
        }
    }

    func testQuickCaptureStoresTheDateItNamed() {
        for mac in everywhere {
            var data = AppData()
            QuickCaptureParser.add("Essay dec 25", to: &data, now: at("2026-12-20T12:00:00Z"), calendar: mac)
            XCTAssertEqual(data.tasks.first?.dueDate, at("2026-12-25T12:00:00Z"), mac.timeZone.identifier)
            XCTAssertEqual(data.tasks.first?.hasTime, false)
        }
    }

    func testImportedDeadlineStaysOnItsDayInAuckland() throws {
        let due = try XCTUnwrap(SchoolTime.parse("2026-12-25", zone: seattle.timeZone)).due
        XCTAssertEqual(shown(due.date, on: auckland), christmas)
        var a = Assignment(title: "Lab", dueDate: due.date); a.hasTime = due.hasTime
        var data = AppData(); data.assignments = [a]

        XCTAssertEqual(DueDate.start(due.date, hasTime: false, calendar: auckland, device: auckland), at("2026-12-24T11:00:00Z"))  // 00:00 on the 25th
        XCTAssertEqual(Workload.deadline(due.date, hasTime: false, calendar: auckland), at("2026-12-25T11:00:00Z"))              // the end of the 25th
        let items = Agenda.items(data, from: at("2026-12-24T11:00:00Z"), to: at("2026-12-25T11:00:00Z"), calendar: auckland)
        XCTAssertEqual(items.count, 1, "on the 25th in the agenda")
        data.preferences.notificationsEnabled = true
        data.preferences.notifyAssignments = true
        let alerts = NotificationPlanner.plan(data, now: at("2026-12-20T00:00:00Z"), calendar: auckland)
        let dueToday = try XCTUnwrap(alerts.first { $0.id.hasSuffix("-day") })
        XCTAssertEqual(LocalDate(dueToday.date, zone: auckland.timeZone), christmas)
    }

    func testEditingWithoutChangingTheDateKeepsTheStoredValue() {
        // An anchored value and one saved before anchors (local midnight). Neither is rewritten by opening and saving it.
        let anchored = DueDate.dateOnly(christmas)
        let older = christmas.instant(minute: 0, in: seattle.timeZone)
        for value in [anchored, older] {
            XCTAssertEqual(DueDate.repicked(value, picked: DueDate.pickerDate(value, device: seattle), device: seattle), value)
        }
        XCTAssertEqual(shown(older, on: seattle), christmas, "an older value still reads on the Mac it was saved on")
        // A different date is a real edit and is stored the current way.
        let next = christmas.adding(days: 1).instant(minute: 12 * 60, in: seattle.timeZone)
        XCTAssertEqual(DueDate.repicked(older, picked: next, device: seattle), DueDate.dateOnly(christmas.adding(days: 1)))
    }

    func testAddingAndRemovingATimeKeepsTheDay() {
        let school = seattle
        for mac in everywhere {
            let timed = DueDate.setting(hasTime: true, on: DueDate.dateOnly(christmas), hadTime: false, school: school, device: mac)
            XCTAssertEqual(timed, at("2026-12-26T01:00:00Z"), "5 PM on the school's clock")
            XCTAssertEqual(DueDate.setting(hasTime: false, on: timed, hadTime: true, school: school, device: mac), DueDate.dateOnly(christmas),
                           mac.timeZone.identifier)
        }
    }

    func testSchoolMidnight() {
        let lastMinute = at("2026-12-26T07:59:00Z"), midnight = at("2026-12-26T08:00:00Z")     // 23:59 and 00:00 in Seattle
        XCTAssertEqual(DueDate.setting(hasTime: false, on: lastMinute, hadTime: true, school: seattle, device: auckland), DueDate.dateOnly(christmas))
        XCTAssertEqual(DueDate.setting(hasTime: false, on: midnight, hadTime: true, school: seattle, device: auckland),
                       DueDate.dateOnly(christmas.adding(days: 1)))
        // A date is due all of that school day and overdue from the next one.
        let due = DueDate.dateOnly(christmas)
        for mac in everywhere {
            XCTAssertFalse(DueDate.isOverdue(due, hasTime: false, completed: false, now: lastMinute, calendar: seattle, device: mac))
            XCTAssertTrue(DueDate.isOverdue(due, hasTime: false, completed: false, now: midnight, calendar: seattle, device: mac))
        }
        var a = Assignment(title: "Lab", dueDate: due); a.hasTime = false
        func group(_ now: Date) -> [AssignmentGroup.Kind] {
            AssignmentGroup.make([a], filter: .open, now: now, calendar: seattle).map(\.kind)
        }
        XCTAssertEqual(group(lastMinute), [.today])
        XCTAssertEqual(group(at("2026-12-25T07:59:00Z")), [.tomorrow])
    }

    func testReschedulingAndRepeatingStoreDates() {
        var task = TaskItem(title: "Trash", dueDate: DueDate.dateOnly(christmas))
        task.recurrence = RecurrenceRule(frequency: .weekly)
        var data = AppData(); data.tasks = [task]
        TaskActions.setCompleted(true, task: task.id, in: &data, now: at("2026-12-25T12:00:00Z"), calendar: auckland)
        XCTAssertEqual(data.tasks.last?.dueDate, DueDate.dateOnly(christmas.adding(days: 7)))
        TaskActions.reschedule(task.id, to: christmas.instant(minute: 0, in: auckland.timeZone), in: &data, calendar: auckland)
        XCTAssertEqual(data.tasks.first?.dueDate, DueDate.dateOnly(christmas))
    }

    func testRemindersDoNotRewriteAnOlderDate() {
        let older = christmas.instant(minute: 0, in: seattle.timeZone)
        var task = TaskItem(title: "Slip", dueDate: older)
        task.reminderID = "r1"; task.reminderSnapshot = ReminderSync.snapshot(of: task)
        var data = AppData(); data.tasks = [task]
        // Reading Reminders gives the same date as an anchor.
        var fields = ReminderSync.snapshot(of: task); fields.dueDate = DueDate.dateOnly(christmas)
        let remote = ReminderRecord(id: "r1", listID: "l", fields: fields, modified: task.modifiedAt.addingTimeInterval(60))
        let plan = ReminderSync.merge([remote], listIDs: ["l"], into: &data, calendar: seattle)
        XCTAssertEqual(data.tasks.first?.dueDate, older)
        XCTAssertTrue(plan.push.isEmpty)
    }

    func testReminderDateIsTheOneWrittenWhateverZoneItCarries() {
        for remote in everywhere {
            for mac in everywhere {
                // With the zone on the components, on their calendar, and both.
                var gregorian = Calendar(identifier: .gregorian); gregorian.timeZone = remote.timeZone
                for c in [DateComponents(timeZone: remote.timeZone, year: 2026, month: 12, day: 25),
                          DateComponents(calendar: gregorian, year: 2026, month: 12, day: 25),
                          DateComponents(calendar: mac, timeZone: remote.timeZone, year: 2026, month: 12, day: 25)] {
                    let due = ReminderSync.due(c)
                    XCTAssertEqual(due.date, DueDate.dateOnly(christmas), "\(remote.timeZone.identifier) on \(mac.timeZone.identifier)")
                    XCTAssertFalse(due.hasTime)
                }
                let written = ReminderSync.components(DueDate.dateOnly(christmas), hasTime: false, calendar: mac)
                XCTAssertEqual([written.year, written.month, written.day, written.hour], [2026, 12, 25, nil])
                XCTAssertNil(written.timeZone)
            }
        }
        var buddhist = Calendar(identifier: .buddhist); buddhist.timeZone = auckland.timeZone
        XCTAssertEqual(ReminderSync.due(DateComponents(calendar: buddhist, year: 2569, month: 12, day: 25)).date, DueDate.dateOnly(christmas))
        // A time is a moment in the zone it names.
        let timed = ReminderSync.due(DateComponents(timeZone: india.timeZone, year: 2026, month: 12, day: 25, hour: 9, minute: 30))
        XCTAssertEqual(timed.date, at("2026-12-25T04:00:00Z"))
        XCTAssertTrue(timed.hasTime)
    }

    func testBackupKeepsBothKindsOfValueExactly() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = try Store(url: dir.appendingPathComponent("db.sqlite"))
        let older = christmas.instant(minute: 0, in: india.timeZone), anchored = DueDate.dateOnly(christmas)
        try store.mutate { $0.tasks = [TaskItem(title: "older", dueDate: older), TaskItem(title: "new", dueDate: anchored)] }
        let file = dir.appendingPathComponent("b.nexusbackup")
        try Backup.export(store, to: file)
        try store.mutate { $0.tasks = [] }
        _ = try Backup.restore(file, into: store, safetyDirectory: dir.appendingPathComponent("safety"))
        XCTAssertEqual(store.data.tasks.map(\.dueDate), [older, anchored])
    }
}
