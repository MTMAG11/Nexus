import XCTest
@testable import NexusCore

/// A desk and a phone of one invented student, exchanging sealed files.
@MainActor final class DeviceExchangeTests: XCTestCase {
    final class Memory: SyncTransport { var files: [String: Data] = [:]; var offline = false, cut = false
        struct Offline: Error {}
        func names() async throws -> [String] { if offline { throw Offline() }; return Array(files.keys) }
        func read(_ n: String) async throws -> Data { if offline { throw Offline() }; return files[n]! }
        func write(_ n: String, _ d: Data) async throws { if offline { throw Offline() }; files[n] = cut ? Data(d.prefix(d.count / 2)) : d }
    }
    struct Device { let store: Store, home: URL }
    private let account = SyncAccount(host: "demo.schoology.com", userId: "4242"), key = PairingKey()
    private var homes: [URL] = []
    private let zone = TimeZone(identifier: "America/Los_Angeles")!
    private let today = LocalDate(year: 2026, month: 12, day: 16)

    override func tearDown() { AppPaths.home = nil; for h in homes { try? FileManager.default.removeItem(at: h) }; homes = [] }
    private func device(_ account: SyncAccount? = nil) throws -> Device {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("exchange-\(UUID().uuidString)"); homes.append(home)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        let s = try Store(url: home.appendingPathComponent("nexus.sqlite"))
        try s.mutate { $0.preferences.schoolTimeZone = "America/Los_Angeles"; $0.syncLink = SyncLink(account: account ?? self.account, now: Date()) }
        return Device(store: s, home: home)
    }
    @discardableResult private func sync(_ d: Device, _ t: Memory, _ x: DeviceExchange? = nil) async throws -> DeviceExchange.Report {
        AppPaths.home = d.home; defer { AppPaths.home = nil }
        return try await (x ?? DeviceExchange(account: account, key: key)).run(d.store, via: t, home: d.home)
    }
    private func work(_ title: String = "Lab report", due: String = "2026-12-18") -> ImportPayload {
        var i = ImportPayload.Item(title: title); i.schoologyId = "81001"; i.courseId = "7101"; i.host = account.host; i.due = due; i.grade = "18/20"; i.url = "https://demo.schoology.com/assignment/81001"
        return ImportPayload(format: ImportPayload.formatName, formatVersion: 1, courses: [.init(id: "7101", name: "Biology 2")], assignments: [i], account: account)
    }
    private func grades(_ letter: String, at: Double) -> GradeSnapshot { GradeSnapshot(v: 1, at: at, courses: ["7101": CourseGrade(period: "S1", letter: letter, pct: 91, at: at, src: "schoology", series: [], changes: [])], account: account) }
    private func held(_ d: Device) -> GradeSnapshot? { GradeShare.read(in: d.home.appendingPathComponent("Grades")) }

    func testEverythingArrivesOnceAndRepeatingChangesNothing() async throws {
        let desk = try device(), phone = try device(), t = Memory()
        try desk.store.mutate { d in ExtensionImport.apply(self.work(), to: &d) }
        try desk.store.mutate { d in
            d.assignments[0].completedAt = Date(); d.courses[0].nickname = "Bio"; d.courses[0].colorHex = "#123456"
            var t = TaskItem(title: "Print slip", dueDate: DueDate.dateOnly(self.today)); t.courseID = d.courses[0].id; t.priority = .high; d.tasks.append(t)
            var e = EventItem(title: "Club", start: Date(), end: Date()); e.recurrence = RecurrenceRule(frequency: .weekly)
            e.wall = EventWall(start: WallTime(self.today, minute: 960), end: WallTime(self.today, minute: 1020)); d.events.append(e)
            var l = LookState(); l.theme = "nexus-dark"; d.preferences.look = l
        }
        try await sync(desk, t); let first = try await sync(phone, t)
        XCTAssertEqual(first.devices, 1); XCTAssertTrue(first.changed)
        let p = phone.store.data
        XCTAssertEqual(p.assignments.map(\.title), ["Lab report"]); XCTAssertTrue(p.assignments[0].isCompleted); XCTAssertNil(p.assignments[0].school?.grade, "a score needs consent")
        XCTAssertEqual(p.courses.map(\.nickname), ["Bio"]); XCTAssertEqual(p.courses[0].colorHex, "#123456")
        XCTAssertEqual(p.tasks.map(\.title), ["Print slip"]); XCTAssertEqual(p.tasks[0].courseID, p.courses[0].id); XCTAssertEqual(p.tasks[0].priority, .high)
        XCTAssertEqual(p.tasks[0].id, desk.store.data.tasks[0].id); XCTAssertEqual(p.events[0].wall, desk.store.data.events[0].wall); XCTAssertEqual(p.preferences.look?.theme, "nexus-dark")
        for _ in 0..<3 { let a = try await sync(phone, t), b = try await sync(desk, t); XCTAssertFalse(a.changed); XCTAssertFalse(b.changed); XCTAssertEqual(a.damaged + b.damaged, 0) }
        XCTAssertEqual(phone.store.data.assignments.count, 1); XCTAssertEqual(desk.store.data.tasks.count, 1); XCTAssertEqual(desk.store.data.events.count, 1)
    }

