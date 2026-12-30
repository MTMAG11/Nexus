#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
import XCTest
@testable import NexusCore

final class UpdatesTests: XCTestCase {
    private let owner = Curve25519.Signing.PrivateKey()
    private var key: String { owner.publicKey.rawRepresentation.base64EncodedString() }
    private var folder: URL!
    override func setUpWithError() throws { folder = FileManager.default.temporaryDirectory.appendingPathComponent("nexus-updates-" + UUID().uuidString); try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    private func list(_ build: Int = 80, product: String = "desk", channel: String = "beta", rollout: Double = 100, held: [Double] = [], needs: String? = nil, url: String = "https://dl.example/Nexus-Desk-1.6.0.zip", sha: String = String(repeating: "a", count: 64), size: Int = 5, by k: Curve25519.Signing.PrivateKey? = nil, format: String = "nexus-release", change: (String) -> String = { $0 }) throws -> JSONValue {
        var o: [String: JSONValue] = ["format": .string(format), "product": .string(product), "channel": .string(channel), "version": .string("1.6.0"), "build": .number(Double(build)), "url": .string(url), "sha256": .string(sha), "size": .number(Double(size)), "notes": .array([.string("Faster")])]
        if let needs { o["needs"] = .string(needs) }
        let text = String(decoding: try JSONEncoder().encode(JSONValue.object(o)), as: UTF8.self), sign = try (k ?? owner).signature(for: Data(text.utf8)).base64EncodedString()
        return .object(["held": .array(held.map(JSONValue.number)), "latest": .object(["manifest": .string(change(text)), "signature": .string(sign), "rollout": .number(rollout)])])
    }
    private func find(_ a: JSONValue, build: Int = 70, system: String = "27.3", lot: Int = 50, beta: Bool = true) throws -> (release: Release?, isHeld: Bool) { try Updates.find(in: a, product: "desk", build: build, system: system, lot: lot, beta: beta, key: key) }

    func testOnlyWhatTheOwnerSignedIsOffered() throws {
        let r = try XCTUnwrap(find(list()).release); XCTAssertEqual(r.version, "1.6.0"); XCTAssertEqual(r.notes, ["Faster"])
        XCTAssertThrowsError(try find(list(by: Curve25519.Signing.PrivateKey())), "somebody else's signature")
        XCTAssertThrowsError(try find(list(change: { $0.replacingOccurrences(of: "dl.example", with: "bad.example") })), "changed after it was signed")
        XCTAssertThrowsError(try find(list(product: "windows")), "signed, but for another program"); XCTAssertThrowsError(try find(list(format: "nexus-theme")))
        XCTAssertThrowsError(try find(list(url: "http://dl.example/x.zip")), "not an encrypted address"); XCTAssertThrowsError(try find(list(), beta: false), "a beta for somebody who asked for the finished ones")
        XCTAssertThrowsError(try Updates.find(in: list(), product: "desk", build: 70, system: "27", lot: 1, beta: true, key: ""), "no key, no updates")
        XCTAssertTrue(Updates.key.isEmpty || Data(base64Encoded: Updates.key)?.count == 32)
    }
    func testNobodyIsSentBackAndATenthGoesFirst() throws {
        XCTAssertNil(try find(list(70)).release); XCTAssertNil(try find(list(12)).release); XCTAssertNil(try find(list(rollout: 10), lot: 10).release); XCTAssertNotNil(try find(list(rollout: 10), lot: 9).release)
        let both = JSONValue.object(["latest": try list(80, rollout: 10)["latest"]!, "before": try list(75)["latest"]!])
        XCTAssertEqual(try find(both, lot: 5).release?.build, 80); XCTAssertEqual(try find(both, lot: 50).release?.build, 75, "whose turn it is not yet still gets the one before")
        let bad = try find(list(rollout: 0, held: [70])); XCTAssertTrue(bad.isHeld); XCTAssertNotNil(bad.release, "whoever has the version that was taken back need not wait")
        XCTAssertNil(try find(list(needs: "28.0")).release); XCTAssertNotNil(try find(list(needs: "9.10")).release)
        let none = try find(.object(["latest": .null, "held": .array([])])); XCTAssertNil(none.release); XCTAssertFalse(none.isHeld)
    }
    func testAFileIsHandedOverOnlyWhenItIsTheSignedOne() throws {
        let data = Data((0..<3_000_000).map { UInt8(truncatingIfNeeded: $0 &* 31) }), file = folder.appendingPathComponent("Nexus.zip"); try data.write(to: file)
        var r = Release(product: "desk", channel: "beta", version: "1.6.0", build: 80, url: "https://dl.example/Nexus.zip", sha256: SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined(), size: data.count)
        XCTAssertTrue(Updates.isWhole(file, r)); r.size -= 1; XCTAssertFalse(Updates.isWhole(file, r)); r.size += 1
        var other = data; other[1_500_000] ^= 1; try other.write(to: file); XCTAssertFalse(Updates.isWhole(file, r))
    }
    func testOnceADayAndTheNumberStays() throws {
        var b = UpdateBook.read(folder); XCTAssertEqual(UpdateBook.read(folder).lot, b.lot); XCTAssertTrue((0..<100).contains(b.lot)); XCTAssertTrue(b.isDue())
        b.checked = Date(timeIntervalSinceNow: -3600); XCTAssertFalse(b.isDue()); b.checked = Date(timeIntervalSinceNow: -90_000); XCTAssertTrue(b.isDue()); b.checked = Date(timeIntervalSinceNow: 9e6); XCTAssertTrue(b.isDue(), "a clock that was wrong"); b.automatic = false; XCTAssertFalse(b.isDue())
    }
}
