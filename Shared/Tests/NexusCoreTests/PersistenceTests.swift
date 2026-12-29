import XCTest
@testable import NexusCore

final class PersistenceTests: XCTestCase {
    var dir: URL!
    override func setUp() { dir = T.temporaryDirectory() }
    override func tearDown() { try? FileManager.default.removeItem(at: dir) }
    var dbURL: URL { dir.appendingPathComponent("nexus.sqlite") }

    func populate(_ store: Store) throws {
        try store.mutate { data in
            data.tasks.append(TaskItem(title: "One", dueDate: T.day(15, 9), hasTime: true))
            data.projects.append(Project(name: "Rocket"))
            data.notes.append(Note(title: "Idea"))
            data.assignments.append(Assignment(title: "Essay"))
            data.preferences.onboardingDone = true
        }
    }

    func testRoundTripUpdateAndDelete() throws {
        let store = try Store(url: dbURL)
        try populate(store)
        var reopened = try Store(url: dbURL)
        XCTAssertEqual(reopened.data, store.data)
        try reopened.mutate { $0.tasks[0].title = "Two"; $0.notes.removeAll() }
        XCTAssertGreaterThan(reopened.data.tasks[0].modifiedAt, reopened.data.tasks[0].createdAt)
        reopened = try Store(url: dbURL)
        XCTAssertEqual(reopened.data.tasks.map(\.title), ["Two"])
        XCTAssertTrue(reopened.data.notes.isEmpty)
    }

    func testFailedMutationChangesNothing() throws {
        let store = try Store(url: dbURL)
        try populate(store)
        struct Boom: Error {}
        XCTAssertThrowsError(try store.mutate { data in data.tasks.removeAll(); throw Boom() })
        XCTAssertEqual(store.data.tasks.count, 1)
        XCTAssertEqual(try Store(url: dbURL).data.tasks.count, 1)
    }

    /// The disk is full, or something else holds the file: the change fails whole, in memory too, and the next one works.
    func testAFullDiskChangesNothing() throws {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".sqlite"); defer { try? FileManager.default.removeItem(at: u) }
        let store = try Store(url: u); try store.mutate { $0.tasks = [TaskItem(title: "first")] }; let was = store.data
        let pages = Int(String(decoding: try store.db.query("PRAGMA page_count")[0][0], as: UTF8.self))!
        try store.db.execute("PRAGMA max_page_count = \(pages + 2)")
        XCTAssertThrowsError(try store.mutate { d in d.tasks[0].title = "changed"; for i in 0..<500 { d.tasks.append(TaskItem(title: "\(i) " + String(repeating: "x", count: 400))) } }) { XCTAssertTrue("\($0)".contains("no room left") || ($0 as? StoreError)?.localizedDescription.contains("no room left") == true, "\($0)") }
        XCTAssertEqual(store.data, was); XCTAssertEqual(try Store.snapshot(of: u).tasks, was.tasks)
        try store.db.execute("PRAGMA max_page_count = 100000"); try store.mutate { $0.tasks[0].title = "after" }; XCTAssertEqual(try Store.snapshot(of: u).tasks.map(\.title), ["after"])
    }

    func testUnreadableRecordIsKeptAndReported() throws {
        do { try populate(try Store(url: dbURL)) }
        let db = try SQLiteDB(path: dbURL.path)
        try db.execute("INSERT INTO records VALUES ('task', 'bad', CAST('{\"nope\":1}' AS BLOB))")
        let store = try Store(url: dbURL)
        XCTAssertEqual(store.loadWarnings.count, 1)
        try store.mutate { $0.tasks.removeAll() }
        XCTAssertEqual(try db.query("SELECT id FROM records WHERE id = 'bad'").count, 1)
    }

    func testMigrationRunsOnceAndKeepsACopy() throws {
        do { try populate(try Store(url: dbURL)) }
        var runs = 0
        let next = Migration.all + [Migration { db in runs += 1; try db.execute("CREATE TABLE extra (x)") }]
        XCTAssertEqual(try Store(url: dbURL, migrations: next).data.tasks.count, 1)
        _ = try Store(url: dbURL, migrations: next)
        XCTAssertEqual(runs, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: dir.appendingPathComponent("nexus.pre-migration-v\(Store.currentSchemaVersion).sqlite").path))
        XCTAssertThrowsError(try Store(url: dbURL), "An older app must not open a newer database")
    }

    func testFailedMigrationRollsBack() throws {
        do { try populate(try Store(url: dbURL)) }
        let broken = Migration.all + [Migration { db in try db.execute("DELETE FROM records"); try db.execute("nonsense") }]
        XCTAssertThrowsError(try Store(url: dbURL, migrations: broken))
        XCTAssertEqual(try Store(url: dbURL).data.tasks.count, 1)
    }

    func testBackupAndRestore() throws {
        let store = try Store(url: dbURL)
        try populate(store)
        let file = dir.appendingPathComponent("b.nexusbackup")
        try Backup.export(store, to: file)
        let saved = store.data
        try store.mutate { $0.tasks.removeAll(); $0.projects[0].name = "Changed" }
        let safety = try Backup.restore(file, into: store, safetyDirectory: dir.appendingPathComponent("safety"))
        XCTAssertEqual(store.data.tasks, saved.tasks)
        XCTAssertEqual(try Store(url: dbURL).data.projects[0].name, "Rocket")
        XCTAssertEqual(try Backup.read(safety).data.projects[0].name, "Changed")
    }

    func testDamagedBackupIsRefused() throws {
        let store = try Store(url: dbURL)
        try populate(store)
        for text in ["junk", #"{"format":"nexusdesk-backup","schemaVersion":1}"#, #"{"format":"nexusdesk-backup","schemaVersion":99}"#] {
            let file = dir.appendingPathComponent("bad")
            try Data(text.utf8).write(to: file)
            XCTAssertThrowsError(try Backup.restore(file, into: store, safetyDirectory: dir))
        }
        XCTAssertEqual(store.data.tasks.count, 1)
    }

    func testAutoBackupOncePerDayAndPrunes() throws {
        let store = try Store(url: dbURL)
        let backups = dir.appendingPathComponent("Backups")
        for d in 1...5 { try Backup.autoBackup(store, directory: backups, keep: 3, now: T.day(d, 12)) }
        try Backup.autoBackup(store, directory: backups, keep: 3, now: T.day(5, 13))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: backups.path).count, 3)
    }

    func testBridgePreviewsAndQueuesWithoutWritingDatabase() throws {
        do { try populate(try Store(url: dbURL)) }
        let inbox = dir.appendingPathComponent("Inbox")
        let before = try Data(contentsOf: dbURL)
        let message = #"{"type":"TYPE","payload":{"format":"nexusdesk-import","formatVersion":1,"assignments":[{"title":"Quiz","due":"2026-12-18"}]}}"#
        func send(_ type: String) -> BridgeHost.Response {
            BridgeHost.handle(Data(message.replacingOccurrences(of: "TYPE", with: type).utf8), database: dbURL, inbox: inbox)
        }
        XCTAssertEqual(send("preview").statuses, ["new"])
        XCTAssertEqual(send("import").queued, 1)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: inbox.path).count, 1)
        XCTAssertEqual(try Data(contentsOf: dbURL), before)
        XCTAssertFalse(send("erase").ok)
        XCTAssertFalse(BridgeHost.handle(Data("x".utf8), database: dbURL, inbox: inbox).ok)
    }
}
