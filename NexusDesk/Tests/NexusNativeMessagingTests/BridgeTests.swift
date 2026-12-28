import XCTest
@testable import NexusCore
import NexusNativeMessaging

final class BridgeTests: XCTestCase {
    var dir: URL!
    var inbox: URL { dir.appendingPathComponent("Inbox") }
    var database: URL { dir.appendingPathComponent("nexus.sqlite") }
    override func setUp() { dir = FileManager.default.temporaryDirectory.appendingPathComponent("nexus-bridge-" + UUID().uuidString); try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true) }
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


    func testOnlyOurExtensionMayCall() {
        XCTAssertTrue(BridgeHost.isAllowedCaller(["nexus-bridge", "chrome-extension://\(BridgeHost.extensionID)/"]))
        XCTAssertFalse(BridgeHost.isAllowedCaller(["nexus-bridge", "chrome-extension://aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/"]))
        XCTAssertFalse(BridgeHost.isAllowedCaller(["nexus-bridge", "--anything"]))
        XCTAssertFalse(BridgeHost.isAllowedCaller(["nexus-bridge"]))
        // Exact names only: nothing beside, before or after one.
        for near in ["chrome-extension://\(BridgeHost.extensionID)", "chrome-extension://\(BridgeHost.extensionID)/x", "chrome-extension://*/", "chrome-extension://\(BridgeHost.extensionID.uppercased())/"] {
            XCTAssertFalse(BridgeHost.isAllowedCaller(["nexus-bridge", near]), near)
        }
    }

    /// The store's copy is another extension to Chrome. Both may be named, and only by their whole id.
    func testThoseWhoMayCallAreNamedExactly() throws {
        XCTAssertEqual(BridgeHost.callers, [BridgeHost.extensionID] + [BridgeHost.storeExtensionID].compactMap { $0 })
        XCTAssertTrue(BridgeHost.callers.allSatisfy { $0.range(of: "^[a-p]{32}$", options: .regularExpression) != nil })
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString); defer { try? FileManager.default.removeItem(at: dir) }
        let url = try BridgeHost.install(executable: URL(fileURLWithPath: "/bin/ls"), directory: dir)
        let manifest = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
        XCTAssertEqual(manifest["allowed_origins"] as? [String], BridgeHost.callers.map { "chrome-extension://\($0)/" })
    }
}
