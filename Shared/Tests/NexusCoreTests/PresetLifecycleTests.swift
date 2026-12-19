import XCTest
@testable import NexusCore

/// Third review: saved themes created and deleted without limit, deletion records, backup restore and an offline replica coming back.
final class PresetLifecycleTests: XCTestCase {
    private let a = SyncAccount(host: "school.schoology.com", userId: "111")
    private var dir: URL!
    private var store: Store!
    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("presets-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        store = try Store(url: dir.appendingPathComponent("nexus.sqlite"))
        try store.mutate(stamping: false) { $0.syncLink = SyncLink(account: a, now: Date()) }
    }
    override func tearDown() { try? FileManager.default.removeItem(at: dir) }
    private func wires(_ id: String, _ ms: Int64, deleted: Bool = false, by: String = "ext-1") -> [WireValue] {
        [WireValue(key: "pre:" + id, field: "name", value: .string("T " + id), at: Stamp(ms: ms, by: by)),
         WireValue(key: "pre:" + id, field: "theme", value: .object(["base": .string("light")]), at: Stamp(ms: ms, by: by)),
         WireValue(key: "pre:" + id, field: "deleted", value: .bool(deleted), at: Stamp(ms: ms, by: by))]
    }
    private func receive(_ values: [WireValue]) throws {
        try store.mutate(stamping: false) { d in
            XCTAssertTrue(SharedSync.receive(SyncBatch(account: a, replica: "ext-1", link: false, values: values), in: &d, replica: "desk-1", now: Date()))
        }
    }

    func testMoreThanTwoHundredThemesCreatedAndDeletedLeaveNoRecordsAndTheBackupStillWorks() throws {
        for i in 0..<260 {
            let id = "m\(i)"
            try store.mutate { $0.presets.append(ThemePreset(presetID: id, name: "Mine \(i)", theme: .object(["base": .string("light")]))) }
            XCTAssertTrue(store.data.presets.contains { $0.presetID == id && $0.deletedAt == nil })
            try store.mutate { d in if let k = d.presets.firstIndex(where: { $0.presetID == id }) { d.presets[k].deletedAt = Date(); d.presets[k].modifiedAt = Date() } }
        }
        XCTAssertEqual(store.data.presets.count, 0, "deletions are values; no record is kept for them")
        let deleted = store.data.sharedValues.filter { $0.key.hasPrefix("pre:") && $0.field == "deleted" }
        XCTAssertEqual(deleted.count, 260, "and every deletion is still remembered as a stamped value")
        XCTAssertTrue(deleted.allSatisfy { $0.value == .bool(true) })
        // live themes can still be made afterwards
        try store.mutate { $0.presets.append(ThemePreset(presetID: "again", name: "Again", theme: .object(["base": .string("light")]))) }
        let file = dir.appendingPathComponent("b.nexusbackup")
        try Backup.export(store, to: file)
        _ = try Backup.restore(file, into: store, safetyDirectory: dir.appendingPathComponent("safety"))
        XCTAssertEqual(store.data.presets.map(\.presetID), ["again"])
    }
    func testABackupFullOfDeletionRecordsRestoresAndTheyAreCompacted() throws {
        var d = store.data
        d.presets = (0..<350).map { i in var p = ThemePreset(presetID: "o\(i)", name: "Old \(i)", theme: .object(["base": .string("light")])); p.deletedAt = Date(); return p }
        d.presets.append(ThemePreset(presetID: "keep", name: "Keep", theme: .object(["base": .string("light")])))
        try store.mutate(stamping: false) { $0 = d }
        XCTAssertEqual(store.data.presets.filter { $0.deletedAt != nil }.count, 350, "stamped by no one, so still waiting to be proven deleted")
        let file = dir.appendingPathComponent("c.nexusbackup")
        try Backup.export(store, to: file)
        _ = try Backup.restore(file, into: store, safetyDirectory: dir.appendingPathComponent("safety"))
        XCTAssertTrue(store.data.presets.contains { $0.presetID == "keep" && $0.deletedAt == nil }, "the live theme is back")
    }
    func testAnOfflineReplicaReconnectingNeitherResurrectsNorLosesThemes() throws {
        try receive(wires("a", 1000) + wires("b", 1000) + wires("c", 1000))
        XCTAssertEqual(Set(store.data.presets.map(\.presetID)), ["a", "b", "c"])
        // deleted in Desk
        try store.mutate { d in let k = d.presets.firstIndex { $0.presetID == "a" }!; d.presets[k].deletedAt = Date(); d.presets[k].modifiedAt = Date() }
        XCTAssertEqual(Set(store.data.presets.map(\.presetID)), ["b", "c"], "the deletion record was compacted")
        // the extension was offline and still has the old live copy, reported again: not brought back
        try receive(wires("a", 1000))
        XCTAssertEqual(Set(store.data.presets.map(\.presetID)), ["b", "c"])
        // the extension edited it after the deletion while offline: that is a newer choice and it returns
        try receive(wires("a", Int64(Date().timeIntervalSince1970 * 1000) + 60_000))
        XCTAssertEqual(Set(store.data.presets.map(\.presetID)), ["a", "b", "c"])
        // deleted in the extension while Desk was off: the record goes and nothing waits
        try receive(wires("b", Int64(Date().timeIntervalSince1970 * 1000) + 120_000, deleted: true))
        XCTAssertEqual(Set(store.data.presets.map(\.presetID)), ["a", "c"])
        XCTAssertEqual(LookSync.presetsWaiting(store.data), 0)
    }
    func testNothingArrivingBeyondTheLimitIsLostAndRoomBringsItIn() throws {
        try receive((0..<ThemeTokens.presetLimit + 4).flatMap { wires("p\($0)", 1000 + Int64($0)) })
        XCTAssertEqual(store.data.presets.count, ThemeTokens.presetLimit)
        XCTAssertEqual(LookSync.presetsWaiting(store.data), 4)
        try store.mutate { d in let k = d.presets.firstIndex { $0.presetID == "p0" }!; d.presets[k].deletedAt = Date(); d.presets[k].modifiedAt = Date() }
        try receive([])
        XCTAssertEqual(store.data.presets.filter { $0.deletedAt == nil }.count, ThemeTokens.presetLimit, "a waiting theme took the room")
        XCTAssertEqual(LookSync.presetsWaiting(store.data), 3)
    }
}
