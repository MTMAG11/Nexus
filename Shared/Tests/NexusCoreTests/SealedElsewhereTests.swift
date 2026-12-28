import XCTest
@testable import NexusCore

/// Contracts/sealed-elsewhere.json was made on a Mac with Apple's cryptography. Windows, Android and Linux use another library; what one seals the other has to open, down to the last letter.
/// NEXUS_WRITE_VECTORS=1 on a Mac makes it again. Key, password and content are invented.
final class SealedElsewhereTests: XCTestCase {
    private struct Vectors: Codable { var key: String; var host: String; var user: String; var purpose: String; var plain: String; var sealed: Data; var password: String; var backup: Data }
    private var file: URL { URL(fileURLWithPath: here(#filePath)).deletingLastPathComponent().appendingPathComponent("../../../Contracts/sealed-elsewhere.json").standardizedFileURL }
    private func made(_ body: (URL) throws -> Void) throws { let d = FileManager.default.temporaryDirectory.appendingPathComponent("sealed-" + UUID().uuidString); try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true); defer { try? FileManager.default.removeItem(at: d) }; try body(d) }
    private let titles = ["Größe messen", "日本語の宿題", "Lab 👩‍🔬", "e\u{301}tude"]

    #if canImport(Darwin)
    func testWriteWhenAsked() throws {
        guard ProcessInfo.processInfo.environment["NEXUS_WRITE_VECTORS"] == "1" else { return }
        try made { d in
            let key = PairingKey(), me = SyncAccount(host: "demo.schoology.com", userId: "4242"), plain = titles.joined(separator: "\n"), s = try Store(url: d.appendingPathComponent("a.sqlite")), out = d.appendingPathComponent("a.nexusbackup")
            try s.mutate { $0.tasks = self.titles.map { TaskItem(title: $0) } }; try Backup.export(s, to: out, password: "correct horse ü")
            let v = Vectors(key: key.text, host: me.host, user: me.userId, purpose: "values", plain: plain, sealed: try DeviceExchange(account: me, key: key).seal(Data(plain.utf8), "values"), password: "correct horse ü", backup: try Data(contentsOf: out))
            let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]; try e.encode(v).write(to: file)
        }
    }
    #endif
    func testWhatAMacSealedOpensHere() throws {
        let v = try JSONDecoder().decode(Vectors.self, from: Data(contentsOf: file)), key = try XCTUnwrap(PairingKey(text: v.key)), me = SyncAccount(host: v.host, userId: v.user), x = DeviceExchange(account: me, key: key)
        guard case .ok(let d) = x.open(v.sealed, v.purpose) else { return XCTFail("not opened") }
        XCTAssertEqual(d, Data(v.plain.utf8), "byte for byte"); XCTAssertEqual(String(decoding: d, as: UTF8.self).components(separatedBy: "\n").map { Array($0.utf8) }, titles.map { Array($0.utf8) })
        if case .ok = DeviceExchange(account: SyncAccount(host: v.host, userId: "4243"), key: key).open(v.sealed, v.purpose) { XCTFail("another account opened it") }
        var cut = v.sealed; cut[cut.count - 1] ^= 1; if case .ok = x.open(cut, v.purpose) { XCTFail("a changed file was taken") }
    }
    func testABackupFromAMacIsRestoredHere() throws {
        let v = try JSONDecoder().decode(Vectors.self, from: Data(contentsOf: file))
        try made { d in
            let f = d.appendingPathComponent("from a Mac.nexusbackup"); try v.backup.write(to: f); XCTAssertTrue(Backup.isEncrypted(f)); XCTAssertThrowsError(try Backup.read(f, password: "correct horse u"))
            XCTAssertEqual(try Backup.read(f, password: v.password).data.tasks.map { Array($0.title.utf8) }, titles.map { Array($0.utf8) })
        }
    }
}
