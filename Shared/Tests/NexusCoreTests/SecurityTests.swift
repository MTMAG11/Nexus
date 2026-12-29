import XCTest
#if canImport(Security)
import Security
#endif
@testable import NexusCore

final class SecurityTests: XCTestCase {
    var dir: URL!
    override func setUp() { dir = T.temporaryDirectory() }
    override func tearDown() { try? FileManager.default.removeItem(at: dir) }

    func file(_ name: String, _ text: String) throws -> URL {
        let url = dir.appendingPathComponent(name)
        try Data(text.utf8).write(to: url)
        return url
    }
    func populated() throws -> Store {
        let store = try Store(url: dir.appendingPathComponent("nexus.sqlite"))
        try store.mutate { data in
            data.tasks = [TaskItem(title: "Private task")]
            var a = Assignment(title: "Essay")
            a.url = "https://x.schoology.com/assignment/7000001"
            data.assignments = [a]
        }
        return store
    }

    // MARK: Files and input

    func testSizeIsCheckedBeforeReading() throws {
        let big = dir.appendingPathComponent("big.nexusbackup")
        FileManager.default.createFile(atPath: big.path, contents: nil)
        let handle = try FileHandle(forWritingTo: big)
        try handle.truncate(atOffset: UInt64(Backup.maxBytes) + 1)   // Sparse: costs no disk or memory.
        try handle.close()
        XCTAssertThrowsError(try Backup.read(big)) { XCTAssertTrue($0.localizedDescription.contains("too large")) }
        XCTAssertThrowsError(try BoundedFile.read(big, limit: ExtensionImport.maxBytes))
        XCTAssertThrowsError(try BoundedFile.read(dir, limit: 10), "Folders and devices are refused")
    }

