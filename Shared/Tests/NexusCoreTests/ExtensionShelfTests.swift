import XCTest
@testable import NexusCore

/// Safari's part of Nexus on a phone answers from a copy and queues what it hears; only the app files it.
@CoreActor final class ExtensionShelfTests: XCTestCase {
    private let me = SyncAccount(host: "demo.schoology.com", userId: "4242"), other = SyncAccount(host: "demo.schoology.com", userId: "5353")
    private var root: URL!
    override func setUp() async throws { root = FileManager.default.temporaryDirectory.appendingPathComponent("shelf-\(UUID())"); try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true) }
    override func tearDown() async throws { AppPaths.home = nil; try? FileManager.default.removeItem(at: root) }
    private func app(_ who: SyncAccount) throws -> (Store, URL) {
        let h = root.appendingPathComponent("app-\(who.userId)"); try FileManager.default.createDirectory(at: h, withIntermediateDirectories: true)
        let s = try Store(url: h.appendingPathComponent("nexus.sqlite"))
        var i = ImportPayload.Item(title: "Lab report"); i.schoologyId = "81001"; i.courseId = "7101"; i.host = who.host; i.due = "2026-12-18"; i.grade = "18/20"
        try s.mutate { $0.syncLink = SyncLink(account: who, now: Date()); $0.preferences.schoolTimeZone = "America/Los_Angeles"
            ExtensionImport.apply(ImportPayload(format: ImportPayload.formatName, formatVersion: 1, courses: [.init(id: "7101", name: "Biology")], assignments: [i], account: who), to: &$0); $0.assignments[0].notes = "private" }
        return (s, h)
    }
    private func ask(_ shelf: ExtensionShelf, _ m: [String: Any]) throws -> [String: Any] { try JSONSerialization.jsonObject(with: JSONEncoder().encode(shelf.answer(JSONSerialization.data(withJSONObject: m)))) as! [String: Any] }
    private func who(_ a: SyncAccount) -> [String: Any] { ["host": a.host, "userId": a.userId] }
    private func mark(_ a: SyncAccount, _ done: Bool, _ ms: Int64) -> [String: Any] { ["type": "sync", "protocol": 3, "calendar": true, "account": who(a), "replica": "ext-1", "values": [["key": "sgy:\(a.host)/a/81001", "field": "done", "value": done, "at": [ms, 0, "ext-1"]]]] }
    private var now: Int64 { Int64(Date().timeIntervalSince1970 * 1000) }

    func testMarksGoBothWaysAndRepeatingChangesNothing() async throws {
        let shelf = ExtensionShelf(root: root.appendingPathComponent("group")), (s, h) = try app(me); let pictures = h.appendingPathComponent("Assets")
        XCTAssertEqual(try ask(shelf, mark(me, true, now))["code"] as? String, "not-linked", "before the app has been opened")
        try shelf.put(s.data, pictures: pictures)
        XCTAssertEqual(try ask(shelf, ["type": "ping", "account": who(me)])["hub"] as? String, me.scope)
        XCTAssertEqual(try ask(shelf, mark(me, true, now))["ok"] as? Bool, true)
        XCTAssertFalse(s.data.assignments[0].isCompleted, "nothing is filed by Safari's part"); XCTAssertTrue(shelf.take(into: s, home: h)); XCTAssertTrue(s.data.assignments[0].isCompleted); XCTAssertFalse(shelf.take(into: s, home: h))
        try shelf.put(s.data, pictures: pictures); XCTAssertEqual(try ask(shelf, mark(me, true, now - 50_000))["ok"] as? Bool, true); XCTAssertFalse(shelf.take(into: s, home: h), "an older mark is not news")
        // Undone in the app: the extension is told, with a later stamp than its own.
        try s.mutate { $0.assignments[0].completedAt = nil }; try shelf.put(s.data, pictures: pictures)
        let back = try XCTUnwrap(try ask(shelf, ["type": "sync", "protocol": 3, "account": who(me), "replica": "ext-1", "values": []])["values"] as? [[String: Any]]).first { ($0["field"] as? String) == "done" }; XCTAssertEqual(back?["value"] as? Bool, false)
    }
    /// Before the student has agreed the extension cannot say who is signed in. It hears that Nexus was set up here, and no more.
    func testAnExtensionThatMayNotReadYetHearsOnlyThatNexusIsSetUp() async throws {
        let shelf = ExtensionShelf(root: root.appendingPathComponent("group")), (s, h) = try app(me)
        XCTAssertNil(try ask(shelf, ["type": "ping"])["agreed"], "nobody has set anything up")
        try shelf.put(s.data, pictures: h)
        let r = try ask(shelf, ["type": "ping"]); XCTAssertEqual(r["agreed"] as? Bool, true); XCTAssertNil(r["hub"])
        XCTAssertFalse(String(describing: r).contains(me.userId)); XCTAssertFalse(String(describing: r).contains(me.host))
        XCTAssertNil(try ask(shelf, ["type": "ping", "account": who(other)])["agreed"], "an account that is not in Nexus is told nothing")
        XCTAssertEqual(try ask(shelf, ["type": "sync"])["ok"] as? Bool, false, "and nothing is handed over without a name")
        try shelf.remove(me); XCTAssertNil(try ask(shelf, ["type": "ping"])["agreed"], "gone with the account")
    }
    func testAccountsHaveTheirOwnShelvesAndNothingPrivateLiesThere() async throws {
        let shelf = ExtensionShelf(root: root.appendingPathComponent("group")), (a, ah) = try app(me), (b, bh) = try app(other)
        try shelf.put(a.data, pictures: ah); try shelf.put(b.data, pictures: bh)
        XCTAssertEqual(try ask(shelf, mark(other, true, now))["ok"] as? Bool, true); XCTAssertFalse(shelf.take(into: a, home: ah)); XCTAssertTrue(shelf.take(into: b, home: bh)); XCTAssertFalse(a.data.assignments[0].isCompleted); XCTAssertTrue(b.data.assignments[0].isCompleted)
        let text = try String(contentsOf: shelf.home(me).appendingPathComponent("copy.json"), encoding: .utf8); XCTAssertFalse(text.contains("private")); XCTAssertFalse(text.contains("18"+"\\/20")); XCTAssertFalse(text.contains("18/20"))
        try shelf.remove(other); XCTAssertEqual(try ask(shelf, mark(other, false, now))["code"] as? String, "not-linked"); XCTAssertEqual(try ask(shelf, mark(me, false, now))["ok"] as? Bool, true)
        XCTAssertNil(try ask(shelf, ["type": "ping", "account": who(other)])["hub"]); XCTAssertEqual(try ask(shelf, ["type": "sync"])["ok"] as? Bool, false); XCTAssertEqual(shelf.answer(Data("no".utf8)).ok, false)
    }
    func testAnUnchangedShelfIsNotWrittenAgain() async throws {
        let shelf = ExtensionShelf(root: root.appendingPathComponent("group")), (s, h) = try app(me), f = shelf.home(me).appendingPathComponent("copy.json")
        try shelf.put(s.data, pictures: h); let was = try FileManager.default.attributesOfItem(atPath: f.path)[.systemFileNumber] as? Int
        try shelf.put(s.data, pictures: h); XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: f.path)[.systemFileNumber] as? Int, was)
    }
    func testPicturesAndImportsPassThrough() async throws {
        let shelf = ExtensionShelf(root: root.appendingPathComponent("group")), (s, h) = try app(me), pictures = h.appendingPathComponent("Assets")
        let png = "data:image/png;base64," + (Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) + Data(repeating: 7, count: 60)).base64EncodedString(), id = AssetStore.id(of: png)
        AssetStore.store(png, in: pictures, owner: me.scope); try s.mutate { $0.courses[0].cover = "asset:" + id }; try shelf.put(s.data, pictures: pictures)
        XCTAssertEqual(try ask(shelf, ["type": "asset", "protocol": 3, "action": "list", "account": who(me)])["assets"] as? [String], [id])
        try s.mutate { $0.courses[0].cover = nil }; try shelf.put(s.data, pictures: pictures); XCTAssertEqual(try ask(shelf, ["type": "asset", "protocol": 3, "action": "list", "account": who(me)])["assets"] as? [String], [])
        let item: [String: Any] = ["title": "Essay", "schoologyId": "81002", "courseId": "7101", "host": me.host, "due": "2026-12-20"]
        let r = try ask(shelf, ["type": "import", "payload": ["format": ImportPayload.formatName, "formatVersion": 1, "account": who(me), "assignments": [item]]]); XCTAssertEqual(r["queued"] as? Int, 1)
        XCTAssertTrue(shelf.take(into: s, home: h)); XCTAssertEqual(Set(s.data.assignments.map(\.title)), ["Lab report", "Essay"])
        let receipts = try ask(shelf, ["type": "status", "account": who(me), "batches": [r["batch"] as! String]])["receipts"] as? [String: Any]; XCTAssertEqual(receipts?.count, 1)
    }
    /// The extension replaces and withdraws only what it gave. What the app recorded itself is the student's history.
    func testTheExtensionsGradesNeverTouchTheAppsOwn() async throws {
        let shelf = ExtensionShelf(root: root.appendingPathComponent("group")), (s, h) = try app(me), own = h.appendingPathComponent("Grades"); try shelf.put(s.data, pictures: h)
        let t = Double(now) - 9_000_000
        XCTAssertTrue(GradeShare.write(GradeSnapshot(v: 1, at: t, courses: ["7101": CourseGrade(period: "Q1", letter: "B", pct: 85, at: t, src: "schoology", series: [[t - 5000, 80], [t, 85]], changes: []), "7102": CourseGrade(period: "Q1", letter: "A", pct: 95, at: t, src: "schoology", series: [[t, 95]], changes: [])], account: me), to: own))
        let mine = try Data(contentsOf: GradeShare.file(in: own))
        func put(_ at: Double, _ pct: Double) throws { let c: [String: Any] = ["period": "Q1", "letter": "A", "pct": pct, "at": at, "src": "schoology", "series": [[at, pct]], "changes": []]; XCTAssertEqual(try ask(shelf, ["type": "grades", "protocol": 3, "action": "put", "account": who(me), "grades": ["v": 1, "at": at, "courses": ["7101": c]]])["ok"] as? Bool, true) }
        try put(t + 1000, 91); XCTAssertTrue(shelf.take(into: s, home: h))
        let both = try XCTUnwrap(DeviceExchange.grades(home: h, account: me)); XCTAssertEqual(both.courses["7101"]?.pct, 91); XCTAssertEqual(both.courses["7101"]?.series.count, 3, "one line, made of both"); XCTAssertEqual(both.courses["7102"]?.pct, 95, "a course the extension does not know")
        XCTAssertEqual(try Data(contentsOf: GradeShare.file(in: own)), mine)
        XCTAssertEqual(try ask(shelf, ["type": "grades", "protocol": 3, "action": "clear", "account": who(me)])["ok"] as? Bool, true); XCTAssertTrue(shelf.take(into: s, home: h))
        XCTAssertEqual(try Data(contentsOf: GradeShare.file(in: own)), mine, "withdrawn in Safari, still recorded here"); XCTAssertEqual(DeviceExchange.grades(home: h, account: me)?.courses["7101"]?.pct, 85)
    }
}
