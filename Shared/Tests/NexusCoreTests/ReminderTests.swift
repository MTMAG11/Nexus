import XCTest
@testable import NexusCore

/// Quiet hours, saying several things once, and one device reminding instead of two.
final class ReminderTests: XCTestCase {
    private let la = TimeZone(identifier: "America/Los_Angeles")!
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = la; return c }
    private func at(_ s: String, _ m: Int) -> Date { LocalDate(s)!.instant(minute: m, in: la) }
    private func data(_ due: [(String, Date, Bool)]) -> AppData {
        var d = AppData(); d.preferences.schoolTimeZone = la.identifier; d.preferences.notificationsEnabled = true; d.assignments = due.map { var a = Assignment(title: $0.0); a.dueDate = $0.1; a.hasTime = $0.2; return a }; return d }
    private func plan(_ d: AppData, _ now: Date, without: Set<PlannedNotification.Kind> = []) -> [PlannedNotification] { NotificationPlanner.plan(d, now: now, calendar: cal, without: without, here: cal) }

    func testFourThingsDueAtMidnightAreOneAlert() {
        let d = data([("Essay", at("2026-10-07", 1439), true), ("Lab", at("2026-10-07", 1439), true), ("Quiz", at("2026-10-07", 1439), true), ("Map", at("2026-10-08", 600), true)]), p = plan(d, at("2026-10-05", 600))
        XCTAssertEqual(p.map(\.title), ["3 due soon", "Assignment due soon"]); XCTAssertEqual(Set(p[0].body.split(separator: ", ").map(String.init)), ["Essay", "Lab", "Quiz"]); XCTAssertEqual(p[0].link, .tasks); XCTAssertEqual(p[1].link, .assignment(d.assignments[3].id))
    }
    func testQuietHoursMoveWhatCanWaitAndNeverPastTheDeadline() {
        var d = data([("Essay", at("2026-10-07", 1410), true), ("Early", at("2026-10-07", 390), true)]); d.preferences.quietFrom = 22 * 60; d.preferences.quietUntil = 7 * 60
        var p = plan(d, at("2026-10-05", 600))                                                          // a day before 23:30, and a day before 6:30
        XCTAssertEqual(p.map(\.date), [at("2026-10-06", 420), at("2026-10-07", 420)], "each waits for seven, still before it is due")
        d.preferences.leadHours = 2; p = plan(d, at("2026-10-05", 600)); XCTAssertEqual(p.first { $0.body.contains("Early") }?.date, at("2026-10-06", 1320), "seven would be after it: the evening before"); XCTAssertEqual(p.first { $0.body.contains("Essay") }?.date, at("2026-10-07", 1290))
        XCTAssertTrue(p.allSatisfy { !$0.silent })
        var t = TaskItem(title: "Bins"); t.dueDate = at("2026-10-06", 1380); t.hasTime = true; d.tasks = [t]; let bins = plan(d, at("2026-10-05", 600)).first { $0.kind == .tasks }; XCTAssertEqual(bins?.date, t.dueDate); XCTAssertEqual(bins?.silent, true)
        d.preferences.quietUntil = d.preferences.quietFrom; XCTAssertEqual(plan(d, at("2026-10-05", 600)).filter(\.silent).count, 0, "from ten to ten is no quiet time")
    }
    /// Two pieces of work may have the same name; one piece with two warnings in the same minute is one.
    func testTwoOfTheSameNameAreTwo() {
        var d = data([("Homework", at("2026-10-07", 1439), true), ("Homework", at("2026-10-07", 1439), true)]); XCTAssertEqual(plan(d, at("2026-10-05", 600)).map(\.title), ["2 due soon"])
        d = data([("Essay", at("2026-10-07", 390), true)]); d.preferences.quietFrom = 22 * 60; d.preferences.quietUntil = 7 * 60; d.preferences.leadHours = 2; d.preferences.secondLeadHours = 1; XCTAssertEqual(plan(d, at("2026-10-05", 600)).map(\.title), ["Assignment due soon"])
    }
    /// "In an hour" ends with the work it was about, and with reminders being switched off.
    func testAskedForAgainOnlyWhileItIsToBeDone() {
        var d = data([("Essay", at("2026-10-07", 1439), true)]); let t = TaskItem(title: "Mine"); d.tasks = [t]; let a = DeepLink.assignment(d.assignments[0].id), b = DeepLink.task(t.id)
        XCTAssertTrue(NotificationPlanner.isWanted(a, in: d)); XCTAssertTrue(NotificationPlanner.isWanted(b, in: d)); XCTAssertTrue(NotificationPlanner.isWanted(.today, in: d)); XCTAssertTrue(NotificationPlanner.isWanted(nil, in: d))
        d.tasks[0].completedAt = Date(); d.assignments[0].deletedAt = Date(); XCTAssertFalse(NotificationPlanner.isWanted(a, in: d)); XCTAssertFalse(NotificationPlanner.isWanted(b, in: d))
        XCTAssertFalse(NotificationPlanner.isWanted(.assignment(UUID()), in: d), "another account's, or gone"); d.preferences.notificationsEnabled = false; XCTAssertFalse(NotificationPlanner.isWanted(.today, in: d))
        XCTAssertEqual(NotificationPlanner.later(NotificationPlanner.later("x")), "later-x")
    }
    func testASecondWarning() {
        var d = data([("Essay", at("2026-10-07", 1439), true)]); d.preferences.secondLeadHours = 2
        XCTAssertEqual(plan(d, at("2026-10-05", 600)).map(\.date), [at("2026-10-06", 1439), at("2026-10-07", 1319)]); d.preferences.secondLeadHours = 24; XCTAssertEqual(plan(d, at("2026-10-05", 600)).count, 1)
    }
    func testOneDeviceRemindsNotTwo() throws {
        var d = data([("Essay", at("2026-10-07", 1439), true)]); var t = TaskItem(title: "Mine"); t.dueDate = at("2026-10-07", 900); t.hasTime = true; d.tasks = [t]; d.syncLink = SyncLink(account: SyncAccount(host: "school.example", userId: "7"), now: Date())
        let now = at("2026-10-05", 600); DeviceSync.announce([.work], in: &d, replica: "phone-1234abcd", now: now); XCTAssertEqual(DeviceSync.given(byPhoneIn: d, now: now), [.work]); XCTAssertTrue(DeviceSync.isValid(d.sharedValues[0].wire))
        XCTAssertEqual(plan(d, now, without: DeviceSync.given(byPhoneIn: d, now: now)).map(\.kind), [.tasks], "only what the phone gives is left out")
        let first = d.sharedValues; DeviceSync.announce([.work], in: &d, replica: "phone-1234abcd", now: now.addingTimeInterval(3600)); XCTAssertEqual(d.sharedValues, first, "not said twice in an hour")
        DeviceSync.announce([.work], in: &d, replica: "phone-1234abcd", now: now.addingTimeInterval(90_000)); XCTAssertNotEqual(d.sharedValues, first)
        XCTAssertTrue(DeviceSync.given(byPhoneIn: d, now: now.addingTimeInterval(5 * 86400)).isEmpty, "a phone that is gone silences nobody"); DeviceSync.announce([], in: &d, replica: "phone-1234abcd", now: now.addingTimeInterval(91_000)); XCTAssertTrue(DeviceSync.given(byPhoneIn: d, now: now.addingTimeInterval(91_000)).isEmpty)
        DeviceSync.announce([.work], in: &d, replica: "desk-1234abcd", now: now); XCTAssertTrue(DeviceSync.given(byPhoneIn: d, now: now).isEmpty); XCTAssertTrue(SharedSync.isBetweenDevices("al:phone-1234abcd"))
    }
}