    func testBothEditedOfflineTheNewerEditOfEachFieldWins() async throws {
        let desk = try device(), phone = try device(), t = Memory()
        try desk.store.mutate { $0.tasks = [TaskItem(title: "Essay", dueDate: DueDate.dateOnly(self.today))] }
        try await sync(desk, t); try await sync(phone, t)
        t.offline = true
        do { try await sync(phone, t); XCTFail("offline must be said") } catch {}
        try phone.store.mutate { $0.tasks[0].title = "Essay draft" }
        try await Task.sleep(for: .milliseconds(5))
        try desk.store.mutate { $0.tasks[0].priority = .high; $0.tasks[0].title = "Essay, final" }
        t.offline = false
        try await sync(phone, t); try await sync(desk, t); try await sync(phone, t)
        for d in [desk, phone] { XCTAssertEqual(d.store.data.tasks[0].title, "Essay, final"); XCTAssertEqual(d.store.data.tasks[0].priority, .high) }
    }

    func testRepeatingTaskFinishedOnBothMakesOneNext() async throws {
        let desk = try device(), phone = try device(), t = Memory()
        try desk.store.mutate { d in var x = TaskItem(title: "Water plants", dueDate: DueDate.dateOnly(self.today)); x.recurrence = RecurrenceRule(frequency: .daily); d.tasks = [x] }
        try await sync(desk, t); try await sync(phone, t)
        for d in [desk, phone] { try d.store.mutate { TaskActions.setCompleted(true, task: $0.tasks[0].id, in: &$0) } }
        try await sync(phone, t); try await sync(desk, t); try await sync(phone, t)
        for d in [desk, phone] { XCTAssertEqual(d.store.data.tasks.filter { $0.deletedAt == nil }.count, 2) }
        // Undone on one: the next one goes on both.
        try phone.store.mutate { TaskActions.setCompleted(false, task: $0.tasks.first { $0.isCompleted }!.id, in: &$0) }
        try await sync(phone, t); try await sync(desk, t)
        XCTAssertEqual(desk.store.data.tasks.filter { $0.deletedAt == nil }.map(\.isCompleted), [false])
    }

    func testDeletedThingsAndRepeatsStayDeleted() async throws {
        let desk = try device(), phone = try device(), t = Memory(), at = WallTime(today.adding(days: 7), minute: 960)
        try desk.store.mutate { d in
            var e = EventItem(title: "Club", start: Date(), end: Date()); e.recurrence = RecurrenceRule(frequency: .weekly)
            e.wall = EventWall(start: WallTime(self.today, minute: 960), end: WallTime(self.today, minute: 1020)); d.events = [e]; d.tasks = [TaskItem(title: "Old")]
        }
        try await sync(desk, t); let old = t.files; try await sync(phone, t)
        try phone.store.mutate { EventSeries.delete($0.events[0].id, occurrence: at, scope: .this, in: &$0); $0.tasks[0].deletedAt = Date() }
        try await sync(phone, t); try await sync(desk, t)
        XCTAssertEqual(desk.store.data.events[0].wall?.skipped, [at]); XCTAssertNotNil(desk.store.data.tasks[0].deletedAt)
        // The folder service brings back an old copy.
        for (k, v) in old { t.files[k] = v }
        try await sync(phone, t); try await sync(desk, t)
        for d in [desk, phone] { XCTAssertEqual(d.store.data.events[0].wall?.skipped, [at]); XCTAssertTrue(d.store.data.tasks.allSatisfy { $0.deletedAt != nil }) }
    }

