import XCTest
@testable import NexusCore

/// Regression tests for the second independent review (of 9d6ef97): the page background value, the asset store across
/// accounts, saved-theme capacity, grade consent and snapshot commit.
final class AuditFollowUpTests: XCTestCase {
    private let host = "school.schoology.com"
    private let a = SyncAccount(host: "school.schoology.com", userId: "111"), b = SyncAccount(host: "school.schoology.com", userId: "222")
    private var root: URL!
    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("audit2-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
    override func tearDown() { try? FileManager.default.removeItem(at: root) }

    // MARK: background value: replace, remove, revert, reconnect

    private func receive(_ data: inout AppData, _ value: JSONValue, at ms: Int64) {
        let v = WireValue(key: "app:look", field: "backgroundArt", value: value, at: Stamp(ms: ms, by: "ext-1"))
        XCTAssertTrue(SharedSync.receive(SyncBatch(account: a, replica: "ext-1", link: false, values: [v]), in: &data, replica: "desk-1", now: Date(timeIntervalSince1970: 5000)))
    }
    func testTheBackgroundCanBeReplacedRemovedAndRestoredWithoutBeingRefused() {
        var d = AppData(); d.syncLink = SyncLink(account: a, now: Date())
        let one = "asset:" + String(repeating: "1", count: 24), two = "asset:" + String(repeating: "2", count: 24)
        receive(&d, .string(one), at: 1000); XCTAssertEqual(d.preferences.look?.backgroundArt, one)
        receive(&d, .string(two), at: 2000); XCTAssertEqual(d.preferences.look?.backgroundArt, two, "replaced")
        receive(&d, .null, at: 3000); XCTAssertNil(d.preferences.look?.backgroundArt, "removed")
        receive(&d, .string(one), at: 4000); XCTAssertEqual(d.preferences.look?.backgroundArt, one, "an earlier picture again")
        receive(&d, .string(two), at: 3500); XCTAssertEqual(d.preferences.look?.backgroundArt, one, "an older change arriving late (offline) never wins")
        receive(&d, .null, at: 9000); XCTAssertNil(d.preferences.look?.backgroundArt, "the last change after reconnecting wins")
    }

    // MARK: asset store across accounts

    private var png: String { "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==" }
    private func ask(_ body: [String: Any], as who: SyncAccount, linked: SyncAccount) throws -> BridgeHost.Response {
        let db = root.appendingPathComponent("nexus.sqlite"), store = try Store(url: db)
        try store.mutate { $0.syncLink = SyncLink(account: linked, now: Date()) }
        var body = body; body["account"] = ["host": who.host, "userId": who.userId]
        return BridgeHost.handle(try JSONSerialization.data(withJSONObject: body), database: db, inbox: root.appendingPathComponent("Inbox"))
    }
    func testAPictureOfOneAccountIsNeverOfferedToAnotherLinkedLater() throws {
        let id = AssetStore.id(of: png), inbox = root.appendingPathComponent("Inbox"), kept = root.appendingPathComponent("Assets")
        let put: [String: Any] = ["type": "asset", "protocol": 3, "action": "put", "asset": ["id": id, "part": 0, "parts": 1, "data": png]]
        XCTAssertTrue(try ask(put, as: a, linked: a).ok)
        XCTAssertEqual(AssetStore.held(inbox: inbox, in: kept, for: a.scope), [id], "waiting in the inbox: its sender sees it")
        XCTAssertEqual(AssetStore.held(inbox: inbox, in: kept, for: b.scope), [], "and nobody else does")
        XCTAssertEqual(AssetStore.drain(inbox: inbox, into: kept).stored, 1)
        XCTAssertEqual(AssetStore.held(inbox: inbox, in: kept, for: a.scope), [id])
        // Desk is unlinked and linked to another account: that account sees and gets nothing of the first one's
        XCTAssertEqual(AssetStore.held(inbox: inbox, in: kept, for: b.scope), [])
        XCTAssertNil(AssetStore.part(id, 0, in: kept, staged: inbox, for: b.scope))
        XCTAssertNotNil(AssetStore.part(id, 0, in: kept, staged: inbox, for: a.scope))
        XCTAssertNotNil(AssetStore.read(id, in: kept), "and nothing was removed from the store")
        // the bridge refuses a part it may not serve, the same way
        let get = try ask(["type": "asset", "protocol": 3, "action": "get", "asset": ["id": id, "part": 0, "parts": 1, "data": ""]], as: b, linked: b)
        XCTAssertFalse(get.ok)
        // the same picture from the second account is also theirs, and the first keeps access
        XCTAssertTrue(try ask(put, as: b, linked: b).ok)
        XCTAssertEqual(AssetStore.drain(inbox: inbox, into: kept).stored, 0)
        XCTAssertEqual(AssetStore.held(inbox: inbox, in: kept, for: b.scope), [id])
        XCTAssertEqual(AssetStore.held(inbox: inbox, in: kept, for: a.scope), [id])
    }
    func testAPictureChosenInDeskHasNoOwnerAndIsSharedWithTheLinkedAccount() throws {
        let kept = AssetStore.assetsFolder.deletingLastPathComponent().appendingPathComponent("unused")
        _ = kept
        let folder = root.appendingPathComponent("Assets")
        XCTAssertEqual(AssetStore.store(png, in: folder), .stored)
        XCTAssertTrue(AssetStore.mayServe(AssetStore.id(of: png), to: a.scope, in: folder))
        XCTAssertTrue(AssetStore.mayServe(AssetStore.id(of: png), to: b.scope, in: folder))
        // and once an account's own copy arrives as well, the picture stays shared (it was Desk's first)
        XCTAssertEqual(AssetStore.store(png, in: folder, owner: a.scope), .already)
        XCTAssertTrue(AssetStore.mayServe(AssetStore.id(of: png), to: b.scope, in: folder))
    }

    // MARK: saved-theme capacity and deletion records

    private func theme(_ n: Int) -> [JSONValue] { [] }
    private func preset(_ id: String, _ stamp: Int64, deleted: Bool = false, name: String = "T") -> [WireValue] {
        let by = "ext-1"
        return [WireValue(key: "pre:" + id, field: "name", value: .string(name), at: Stamp(ms: stamp, by: by)),
                WireValue(key: "pre:" + id, field: "theme", value: .object(["base": .string("light")]), at: Stamp(ms: stamp, by: by)),
                WireValue(key: "pre:" + id, field: "deleted", value: .bool(deleted), at: Stamp(ms: stamp, by: by))]
    }
    private func give(_ values: [WireValue], to d: inout AppData) {
        XCTAssertTrue(SharedSync.receive(SyncBatch(account: a, replica: "ext-1", link: false, values: values), in: &d, replica: "desk-1", now: Date(timeIntervalSince1970: 5000)))
    }
    func testDeskKeepsTheSameNumberOfLiveThemesAsTheExtensionAndReportsTheRest() {
        var d = AppData(); d.syncLink = SyncLink(account: a, now: Date())
        give((0..<ThemeTokens.presetLimit + 5).flatMap { preset("t\($0)", 1000 + Int64($0)) }, to: &d)
        XCTAssertEqual(d.presets.filter { $0.deletedAt == nil }.count, ThemeTokens.presetLimit)
        XCTAssertEqual(LookSync.presetsWaiting(d), 5, "the surplus waits as values and is reported")
        // deleting one in Desk makes room: the next project fills it, nothing is lost
        let before = d
        d.presets[0].deletedAt = Date(timeIntervalSince1970: 6000); d.presets[0].modifiedAt = Date(timeIntervalSince1970: 6000)
        SharedSync.capture(before: before, after: &d, replica: "desk-1", now: Date(timeIntervalSince1970: 6000))
        LookSync.project(&d, now: Date(timeIntervalSince1970: 6001))
        XCTAssertEqual(d.presets.filter { $0.deletedAt == nil }.count, ThemeTokens.presetLimit)
        XCTAssertEqual(LookSync.presetsWaiting(d), 4)
    }
    func testDeletedThemesNeedNoRecordsAndNeverFillTheCapacity() {
        var d = AppData(); d.syncLink = SyncLink(account: a, now: Date())
        give((0..<300).flatMap { preset("d\($0)", 1000 + Int64($0), deleted: true) }, to: &d)
        XCTAssertTrue(d.presets.isEmpty, "a theme deleted before it ever arrived leaves no record here")
        give(preset("live", 5000), to: &d)
        XCTAssertEqual(d.presets.map(\.presetID), ["live"], "and 300 deletions did not use up the room")
        give(preset("live", 6000, deleted: true), to: &d)
        XCTAssertNotNil(d.presets.first?.deletedAt, "a later deletion still removes a theme that exists")
    }

    // MARK: grades: consent, failed clears, relinking

    private var inbox: URL { root.appendingPathComponent("Inbox") }
    private var folder: URL { root.appendingPathComponent("Grades") }
    private func put(_ account: SyncAccount, at: Double = 5000) throws -> BridgeHost.Response {
        let db = root.appendingPathComponent("nexus.sqlite"), store = try Store(url: db)
        try store.mutate { $0.syncLink = SyncLink(account: account, now: Date()) }
        let snap: [String: Any] = ["v": 1, "at": at, "courses": ["7101": ["period": "S1", "letter": "A", "pct": 95, "at": 1, "src": "schoology", "series": [], "changes": []]]]
        let body: [String: Any] = ["type": "grades", "protocol": 3, "action": "put", "account": ["host": account.host, "userId": account.userId], "grades": snap]
        return BridgeHost.handle(try JSONSerialization.data(withJSONObject: body), database: db, inbox: inbox)
    }
    func testAWithdrawalAfterAStagedUploadLeavesNoGradesBehind() throws {
        XCTAssertTrue(try put(a).ok)                                  // staged, Desk not running yet
        Thread.sleep(forTimeInterval: 0.05)
        GradeShare.stageClear(account: a, inbox: inbox)               // consent withdrawn before Desk drained it
        _ = GradeShare.drain(inbox: inbox, linked: a, into: folder)
        _ = GradeShare.drain(inbox: inbox, linked: a, into: folder)
        XCTAssertNil(GradeShare.read(in: folder), "the staged upload did not come back after the withdrawal")
    }
    func testSharingTurnedBackOnAfterAWithdrawalIsKept() throws {
        GradeShare.stageClear(account: a, inbox: inbox)
        Thread.sleep(forTimeInterval: 0.05)
        XCTAssertTrue(try put(a, at: 9000).ok)
        _ = GradeShare.drain(inbox: inbox, linked: a, into: folder)
        _ = GradeShare.drain(inbox: inbox, linked: a, into: folder)
        XCTAssertEqual(GradeShare.read(in: folder)?.at, 9000)
    }
    func testAFailedEraseKeepsTheRequestUntilItWorks() throws {
        XCTAssertTrue(try put(a).ok); XCTAssertTrue(GradeShare.drain(inbox: inbox, linked: a, into: folder))
        GradeShare.stageClear(account: a, inbox: inbox)
        // make the file impossible to remove: a read-only folder
        #if os(Windows)
        throw XCTSkip("A folder's mode does not stop anybody on Windows")
        #endif
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
        XCTAssertFalse(GradeShare.drain(inbox: inbox, linked: a, into: folder), "not erased")
        XCTAssertTrue(FileManager.default.fileExists(atPath: GradeShare.staging(inbox).appendingPathComponent("clear").path), "the request is kept")
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        XCTAssertTrue(GradeShare.drain(inbox: inbox, linked: a, into: folder)); XCTAssertNil(GradeShare.read(in: folder))
    }
    func testGradesOfTheFirstAccountDoNotSurviveRelinkingToAnotherEvenWhenTheClearNeverCame() throws {
        XCTAssertTrue(try put(a).ok); XCTAssertTrue(GradeShare.drain(inbox: inbox, linked: a, into: folder))
        // a different account is linked and sends its own grades: they replace, never merge with, the first account's
        XCTAssertTrue(try put(b, at: 6000).ok); XCTAssertTrue(GradeShare.drain(inbox: inbox, linked: b, into: folder))
        XCTAssertEqual(GradeShare.read(in: folder)?.account, b)
        XCTAssertFalse(try ClearRequest.accepted(for: a, linked: b, root: root), "a late clear for the first account is not allowed to touch the new account's grades")
        XCTAssertEqual(GradeShare.read(in: folder)?.account, b)
    }

    // MARK: snapshot: no partial commit, no inappropriate grades

    private func snapshot(account: SyncAccount, grades: Bool) -> DeskSnapshot {
        let doc: [String: Any] = ["format": "nexus-desk-snapshot", "v": 1, "at": 1_766_000_000_000, "account": ["host": account.host, "userId": account.userId],
            "works": [], "values": [], "assets": [AssetStore.id(of: png): png],
            "grades": grades ? ["v": 1, "at": 5, "courses": ["7101": ["period": "", "letter": "B", "pct": 85.0, "at": 1, "src": "schoology", "series": [], "changes": []]]] : NSNull()]
        return try! SnapshotImport.decode(JSONSerialization.data(withJSONObject: doc))
    }
    func testNothingOutsideTheDatabaseChangesUntilTheCallerSaysTheSaveWorked() throws {
        var data = AppData()
        let plan = try SnapshotImport.prepare(snapshot(account: a, grades: true), to: &data, grades: folder)
        XCTAssertNotNil(data.syncLink, "the database copy took the snapshot")
        XCTAssertNil(GradeShare.read(in: folder)); XCTAssertTrue(AssetStore.ids(in: root.appendingPathComponent("Assets")).isEmpty, "a failed save files no picture and no grades")
        let report = SnapshotImport.commit(plan, assets: root.appendingPathComponent("Assets"), grades: folder)
        XCTAssertEqual(report.pictures, 1); XCTAssertEqual(GradeShare.read(in: folder)?.account, a)
        XCTAssertEqual(AssetStore.owners(of: AssetStore.id(of: png), in: root.appendingPathComponent("Assets")), [a.scope], "and the picture is that account's")
    }
    func testASnapshotWithoutGradesErasesAnotherAccountsHeldGrades() throws {
        var data = AppData()
        _ = try SnapshotImport.apply(snapshot(account: a, grades: true), to: &data, assets: root.appendingPathComponent("Assets"), grades: folder)
        XCTAssertEqual(GradeShare.read(in: folder)?.account, a)
        var other = AppData()
        _ = try SnapshotImport.apply(snapshot(account: b, grades: false), to: &other, assets: root.appendingPathComponent("Assets"), grades: folder)
        XCTAssertNil(GradeShare.read(in: folder), "the first account's grades are not kept for the second")
    }
    func testASnapshotWithoutGradesKeepsTheSameAccountsNewerGrades() throws {
        var data = AppData()
        _ = try SnapshotImport.apply(snapshot(account: a, grades: true), to: &data, assets: root.appendingPathComponent("Assets"), grades: folder)
        _ = try SnapshotImport.apply(snapshot(account: a, grades: false), to: &data, assets: root.appendingPathComponent("Assets"), grades: folder)
        XCTAssertEqual(GradeShare.read(in: folder)?.account, a)
    }
}

/// What the bridge would do with a late clear for an account that is no longer the linked one.
private enum ClearRequest {
    static func accepted(for who: SyncAccount, linked: SyncAccount, root: URL) throws -> Bool {
        let db = root.appendingPathComponent("nexus.sqlite"), store = try Store(url: db)
        try store.mutate { $0.syncLink = SyncLink(account: linked, now: Date()) }
        let body: [String: Any] = ["type": "grades", "protocol": 3, "action": "clear", "account": ["host": who.host, "userId": who.userId]]
        return BridgeHost.handle(try JSONSerialization.data(withJSONObject: body), database: db, inbox: root.appendingPathComponent("Inbox")).ok
    }
}
