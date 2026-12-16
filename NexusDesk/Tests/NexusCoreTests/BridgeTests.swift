import XCTest
@testable import NexusCore

final class BridgeTests: XCTestCase {
    var dir: URL!
    var inbox: URL { dir.appendingPathComponent("Inbox") }
    var database: URL { dir.appendingPathComponent("nexus.sqlite") }
    override func setUp() { dir = T.temporaryDirectory() }
    override func tearDown() { try? FileManager.default.removeItem(at: dir) }

    /// Delivers input at most `step` bytes at a time, as a pipe may.
    final class Pipe {
        var data: Data
        let step: Int
        var largestRequest = 0
        init(_ data: Data, step: Int = 1) { self.data = data; self.step = step }
        func read(_ count: Int) -> Data {
            largestRequest = max(largestRequest, count)
            let n = min(count, step, data.count)
            defer { data = Data(data.dropFirst(n)) }
            return Data(data.prefix(n))
        }
    }

    func messages(_ input: Data, step: Int = 1, limit: Int = 100) throws -> [Data] {
        let pipe = Pipe(input, step: step)
        var all: [Data] = []
        while let message = try NativeMessaging.read(from: pipe.read, limit: limit) { all.append(message) }
        return all
    }
    func header(_ length: Int) -> Data {
        var size = UInt32(length)
        return Data(bytes: &size, count: 4)
    }

    func testPartialReadsAndSequentialMessages() throws {
        let input = NativeMessaging.frame(Data("first".utf8)) + NativeMessaging.frame(Data()) + NativeMessaging.frame(Data("third".utf8))
        for step in [1, 2, 3, 5, 100] {
            XCTAssertEqual(try messages(input, step: step), [Data("first".utf8), Data(), Data("third".utf8)], "step \(step)")
        }
    }

    func testTruncationAndBadLengths() {
        func error(_ input: Data) -> NativeMessaging.FramingError? {
            do { _ = try messages(input); return nil } catch { return error as? NativeMessaging.FramingError }
        }
        XCTAssertEqual(error(Data([1, 0])), .truncatedHeader)
        XCTAssertEqual(error(header(10) + Data("abc".utf8)), .truncatedBody)
        XCTAssertEqual(error(header(101)), .tooLarge(101))
        XCTAssertEqual(error(header(Int(UInt32.max))), .tooLarge(Int(UInt32.max)))
    }

    func testServeAnswersEachMessageAndExplainsBrokenFrames() throws {
        func serve(_ input: Data) throws -> [BridgeHost.Response] {
            var output = Data()
            let pipe = Pipe(input, step: 3)
            BridgeHost.serve(source: pipe.read, write: { output.append($0) },
                             handler: { BridgeHost.handle($0, database: database, inbox: inbox) })
            XCTAssertLessThanOrEqual(pipe.largestRequest, 65536, "Never ask for, or allocate, the claimed size")
            return try messages(output, step: 7, limit: 1_000_000).map { try JSONDecoder().decode(BridgeHost.Response.self, from: $0) }
        }
        let ping = NativeMessaging.frame(Data(#"{"type":"ping"}"#.utf8))
        XCTAssertEqual(try serve(ping + NativeMessaging.frame(Data("nonsense".utf8)) + NativeMessaging.frame(Data()) + ping).map(\.ok),
                       [true, false, false, true])
        XCTAssertEqual(try serve(ping + header(900_000_000)).map(\.ok), [true, false])
        XCTAssertEqual(try serve(header(20) + Data("{".utf8)).map(\.ok), [false])
        XCTAssertEqual(try serve(Data()).count, 0)
    }

    func testDeeplyNestedInputIsRefused() {
        let bomb = Data((String(repeating: "[", count: 100_000) + String(repeating: "]", count: 100_000)).utf8)
        XCTAssertFalse(BridgeHost.handle(bomb, database: database, inbox: inbox).ok)
        XCTAssertThrowsError(try ExtensionImport.decode(bomb))
    }

    func testOnlyOurExtensionMayCall() {
        XCTAssertTrue(BridgeHost.isAllowedCaller(["nexus-bridge", "chrome-extension://\(BridgeHost.extensionID)/"]))
        XCTAssertFalse(BridgeHost.isAllowedCaller(["nexus-bridge", "chrome-extension://aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/"]))
        XCTAssertFalse(BridgeHost.isAllowedCaller(["nexus-bridge", "--anything"]))
        XCTAssertFalse(BridgeHost.isAllowedCaller(["nexus-bridge"]))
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
