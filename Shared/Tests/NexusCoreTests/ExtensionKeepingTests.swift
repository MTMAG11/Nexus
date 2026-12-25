import XCTest
@testable import NexusCore

/// What the extension inside the phone app keeps: carried by the app's backup, brought in from elsewhere, never mixed between people, never lost halfway.
final class ExtensionKeepingTests: XCTestCase {
    private let alice = SyncAccount(host: "demo.schoology.com", userId: "4242"), bob = SyncAccount(host: "demo.schoology.com", userId: "5353")
    private func home() -> URL { let u = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true); try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true); return u }
    private func file(_ who: [SyncAccount], note: String = "Bring the atlas", on: Bool = true) -> String {
        let all = who.map { w in ["scope": w.scope, "data": ["notes": ["1": ["text": note, "at": 5]], "gradeHistory": [
            ["c": "7101", "p": "", "l": "A", "pct": 93.25, "at": 1_700_000_000_000, "src": "schoology"], ["c": "7101", "p": "Q2", "l": "B+", "pct": NSNull(), "at": 1_700_000_100_000, "src": "schoology"],
            ["c": "7101", "p": "", "l": "A", "pct": 99, "at": 1_700_000_200_000, "src": "entered"], ["c": "7101", "p": "", "l": "", "pct": NSNull(), "at": 1_700_000_300_000, "src": "schoology", "gap": true], ["c": "../x", "p": "", "l": "A", "pct": 90, "at": 1_700_000_400_000, "src": "schoology"]]]] as [String: Any] }
        return String(decoding: try! JSONSerialization.data(withJSONObject: ["format": "nexus-extension-backup", "formatVersion": 1, "settings": ["features": ["gradeHistory": on]], "accounts": all]), as: UTF8.self)
    }
    private func note(_ t: String?) -> String? { guard let t, let o = try? JSONSerialization.jsonObject(with: Data(t.utf8)) as? [String: Any], let a = (o["accounts"] as? [[String: Any]])?.first, let n = (a["data"] as? [String: Any])?["notes"] as? [String: [String: Any]] else { return nil }; return n["1"]?["text"] as? String }

    func testOnlyTheirOwnThings() throws {
        let both = file([alice, bob]); XCTAssertEqual(ExtensionKeeping.owners(of: both), [alice.scope, bob.scope])
        let mine = try XCTUnwrap(ExtensionKeeping.only(alice, in: both)); XCTAssertEqual(ExtensionKeeping.owners(of: mine), [alice.scope]); XCTAssertNil(ExtensionKeeping.only(bob, in: mine))
        let k = ExtensionKeeping(home()); XCTAssertThrowsError(try k.put(mine, prefer: "here", for: bob)); XCTAssertThrowsError(try k.save(both, for: alice)); XCTAssertNil(k.waiting); XCTAssertTrue(k.all.isEmpty)
        for t in ["", "{}", "[]", #"{"format":"nexus-extension-backup"}"#, #"{"format":"nexusdesk-backup","accounts":[]}"#] { XCTAssertNil(ExtensionKeeping.owners(of: t), t) }
        XCTAssertTrue(ExtensionKeeping.recordsGrades(both)); XCTAssertFalse(ExtensionKeeping.recordsGrades(file([alice], on: false)))
    }
    /// Read from Schoology, with its exact time and value. Not what was typed in, not a gap, not nonsense.
    func testReadingsAreTakenAsTheyAre() throws {
        let r = ExtensionKeeping.readings(of: alice, in: file([alice]))
        XCTAssertEqual(r, [GradeReading(course: "7101", period: "", letter: "A", pct: 93.25, at: 1_700_000_000_000), GradeReading(course: "7101", period: "Q2", letter: "B+", pct: nil, at: 1_700_000_100_000)])
        let g = home().appendingPathComponent("Grades"), before = GradeReading(course: "7101", period: "", letter: "A-", pct: 91, at: 1_699_000_000_000); try GradeHistory.add([before], in: g)
        for _ in 0..<2 { try GradeHistory.add(r, in: g) }; XCTAssertEqual(try GradeHistory.read(in: g), [before] + r, "twice is once, and what was there stays first")
    }
    /// It waits until the extension has said that it is done; the same file twice waits once; one that is refused is set aside, not thrown away.
    func testWaitsUntilItIsDone() throws {
        let h = home(), k = ExtensionKeeping(h); try k.save(file([alice], note: "kept"), for: alice)
        try k.put(file([alice], note: "one"), prefer: "here", for: alice); try k.put(file([alice], note: "one"), prefer: "here", for: alice); try k.put(file([alice], note: "two"), prefer: "file", for: alice)
        XCTAssertEqual(ExtensionKeeping(h).all.map(note), ["kept", "one", "two"]); let a = try XCTUnwrap(ExtensionKeeping(h).waiting); XCTAssertEqual(note(a.text), "one"); XCTAssertEqual(a.prefer, "here")
        k.done("../kept"); XCTAssertEqual(k.all.count, 3); k.done(a.id); let b = try XCTUnwrap(k.waiting); XCTAssertEqual(note(b.text), "two"); k.refused(b.id); XCTAssertNil(k.waiting)
        XCTAssertTrue(FileManager.default.fileExists(atPath: h.appendingPathComponent("Extension/refused-\(b.id).json").path)); XCTAssertEqual(k.all.map(note), ["kept"])
    }
    @MainActor func testTheAppsBackupHoldsIt() throws {
        let a = home(), b = home(), s = try Store(url: a.appendingPathComponent("nexus.sqlite")), t = try Store(url: b.appendingPathComponent("nexus.sqlite"))
        try s.mutate { d in SharedSync.link(self.alice, in: &d, replica: s.replica, now: Date()); d.tasks = [TaskItem(title: "Kept")] }; try ExtensionKeeping(a).save(file([alice]), for: alice)
        let f = a.appendingPathComponent("x.nexusbackup"); try Backup.export(s, to: f, beside: try BackupExtras.gather(s.data, home: a)); let read = try Backup.read(f)
        XCTAssertThrowsError(try read.check(for: bob)); try FullRestore.run(read, into: t, home: b, account: alice, safety: b.appendingPathComponent("Backups"))
        let w = try XCTUnwrap(ExtensionKeeping(b).waiting); XCTAssertEqual(note(w.text), "Bring the atlas"); XCTAssertEqual(w.prefer, "file"); XCTAssertEqual(t.data.tasks.map(\.title), ["Kept"])
        // A file made before this existed has none, and is as good as before.
        try s.mutate { _ in }; let old = a.appendingPathComponent("old.nexusbackup"); try Backup.export(s, to: old, beside: BackupExtras(grades: nil, history: nil, pictures: nil)); XCTAssertNil(try Backup.read(old).beside?.extensions)
    }
}