    func testInterruptedOtherAccountAndWrongKeyChangeNothing() async throws {
        let desk = try device(), phone = try device(), t = Memory()
        try desk.store.mutate { $0.tasks = [TaskItem(title: "Private")] }
        t.cut = true; try await sync(desk, t); t.cut = false
        var r = try await sync(phone, t); XCTAssertEqual([r.devices, r.damaged, r.foreign], [0, 1, 0]); XCTAssertTrue(phone.store.data.tasks.isEmpty)
        try await sync(desk, t); let wrongKey = DeviceExchange(account: account, key: PairingKey()), third = try device()
        r = try await sync(third, t, wrongKey); XCTAssertEqual([r.devices, r.damaged, r.foreign], [0, 0, 2])
        let other = SyncAccount(host: "demo.schoology.com", userId: "9999"), stranger = try device(other)
        r = try await sync(stranger, t, DeviceExchange(account: other, key: key)); XCTAssertEqual(r.devices, 0); XCTAssertTrue(stranger.store.data.tasks.isEmpty)
        do { try await sync(stranger, t); XCTFail("a store of another account is refused") } catch {}
        r = try await sync(phone, t); XCTAssertEqual(r.devices, 1); XCTAssertEqual(phone.store.data.tasks.map(\.title), ["Private"])
    }

    func testGradesNeedConsentAndWithdrawalErasesThem() async throws {
        let desk = try device(), phone = try device(), t = Memory(), now = Date().timeIntervalSince1970 * 1000
        XCTAssertTrue(GradeShare.write(grades("A", at: now), to: desk.home.appendingPathComponent("Grades")))
        try await sync(desk, t); try await sync(phone, t); XCTAssertNil(held(phone), "not shared yet")
        try DeviceExchange.shareGrades(true, home: desk.home); try await sync(desk, t); let shared = t.files; try await sync(phone, t)
        XCTAssertEqual(held(phone)?.courses["7101"]?.letter, "A")
        try DeviceExchange.shareGrades(false, home: desk.home, now: Date().addingTimeInterval(1)); try await sync(desk, t); try await sync(phone, t)
        XCTAssertNil(held(phone), "withdrawn"); XCTAssertNotNil(held(desk), "the device that read them keeps them")
        for (k, v) in shared { t.files[k] = v }
        try await sync(phone, t); XCTAssertNil(held(phone), "an old copy does not bring them back")
    }

    func testAnOlderReadingOfSchoologyNeverUndoesANewerOne() async throws {
        let desk = try device(), phone = try device(), t = Memory()
        try desk.store.mutate { d in ExtensionImport.apply(self.work(due: "2026-12-18"), to: &d, now: Date().addingTimeInterval(-3600)) }
        try phone.store.mutate { d in ExtensionImport.apply(self.work(due: "2026-12-21"), to: &d, now: Date()) }
        try await sync(desk, t); try await sync(phone, t); try await sync(desk, t)
        for d in [desk, phone] { XCTAssertEqual(DueDate.day(d.store.data.assignments[0].dueDate!, hasTime: false, calendar: .current).description, "2026-12-21") }
    }

    func testPicturesAreCheckedAndCarriedOnce() async throws {
        let desk = try device(), phone = try device(), t = Memory()
        let picture = "data:image/png;base64," + (Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) + Data(repeating: 7, count: 60)).base64EncodedString(), id = AssetStore.id(of: picture)
        AppPaths.home = desk.home; XCTAssertEqual(AssetStore.store(picture), .stored)
        try desk.store.mutate { d in ExtensionImport.apply(self.work(), to: &d) }
        try desk.store.mutate { $0.courses[0].cover = "asset:" + id }
        try await sync(desk, t); let r = try await sync(phone, t)
        XCTAssertEqual(r.pictures, 1); AppPaths.home = phone.home; XCTAssertEqual(AssetStore.read(id), picture)
        XCTAssertEqual(phone.store.data.courses[0].cover, "asset:" + id)
        let again = try await sync(phone, t); XCTAssertEqual(again.pictures, 0)
    }

    func testPairingCode() {
        XCTAssertEqual(PairingKey(text: key.text), key); XCTAssertEqual(PairingKey(text: " " + key.text.lowercased().replacingOccurrences(of: "-", with: " ")), key)
        var typed = Array(key.text); typed[3] = typed[3] == "A" ? "B" : "A"; XCTAssertNil(PairingKey(text: String(typed))); XCTAssertNil(PairingKey(text: "ABCD"))
    }

    func testTasksNeverReachTheExtension() throws {
        XCTAssertNil(CalendarSync.kind(of: TaskSync.key(UUID()))); XCTAssertNil(LookSync.kind(of: TaskSync.key(UUID())))
        XCTAssertFalse(TaskSync.isValid(WireValue(key: "tk:nonsense", field: "title", value: .string("x"), at: Stamp(ms: 1, by: "a"))))
        XCTAssertFalse(TaskSync.isValid(WireValue(key: TaskSync.key(UUID()), field: "due", value: .string("tomorrow"), at: Stamp(ms: 1, by: "a"))))
    }
}
