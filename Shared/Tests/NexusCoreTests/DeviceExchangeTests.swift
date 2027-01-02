import XCTest
@testable import NexusCore

/// A desk and a phone of one invented student, exchanging sealed files.
@CoreActor final class DeviceExchangeTests: XCTestCase {
    final class Memory: SyncTransport { var files: [String: Data] = [:]; var offline = false, cut = false
        /// Something the person does while a file is on its way.
        var during: ((String) async throws -> Void)?
        struct Offline: Error {}
        func names() async throws -> [String] { if offline { throw Offline() }; return Array(files.keys) }
        func read(_ n: String) async throws -> Data { try await during?("read " + n); if offline { throw Offline() }; guard let d = files[n] else { throw Offline() }; return d }
        func write(_ n: String, _ d: Data) async throws { try await during?("write " + n); if offline { throw Offline() }; files[n] = cut ? Data(d.prefix(d.count / 2)) : d }
        func remove(_ n: String) async throws { try await during?("remove " + n); if offline { throw Offline() }; files[n] = nil }
    }
    struct Device { let store: Store, home: URL }
    /// For other tests that need its devices. Off Apple's systems a test case is made with a name.
    nonisolated static func kit() -> DeviceExchangeTests {
        #if canImport(ObjectiveC)
        MainActor.assumeIsolated { DeviceExchangeTests() }
        #else
        DeviceExchangeTests(name: "kit", testClosure: { _ in })
        #endif
    }
    private let account = SyncAccount(host: "demo.schoology.com", userId: "4242"), key = PairingKey()
    nonisolated(unsafe) private var homes: [URL] = []
    private let zone = TimeZone(identifier: "America/Los_Angeles")!
    private let today = LocalDate(year: 2026, month: 12, day: 16)

    override func tearDown() { AppPaths.home = nil; for h in homes { try? FileManager.default.removeItem(at: h) }; homes = [] }
    func device(_ account: SyncAccount? = nil) throws -> Device {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("exchange-\(UUID().uuidString)"); homes.append(home)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        let s = try Store(url: home.appendingPathComponent("nexus.sqlite"))
        try s.mutate { $0.preferences.schoolTimeZone = "America/Los_Angeles"; $0.syncLink = SyncLink(account: account ?? self.account, now: Date()) }
        return Device(store: s, home: home)
    }
    @discardableResult func sync(_ d: Device, _ t: Memory, _ x: DeviceExchange? = nil) async throws -> DeviceExchange.Report {
        AppPaths.home = d.home; defer { AppPaths.home = nil }
        return try await (x ?? DeviceExchange(account: account, key: key)).run(d.store, via: t, home: d.home)
    }
    func work(_ title: String = "Lab report", due: String = "2026-12-18") -> ImportPayload {
        var i = ImportPayload.Item(title: title); i.schoologyId = "81001"; i.courseId = "7101"; i.host = account.host; i.due = due; i.grade = "18/20"; i.url = "https://demo.schoology.com/assignment/81001"
        return ImportPayload(format: ImportPayload.formatName, formatVersion: 1, courses: [.init(id: "7101", name: "Biology 2")], assignments: [i], account: account)
    }
    private func grades(_ letter: String, at: Double) -> GradeSnapshot { GradeSnapshot(v: 1, at: at, courses: ["7101": CourseGrade(period: "S1", letter: letter, pct: 91, at: at, src: "schoology", series: [], changes: [])], account: account) }
    /// What a screen would show: this device's own and what others gave it.
    private func seen(_ d: Device) -> GradeSnapshot? { DeviceExchange.grades(home: d.home, account: account) }
    private func held(_ d: Device) -> GradeSnapshot? { GradeShare.read(in: d.home.appendingPathComponent("Grades")) }

    /// A desk whose clock ran a day ahead sends its reading, and is put right: what it reads next arrives now, not tomorrow.
    func testAClockThatWasAheadIsHeardAgain() async throws {
        let desk = try device(), phone = try device(), t = Memory(), now = Date()
        try desk.store.mutate { ExtensionImport.apply(self.work(), to: &$0, now: now.addingTimeInterval(86_400)) }; try await sync(desk, t); try await sync(phone, t); XCTAssertEqual(phone.store.data.assignments.map(\.title), ["Lab report"])
        try desk.store.mutate { d in d.syncRuns.removeAll(); ExtensionImport.apply(self.work("Lab report, part two"), to: &d, now: now.addingTimeInterval(60)) }; try await sync(desk, t)
        try await sync(phone, t); XCTAssertEqual(phone.store.data.assignments.map(\.title), ["Lab report, part two"]); let r = try await sync(phone, t); XCTAssertFalse(r.changed, "and once")
    }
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

