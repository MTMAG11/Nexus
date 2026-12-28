import XCTest
@testable import NexusCore

final class GradeShareTests: XCTestCase {
    let acct = SyncAccount(host: "school.schoology.com", userId: "111")
    private var root: URL!
    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("grades-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
    override func tearDown() { try? FileManager.default.removeItem(at: root) }
    private var inbox: URL { root.appendingPathComponent("Inbox") }
    private var kept: URL { root.appendingPathComponent("Grades") }

    private func vectors() throws -> [String: Any] {
        let url = URL(fileURLWithPath: here(#filePath)).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Contracts/grade-share-vectors.json")
        return try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
    }
    private func data(_ any: Any) throws -> Data { try JSONSerialization.data(withJSONObject: any, options: [.fragmentsAllowed]) }

    func testSharedVectors() throws {
        let doc = try vectors()
        for v in doc["valid"] as! [[String: Any]] {
            let raw = try data(v["snapshot"]!)
            let snap = try XCTUnwrap(GradeShare.validate(raw), v["name"] as! String)
            XCTAssertEqual(snap, try JSONDecoder().decode(GradeSnapshot.self, from: raw), "unchanged: \(v["name"]!)")
        }
        for v in doc["refused"] as! [[String: Any]] {
            XCTAssertNil(GradeShare.validate(try data(v["snapshot"]!)), v["why"] as! String)
        }
    }

    func testStageDrainReplaceAndErase() throws {
        let good = try data((try vectors()["valid"] as! [[String: Any]])[0]["snapshot"]!)
        XCTAssertTrue(GradeShare.stage(good, account: acct, inbox: inbox))
        XCTAssertNil(GradeShare.read(in: kept), "staging alone keeps nothing")
        XCTAssertTrue(GradeShare.drain(inbox: inbox, linked: acct, into: kept))
        let snap = try XCTUnwrap(GradeShare.read(in: kept))
        XCTAssertEqual(snap.courses["7100"]?.letter, "A-")
        XCTAssertEqual(snap.courses["7100"]?.trend ?? 0, 3.2, accuracy: 0.001)
        // the file is private to the user
        let perms = try FileManager.default.attributesOfItem(atPath: kept.appendingPathComponent("grades.json").path)[.posixPermissions] as? Int
        XCTAssertEqual(perms, 0o600)
        // an older snapshot never replaces a newer one
        var older = snap; older.at -= 1000; older.courses = [:]
        XCTAssertTrue(GradeShare.stage(try JSONEncoder().encode(older), account: acct, inbox: inbox))
        XCTAssertFalse(GradeShare.drain(inbox: inbox, linked: acct, into: kept))
        XCTAssertEqual(GradeShare.read(in: kept)?.courses.count, 1)
        // turning sharing off in the extension erases what is held
        GradeShare.stageClear(account: acct, inbox: inbox)
        XCTAssertTrue(GradeShare.drain(inbox: inbox, linked: acct, into: kept))
        XCTAssertNil(GradeShare.read(in: kept))
    }

    func testBadSnapshotIsNeverStaged() throws {
        XCTAssertFalse(GradeShare.stage(Data("{\"v\":1}".utf8), account: acct, inbox: inbox))
        XCTAssertFalse(FileManager.default.fileExists(atPath: inbox.appendingPathComponent("Grades/snapshot.json").path))
    }

    func testBridgeRefusesGradesUntilLinked() throws {
        let body = try data(["type": "grades", "protocol": 3, "action": "put", "grades": (try vectors()["valid"] as! [[String: Any]])[0]["snapshot"]!])
        let reply = BridgeHost.handle(body, database: root.appendingPathComponent("nexus.sqlite"), inbox: inbox)
        XCTAssertFalse(reply.ok)
        XCTAssertEqual(reply.code, "not-linked")
        XCTAssertNil(GradeShare.read(in: kept))
        XCTAssertFalse(FileManager.default.fileExists(atPath: inbox.appendingPathComponent("Grades/snapshot.json").path))
    }
}

/// Grades belong to one Schoology account. A stale tab, another account or a transfer staged before the link changed never
/// reaches or erases what Desk holds.
final class GradeAccountTests: XCTestCase {
    let a = SyncAccount(host: "school.schoology.com", userId: "111"), b = SyncAccount(host: "school.schoology.com", userId: "222")
    var root: URL!
    var inbox: URL { root.appendingPathComponent("Inbox") }
    var folder: URL { root.appendingPathComponent("Grades") }
    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("grade-account-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
    override func tearDown() { try? FileManager.default.removeItem(at: root) }

    func snapshot(_ at: Double = 5000) -> [String: Any] {
        ["v": 1, "at": at, "courses": ["7101": ["period": "S1", "letter": "A", "pct": 95, "at": 1, "src": "schoology", "series": [], "changes": []]]]
    }
    /// Desk linked to `linked` (or not linked at all), asked by `who`.
    func send(_ action: String, as who: SyncAccount?, linked: SyncAccount?, at: Double = 5000) throws -> BridgeHost.Response {
        let db = root.appendingPathComponent("nexus.sqlite"), store = try Store(url: db)
        try store.mutate { $0.syncLink = linked.map { SyncLink(account: $0, now: Date()) } }
        var body: [String: Any] = ["type": "grades", "protocol": 3, "action": action]
        if action == "put" { body["grades"] = snapshot(at) }
        if let who { body["account"] = ["host": who.host, "userId": who.userId] }
        return BridgeHost.handle(try JSONSerialization.data(withJSONObject: body), database: db, inbox: inbox)
    }

    func testAnotherAccountsGradesAreRefusedAndNothingChanges() throws {
        XCTAssertTrue(try send("put", as: a, linked: a).ok)
        XCTAssertTrue(GradeShare.drain(inbox: inbox, linked: a, into: folder))
        let wrong = try send("put", as: b, linked: a)
        XCTAssertFalse(wrong.ok); XCTAssertEqual(wrong.code, "other-account")
        XCTAssertFalse(GradeShare.drain(inbox: inbox, linked: a, into: folder), "nothing was staged")
        XCTAssertEqual(GradeShare.read(in: folder)?.account, a, "what was held is untouched")
        XCTAssertEqual(try send("put", as: nil, linked: a).code, "other-account", "a request with no account is refused")
        XCTAssertEqual(try send("put", as: a, linked: nil).code, "not-linked")
    }
    func testClearOnlyErasesTheRequestersOwnGrades() throws {
        _ = try send("put", as: a, linked: a); GradeShare.drain(inbox: inbox, linked: a, into: folder)
        XCTAssertEqual(try send("clear", as: b, linked: a).code, "other-account")
        XCTAssertFalse(GradeShare.drain(inbox: inbox, linked: a, into: folder)); XCTAssertNotNil(GradeShare.read(in: folder), "another account cannot erase them")
        // consent withdrawn by the owner of the grades after Desk was unlinked: still honoured
        XCTAssertTrue(try send("clear", as: a, linked: nil).ok)
        XCTAssertTrue(GradeShare.drain(inbox: inbox, linked: nil, into: folder)); XCTAssertNil(GradeShare.read(in: folder))
    }
    func testATransferStagedBeforeTheLinkChangedIsDroppedAndHeldGradesSurvive() throws {
        _ = try send("put", as: a, linked: a); GradeShare.drain(inbox: inbox, linked: a, into: folder)
        _ = try send("put", as: a, linked: a, at: 6000)       // staged, then the link moves to b before the app files it
        XCTAssertFalse(GradeShare.drain(inbox: inbox, linked: b, into: folder))
        XCTAssertEqual(GradeShare.read(in: folder)?.account, a, "not replaced or erased by a mismatched transfer")
        XCTAssertFalse(FileManager.default.fileExists(atPath: inbox.appendingPathComponent("Grades/snapshot.json").path), "and the stale transfer is gone")
    }
    func testAnOlderSnapshotOfTheSameAccountDoesNotReplaceANewerOne() throws {
        _ = try send("put", as: a, linked: a, at: 9000); GradeShare.drain(inbox: inbox, linked: a, into: folder)
        _ = try send("put", as: a, linked: a, at: 5000)
        XCTAssertFalse(GradeShare.drain(inbox: inbox, linked: a, into: folder)); XCTAssertEqual(GradeShare.read(in: folder)?.at, 9000)
    }
}