/// Work sessions between the student's devices.
extension DeviceExchangeTests {
    func testWorkSessionsTravelAndFindTheSameWork() async throws {
        let t = Memory(), phone = try device(), desk = try device()
        for d in [phone, desk] { try d.store.mutate { ExtensionImport.apply(self.work(), to: &$0) } }
        let a = phone.store.data.assignments[0], start = Date(timeIntervalSince1970: 1_790_000_000.123); XCTAssertNotEqual(a.id, desk.store.data.assignments[0].id)
        try phone.store.mutate { FocusTimer.on(.assignment(a.id), in: $0, minutes: 25, now: start).record(in: &$0, now: start.addingTimeInterval(1500)); $0.workSessions.append(WorkSession(start: start, end: start.addingTimeInterval(3600))) }
        for _ in 0..<2 { try await sync(phone, t); try await sync(desk, t) }
        XCTAssertEqual(desk.store.data.workSessions.count, 2); let s = try XCTUnwrap(desk.store.data.workSessions.first { $0.actualMinutes == 25 }); XCTAssertEqual(s.assignmentID, desk.store.data.assignments[0].id); XCTAssertTrue(s.isCompleted)
        let before = phone.store.data.workSessions; try await sync(phone, t); XCTAssertEqual(phone.store.data.workSessions, before, "nothing it had is touched")
        try desk.store.mutate { let i = $0.workSessions.firstIndex { $0.actualMinutes == nil }!; $0.workSessions[i].deletedAt = Date() }
        for _ in 0..<2 { try await sync(desk, t); try await sync(phone, t) }
        XCTAssertEqual(phone.store.data.workSessions.filter { $0.deletedAt == nil }.map(\.actualMinutes), [25])
    }
    func testASessionForWorkThatIsNotHereYetFindsItLater() async throws {
        let t = Memory(), phone = try device(), desk = try device(); try phone.store.mutate { ExtensionImport.apply(self.work(), to: &$0) }
        let a = phone.store.data.assignments[0]; try phone.store.mutate { var s = WorkSession(start: Date(), end: Date().addingTimeInterval(1800)); s.assignmentID = a.id; $0.workSessions = [s] }
        for _ in 0..<2 { try await sync(phone, t); try await sync(desk, t) }; XCTAssertEqual(desk.store.data.workSessions.count, 1)
        try desk.store.mutate { ExtensionImport.apply(self.work(), to: &$0) }; try await sync(desk, t); XCTAssertEqual(desk.store.data.workSessions[0].assignmentID, desk.store.data.assignments.first?.id); XCTAssertNotNil(desk.store.data.workSessions[0].assignmentID)
        try await sync(desk, t); try await sync(phone, t); XCTAssertEqual(phone.store.data.workSessions[0].assignmentID, a.id)
    }
}