    /// Losing the place, in whatever way, never costs a device what it has: emptied, garbage, cut in half, swapped, old copies, files of nobody, unreachable. Afterwards they share again.
    func testNothingThatHappensToTheSharedPlaceCostsADeviceItsWork() async throws {
        final class Away: SyncTransport { func names() async throws -> [String] { throw DriveTrouble.away }; func read(_ n: String) async throws -> Data { throw DriveTrouble.away }; func write(_ n: String, _ d: Data) async throws { throw DriveTrouble.away }; func remove(_ n: String) async throws { throw DriveTrouble.away } }
        let desk = try device(), phone = try device(), t = Memory()
        try desk.store.mutate { d in ExtensionImport.apply(self.work(), to: &d); d.tasks = [TaskItem(title: "From the desk")]; var n = Note(title: "Kept"); n.body = "Every word"; d.notes = [n]; d.events = [EventItem(title: "Concert", start: Date(timeIntervalSince1970: 1_798_000_000), end: Date(timeIntervalSince1970: 1_798_003_600))] }
        try await sync(desk, t); try await sync(phone, t); let old = t.files; try phone.store.mutate { $0.tasks.append(TaskItem(title: "From the phone")) }; try await sync(phone, t); try await sync(desk, t); try await sync(phone, t)
        func kept(_ d: Device) -> [[String]] { let x = d.store.data; return [x.tasks.filter { $0.deletedAt == nil }.map(\.title).sorted(), x.notes.map { $0.title + $0.body }.sorted(), x.events.filter { $0.deletedAt == nil }.map(\.title).sorted(), x.assignments.map(\.title).sorted(), x.courses.map(\.name).sorted()] }
        let whole = kept(desk), good = t.files; XCTAssertEqual(whole[0], ["From the desk", "From the phone"]); XCTAssertEqual(kept(phone), whole); let names = good.keys.sorted()
        let harm: [(String, [String: Data])] = [("emptied", [:]), ("garbage", good.mapValues { _ in Data("not this".utf8) }), ("nothing in the files", good.mapValues { _ in Data() }), ("cut in half", good.mapValues { $0.prefix($0.count / 2) }), ("one bit", good.mapValues { var d = $0; d[d.index(d.startIndex, offsetBy: d.count / 2)] ^= 1; return d }),
            ("swapped", Dictionary(uniqueKeysWithValues: zip(names, names.reversed().map { good[$0]! }))), ("an old copy", old), ("half the files", good.filter { $0.key == names.first }), ("somebody else's", ["zz" + DeviceExchange.suffix: Data("?".utf8), "holiday.jpg": Data([1, 2, 3])])]
        for (what, files) in harm { for d in [desk, phone] { t.files = files; _ = try? await sync(d, t); XCTAssertEqual(kept(d), whole, what) } }
        for d in [desk, phone] { AppPaths.home = d.home; do { _ = try await DeviceExchange(account: account, key: key).run(d.store, via: Away(), home: d.home); XCTFail("unreachable is said") } catch {}; AppPaths.home = nil; XCTAssertEqual(kept(d), whole) }
        // What was done meanwhile goes across once there is a place again.
        try phone.store.mutate { $0.tasks.append(TaskItem(title: "Meanwhile")) }; t.files = [:]; try await sync(phone, t); try await sync(desk, t); try await sync(phone, t)
        XCTAssertEqual(kept(desk), kept(phone)); XCTAssertEqual(kept(desk)[0], ["From the desk", "From the phone", "Meanwhile"]); XCTAssertEqual(Array(kept(desk)[1...]), Array(whole[1...]))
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
        try await sync(desk, t); try await sync(phone, t); XCTAssertNil(seen(phone), "not shared yet")
        try DeviceExchange.shareGrades(true, home: desk.home); try await sync(desk, t); let shared = t.files; try await sync(phone, t)
        XCTAssertEqual(seen(phone)?.courses["7101"]?.letter, "A")
        try DeviceExchange.shareGrades(false, home: desk.home, now: Date().addingTimeInterval(1)); try await sync(desk, t); try await sync(phone, t)
        XCTAssertNil(seen(phone), "withdrawn"); XCTAssertNotNil(held(desk), "the device that read them keeps them")
        for (k, v) in shared { t.files[k] = v }
        try await sync(phone, t); XCTAssertNil(seen(phone), "an old copy does not bring them back")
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

    // MARK: Found in the review of 42413f9: things that happen while an exchange waits for a file

    private func picture(_ n: UInt8) -> String { "data:image/png;base64," + (Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) + Data(repeating: n, count: 60)).base64EncodedString() }
    private func giveCover(_ d: Device, _ picture: String) throws {
        XCTAssertNotEqual(AssetStore.store(picture, in: d.home.appendingPathComponent("Assets")), .refused)
        try d.store.mutate { x in ExtensionImport.apply(self.work(), to: &x) }; try d.store.mutate { $0.courses[0].cover = "asset:" + AssetStore.id(of: picture) }
    }

    /// Withdrawing while files are being read, or while this device's own is being written, must hold and must reach the others.
    func testWithdrawingDuringAnExchangeHolds() async throws {
        for moment in ["read phone", "read desk", "write"] {
            let desk = try device(), phone = try device(), t = Memory(), now = Date().timeIntervalSince1970 * 1000
            XCTAssertTrue(GradeShare.write(grades("A", at: now), to: desk.home.appendingPathComponent("Grades")))
            try DeviceExchange.shareGrades(true, home: desk.home); try await sync(phone, t); try await sync(desk, t); try await sync(phone, t)
            XCTAssertNotNil(seen(phone), moment)
            if moment == "write" { try desk.store.mutate { $0.tasks = [TaskItem(title: "Something to write")] } }
            let own = DeviceExchange.name(desk.store.replica), awaited = moment == "read phone" ? "read " + DeviceExchange.name(phone.store.replica) : moment == "read desk" ? "read " + own : "write " + own; var came = false; defer { XCTAssertTrue(came, "\(moment) happened") }
            t.during = { if $0 == awaited { came = true; t.during = nil; try DeviceExchange.shareGrades(false, home: desk.home, now: Date().addingTimeInterval(1)) } }
            try await sync(desk, t)
            XCTAssertFalse(DeviceExchange.sharesGrades(home: desk.home), "\(moment): the answer is not overwritten"); try await sync(phone, t)
            XCTAssertNil(seen(phone), "\(moment): the phone was told")
        }
    }
    /// The phone's own readings are its own: another device's grades are shown beside them and leave without taking them along.
    func testAnotherDevicesGradesNeverReplaceThisOnesHistory() async throws {
        let desk = try device(), phone = try device(), t = Memory(), now = Date().timeIntervalSince1970 * 1000
        var mine = grades("B", at: now - 1000); mine.courses["7101"]?.series = [[now - 9000, 80], [now - 1000, 84]]
        XCTAssertTrue(GradeShare.write(mine, to: phone.home.appendingPathComponent("Grades"))); let recorded = held(phone)
        XCTAssertTrue(GradeShare.write(grades("A", at: now), to: desk.home.appendingPathComponent("Grades")))
        try DeviceExchange.shareGrades(true, home: desk.home); try await sync(desk, t); try await sync(phone, t)
        XCTAssertEqual(held(phone), recorded); XCTAssertEqual(seen(phone)?.courses["7101"]?.letter, "A", "the newer reading is shown")
        try DeviceExchange.shareGrades(false, home: desk.home, now: Date().addingTimeInterval(1)); try await sync(desk, t); try await sync(phone, t)
        XCTAssertEqual(held(phone), recorded); XCTAssertEqual(seen(phone)?.courses["7101"]?.letter, "B")
    }
    /// Two accounts may use the same folder and the same picture. Neither may stand in the other's way.
    func testTheSamePictureOfTwoAccountsInOneFolder() async throws {
        let bob = SyncAccount(host: "demo.schoology.com", userId: "5353"), bobKey = PairingKey(), p = picture(7), t = Memory()
        let a1 = try device(), a2 = try device(), b1 = try device(bob), b2 = try device(bob), b = DeviceExchange(account: bob, key: bobKey)
        try giveCover(a1, p); _ = AssetStore.store(p, in: b1.home.appendingPathComponent("Assets"))
        try b1.store.mutate { x in var w = self.work(); w.account = bob; ExtensionImport.apply(w, to: &x) }; try b1.store.mutate { $0.courses[0].cover = "asset:" + AssetStore.id(of: p) }
        try await sync(a1, t); try await sync(b1, t, b); let ra = try await sync(a2, t), rb = try await sync(b2, t, b)
        XCTAssertEqual(ra.pictures, 1); XCTAssertEqual(rb.pictures, 1, "the second account's picture arrives too")
        XCTAssertTrue(t.files.keys.allSatisfy { !$0.contains(AssetStore.id(of: p)) }, "a name does not say which picture it is")
    }
    /// A picture cut short on the way is sent again.
    func testAPictureCutShortIsRepaired() async throws {
        let desk = try device(), phone = try device(), t = Memory(), p = picture(9); try giveCover(desk, p)
        try await sync(desk, t); let name = try XCTUnwrap(t.files.keys.first { $0.hasPrefix("p-") }); t.files[name] = t.files[name]!.prefix(30)
        for _ in 0..<2 { try await sync(phone, t); try await sync(desk, t) }; try await sync(phone, t)
        XCTAssertEqual(AssetStore.read(AssetStore.id(of: p), in: phone.home.appendingPathComponent("Assets")), p)
    }
    /// The account shown may change while an exchange ends. What it still writes goes where it began.
    func testPicturesGoToTheFolderTheExchangeBeganWith() async throws {
        let desk = try device(), phone = try device(), stranger = try device(), t = Memory(), p = picture(11); try giveCover(desk, p); try await sync(desk, t)
        t.during = { _ in AppPaths.home = stranger.home }
        try await sync(phone, t); let id = AssetStore.id(of: p)
        XCTAssertNil(AssetStore.read(id, in: stranger.home.appendingPathComponent("Assets"))); XCTAssertEqual(AssetStore.read(id, in: phone.home.appendingPathComponent("Assets")), p)
    }
    /// What cannot be read back is not taken for "never agreed": nothing is sent until it can be.
    func testAnUnreadableMemoryStopsTheExchange() async throws {
        let desk = try device(), t = Memory(); try DeviceExchange.shareGrades(true, home: desk.home); try DeviceExchange.shareGrades(false, home: desk.home)
        try Data("{".utf8).write(to: desk.home.appendingPathComponent("exchange.json"))
        do { try await sync(desk, t); XCTFail("it went on") } catch {}
        XCTAssertTrue(t.files.isEmpty)
    }
    /// Stopping ends it: nothing is taken or written afterwards.
    func testStoppingEndsTheExchange() async throws {
        let desk = try device(), phone = try device(), t = Memory(); try desk.store.mutate { $0.tasks = [TaskItem(title: "Later")] }; try await sync(desk, t)
        let before = t.files.count, x = DeviceExchange(account: account, key: key)
        let run = Task { @CoreActor in try await x.run(phone.store, via: t, home: phone.home) }
        t.during = { _ in run.cancel() }
        do { _ = try await run.value; XCTFail("it went on") } catch { XCTAssertTrue(error is CancellationError, "\(error)") }
        XCTAssertTrue(phone.store.data.tasks.isEmpty); XCTAssertEqual(t.files.count, before)
    }

