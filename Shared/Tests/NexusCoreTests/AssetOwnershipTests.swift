import XCTest
@testable import NexusCore

/// Third review: shared, account-owned and unknown pictures are told apart; unreadable or missing records never mean "shared";
/// a picture is never kept without its label; account switching and interrupted writes.
final class AssetOwnershipTests: XCTestCase {
    private let a = SyncAccount(host: "school.schoology.com", userId: "111"), b = SyncAccount(host: "school.schoology.com", userId: "222")
    private var root: URL!
    private var kept: URL { root.appendingPathComponent("Assets") }
    private var inbox: URL { root.appendingPathComponent("Inbox") }
    private let png = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg=="
    private var id: String { AssetStore.id(of: png) }
    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("own-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
    override func tearDown() { try? FileManager.default.removeItem(at: root) }
    private func record(_ id: String) -> URL { kept.appendingPathComponent(id + ".owners") }
    private func part(_ whole: String) -> AssetStore.Part { AssetStore.Part(id: AssetStore.id(of: whole), part: 0, parts: 1, data: whole) }

    func testSharedOwnedAndUnknownAreTold() {
        XCTAssertEqual(AssetStore.store(png, in: kept), .stored)
        XCTAssertEqual(AssetStore.access(of: id, in: kept), .shared)
        let other = png.replacingOccurrences(of: "AAAADUlEQVR42mNkYPhf", with: "AAAADUlEQVR42mNkYPhg")
        if AssetStore.isPicture(other) {
            XCTAssertEqual(AssetStore.store(other, in: kept, owner: a.scope), .stored)
            XCTAssertEqual(AssetStore.access(of: AssetStore.id(of: other), in: kept), .owned([a.scope]))
        }
    }
    func testAPictureWithNoRecordIsKeptButOfferedToNoOne() throws {
        try FileManager.default.createDirectory(at: kept, withIntermediateDirectories: true)
        try Data(png.utf8).write(to: kept.appendingPathComponent(id + ".txt"))         // an older build's picture
        XCTAssertNotNil(AssetStore.read(id, in: kept), "kept and still shown in Desk")
        XCTAssertEqual(AssetStore.access(of: id, in: kept), .unknown)
        XCTAssertEqual(AssetStore.held(inbox: inbox, in: kept, for: a.scope), [])
        XCTAssertNil(AssetStore.part(id, 0, in: kept, staged: inbox, for: b.scope))
    }
    func testCorruptedRecordsAreAmbiguousNeverShared() throws {
        XCTAssertEqual(AssetStore.store(png, in: kept, owner: a.scope), .stored)
        for junk in ["", "not json", "{\"v\":1}", "{\"v\":1,\"owners\":[]}", "{\"v\":2,\"shared\":true}", "[]", "{\"v\":1,\"owners\":[" + String(repeating: "\"x\",", count: 30) + "\"y\"]}"] {
            try Data(junk.utf8).write(to: record(id))
            XCTAssertEqual(AssetStore.access(of: id, in: kept), .unknown, junk)
            XCTAssertFalse(AssetStore.mayServe(id, to: a.scope, in: kept), "even the former owner is not trusted blindly: " + junk)
            XCTAssertFalse(AssetStore.mayServe(id, to: b.scope, in: kept), junk)
            XCTAssertNotNil(AssetStore.read(id, in: kept), "the picture itself is untouched")
        }
        // a directory where the record belongs, or an oversized one, is also just unknown
        try FileManager.default.removeItem(at: record(id)); try FileManager.default.createDirectory(at: record(id), withIntermediateDirectories: true)
        XCTAssertEqual(AssetStore.access(of: id, in: kept), .unknown)
    }
    func testTheAccountThatSendsItAgainClaimsAnAmbiguousPictureAndOthersStillCannot() throws {
        XCTAssertEqual(AssetStore.store(png, in: kept, owner: a.scope), .stored)
        try Data("garbage".utf8).write(to: record(id))
        XCTAssertFalse(AssetStore.mayServe(id, to: b.scope, in: kept))
        // account B's extension holds it too and sends it: it is B's now (A's claim was lost with the record and A re-sends its own)
        XCTAssertTrue(AssetStore.receive(part(png), inbox: inbox, owner: b.scope))
        XCTAssertEqual(AssetStore.drain(inbox: inbox, into: kept).stored, 0)
        XCTAssertEqual(AssetStore.access(of: id, in: kept), .owned([b.scope]))
        XCTAssertFalse(AssetStore.mayServe(id, to: a.scope, in: kept))
        XCTAssertTrue(AssetStore.receive(part(png), inbox: inbox, owner: a.scope))
        AssetStore.drain(inbox: inbox, into: kept)
        XCTAssertEqual(AssetStore.access(of: id, in: kept), .owned([b.scope, a.scope]))
    }
    func testAccountSwitchingNeverCrossesPictures() throws {
        XCTAssertTrue(AssetStore.receive(part(png), inbox: inbox, owner: a.scope))
        AssetStore.drain(inbox: inbox, into: kept)
        XCTAssertEqual(AssetStore.held(inbox: inbox, in: kept, for: a.scope), [id])
        XCTAssertEqual(AssetStore.held(inbox: inbox, in: kept, for: b.scope), [])
        XCTAssertNil(AssetStore.part(id, 0, in: kept, staged: inbox, for: b.scope))
        XCTAssertNotNil(AssetStore.part(id, 0, in: kept, staged: inbox, for: a.scope))
        XCTAssertEqual(AssetStore.held(inbox: inbox, in: kept, for: a.scope), [id], "switching back, nothing was lost")
    }
    func testADeskPictureIsSharedOnPurposeAndNoAccountIsRequiredToSeeItAsShared() {
        XCTAssertEqual(AssetStore.store(png, in: kept, owner: nil), .stored)
        XCTAssertTrue(AssetStore.mayServe(id, to: a.scope, in: kept)); XCTAssertTrue(AssetStore.mayServe(id, to: b.scope, in: kept))
        XCTAssertFalse(AssetStore.mayServe(id, to: nil, in: kept), "with no linked account nothing is offered")
    }
    func testAPictureWhoseLabelCannotBeWrittenIsNotKept() throws {
        try FileManager.default.createDirectory(at: kept, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: record(id), withIntermediateDirectories: true)      // blocks the label file
        XCTAssertEqual(AssetStore.store(png, in: kept, owner: a.scope), .refused)
        XCTAssertNil(AssetStore.read(id, in: kept), "no picture without its label")
        // the same while staging: the staged picture is dropped, the extension keeps its own copy and sends it again
        let staged = AssetStore.staging(inbox)
        try FileManager.default.createDirectory(at: staged.appendingPathComponent(id + ".owners"), withIntermediateDirectories: true)
        XCTAssertFalse(AssetStore.receive(part(png), inbox: inbox, owner: a.scope))
        XCTAssertFalse(FileManager.default.fileExists(atPath: staged.appendingPathComponent(id + ".txt").path))
    }
    func testAnInterruptedFilingIsRetriedAndNeverLeavesAnUnlabelledPicture() throws {
        XCTAssertTrue(AssetStore.receive(part(png), inbox: inbox, owner: a.scope))
        // the label cannot be written into the store right now: the staged picture waits
        try FileManager.default.createDirectory(at: kept, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: record(id), withIntermediateDirectories: true)
        XCTAssertEqual(AssetStore.drain(inbox: inbox, into: kept).stored, 0)
        XCTAssertNil(AssetStore.read(id, in: kept))
        XCTAssertTrue(FileManager.default.fileExists(atPath: AssetStore.staging(inbox).appendingPathComponent(id + ".txt").path), "still staged")
        try FileManager.default.removeItem(at: record(id))
        XCTAssertEqual(AssetStore.drain(inbox: inbox, into: kept).stored, 1, "the next round files it")
        XCTAssertEqual(AssetStore.access(of: id, in: kept), .owned([a.scope]))
        // a record left behind with no picture (a crash between the two writes) is harmless and is reused
        let other = "data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7"
        XCTAssertTrue(AssetStore.isPicture(other))
        try FileManager.default.removeItem(at: kept.appendingPathComponent(id + ".txt"))
        XCTAssertEqual(AssetStore.ids(in: kept), [])
        XCTAssertEqual(AssetStore.store(other, in: kept, owner: b.scope), .stored)
    }
    func testAStagedPictureNobodyVouchesForIsDropped() throws {
        let staged = AssetStore.staging(inbox)
        try FileManager.default.createDirectory(at: staged, withIntermediateDirectories: true)
        try Data(png.utf8).write(to: staged.appendingPathComponent(id + ".txt"))
        XCTAssertEqual(AssetStore.held(inbox: inbox, in: kept, for: a.scope), [], "not offered while waiting")
        XCTAssertEqual(AssetStore.drain(inbox: inbox, into: kept).stored, 0)
        XCTAssertNil(AssetStore.read(id, in: kept))
    }
    func testTheFirstDevelopmentFormatOfTheRecordStillReads() throws {
        XCTAssertEqual(AssetStore.store(png, in: kept, owner: a.scope), .stored)
        try JSONEncoder().encode([a.scope, b.scope]).write(to: record(id))
        XCTAssertEqual(AssetStore.access(of: id, in: kept), .owned([a.scope, b.scope]))
    }
}
