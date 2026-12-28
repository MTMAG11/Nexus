import XCTest
@testable import NexusCore

/// Whose data this is must stay certain: through a restore that breaks off, a backup without a name on it, and an update from the first alpha.
@CoreActor final class RestoreAndProvenanceTests: XCTestCase {
    private let me = SyncAccount(host: "demo.schoology.com", userId: "4242"), other = SyncAccount(host: "demo.schoology.com", userId: "77")
    nonisolated(unsafe) private var homes: [URL] = []
    override func tearDown() { FullRestore.breaksOff = nil; for h in homes { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: h.path); try? FileManager.default.removeItem(at: h) }; homes = [] }
    private func home() throws -> URL { let h = FileManager.default.temporaryDirectory.appendingPathComponent("restore-\(UUID().uuidString)"); homes.append(h); try FileManager.default.createDirectory(at: h, withIntermediateDirectories: true); return h }
    private func store(_ home: URL, _ account: SyncAccount?, task: String) throws -> Store {
        let s = try Store(url: home.appendingPathComponent("nexus.sqlite")); try s.mutate { d in d.tasks = [TaskItem(title: task)]; if let account { SharedSync.link(account, in: &d, replica: s.replica, now: Date()) } }; return s
    }
    private func snap(_ letter: String, at: Double, _ a: SyncAccount?) -> GradeSnapshot { GradeSnapshot(v: 1, at: at, courses: ["7101": CourseGrade(period: "S1", letter: letter, pct: 91, at: at, src: "schoology", series: [[at, 91]], changes: [])], account: a) }
    private func grades(_ home: URL) -> URL { home.appendingPathComponent("Grades") }
    private func backup(of owner: SyncAccount?, gradesOf: SyncAccount?, task: String = "From the backup") throws -> URL {
        let h = try home(), s = try store(h, owner, task: task); XCTAssertTrue(GradeShare.write(snap("A", at: 1_000, gradesOf), to: grades(h))); try GradeHistory.add([GradeReading(course: "7101", period: "S1", letter: "A", pct: 91, at: 1_000)], in: grades(h))
        let f = h.appendingPathComponent("x.nexusbackup"); try Backup.export(s, to: f, beside: try BackupExtras.gather(s.data, home: h)); return f
    }

    /// Breaking off at any point leaves everything as it was, or everything restored: at once, or when the account is next opened.
    func testARestoreIsAllOrNothing() async throws {
        struct Stop: Error {}
        let file = try backup(of: me, gradesOf: me)
        for step in FullRestore.Step.allCases { for dies in [false, true] {
            let h = try home(); var s = try store(h, me, task: "Here before"); XCTAssertTrue(GradeShare.write(snap("C", at: 500, me), to: grades(h))); try GradeHistory.add([GradeReading(course: "7101", period: "S1", letter: "C", pct: 71, at: 500)], in: grades(h))
            let was = s.data, record = try Data(contentsOf: grades(h).appendingPathComponent("history.jsonl")), held = GradeShare.read(in: grades(h))
            FullRestore.breaksOff = { at in if at == step { if dies { throw FullRestore.Died() }; throw Stop() } }
            XCTAssertThrowsError(try FullRestore.run(try Backup.read(file), into: s, home: h, safety: h.appendingPathComponent("Backups")))
            FullRestore.breaksOff = nil
            if dies { s = try Store(url: h.appendingPathComponent("nexus.sqlite")); try FullRestore.recover(s, home: h) }      // the app was ended there, and is opened again
            if step == .finished, dies { XCTAssertEqual(s.data.tasks.map(\.title), ["From the backup"]); XCTAssertEqual(try GradeHistory.read(in: grades(h)).count, 2) }
            else {
                XCTAssertEqual(s.data.tasks.map(\.title), was.tasks.map(\.title), "\(step) \(dies)"); XCTAssertEqual(s.data.syncLink?.account, was.syncLink?.account); XCTAssertEqual(Set(s.data.sharedValues.map { $0.key + $0.field + "\($0.value)\($0.at)" }), Set(was.sharedValues.map { $0.key + $0.field + "\($0.value)\($0.at)" })); XCTAssertEqual(GradeShare.read(in: grades(h)), held, "\(step) \(dies)"); XCTAssertEqual(try Data(contentsOf: grades(h).appendingPathComponent("history.jsonl")), record, "\(step) \(dies)")
            }
            XCTAssertFalse(FileManager.default.fileExists(atPath: h.appendingPathComponent("Restoring").path), "nothing is left lying about")
            try FullRestore.run(try Backup.read(file), into: s, home: h, safety: h.appendingPathComponent("Backups")); XCTAssertEqual(s.data.tasks.map(\.title), ["From the backup"], "and it can be done again")
        } }
    }
    /// Each restore keeps its own copy of what was there, with the grades in it.
    func testEveryRestoreKeepsItsOwnCopy() async throws {
        let file = try backup(of: me, gradesOf: me), h = try home(), s = try store(h, me, task: "First"), dir = h.appendingPathComponent("Backups")
        try FullRestore.run(try Backup.read(file), into: s, home: h, safety: dir); try s.mutate { $0.tasks[0].title = "Second" }; try FullRestore.run(try Backup.read(file), into: s, home: h, safety: dir)
        let kept = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil).map { try Backup.read($0) }
        XCTAssertTrue(kept.contains { $0.data.tasks.contains { $0.title == "First" } }); XCTAssertTrue(kept.contains { $0.data.tasks.contains { $0.title == "Second" } && $0.beside?.grades != nil })
    }
    /// A file that names someone else anywhere is refused before anything is touched, by Desk's restore too.
    func testABackupOfSomeoneElseIsRefusedHoweverItSaysSo() async throws {
        for (link, theirs) in [(other, other), (nil, other)] as [(SyncAccount?, SyncAccount)] {
            let f = try backup(of: link, gradesOf: theirs), h = try home(), s = try store(h, me, task: "Mine"), was = s.data
            XCTAssertThrowsError(try FullRestore.run(try Backup.read(f), into: s, home: h, safety: h.appendingPathComponent("Backups"))); XCTAssertEqual(s.data, was); XCTAssertTrue(try GradeHistory.read(in: grades(h)).isEmpty, "not even the history")
        }
        let f = try backup(of: other, gradesOf: other), h = try home(), s = try store(h, me, task: "Mine"), was = s.data
        XCTAssertThrowsError(try Backup.restore(f, into: s, safetyDirectory: h)); XCTAssertEqual(s.data, was)
        // Schoolwork of another school, in a file that names nobody.
        let h2 = try home(), s2 = try store(h2, nil, task: "x"); var i = ImportPayload.Item(title: "Essay"); i.schoologyId = "9"; i.host = "elsewhere.schoology.com"; i.url = "https://elsewhere.schoology.com/assignment/9"
        try s2.mutate { ExtensionImport.apply(ImportPayload(format: ImportPayload.formatName, formatVersion: 1, assignments: [i]), to: &$0) }; let g = h2.appendingPathComponent("x.nexusbackup"); try Backup.export(s2, to: g)
        XCTAssertThrowsError(try FullRestore.run(try Backup.read(g), into: s, home: h, safety: h)); XCTAssertEqual(s.data, was)
    }
    /// A backup from before any account was connected goes into a connected one, keeps that account, and what it brought reaches the other devices.
    func testAnUnlinkedBackupJoinsTheAccount() async throws {
        let f = try backup(of: nil, gradesOf: nil), h = try home(), s = try store(h, me, task: "Mine")
        try FullRestore.run(try Backup.read(f), into: s, home: h, safety: h.appendingPathComponent("Backups"))
        XCTAssertEqual(s.data.syncLink?.account, me); XCTAssertEqual(GradeShare.read(in: grades(h))?.account, me)
        let id = try XCTUnwrap(s.data.tasks.first { $0.title == "From the backup" }).id
        XCTAssertTrue(s.data.sharedValues.contains { $0.key == TaskSync.key(id) && $0.account == me.scope }, "known to the exchange")
        let h2 = try home(), phone = try store(h2, me, task: "x"), t = DeviceExchangeTests.Memory(), x = DeviceExchange(account: me, key: PairingKey())
        try await x.run(s, via: t, home: h); try await x.run(phone, via: t, home: h2); XCTAssertTrue(phone.data.tasks.contains { $0.title == "From the backup" })
    }

    // MARK: Updating from the first alpha

    private func alpha(_ memory: String) throws -> (URL, Store) { let h = try home(), s = try store(h, me, task: "x"); try Data(memory.utf8).write(to: h.appendingPathComponent("exchange.json")); return (h, s) }
    /// Another device's grades had been put in place of this one's own. They are moved to where they belong, or stay marked until they can be.
    func testRelayedGradesNeverBecomeOnesOwn() async throws {
        let (h, s) = try alpha(#"{"grades":{"desk-1":5},"work":{},"mine":{"shared":true,"at":5},"gradesFrom":"desk-1"}"#); XCTAssertTrue(GradeShare.write(snap("A", at: 9, me), to: grades(h)))
        // The place they belong cannot be written: nothing may be sent, and the mark must stay.
        try Data("in the way".utf8).write(to: h.appendingPathComponent("GradesFrom")); let t = DeviceExchangeTests.Memory(), x = DeviceExchange(account: me, key: PairingKey())
        do { try await x.run(s, via: t, home: h); XCTFail("went on") } catch {}; XCTAssertTrue(t.files.isEmpty); XCTAssertEqual(try DeviceExchange.memory(h).gradesFrom, "desk-1")
        try FileManager.default.removeItem(at: h.appendingPathComponent("GradesFrom"))
        try DeviceExchange.settle(s, home: h); XCTAssertNil(GradeShare.read(in: grades(h)), "not this device's own"); XCTAssertEqual(DeviceExchange.grades(home: h, account: me)?.courses["7101"]?.letter, "A", "still shown"); XCTAssertNil(try DeviceExchange.memory(h).gradesFrom)
        XCTAssertNil(try x.envelope(s.data, replica: s.replica, home: h).grades?.snapshot, "nor sent")
    }
    /// A name that cannot be a device's: nobody knows whose they are, so they are put aside, not kept as one's own and not destroyed.
    func testGradesOfAnUnknownDeviceArePutAside() async throws {
        let (h, s) = try alpha(#"{"grades":{},"work":{},"gradesFrom":"../x"}"#); XCTAssertTrue(GradeShare.write(snap("A", at: 9, me), to: grades(h))); try DeviceExchange.settle(s, home: h)
        XCTAssertNil(GradeShare.read(in: grades(h))); XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: grades(h).path).contains { $0.hasPrefix("unknown-device-") })
    }
    /// A score from before scores said when they were read is kept as this device's, whatever another one shares and
    /// takes back (a Mac lost 37 of its own that way). It is not sent until Schoology is read here again.
    func testAScoreFromAnEarlierVersionIsKeptButNotSent() async throws {
        func scored(_ s: Store, at: Date?) throws { var i = ImportPayload.Item(title: "Lab"); i.schoologyId = "81001"; i.courseId = "7101"; i.host = me.host; i.grade = "18/20"; try s.mutate { d in ExtensionImport.apply(ImportPayload(format: ImportPayload.formatName, formatVersion: 1, courses: [.init(id: "7101", name: "Biology")], assignments: [i], account: self.me), to: &d); d.assignments[0].school?.gradeAt = at } }
        let hb = try home(), b = try store(hb, me, task: "b"), x = DeviceExchange(account: me, key: PairingKey()), t = DeviceExchangeTests.Memory()
        try scored(b, at: nil); XCTAssertTrue(GradeShare.write(snap("B", at: 9, me), to: grades(hb))); try DeviceExchange.shareGrades(true, home: hb)
        XCTAssertEqual(try x.envelope(b.data, replica: b.replica, home: hb).scores, [:]); XCTAssertEqual(b.data.assignments[0].school?.score, "18/20")
        let ha = try home(), a = try store(ha, me, task: "a"); try scored(a, at: Date()); try DeviceExchange.shareGrades(true, home: ha); try await x.run(a, via: t, home: ha); try await x.run(b, via: t, home: hb)
        XCTAssertEqual(b.data.assignments[0].school?.grade, "18/20", "still its own"); XCTAssertNotNil(b.data.assignments[0].school?.shared, "and A's beside it")
        try DeviceExchange.shareGrades(false, home: ha, now: Date().addingTimeInterval(1)); try await x.run(a, via: t, home: ha); try await x.run(b, via: t, home: hb); XCTAssertNil(b.data.assignments[0].school?.shared, "A's is gone"); XCTAssertEqual(b.data.assignments[0].school?.score, "18/20", "its own is not")
        var i = ImportPayload.Item(title: "Lab"); i.schoologyId = "81001"; i.courseId = "7101"; i.host = me.host; i.grade = "18/20"
        try b.mutate { ExtensionImport.apply(ImportPayload(format: ImportPayload.formatName, formatVersion: 1, assignments: [i], account: self.me), to: &$0) }; XCTAssertNotNil(b.data.assignments[0].school?.gradeAt, "read here again, it is this device's")
    }
    /// A device whose clock is a year ahead cannot make its reading the last word.
    func testAClockThatIsAheadDoesNotWin() async throws {
        func work(_ title: String) -> ImportPayload { var i = ImportPayload.Item(title: title); i.schoologyId = "81001"; i.host = me.host; return ImportPayload(format: ImportPayload.formatName, formatVersion: 1, assignments: [i], account: me) }
        let ha = try home(), a = try store(ha, me, task: "a"), hb = try home(), b = try store(hb, me, task: "b"), hc = try home(), c = try store(hc, me, task: "c"), x = DeviceExchange(account: me, key: PairingKey()), t = DeviceExchangeTests.Memory()
        try a.mutate { ExtensionImport.apply(work("Old name"), to: &$0, now: Date().addingTimeInterval(365 * 86400)) }; try await x.run(a, via: t, home: ha); try await x.run(c, via: t, home: hc); XCTAssertEqual(c.data.assignments.first?.title, "Old name")
        try await Task.sleep(for: .milliseconds(20)); try b.mutate { ExtensionImport.apply(work("New name"), to: &$0) }; t.files = [:]; try await x.run(b, via: t, home: hb); try await x.run(c, via: t, home: hc); XCTAssertEqual(c.data.assignments.first?.title, "New name")
    }
}