    /// Grades from other devices can be refused here, and had again later.
    func testRefusingGradesFromOtherDevices() async throws {
        let desk = try device(), phone = try device(), t = Memory()
        XCTAssertTrue(GradeShare.write(grades("A", at: Date().timeIntervalSince1970 * 1000), to: desk.home.appendingPathComponent("Grades")))
        try DeviceExchange.shareGrades(true, home: desk.home); try await sync(desk, t); try await sync(phone, t); XCTAssertNotNil(seen(phone))
        t.during = { _ in t.during = nil; try DeviceExchange.acceptGrades(false, home: phone.home) }
        try await sync(phone, t); XCTAssertNil(seen(phone), "refused while a file was on its way")
        try await sync(phone, t); XCTAssertNil(seen(phone)); try DeviceExchange.acceptGrades(true, home: phone.home); try await sync(phone, t); XCTAssertNotNil(seen(phone))
    }
    /// The whole grade history outlives the device that read it: a laptop that is gone, a school that closed. Taking it back reaches every copy, also by way of others.
    func testTheWholeGradeHistoryOutlivesItsDevice() async throws {
        let laptop = try device(), phone = try device(), t = Memory(), gr = laptop.home.appendingPathComponent("Grades"), start = Date().timeIntervalSince1970 * 1000 - 9e9
        let all = (0..<400).map { GradeReading(course: "7101", period: "S1", letter: "B", pct: 80 + Double($0 % 7), at: start + Double($0) * 1e6) }; try GradeHistory.add(all, in: gr)
        XCTAssertTrue(GradeShare.write(grades("B", at: start + 4e8), to: gr)); try await sync(laptop, t); try await sync(phone, t)
        XCTAssertEqual(try DeviceExchange.records(phone.home), [:], "nothing without the student's word")
        try DeviceExchange.shareGrades(true, home: laptop.home); try await sync(laptop, t); try await sync(phone, t)
        XCTAssertEqual(try DeviceExchange.records(phone.home)[laptop.store.replica]?.list, all)
        t.files[DeviceExchange.name(laptop.store.replica)] = nil                // the laptop is gone for good
        let tablet = try device(); try await sync(tablet, t); XCTAssertEqual(try DeviceExchange.records(tablet.home)[laptop.store.replica]?.list, all); XCTAssertEqual(seen(tablet)?.courses["7101"]?.series.count, 400); XCTAssertEqual(seen(tablet)?.courses["7101"]?.pct, all.last?.pct)
        XCTAssertNil(held(tablet), "and never taken for its own"); let quiet = try await sync(tablet, t); XCTAssertFalse(quiet.changed)
        // A backup of a device that was only given it has it too.
        let more = try BackupExtras.gather(tablet.store.data, home: tablet.home), fresh = try device(); try more.put(home: fresh.home, account: account); XCTAssertEqual(try DeviceExchange.records(fresh.home)[laptop.store.replica]?.list, all)
        // Taken back: also from the one that had it at second hand, and an old file brings nothing back.
        let old = t.files; try DeviceExchange.shareGrades(false, home: laptop.home); try await sync(laptop, t); try await sync(phone, t); t.files[DeviceExchange.name(laptop.store.replica)] = nil
        try await sync(tablet, t); XCTAssertEqual(try DeviceExchange.records(tablet.home), [:]); XCTAssertNil(seen(tablet)); for (k, v) in old { t.files[k] = v }; try await sync(tablet, t); XCTAssertEqual(try DeviceExchange.records(tablet.home), [:]); XCTAssertEqual(try GradeHistory.read(in: gr), all, "the laptop's own record stays")
        try DeviceExchange.shareGrades(true, home: laptop.home); try await sync(laptop, t); try await sync(tablet, t); XCTAssertEqual(try DeviceExchange.records(tablet.home)[laptop.store.replica]?.list, all, "shared again")
    }
    /// Nexus Desk reads Schoology itself and has the extension beside it, whose snapshots replace each other: neither costs the other a reading.
    func testWhatTheMacReadItselfStandsBesideTheExtensions() async throws {
        let desk = try device(), phone = try device(), t = Memory(), now = Date().timeIntervalSince1970 * 1000
        let signedIn = DeviceExchange.school(desk.home, account).appendingPathComponent("Grades"), ext = desk.home.appendingPathComponent("Grades")
        let mine = (0..<30).map { GradeReading(course: "7101", period: "S1", letter: "A", pct: 90 + Double($0 % 5), at: now - 9e8 + Double($0) * 1e6) }
        try GradeHistory.add(mine, in: signedIn); XCTAssertTrue(GradeShare.write(grades("A", at: now - 5e5), to: signedIn))
        XCTAssertTrue(GradeShare.write(grades("B", at: now - 9e5), to: ext)); XCTAssertEqual(seen(desk)?.courses["7101"]?.letter, "A", "the newer of the two")
        XCTAssertTrue(GradeShare.write(grades("B+", at: now - 1e5), to: ext)); XCTAssertEqual(seen(desk)?.courses["7101"]?.letter, "B+")
        XCTAssertEqual(try GradeHistory.read(in: signedIn), mine, "the extension's snapshot replaced nothing of the Mac's own")
        XCTAssertNil(DeviceExchange.grades(home: desk.home, account: SyncAccount(host: account.host, userId: "99")), "and another student sees none of it")
        let b = try BackupExtras.gather(desk.store.data, home: desk.home); XCTAssertTrue(Set(b.history ?? []).isSuperset(of: mine)); XCTAssertEqual(b.grades?.courses["7101"]?.letter, "B+")
        try await sync(desk, t); try DeviceExchange.shareGrades(true, home: desk.home); try await sync(desk, t); try await sync(phone, t)
        XCTAssertTrue(Set(try DeviceExchange.records(phone.home)[desk.store.replica]?.list ?? []).isSuperset(of: mine), "both reach the student's other devices")
    }
    /// A reading that stopped half way does not keep out what a complete, older one knows, and is not passed on as complete.
    func testAnIncompleteReadingIsFilledInAndNotCalledComplete() async throws {
        let desk = try device(), phone = try device(), t = Memory(); var two = work(due: "2026-12-18"), second = two.assignments[0]; second.schoologyId = "81002"; second.title = "Quiz"; two.assignments.append(second)
        try desk.store.mutate { d in ExtensionImport.apply(two, to: &d, now: Date().addingTimeInterval(-3600)) }
        var half = work(due: "2026-12-21"); half.complete = false; try phone.store.mutate { d in ExtensionImport.apply(half, to: &d, now: Date()) }
        try await sync(desk, t); try await sync(phone, t)
        XCTAssertEqual(Set(phone.store.data.assignments.map(\.title)), ["Lab report", "Quiz"])
        XCTAssertEqual(DueDate.day(phone.store.data.assignments.first { $0.title == "Lab report" }!.dueDate!, hasTime: false, calendar: .current).description, "2026-12-21")
        XCTAssertEqual(try DeviceExchange(account: account, key: key).envelope(phone.store.data, replica: "phone-1", home: phone.home).work?.payload.complete, false)
    }
    /// In iCloud each writing is an upload: a device with nothing new to say writes nothing, and one whose file was damaged or taken away writes it again.
    func testWritesOnlyWhatIsNew() async throws {
        let desk = try device(), phone = try device(), t = Memory(); var written: [String] = []
        t.during = { if $0.hasPrefix("write ") { written.append(String($0.dropFirst(6))) } }
        try desk.store.mutate { $0.tasks = [TaskItem(title: "Practice")] }; try await sync(desk, t); try await sync(phone, t); try await sync(desk, t); try await sync(phone, t); written = []
        for _ in 0..<3 { try await sync(desk, t); try await sync(phone, t) }; XCTAssertEqual(written, [], "nothing changed, so nothing is written")
        try desk.store.mutate { $0.tasks[0].title = "Practice more" }; try await sync(desk, t); let mine = DeviceExchange.name(desk.store.replica); XCTAssertEqual(written, [mine]); try await sync(phone, t); XCTAssertEqual(phone.store.data.tasks[0].title, "Practice more")
        try await sync(phone, t); try await sync(desk, t); let whole = t.files[mine]!; t.files[mine] = Data(whole.prefix(whole.count / 2)); try await sync(desk, t)
        if case .ok = DeviceExchange(account: account, key: key).open(t.files[mine]!, "device") {} else { XCTFail("cut short on its way, and not mended") }
        t.files[mine] = nil; try await sync(desk, t); XCTAssertNotNil(t.files[mine], "taken away: put back")
        written = []; try await sync(desk, t, DeviceExchange(account: account, key: PairingKey())); XCTAssertEqual(written, [mine], "a new key: written with it")
    }
    func testNewsIsNoticedWithoutReading() async throws {
        let f = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString); try FileManager.default.createDirectory(at: f, withIntermediateDirectories: true); addTeardownBlock { try? FileManager.default.removeItem(at: f) }
        let t = FolderTransport(folder: f), w = ExchangeWatch(), now = Date(); func news(_ s: Double) async -> Bool { await w.hasNews(t, mine: "desk.x", anywayAfter: 60, now: now.addingTimeInterval(s)) }
        var n = await news(0); XCTAssertTrue(n, "nobody has looked yet"); try await t.write("phone.x", Data([1])); await w.begins(t, mine: "desk.x")
        n = await news(11); XCTAssertFalse(n); try await t.write("desk.x", Data([1])); n = await news(22); XCTAssertFalse(n, "its own file is no news")
        try await t.write("phone.x", Data([1, 2])); n = await news(25); XCTAssertFalse(n, "looked a moment ago"); w.stirred(); n = await news(25); XCTAssertTrue(n, "unless the folder itself said so"); n = await news(36); XCTAssertTrue(n, "the other device wrote")
        await w.begins(t, mine: "desk.x"); n = await news(44); XCTAssertFalse(n); n = await news(75); XCTAssertTrue(n, "and after a while in any case")
    }
    /// The Nexus service answers many students, so a window left open must not ask it once a minute all day.
    func testAQuietPlaceIsAskedLessAndLess() async throws {
        final class Far: SyncTransport { var asked = 0, state = "a"; let pace = 60.0
            func names() async throws -> [String] { [] }; func read(_ n: String) async throws -> Data { Data() }; func write(_ n: String, _ d: Data) async throws {}; func remove(_ n: String) async throws {}
            func glance(except mine: String) async -> String? { asked += 1; return state } }
        let t = Far(), w = ExchangeWatch(), start = Date(); await w.begins(t, mine: "desk.x"); var s = 5.0, rounds = 0, asked = 0
        while s < 3600 { if await w.hasNews(t, mine: "desk.x", anywayAfter: 60, now: start.addingTimeInterval(s), between: 5) { rounds += 1; break }; s += 15 }
        asked = t.asked - 1; XCTAssertLessThan(asked, 25, "an hour with nothing new"); XCTAssertGreaterThan(asked, 10); XCTAssertEqual(rounds, 0)
        t.state = "b"; var found = 0.0; while found < 600 { found += 15; if await w.hasNews(t, mine: "desk.x", anywayAfter: 60, now: start.addingTimeInterval(s + found), between: 5) { break } }
        XCTAssertLessThanOrEqual(found, 315, "news is still found within about five minutes")
    }
    func testAChangeThatWaitsIsKnownToBeDue() async throws {
        let r = ExchangeRunner(); var ran = 0; XCTAssertFalse(r.isDue); r.soon(30) { ran += 100 }; XCTAssertTrue(r.isDue, "it waits a moment, and leaving the app must not lose it")
        await r.run({ ran += 1; return DeviceExchange.Report() }) { _ in }; XCTAssertEqual(ran, 1); XCTAssertFalse(r.isDue, "said now, so not once more later")
    }
    func testOneExchangeAtATimeAndStoppingWaitsForItsEnd() async throws {
        let r = ExchangeRunner(); var began = 0, ended = 0, heard = 0
        let job: ExchangeRunner.Job = { began += 1; defer { ended += 1 }; for _ in 0..<20 { try? await Task.sleep(for: .milliseconds(5)) }; try Task.checkCancellation(); return DeviceExchange.Report() }
        let first = Task { await r.run(job) { _ in heard += 1 } }; await Task.yield(); try await Task.sleep(for: .milliseconds(10))
        await r.run(job) { _ in heard += 1 }; await first.value
        XCTAssertEqual([began, ended, heard], [2, 2, 2], "asked for during the first: once more, never at the same time"); XCTAssertFalse(r.isBusy)
        let last = Task { await r.run(job) { _ in heard += 1 } }; try await Task.sleep(for: .milliseconds(10)); XCTAssertTrue(r.isBusy)
        await r.stop(); XCTAssertEqual(ended, 3, "really over"); XCTAssertFalse(r.isBusy); XCTAssertEqual(heard, 2, "a stopped one reports nothing"); await last.value
    }

    /// Scores on single assignments follow the same consent: not sharing them blanks nobody's, and withdrawing takes back what was given.
    func testScoresFollowConsent() async throws {
        let desk = try device(), phone = try device(), t = Memory()
        func scored(_ g: String?) -> ImportPayload { var w = work(); w.assignments[0].grade = g; return w }
        func score(_ d: Device) -> String? { d.store.data.assignments.first?.school?.score }
        try desk.store.mutate { d in ExtensionImport.apply(scored("18 / 20"), to: &d, now: Date().addingTimeInterval(-3600)) }
        try phone.store.mutate { d in ExtensionImport.apply(scored(nil), to: &d, now: Date().addingTimeInterval(-60)) }
        try await sync(phone, t); try await sync(desk, t); XCTAssertEqual(score(desk), "18 / 20", "a phone that shares no grades blanks none")
        let other = try device(); try await sync(other, t); XCTAssertNil(score(other))
        try DeviceExchange.shareGrades(true, home: desk.home); try desk.store.mutate { d in ExtensionImport.apply(scored("19 / 20"), to: &d, now: Date()) }
        try await sync(desk, t); try await sync(phone, t); XCTAssertEqual(score(phone), "19 / 20")
        try DeviceExchange.shareGrades(false, home: desk.home, now: Date().addingTimeInterval(1)); try await sync(desk, t); try await sync(phone, t)
        XCTAssertNil(score(phone), "withdrawn"); XCTAssertEqual(score(desk), "19 / 20")
    }

    // MARK: Three devices: a score belongs to the device that read it

    private func score(_ d: Device) -> String? { d.store.data.assignments.first?.school?.score }
    private func read(_ d: Device, _ grade: String?, ago: TimeInterval) throws { var w = work(); w.assignments[0].grade = grade; try d.store.mutate { x in ExtensionImport.apply(w, to: &x, now: Date().addingTimeInterval(-ago)) } }
    /// A gives a score; B, which shares grades of its own, passes the work on to C. When A takes it back it must be gone everywhere, whichever file C
    /// reads first and even if B has not been heard from since. Replica names are random, so several rounds try both orders.
    func testAWithdrawnScoreIsGoneFromAllThree() async throws {
        for round in 0..<6 {
            let a = try device(), b = try device(), c = try device(), t = Memory()
            try read(a, "18 / 20", ago: 3600); try DeviceExchange.shareGrades(true, home: a.home)
            XCTAssertTrue(GradeShare.write(grades("B", at: Date().timeIntervalSince1970 * 1000), to: b.home.appendingPathComponent("Grades"))); try DeviceExchange.shareGrades(true, home: b.home)
            try await sync(a, t); try await sync(b, t); if round % 2 == 0 { try await sync(b, t) }; try await sync(c, t); try await sync(c, t)
            XCTAssertEqual([score(b), score(c)], ["18 / 20", "18 / 20"], "round \(round)")
            try DeviceExchange.shareGrades(false, home: a.home, now: Date().addingTimeInterval(1)); try await sync(a, t)
            try await sync(c, t); XCTAssertNil(score(c), "round \(round): C still has it from B, which has not been heard from")
            try await sync(b, t); try await sync(c, t); try await sync(a, t); try await sync(c, t)
            XCTAssertNil(score(b), "round \(round)"); XCTAssertNil(score(c), "round \(round)"); XCTAssertEqual(score(a), "18 / 20", "its own reading stays")
            XCTAssertEqual(seen(c)?.courses["7101"]?.letter, "B", "what B gave itself is B's to give")
        }
    }
    /// B read the same score itself. A's withdrawal takes nothing from B, and C keeps B's.
    func testASameScoreReadByTwoIsWithdrawnByOne() async throws {
        for round in 0..<6 {
            let a = try device(), b = try device(), c = try device(), t = Memory()
            try read(a, "18 / 20", ago: 3600); try DeviceExchange.shareGrades(true, home: a.home); try await sync(a, t); try await sync(b, t)
            try read(b, "18 / 20", ago: 60); XCTAssertTrue(GradeShare.write(grades("B", at: Date().timeIntervalSince1970 * 1000), to: b.home.appendingPathComponent("Grades"))); try DeviceExchange.shareGrades(true, home: b.home)
            try await sync(b, t); try await sync(c, t)
            try DeviceExchange.shareGrades(false, home: a.home, now: Date().addingTimeInterval(1)); for d in [a, b, c, b, c] { try await sync(d, t) }
            XCTAssertEqual([score(b), score(c)], ["18 / 20", "18 / 20"], "round \(round)")
        }
    }
    /// Another device's newer score is shown, but this device's own reading is kept beneath it and comes back when the other withdraws.
    func testOnesOwnScoreComesBack() async throws {
        let a = try device(), b = try device(), t = Memory(); try read(b, "15 / 20", ago: 3600); try read(a, "18 / 20", ago: 60); try DeviceExchange.shareGrades(true, home: a.home)
        try await sync(a, t); try await sync(b, t); XCTAssertEqual(score(b), "18 / 20")
        try DeviceExchange.shareGrades(false, home: a.home, now: Date().addingTimeInterval(1)); try await sync(a, t); try await sync(b, t); XCTAssertEqual(score(b), "15 / 20")
    }

    /// Refusing takes everyone's scores off at once and accepting brings back what is still shared; an old file cannot bring back what was withdrawn;
    /// a backup carries only this device's own.
    func testSharedScoresAreRefusedReplayedAndBackedUp() async throws {
        let a = try device(), c = try device(), t = Memory(); try read(a, "18 / 20", ago: 60); try DeviceExchange.shareGrades(true, home: a.home)
        try await sync(a, t); try await sync(c, t); XCTAssertEqual(score(c), "18 / 20"); XCTAssertNil(c.store.data.assignments[0].school?.grade, "never as its own")
        XCTAssertFalse(try JSONEncoder().encode(DeviceExchange(account: account, key: key).envelope(c.store.data, replica: "phone-1", home: c.home)).range(of: Data("18 ".utf8)) != nil, "nor passed on")
        let file = c.home.appendingPathComponent("b.json"); try Backup.export(c.store, to: file); XCTAssertNil(try Backup.read(file).data.assignments[0].school?.score)
        try DeviceExchange.acceptGrades(false, home: c.home); try await sync(c, t); XCTAssertNil(score(c)); try DeviceExchange.acceptGrades(true, home: c.home); try await sync(c, t); XCTAssertEqual(score(c), "18 / 20")
        let old = t.files; try DeviceExchange.shareGrades(false, home: a.home, now: Date().addingTimeInterval(1)); try await sync(a, t); try await sync(c, t); XCTAssertNil(score(c))
        let new = t.files; t.files = old; try await sync(c, t); XCTAssertNil(score(c), "an old file came back"); t.files = new; try await sync(c, t); XCTAssertNil(score(c))
    }
    /// The first alpha wrote others' scores over a device's own and noted whose they were. Those are taken off once and come again from their reader.
    func testScoresTheFirstAlphaMixedInAreSettled() async throws {
        let c = try device(), t = Memory(); try read(c, "18 / 20", ago: 60)
        try Data(#"{"grades":{"desk-1":5},"work":{"desk-1":5},"scores":{"desk-1":{"81001":"18 / 20"}}}"#.utf8).write(to: c.home.appendingPathComponent("exchange.json"))
        try await sync(c, t); XCTAssertNil(score(c)); try read(c, "18 / 20", ago: 0); try await sync(c, t); XCTAssertEqual(score(c), "18 / 20", "once only")
    }

    /// The extension withdraws grades from Desk. Desk's own answer to its devices is still yes, but they must not keep what is gone.
    func testGradesGoneFromTheMiddleDeviceAreGoneFromTheOthers() async throws {
        let desk = try device(), phone = try device(), t = Memory(), inbox = desk.home.appendingPathComponent("Inbox"), folder = desk.home.appendingPathComponent("Grades"), now = Date().timeIntervalSince1970 * 1000
        XCTAssertTrue(GradeShare.write(grades("A", at: now), to: folder)); try DeviceExchange.shareGrades(true, home: desk.home); try await sync(desk, t); try await sync(phone, t); XCTAssertNotNil(seen(phone))
        GradeShare.stageClear(account: account, inbox: inbox); XCTAssertTrue(GradeShare.drain(inbox: inbox, linked: account, into: folder))
        for _ in 0..<2 { try await sync(desk, t); try await sync(phone, t); XCTAssertNil(seen(phone)) }
        XCTAssertTrue(DeviceExchange.sharesGrades(home: desk.home)); XCTAssertTrue(GradeShare.write(grades("B", at: now), to: folder))
        for _ in 0..<2 { try await sync(desk, t); try await sync(phone, t); XCTAssertEqual(seen(phone)?.courses["7101"]?.letter, "B", "shared again in the extension") }
    }

    func testPairingCode() async {
        XCTAssertNil(try PairingKey.entered(" \n")); XCTAssertEqual(try PairingKey.entered(key.text), key); XCTAssertThrowsError(try PairingKey.entered("ABCD-EFGH")); XCTAssertThrowsError(try PairingKey.entered(String(key.text.dropLast())))
        XCTAssertEqual(PairingKey(text: key.text), key); XCTAssertEqual(PairingKey(text: " " + key.text.lowercased().replacingOccurrences(of: "-", with: " ")), key)
        XCTAssertNil(PairingKey(text: "ABCD"))
        // One wrong letter, at every place. The check is one byte, so with a new code each time 1 mistake in 256 is let through and this failed by chance
        // (GitHub, 2026-12-28): always the same code here. A mistake let through opens nothing, the devices only do not find each other.
        let fixed = Array(PairingKey(bytes: Data(0..<32))!.text), places = fixed.indices.filter { fixed[$0] != "-" }
        let caught = places.filter { var t = fixed; t[$0] = t[$0] == "A" ? "B" : "A"; return PairingKey(text: String(t)) == nil }
        XCTAssertEqual(places.count, 53); XCTAssertEqual(caught.count, places.count)
    }

    func testTasksNeverReachTheExtension() async throws {
        XCTAssertNil(CalendarSync.kind(of: TaskSync.key(UUID()))); XCTAssertNil(LookSync.kind(of: TaskSync.key(UUID())))
        XCTAssertFalse(TaskSync.isValid(WireValue(key: "tk:nonsense", field: "title", value: .string("x"), at: Stamp(ms: 1, by: "a"))))
        XCTAssertFalse(TaskSync.isValid(WireValue(key: TaskSync.key(UUID()), field: "due", value: .string("tomorrow"), at: Stamp(ms: 1, by: "a"))))
    }

    /// A phone that signed in abroad took that place for the school's. It must not move the Mac's deadlines, and learns the right zone from it.
    /// Found 2026-12-25 with a real account: 230 deadlines had moved by 13.5 hours.
    func testAPhoneAbroadMovesNoDeadline() async throws {
        let desk = try device(), phone = try device(), t = Memory(), written = work(due: "2026-12-18T23:59")
        let right = SchoolTime.parse("2026-12-18T23:59", zone: zone)!.due.date
        try phone.store.mutate { $0.preferences.schoolTimeZone = nil; SchoolTime.guess("Asia/Kolkata", in: &$0) }
        try desk.store.mutate { d in ExtensionImport.apply(written, to: &d, now: Date().addingTimeInterval(-600)) }
        try phone.store.mutate { d in ExtensionImport.apply(written, to: &d) }                       // the newer reading is the phone's
        XCTAssertNotEqual(phone.store.data.assignments[0].dueDate, right)
        try await sync(phone, t); try await sync(desk, t); try await sync(phone, t); try await sync(desk, t)
        for d in [desk, phone] {
            let a = d.store.data.assignments[0], s = a.sources[SyncSource.browserExtension.rawValue]!
            XCTAssertEqual(a.dueDate, right); XCTAssertTrue(a.hasTime); XCTAssertEqual(s.wall, "2026-12-18T23:59"); XCTAssertNotEqual(s.exact, true); XCTAssertNil(s.dueChangedAt); XCTAssertTrue(a.conflicts.isEmpty)
            XCTAssertEqual(d.store.data.preferences.schoolTimeZone, "America/Los_Angeles"); XCTAssertNil(d.store.data.preferences.schoolTimeZoneGuessed)
        }
        // A later choice, on either, reaches the other; the older one does not come back.
        try phone.store.mutate { SchoolTime.setZone("America/Denver", in: &$0) }
        for _ in 0..<2 { try await sync(phone, t); try await sync(desk, t) }
        for d in [desk, phone] { XCTAssertEqual(d.store.data.preferences.schoolTimeZone, "America/Denver"); XCTAssertEqual(d.store.data.assignments[0].dueDate, right.addingTimeInterval(-3600)) }
    }
    func testAGuessedZoneNeverReplacesAnything() async {
        var d = AppData(); SchoolTime.guess("Asia/Kolkata", in: &d); XCTAssertEqual(d.preferences.schoolTimeZoneGuessed, true)
        SchoolTime.adopt(.init(id: "Europe/Paris", guessed: true), in: &d); XCTAssertEqual(d.preferences.schoolTimeZone, "Asia/Kolkata")
        SchoolTime.adopt(.init(id: "Nowhere/None"), in: &d); XCTAssertEqual(d.preferences.schoolTimeZone, "Asia/Kolkata")
        SchoolTime.adopt(.init(id: "America/Chicago"), in: &d); XCTAssertEqual(d.preferences.schoolTimeZone, "America/Chicago"); XCTAssertNil(d.preferences.schoolTimeZoneGuessed)
        SchoolTime.guess("Asia/Kolkata", in: &d); SchoolTime.adopt(.init(id: "Asia/Kolkata", guessed: true, at: 9e15), in: &d); XCTAssertEqual(d.preferences.schoolTimeZone, "America/Chicago")
        // The same when a payload comes from a device that only guesses.
        SchoolTime.guess("Asia/Kolkata", in: &d); d.preferences.schoolTimeZoneGuessed = true; XCTAssertNil(SchoolExport.payload(d, account: account, at: Date()).schoolTimeZone)
    }
    /// An exact moment and the time written beside it both survive the way through another device.
    func testExactAndWrittenDeadlinesTravelAsTheyAre() async throws {
        var w = work(due: "2026-12-19T07:59:00Z"); w.assignments[0].dueLocal = "2026-12-18T23:59"
        var a = AppData(); a.preferences.schoolTimeZone = zone.identifier; ExtensionImport.apply(w, to: &a)
        var b = AppData(); b.preferences.schoolTimeZone = zone.identifier; ExtensionImport.apply(SchoolExport.payload(a, account: account, at: Date()), to: &b)
        let x = a.assignments[0].sources[SyncSource.browserExtension.rawValue]!, y = b.assignments[0].sources[SyncSource.browserExtension.rawValue]!
        XCTAssertEqual(x.due, y.due); XCTAssertEqual(x.wall, y.wall); XCTAssertEqual(x.exact, y.exact); XCTAssertEqual(y.exact, true)
    }
    /// The same course under a longer name on the Mac: both show one colour, and what was chosen on the Mac before they met comes along.
    func testLooksFromBeforeTheyMetAreOffered() async throws {
        let desk = try device(), phone = try device(), t = Memory()
        var long = work(); long.courses![0].name = "Biology 2 : ABCD123-S1-00-1"
        try desk.store.mutate { d in d.syncLink = nil; ExtensionImport.apply(long, to: &d); d.courses[0].nickname = "Bio"; var l = LookState(); l.theme = "nexus-dark"; d.preferences.look = l }
        try desk.store.mutate { $0.syncLink = SyncLink(account: self.account, now: Date()) }
        try phone.store.mutate { d in ExtensionImport.apply(self.work(), to: &d)
            let earlier = ["Biology", "Bio 2", "Biology B", "Life science"].first { Palette.color(for: $0) != desk.store.data.courses[0].colorHex }!      // made up from the name it had then
            d.courses[0].colorHex = Palette.color(for: earlier); d.courses[0].aliases.append(earlier) }
        for _ in 0..<2 { try await sync(desk, t); try await sync(phone, t) }
        XCTAssertEqual(phone.store.data.courses[0].colorHex, desk.store.data.courses[0].colorHex); XCTAssertEqual(phone.store.data.courses[0].nickname, "Bio"); XCTAssertEqual(phone.store.data.preferences.look?.theme, "nexus-dark")
        // The extension's own default beats a made-up colour, and a real choice beats both.
        let key = LookSync.courseKey(host: account.host, number: "7101")!
        try desk.store.mutate { d in SharedSync.receive(SyncBatch(account: self.account, replica: "ext", link: false, values: [WireValue(key: key, field: "color", value: .string("#0a0b0c"), at: Stamp(ms: 0, by: "ext"))]), in: &d, replica: desk.store.replica, now: Date()) }
        XCTAssertEqual(desk.store.data.courses[0].colorHex, "#0A0B0C")
        try phone.store.mutate { $0.courses[0].nickname = "Life" }
        for _ in 0..<2 { try await sync(phone, t); try await sync(desk, t) }
        XCTAssertEqual(desk.store.data.courses[0].nickname, "Life"); XCTAssertEqual(phone.store.data.courses[0].colorHex, "#0A0B0C")
    }

    // MARK: Projects and notes

    func testProjectsAndNotesTravel() async throws {
        let folder = Memory(), a = try device(), b = try device()
        var p = Project(name: "Robotics"); p.milestones = [Milestone(title: "Frame", dueDate: DueDate.dateOnly(LocalDate("2026-12-20")!)), Milestone(title: "Code")]; p.deadline = DueDate.dateOnly(LocalDate("2027-01-10")!); p.notes = "Ask for the drill"
        var t = TaskItem(title: "Buy screws"); t.projectID = p.id; var n = Note(title: "Parts"); n.body = "M4"; n.projectID = p.id
        try a.store.mutate { $0.projects = [p]; $0.tasks = [t]; $0.notes = [n] }
        try await sync(a, folder); try await sync(b, folder); try await sync(a, folder)
        let q = try XCTUnwrap(b.store.data.projects.first); XCTAssertEqual([q.name, q.notes], ["Robotics", "Ask for the drill"]); XCTAssertEqual(q.milestones.map(\.title).sorted(), ["Code", "Frame"]); XCTAssertEqual(q.deadline, p.deadline)
        XCTAssertEqual(b.store.data.tasks.first?.projectID, p.id); XCTAssertEqual(b.store.data.notes.first?.body, "M4"); XCTAssertEqual(b.store.data.notes.first?.projectID, p.id)
        // Both change it while apart: a tick here, another milestone and a new name there. Nothing is lost, and nothing doubles.
        try a.store.mutate { let i = $0.projects[0].milestones.firstIndex { $0.title == "Frame" }!; $0.projects[0].milestones[i].completedAt = Date() }
        try b.store.mutate { $0.projects[0].milestones.append(Milestone(title: "Paint")); $0.projects[0].name = "Robot club"; $0.projects[0].milestones.removeAll { $0.title == "Code" } }
        for _ in 0..<2 { try await sync(b, folder); try await sync(a, folder) }; try await sync(b, folder)
        for d in [a, b] { let x = d.store.data.projects[0]; XCTAssertEqual(d.store.data.projects.count, 1); XCTAssertEqual(x.name, "Robot club"); XCTAssertEqual(x.milestones.map(\.title).sorted(), ["Frame", "Paint"]); XCTAssertNotNil(x.milestones.first { $0.title == "Frame" }?.completedAt) }
        // Deleted here: gone there, with its tasks and notes kept, and it does not come back.
        try a.store.mutate { d in d.projects = []; for i in d.tasks.indices { d.tasks[i].projectID = nil }; for i in d.notes.indices { d.notes[i].projectID = nil } }
        for _ in 0..<2 { try await sync(a, folder); try await sync(b, folder) }
        for d in [a, b] { XCTAssertTrue(d.store.data.projects.isEmpty); XCTAssertEqual(d.store.data.tasks.map(\.title), ["Buy screws"]); XCTAssertNil(d.store.data.tasks[0].projectID); XCTAssertEqual(d.store.data.notes.count, 1); XCTAssertNil(d.store.data.notes[0].projectID) }
        try b.store.mutate { $0.notes = [] }; try await sync(b, folder); try await sync(a, folder); XCTAssertTrue(a.store.data.notes.isEmpty)
    }
    /// Projects made before they could travel, on a device that has been sharing for a while.
    func testOlderProjectsAreOffered() async throws {
        let folder = Memory(), a = try device(), b = try device(), p = Project(name: "Garden"); var t = TaskItem(title: "Seeds"); t.projectID = p.id
        try a.store.mutate { $0.tasks = [t]; $0.projects = [p] }; try a.store.mutate(stamping: false) { d in d.sharedValues.removeAll { $0.key.hasPrefix("pj:") || $0.field == "project" } }
        try await sync(a, folder); try await sync(b, folder); XCTAssertEqual(b.store.data.projects.map(\.name), ["Garden"]); XCTAssertEqual(b.store.data.tasks.first?.projectID, p.id)
        let was = a.store.data.sharedValues; try await sync(a, folder); XCTAssertEqual(a.store.data.sharedValues, was, "offered once")
    }
    func testTheExtensionNeitherSeesNorSendsProjects() async throws {
        let d = try device(); try d.store.mutate { $0.projects = [Project(name: "Secret plan")]; $0.notes = [Note(title: "Diary")]; $0.tasks = [TaskItem(title: "Mine")] }
        XCTAssertEqual(Set(d.store.data.sharedValues.map { String($0.key.prefix(3)) }).intersection(["pj:", "nt:", "tk:"]).count, 3)
        func ask(_ values: [[String: Any]]) throws -> String { let m: [String: Any] = ["type": "sync", "protocol": 3, "calendar": true, "account": ["host": account.host, "userId": account.userId], "replica": "ext-1", "values": values]
            return String(decoding: try JSONEncoder().encode(BridgeHost.handle(JSONSerialization.data(withJSONObject: m), database: d.home.appendingPathComponent("nexus.sqlite"), inbox: d.home.appendingPathComponent("Inbox"))), as: UTF8.self) }
        let r = try ask([]); XCTAssertTrue(r.contains("\"ok\":true")); for w in ["Secret plan", "Diary", "Mine"] { XCTAssertFalse(r.contains(w)) }
        XCTAssertTrue(try ask([["key": "pj:" + UUID().uuidString.lowercased(), "field": "name", "value": "Planted", "at": [1, 0, "ext-1"]]]).contains("\"ok\":false"))
    }
}
