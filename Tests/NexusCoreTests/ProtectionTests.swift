import XCTest
@testable import NexusCore

final class ProtectionTests: XCTestCase {
    var dir: URL!
    var database: URL { dir.appendingPathComponent("nexus.sqlite") }
    var backups: URL { dir.appendingPathComponent("Backups") }
    let password = "correct horse battery"
    override func setUp() { dir = T.temporaryDirectory() }
    override func tearDown() { try? FileManager.default.removeItem(at: dir) }

    func populated() throws -> Store {
        let store = try Store(url: database)
        try store.mutate { $0.tasks = [TaskItem(title: "Private task")] }
        return store
    }
    func contents(_ url: URL) throws -> String { String(decoding: try Data(contentsOf: url), as: UTF8.self) }
    func autoBackups() -> [URL] { Recovery.backups(in: backups) }

    func testAutomaticBackupsAreEncryptedAndNeedThePassword() throws {
        let store = try populated()
        let protection = try Backup.makeProtection(password: password)
        try store.mutate { $0.preferences.backupProtection = protection }
        try Backup.autoBackup(store, directory: backups, now: T.day(14))
        let file = try XCTUnwrap(autoBackups().first)
        XCTAssertTrue(Backup.isEncrypted(file))
        XCTAssertFalse(try contents(file).contains("Private task"))
        XCTAssertEqual(try Backup.read(file, password: password).data.tasks.map(\.title), ["Private task"])
        XCTAssertThrowsError(try Backup.read(file, password: "wrong password"))
        XCTAssertThrowsError(try Backup.read(file))
    }

    func testTamperingWithAnAutomaticBackupIsDetected() throws {
        let store = try populated()
        let file = dir.appendingPathComponent("x.nexusbackup")
        try Backup.export(store, to: file, protection: try Backup.makeProtection(password: password))
        for field in ["sealed", "oneTimeKey", "lockedPrivateKey", "salt"] {
            var envelope = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
            var bytes = try XCTUnwrap(Data(base64Encoded: envelope[field] as! String))
            bytes[bytes.count - 1] ^= 1
            envelope[field] = bytes.base64EncodedString()
            let altered = dir.appendingPathComponent("altered-\(field).nexusbackup")
            try JSONSerialization.data(withJSONObject: envelope).write(to: altered)
            XCTAssertThrowsError(try Backup.read(altered, password: password), field)
        }
    }

    func testExistingPlaintextCopiesAreEncryptedInPlace() throws {
        let store = try populated()
        try Backup.autoBackup(store, directory: backups, now: T.day(13))
        try Backup.autoBackup(store, directory: backups, now: T.day(14))
        let exported = backups.appendingPathComponent("my-own-export.nexusbackup")
        try Backup.export(store, to: exported)
        let protection = try Backup.makeProtection(password: password)
        XCTAssertEqual(try Backup.protectExisting(in: backups, with: protection, password: password), 2)
        XCTAssertFalse(Backup.isEncrypted(exported), "Files you exported yourself are left alone")
        for url in autoBackups() where url.lastPathComponent.hasPrefix("auto-") {
            XCTAssertEqual(try Backup.read(url, password: password).data.tasks.count, 1)
        }
        XCTAssertEqual(try Backup.protectExisting(in: backups, with: protection, password: password), 0)
    }

    func testAWrongPasswordNeverReplacesACopy() throws {
        let store = try populated()
        try Backup.autoBackup(store, directory: backups, now: T.day(14))
        let before = try contents(autoBackups()[0])
        let protection = try Backup.makeProtection(password: password)
        XCTAssertThrowsError(try Backup.protectExisting(in: backups, with: protection, password: "not the password"))
        XCTAssertEqual(try contents(autoBackups()[0]), before)
    }

    func testRestoringKeepsProtectionOnAndOldBackupsReadable() throws {
        let store = try populated()
        let plain = dir.appendingPathComponent("old.nexusbackup")
        try Backup.export(store, to: plain)
        let manual = dir.appendingPathComponent("manual.nexusbackup")
        try Backup.export(store, to: manual, password: password)
        let protection = try Backup.makeProtection(password: password)
        try store.mutate { $0.preferences.backupProtection = protection }
        let safety = try Backup.restore(plain, into: store, safetyDirectory: backups)
        XCTAssertEqual(store.data.preferences.backupProtection, protection)
        XCTAssertTrue(Backup.isEncrypted(safety))
        XCTAssertEqual(try Backup.read(manual, password: password).data.tasks.count, 1)
    }

    func testRecoveryKeepsTheDamagedDatabase() throws {
        let file = dir.appendingPathComponent("good.nexusbackup")
        do { try Backup.export(try populated(), to: file) }
        try Data("this is not a database".utf8).write(to: database)
        XCTAssertThrowsError(try Store(url: database))
        let kept = try Recovery.recover(database: database, from: file)
        XCTAssertEqual(try contents(kept), "this is not a database")
        XCTAssertEqual(try Store(url: database).data.tasks.map(\.title), ["Private task"])
    }

    func testRecoveryTouchesNothingWhenTheBackupIsBad() throws {
        try Data("broken".utf8).write(to: database)
        let bad = dir.appendingPathComponent("bad.nexusbackup")
        try Data("nope".utf8).write(to: bad)
        XCTAssertThrowsError(try Recovery.recover(database: database, from: bad))
        XCTAssertEqual(try contents(database), "broken")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.contains("damaged") }, [])
    }
}