    func testImportValidation() throws {
        let many = #"{"format":"nexusdesk-import","formatVersion":1,"assignments":["# +
            Array(repeating: #"{"title":"a"}"#, count: ExtensionImport.maxItems + 1).joined(separator: ",") + "]}"
        XCTAssertThrowsError(try ExtensionImport.decode(Data(many.utf8)))
        XCTAssertThrowsError(try ExtensionImport.decode(Data(count: ExtensionImport.maxBytes + 1)))
        XCTAssertThrowsError(try ExtensionImport.decode(Data(#"{"format":"nexusdesk-import","formatVersion":1,"assignments":[{"title":7}]}"#.utf8)))

        let long = String(repeating: "a", count: 100_000)
        let item = ImportPayload.Item(schoologyId: "../../x", title: long, courseName: long, due: "9999-01-01", dueText: long,
                                      description: long, url: "https://evil.example.com/assignment/7000001",
                                      resources: [ResourceLink(title: long, url: "data:text/html,x"),
                                                  ResourceLink(title: "ok", url: "https://docs.example.com/a")])
        let result = try XCTUnwrap(ExtensionImport.imported(item, zone: nil))
        XCTAssertEqual([result.title.count, result.courseName!.count, result.details!.count, result.dueText!.count], [500, 200, 20_000, 200])
        XCTAssertNil(result.schoologyID)
        XCTAssertNil(result.url, "An assignment's own link must be on Schoology")
        XCTAssertNil(result.due)
        XCTAssertEqual(result.resources.map(\.title), ["ok"])
    }

    func testLinkRules() {
        for bad in ["javascript:alert(1)", "data:text/html,x", "file:///etc/passwd", "vbscript:x", "https://",
                    "https://schoology.com@evil.example.com/assignment/1234", "https://a.example.com/a b", "not a url"] {
            XCTAssertNil(TextNormalize.webURL(bad), bad)
        }
        XCTAssertNil(TextNormalize.schoologyURL("https://schoology.com.evil.example/assignment/1234"))
        XCTAssertNil(TextNormalize.schoologyURL("https://evilschoology.com/assignment/1234"))
        XCTAssertEqual(TextNormalize.schoologyURL("http://a.schoology.com/assignment/1234"), "https://a.schoology.com/assignment/1234")
    }

    // MARK: Backups

    func testEncryptedBackupRoundTripAndTampering() throws {
        let store = try populated()
        let url = dir.appendingPathComponent("secret.nexusbackup")
        XCTAssertThrowsError(try Backup.export(store, to: url, password: "short"))
        try Backup.export(store, to: url, password: "correct horse battery")
        let bytes = try Data(contentsOf: url)
        XCTAssertFalse(String(decoding: bytes, as: UTF8.self).contains("Private task"))
        XCTAssertTrue(Backup.isEncrypted(url))
        XCTAssertEqual(try Backup.read(url, password: "correct horse battery").data, store.data)
        XCTAssertThrowsError(try Backup.read(url)) { XCTAssertTrue($0.localizedDescription.contains("password")) }
        XCTAssertThrowsError(try Backup.read(url, password: "wrong horse battery"))

        let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        func altered(_ change: (inout [String: Any]) -> Void) throws -> URL {
            var copy = object
            change(&copy)
            let target = dir.appendingPathComponent("altered.nexusbackup")
            try JSONSerialization.data(withJSONObject: copy).write(to: target)
            return target
        }
        let sealed = try XCTUnwrap(Data(base64Encoded: object["sealed"] as! String))
        var flipped = sealed
        flipped[flipped.count / 2] ^= 1
        let cases: [(inout [String: Any]) -> Void] = [
            { $0["sealed"] = flipped.base64EncodedString() },
            { $0["sealed"] = Data(sealed.prefix(10)).base64EncodedString() },
            { $0["iterations"] = 600_001 },
            { $0["iterations"] = 2_000_000_000 },
            { $0["version"] = 2 },
        ]
        for change in cases {
            XCTAssertThrowsError(try Backup.read(altered(change), password: "correct horse battery"))
        }
    }

    func testPlainBackupsStillReadAndOldOnesAreRepaired() throws {
        let store = try populated()
        let url = dir.appendingPathComponent("plain.nexusbackup")
        try Backup.export(store, to: url)
        XCTAssertFalse(Backup.isEncrypted(url))
        XCTAssertEqual(try Backup.read(url).data, store.data)
        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int, 0o600)

        var old = try Backup.read(url)
        var feed = Assignment(title: "Old quiz", dueDate: T.day(1), hasTime: true)
        feed.origin = .ical
        feed.completedAt = T.day(1)
        feed.sources["ical"] = SourceState(firstSeen: T.day(1))
        old.data.assignments = [feed]
        old.schemaVersion = 1
        try JSONEncoder().encode(old).write(to: url)
        let repaired = try Backup.read(url).data.assignments[0]
        XCTAssertNil(repaired.completedAt)
        XCTAssertNotNil(repaired.archivedAt)
    }

    func testRestoreValidatesContents() throws {
        let store = try populated()
        let url = dir.appendingPathComponent("b.nexusbackup")
        try Backup.export(store, to: url)
        var tampered = try Backup.read(url)
        tampered.data.assignments[0].url = "file:///Applications/Calculator.app"
        tampered.data.assignments[0].resources = [ResourceLink(title: "x", url: "javascript:1")]
        try JSONEncoder().encode(tampered).write(to: url)
        let cleaned = try Backup.read(url).data.assignments[0]
        XCTAssertNil(cleaned.url)
        XCTAssertTrue(cleaned.resources.isEmpty)

        tampered.data.tasks += tampered.data.tasks   // Duplicate identifiers
        try JSONEncoder().encode(tampered).write(to: url)
        XCTAssertThrowsError(try Backup.restore(url, into: store, safetyDirectory: dir))
        tampered.data.tasks = [TaskItem(title: String(repeating: "x", count: 600_000))]
        try JSONEncoder().encode(tampered).write(to: url)
        XCTAssertThrowsError(try Backup.restore(url, into: store, safetyDirectory: dir))
        XCTAssertEqual(store.data.tasks.map(\.title), ["Private task"])
        XCTAssertThrowsError(try Backup.read(file("deep.nexusbackup", String(repeating: "[", count: 5000))))
    }

    /// Bookmarks come back as they were; an address that is no web page does not.
    func testBookmarksInABackup() throws {
        let store = try populated(), url = dir.appendingPathComponent("b.nexusbackup")
        func mark(_ u: String, _ kind: String) -> Bookmark { Bookmark(id: Bookmark.id(u, folder: kind == "folder" ? "7" : nil, school: "1"), title: "T", url: u, kind: kind, courseID: nil, school: "1", folder: kind == "folder" ? "7" : nil, color: "blue", path: ["Unit 1"], addedAt: Date(timeIntervalSince1970: 1_800_000_000)) }
        let good = [mark("https://school.example/page/1", "page"), mark("", "folder")]
        try store.mutate { $0.preferences.bookmarks = good }
        try Backup.export(store, to: url); XCTAssertEqual(try Backup.read(url).data.preferences.bookmarks, good)
        try store.mutate { $0.preferences.bookmarks = nil }; _ = try Backup.restore(url, into: store, safetyDirectory: dir); XCTAssertEqual(store.data.preferences.bookmarks, good)
        var file = try Backup.read(url); file.data.preferences.bookmarks = good + [mark("file:///etc/hosts", "page"), good[0]]
        try JSONEncoder().encode(file).write(to: url); XCTAssertEqual(try Backup.read(url).data.preferences.bookmarks, good)
    }

    func testRestoredSettingsAreBroughtIntoRange() throws {
        let store = try populated()
        let url = dir.appendingPathComponent("b.nexusbackup")
        try Backup.export(store, to: url)
        var file = try Backup.read(url)
        file.data.preferences.icalRefreshMinutes = .max
        file.data.preferences.morningHour = 99
        file.data.tasks[0].recurrence = RecurrenceRule(frequency: .yearly)
        file.data.tasks[0].recurrence?.interval = .max
        try JSONEncoder().encode(file).write(to: url)
        let data = try Backup.read(url).data
        XCTAssertEqual([data.preferences.icalRefreshMinutes, data.preferences.morningHour, data.tasks[0].recurrence!.interval], [1440, 23, 1000])
    }

    // MARK: Database upgrade

    func testUpgradeRepairsAutoCompletionAndKeepsACopy() throws {
        let url = dir.appendingPathComponent("nexus.sqlite")
        var auto = Assignment(title: "Auto filed", dueDate: T.day(1), hasTime: true)
        auto.origin = .ical
        auto.completedAt = T.day(1)
        auto.sources["ical"] = SourceState(firstSeen: T.day(1))
        var real = auto
        real.id = UUID()
        real.title = "Really done"
        real.completedAt = T.day(2)
        var allDay = Assignment(title: "All day", dueDate: T.day(20))
        allDay.origin = .ical
        allDay.sources["ical"] = SourceState(firstSeen: T.day(1))
        do {
            let v1 = try Store(url: url, migrations: Array(Migration.all.prefix(1)))
            try v1.mutate { $0.assignments = [auto, real, allDay] }
        }
        XCTAssertEqual(try Store.snapshot(of: url).assignments.count, 3, "The bridge can read before the app upgrades")
        let upgraded = try Store(url: url).data.assignments
        XCTAssertNil(upgraded[0].completedAt)
        XCTAssertTrue(upgraded[0].isArchived)
        XCTAssertEqual(upgraded[1].completedAt, T.day(2), "Work you completed stays completed")
        XCTAssertTrue(SchoolTime.isDayAnchor(upgraded[2].dueDate!))
        let copy = dir.appendingPathComponent("nexus.pre-migration-v1.sqlite")
        XCTAssertTrue(FileManager.default.fileExists(atPath: copy.path))
    }

    // MARK: Keychain

    #if canImport(Security)
    /// An in-memory keychain whose calls can be made to fail.
    final class Fake {
        var value: Data?
        var fail: OSStatus?
        var calls: [String] = []
        var added: [String: Any] = [:]
        var api: KeychainCalls {
            KeychainCalls(
                copy: { _, result in
                    guard let value = self.value else { return errSecItemNotFound }
                    result?.pointee = value as CFData
                    return self.fail ?? errSecSuccess
                },
                add: { item in
                    self.calls.append("add")
                    if let fail = self.fail { return fail }
                    self.added = item as! [String: Any]
                    self.value = self.added[kSecValueData as String] as? Data
                    return errSecSuccess
                },
                update: { _, change in
                    self.calls.append("update")
                    if self.value == nil { return errSecItemNotFound }
                    if let fail = self.fail { return fail }
                    self.value = (change as! [String: Any])[kSecValueData as String] as? Data
                    return errSecSuccess
                },
                delete: { _ in
                    self.calls.append("delete")
                    self.value = nil
                    return errSecSuccess
                })
        }
    }

    func testKeychainStoresUpdatesAndKeepsTheOldValueOnFailure() throws {
        let fake = Fake()
        let store = SecretStore(service: "s", account: "a", label: "l", calls: fake.api)
        XCTAssertNil(try store.read())
        try store.write("first")
        XCTAssertEqual(fake.calls, ["update", "add"])
        XCTAssertEqual(fake.added[kSecAttrSynchronizable as String] as? Bool, false)
        try store.write("second")
        XCTAssertEqual(try store.read(), "second")
        XCTAssertFalse(fake.calls.contains("delete"), "Replacing never removes first")

        fake.fail = errSecAuthFailed
        XCTAssertThrowsError(try store.write("third")) { XCTAssertFalse($0.localizedDescription.contains("third")) }
        XCTAssertThrowsError(try store.read())
        fake.fail = nil
        XCTAssertEqual(try store.read(), "second")
        try store.write(nil)
        XCTAssertNil(try store.read())
    }

    func testKeychainIsAskedOnlyOnce() throws {
        let fake = Fake()
        fake.value = Data("saved".utf8)
        var reads = 0
        var api = fake.api
        let copy = api.copy
        api.copy = { reads += 1; return copy($0, $1) }
        let secret = CachedSecret(SecretStore(service: "s", account: "a", label: "l", calls: api))

        fake.fail = errSecUserCanceled
        XCTAssertThrowsError(try secret.read(), "A refusal is reported")
        fake.fail = nil
        XCTAssertEqual(try secret.read(), "saved", "and is not remembered")
        for _ in 1...5 { XCTAssertEqual(try secret.read(), "saved") }
        XCTAssertEqual(reads, 2)

        fake.fail = errSecAuthFailed
        XCTAssertThrowsError(try secret.write("new"))
        XCTAssertEqual(try secret.read(), "saved")
        fake.fail = nil
        try secret.write("new")
        XCTAssertEqual(try secret.read(), "new")
        try secret.write(nil)
        XCTAssertNil(try secret.read())
        XCTAssertEqual(reads, 2)
    }

    /// Against the real login keychain, with a throwaway item that is removed afterwards.
    func testRealKeychainRoundTrip() throws {
        let store = SecretStore(service: "com.nexusdesk.tests.\(UUID().uuidString)", account: "a", label: "Nexus Desk test item")
        do { try store.write("one") }
        catch { throw XCTSkip("No usable keychain here: \(error.localizedDescription)") }
        defer { try? store.write(nil) }
        XCTAssertEqual(try store.read(), "one")
        try store.write("two")
        XCTAssertEqual(try store.read(), "two")
        try store.write(nil)
        XCTAssertNil(try store.read())
    }
    #endif
}
