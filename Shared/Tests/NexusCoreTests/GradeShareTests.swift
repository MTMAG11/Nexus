import XCTest
@testable import NexusCore

final class GradeShareTests: XCTestCase {
    private var root: URL!
    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("grades-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
    override func tearDown() { try? FileManager.default.removeItem(at: root) }
    private var inbox: URL { root.appendingPathComponent("Inbox") }
    private var kept: URL { root.appendingPathComponent("Grades") }

    private func vectors() throws -> [String: Any] {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Contracts/grade-share-vectors.json")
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
        XCTAssertTrue(GradeShare.stage(good, inbox: inbox))
        XCTAssertNil(GradeShare.read(in: kept), "staging alone keeps nothing")
        XCTAssertTrue(GradeShare.drain(inbox: inbox, into: kept))
        let snap = try XCTUnwrap(GradeShare.read(in: kept))
        XCTAssertEqual(snap.courses["7100"]?.letter, "A-")
        XCTAssertEqual(snap.courses["7100"]?.trend ?? 0, 3.2, accuracy: 0.001)
        // the file is private to the user
        let perms = try FileManager.default.attributesOfItem(atPath: kept.appendingPathComponent("grades.json").path)[.posixPermissions] as? Int
        XCTAssertEqual(perms, 0o600)
        // an older snapshot never replaces a newer one
        var older = snap; older.at -= 1000; older.courses = [:]
        XCTAssertTrue(GradeShare.stage(try JSONEncoder().encode(older), inbox: inbox))
        XCTAssertFalse(GradeShare.drain(inbox: inbox, into: kept))
        XCTAssertEqual(GradeShare.read(in: kept)?.courses.count, 1)
        // turning sharing off in the extension erases what is held
        GradeShare.stageClear(inbox: inbox)
        XCTAssertTrue(GradeShare.drain(inbox: inbox, into: kept))
        XCTAssertNil(GradeShare.read(in: kept))
    }

    func testBadSnapshotIsNeverStaged() throws {
        XCTAssertFalse(GradeShare.stage(Data("{\"v\":1}".utf8), inbox: inbox))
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
