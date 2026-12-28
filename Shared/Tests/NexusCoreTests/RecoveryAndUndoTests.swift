import XCTest
@testable import NexusCore

final class RecoveryAndUndoTests: XCTestCase {
    private func temp() -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("nx-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    func testBackupsAreDescribedWithDateEncryptionAndChecks() throws {
        let dir = temp(); defer { try? FileManager.default.removeItem(at: dir) }
        let store = try Store(url: dir.appendingPathComponent("db.sqlite"))
        try store.mutate { $0.assignments = [Assignment(title: "A")]; $0.workSessions = [WorkSession(start: Date(), end: Date().addingTimeInterval(3600))] }
        let plain = dir.appendingPathComponent("plain.nexusbackup")
        let sealed = dir.appendingPathComponent("sealed.nexusbackup")
        let broken = dir.appendingPathComponent("broken.nexusbackup")
        try Backup.export(store, to: plain)
        try Backup.export(store, to: sealed, password: "correct horse battery")
        try Data("not a backup".utf8).write(to: broken)
        let a = Recovery.inspect(plain)
        XCTAssertEqual([a.valid, a.encrypted], [true, false])
        XCTAssertTrue(a.summary.contains("1 assignments"))
        XCTAssertTrue(a.summary.contains("1 work sessions"))
        let b = Recovery.inspect(sealed)
        XCTAssertEqual([b.valid, b.encrypted], [nil, true], "an encrypted backup is not claimed valid without its password")
        XCTAssertEqual(Recovery.inspect(sealed, password: "correct horse battery").valid, true)
        XCTAssertEqual(Recovery.inspect(sealed, password: "wrong password!!").valid, false)
        let c = Recovery.inspect(broken)
        XCTAssertEqual(c.valid, false)
        XCTAssertFalse(c.summary.isEmpty)
    }

    func testTheDatabaseIsOnlyReplacedByABackupThatChecksOut() throws {
        let dir = temp(); defer { try? FileManager.default.removeItem(at: dir) }
        let db = dir.appendingPathComponent("db.sqlite")
        var store: Store! = try Store(url: db)
        try store.mutate { $0.assignments = [Assignment(title: "Keep me")] }
        let broken = dir.appendingPathComponent("broken.nexusbackup")
        try Data("{\"format\":\"nexusdesk-backup\"}".utf8).write(to: broken)
        XCTAssertThrowsError(try Recovery.recover(database: db, from: broken))
        XCTAssertEqual(try Store(url: db).data.assignments.map(\.title), ["Keep me"], "the existing data is untouched when the backup is bad")
        let good = dir.appendingPathComponent("good.nexusbackup")
        try store.mutate { $0.assignments = [Assignment(title: "Older state")] }
        try Backup.export(store, to: good)
        try store.mutate { $0.assignments = [Assignment(title: "Newer state")] }
        #if os(Windows)
        store = nil      // Windows moves no file that is open
        #endif
        let kept = try Recovery.recover(database: db, from: good)
        XCTAssertEqual(try Store(url: db).data.assignments.map(\.title), ["Older state"])
        XCTAssertTrue(FileManager.default.fileExists(atPath: kept.path), "the replaced database is kept")
    }

    func testBackupsWithImpossibleSessionsAreRefused() throws {
        let dir = temp(); defer { try? FileManager.default.removeItem(at: dir) }
        let store = try Store(url: dir.appendingPathComponent("db.sqlite"))
        var s = WorkSession(start: Date(), end: Date().addingTimeInterval(3600)); s.actualMinutes = 99999
        try store.mutate { $0.workSessions = [s] }
        let file = dir.appendingPathComponent("b.nexusbackup")
        try Backup.export(store, to: file)
        XCTAssertThrowsError(try Backup.read(file))
    }

    // MARK: Undo policy

    func testUndoingACreationRemovesWhatYouMadeButKeepsWhatASyncThenFoundInIt() {
        let before = AppData()
        var data = before
        data.assignments = [Assignment(title: "Mine")]
        let change = UndoChange(before: before, after: data)
        var untouched = data
        change.revert(&untouched)
        XCTAssertTrue(untouched.assignments.isEmpty, "a record only you made goes away")
        var synced = data
        synced.assignments[0].sources["browserExtension"] = SourceState(firstSeen: Date())
        change.revert(&synced)
        XCTAssertEqual(synced.assignments.count, 1, "once Schoology has it too, undo does not delete the sync")
    }

    func testUndoingAnEditKeepsWhatASyncChangedMeanwhile() {
        var base = AppData()
        base.assignments = [Assignment(title: "Essay", dueDate: Date(timeIntervalSince1970: 1_800_000_000))]
        var edited = base
        edited.assignments[0].notes = "my note"
        let change = UndoChange(before: base, after: edited)
        var later = edited
        later.assignments[0].title = "Essay (revised by teacher)"
        change.revert(&later)
        XCTAssertEqual(later.assignments[0].notes, "")
        XCTAssertEqual(later.assignments[0].title, "Essay (revised by teacher)")
    }

    func testUndoingAnEditIsRefusedWhereASyncOverwroteIt() {
        var base = AppData()
        base.assignments = [Assignment(title: "Essay")]
        var edited = base
        edited.assignments[0].notes = "mine"
        let change = UndoChange(before: base, after: edited)
        var later = edited
        later.assignments[0].notes = "someone else's later value"
        change.revert(&later)
        XCTAssertEqual(later.assignments[0].notes, "someone else's later value")
    }

    func testSessionsCanBeUndoneToo() {
        let before = AppData()
        var data = before
        data.workSessions = [WorkSession(start: Date(), end: Date().addingTimeInterval(3600))]
        XCTAssertFalse(UndoChange(before: before, after: data).isEmpty)
        var current = data
        UndoChange(before: before, after: data).revert(&current)
        XCTAssertTrue(current.workSessions.isEmpty)
    }
}
