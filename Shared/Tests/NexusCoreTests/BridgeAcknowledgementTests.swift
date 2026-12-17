import XCTest
@testable import NexusCore

/// The request side of the bridge: what is queued, acknowledged and never read outside the inbox.
final class BridgeAcknowledgementTests: XCTestCase {
    var dir: URL!
    var inbox: URL { dir.appendingPathComponent("Inbox") }
    var database: URL { dir.appendingPathComponent("nexus.sqlite") }
    override func setUp() { dir = T.temporaryDirectory() }
    override func tearDown() { try? FileManager.default.removeItem(at: dir) }

    func testDeeplyNestedInputIsRefused() {
        let bomb = Data((String(repeating: "[", count: 100_000) + String(repeating: "]", count: 100_000)).utf8)
        XCTAssertFalse(BridgeHost.handle(bomb, database: database, inbox: inbox).ok)
        XCTAssertThrowsError(try ExtensionImport.decode(bomb))
    }

    // MARK: Acknowledgement lifecycle

    func request(_ type: String, titles: [String] = ["Essay"], batches: [String] = []) throws -> BridgeHost.Response {
        var object: [String: Any] = ["type": type]
        if type == "status" { object["batches"] = batches }
        else {
            object["payload"] = ["format": "nexusdesk-import", "formatVersion": 1, "assignments": titles.enumerated().map {
                ["schoologyId": "700000\($0.offset)", "title": $0.element, "due": "2026-12-18"]
            }] as [String: Any]
        }
        return BridgeHost.handle(try JSONSerialization.data(withJSONObject: object), database: database, inbox: inbox, now: T.day(14))
    }
    func apply(_ store: Store) -> (ImportPayload) throws -> SyncRun {
        { payload in try store.mutate { ExtensionImport.apply(payload, to: &$0, now: T.day(14), calendar: T.calendar) } }
    }
    func status(_ batch: String) throws -> ImportReceipt.Status? { try request("status", batches: [batch]).receipts?[batch]?.status }

    func testQueuedIsNotImportedUntilTheAppSaysSo() throws {
        let store = try Store(url: database)
        let reply = try request("import", titles: ["Essay", ""])
        let batch = try XCTUnwrap(reply.batch)
        XCTAssertEqual(try status(batch), .queued)
        XCTAssertTrue(try Store.snapshot(of: database).assignments.isEmpty)

        Inbox.process(inbox, apply: apply(store))
        let receipt = try XCTUnwrap(try request("status", batches: [batch]).receipts?[batch])
        XCTAssertEqual(receipt.status, .imported)
        XCTAssertEqual(receipt.rejected, ["7000001"])
        XCTAssertEqual(store.data.assignments.count, 1)
        XCTAssertEqual(try request("preview").statuses, ["synced"])
    }

    func testFailureIsKeptReportedAndRetryingDoesNotDuplicate() throws {
        let store = try Store(url: database)
        let first = try XCTUnwrap(try request("import").batch)
        Inbox.process(inbox) { _ in throw StoreError("Disk is full") }
        let receipt = try XCTUnwrap(try request("status", batches: [first]).receipts?[first])
        XCTAssertEqual(receipt.status, .failed)
        XCTAssertEqual(receipt.message, "Disk is full")
        let kept = inbox.appendingPathComponent("Failed/\(first).json")
        XCTAssertTrue(FileManager.default.fileExists(atPath: kept.path), "The data is preserved")

        _ = try request("import")
        _ = try request("import")
        Inbox.process(inbox, apply: apply(store))
        XCTAssertEqual(store.data.assignments.count, 1)
    }

    func testStatusNeverReadsOutsideTheReceipts() throws {
        try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: dir.appendingPathComponent("secret.json"))
        for name in ["../secret", "../../etc/passwd", "secret", ""] {
            XCTAssertFalse(Inbox.isBatchName(name), name)
            XCTAssertEqual(try status(name), .unknown)
        }
    }

    func testQueuedFilesArePrivate() throws {
        let batch = try XCTUnwrap(try request("import").batch)
        let mode = try FileManager.default.attributesOfItem(atPath: inbox.appendingPathComponent("\(batch).json").path)[.posixPermissions] as? Int
        XCTAssertEqual(mode, 0o600)
    }
}
