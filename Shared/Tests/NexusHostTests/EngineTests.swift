import XCTest
import Foundation
@testable import NexusCore
@testable import NexusHost

/// The engine asked the way the Windows and Android programs ask it: JSON in, JSON out.
final class Machine: @unchecked Sendable {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("nexus-host-\(UUID().uuidString)", isDirectory: true)
    private let lock = NSLock(); private var kept: [String: Data] = [:]
    /// A folder only the program can open, as on Android.
    var shared: URL?
    var secrets: [String] { lock.withLock { kept.keys.sorted() } }
    var calls: HostCalls {
        HostCalls { [self] op, name, data in
            let n = name.split(separator: "\n", omittingEmptySubsequences: false).last.map(String.init) ?? ""
            switch op {
            case "secret.get": guard let d = lock.withLock({ kept[name] }) else { throw HostCalls.Failure.missing }; return d
            case "secret.set": lock.withLock { kept[name] = data }; return Data()
            case "secret.drop": lock.withLock { kept[name] = nil }; return Data()
            default: break
            }
            guard let f = shared else { throw HostCalls.Failure.failed("The folder is away.") }
            let u = f.appendingPathComponent(n)
            switch op {
            case "folder.names": return Data(try FileManager.default.contentsOfDirectory(atPath: f.path).joined(separator: "\n").utf8)
            case "folder.glance": return Data("\(UUID())".utf8)
            case "folder.read": guard let d = try? Data(contentsOf: u) else { throw HostCalls.Failure.missing }; return d
            case "folder.write": try data.write(to: u, options: .atomic); return Data()
            default: try? FileManager.default.removeItem(at: u); return Data()
            }
        }
    }
    deinit { try? FileManager.default.removeItem(at: root) }
}

@CoreActor class HostCase: XCTestCase {
    // A Tuesday, 10:20 in Chicago, during a lesson of the sample student.
    let now = ISO8601DateFormatter().date(from: "2026-11-17T16:20:00Z")!
    func engine(_ m: Machine, at: Date? = nil, device: String = "Laptop") throws -> Engine { try Engine(root: m.root, device: device, host: m.calls, zone: "America/Chicago", locale: "en_US", now: at ?? now) }
    @discardableResult func ask(_ e: Engine, _ what: String, _ more: [String: Any] = [:], fails: Bool = false, file: StaticString = #filePath, line: UInt = #line) async throws -> [String: Any] {
        var o = more; o["do"] = what
        let d = await e.handle(try JSONSerialization.data(withJSONObject: o)), a = try XCTUnwrap(JSONSerialization.jsonObject(with: d) as? [String: Any], file: file, line: line)
        XCTAssertEqual(a["ok"] as? Bool, !fails, "\(what): \(a["error"] ?? "")", file: file, line: line); return a
    }
    func list(_ a: Any?, _ k: String) -> [[String: Any]] { (a as? [String: Any])?[k] as? [[String: Any]] ?? [] }
    func rows(_ a: [String: Any], _ k: String = "sections") -> [[String: Any]] { list(a, k).flatMap { list($0, "items") } }
    func sample(_ m: Machine) async throws -> Engine { let e = try engine(m); try await ask(e, "account.sample"); return e }
}

@CoreActor final class EngineTests: HostCase {
    func testNothingIsShownBeforeAnAccountIsChosen() async throws {
        let e = try engine(Machine()), s = try await ask(e, "state")
        XCTAssertNil(s["account"]); XCTAssertEqual(s["today"] as? String, "2026-11-17"); XCTAssertNotNil((s["look"] as? [String: Any])?["accent"])
        try await ask(e, "capture", ["text": "essay friday"], fails: true)
        try await ask(e, "no such thing", fails: true)
        let bad = await e.handle(Data("nonsense".utf8)); XCTAssertTrue(String(decoding: bad, as: UTF8.self).contains(#""ok":false"#))
    }

    /// Several years of school. What is on a screen after every touch has to come at once; this debug build gets ten times what a person would notice. Prints the times.
    func testEveryScreenOfAVeryLargeAccount() async throws {
        let e = try engine(Machine()); try await ask(e, "account.local", ["name": "Large"]); let at = now
        try e.store!.mutate(stamping: false) { d in d.courses = (0..<24).map { Course(name: "Course \($0)", colorHex: "#336699") }
            d.assignments = (0..<6000).map { i in var a = Assignment(title: "Invented task \(i)", dueDate: at.addingTimeInterval(Double(i % 900 - 800) * 86_400), hasTime: i % 3 == 0); a.courseID = d.courses[i % 24].id; if i % 900 < 780 { a.completedAt = at }; return a }
            d.tasks = (0..<1500).map { i in var t = TaskItem(title: "To-do \(i)"); t.dueDate = at.addingTimeInterval(Double(i % 300 - 250) * 86_400); if i % 300 < 240 { t.completedAt = at }; return t } }
        e.reload(); let c = e.courses[0].id.uuidString, w = e.work[0].id.word
        for (what, more) in [("state", [:]), ("today", [:]), ("tasks", [:]), ("tasks", ["filter": "done"]), ("courses", [:]), ("course", ["id": c]), ("days", ["from": "2026-11-01", "days": 42]), ("search", ["text": "task 59"]), ("glance", [:]), ("reminders", [:]), ("work", ["ref": w]), ("done", ["ref": w, "done": true])] as [(String, [String: Any])] {
            let t = Date(), d = await e.handle(try JSONSerialization.data(withJSONObject: more.merging(["do": what]) { a, _ in a })), s = Date().timeIntervalSince(t)
            print(String(format: "LARGE %-10@ %5.0f ms %6d KB", what as NSString, s * 1000, d.count / 1024)); XCTAssertLessThan(s, 2, what); XCTAssertLessThan(d.count, 3_000_000, what)
        }
    }

    func testTheScreensOfTheSampleStudent() async throws {
        let m = Machine(), e = try await sample(m)
        let t = try await ask(e, "today"); XCTAssertEqual(t["title"] as? String, "Tuesday"); XCTAssertTrue((t["facts"] as? String ?? "").hasPrefix("November 17"))
        let stops = list(t["line"], "stops"); XCTAssertGreaterThan(stops.count, 3); XCTAssertEqual(stops.filter { $0["now"] as? Bool == true }.count, 1, "one lesson is on at 10:20")
        XCTAssertFalse(rows(t, "lists").isEmpty)
        let c = list(try await ask(e, "courses"), "courses"); XCTAssertGreaterThan(c.count, 3); XCTAssertNotNil(c.first { $0["percent"] != nil })
        for one in c {
            let v = try await ask(e, "course", ["id": one["id"]!])["course"]; XCTAssertFalse(list(v, "folders").isEmpty && list(v, "work").isEmpty)
            let p = one["cover"] as? [String: Any]; XCTAssertTrue(["art", "scene", "picture", "drawn"].contains(p?["kind"] as? String ?? ""))
        }
        for r in rows(try await ask(e, "tasks")) { let w = try await ask(e, "work", ["ref": r["ref"]!])["work"] as? [String: Any]; XCTAssertEqual(w?["title"] as? String, r["title"] as? String) }
        let week = list(try await ask(e, "days", ["from": "2026-11-16", "days": 7, "hours": true]), "days"); XCTAssertEqual(week.count, 7); XCTAssertEqual(week[1]["today"] as? Bool, true)
        for h in week.flatMap({ list($0, "hours") }) { XCTAssertLessThan(h["lane"] as! Int, h["lanes"] as! Int); XCTAssertLessThan(h["from"] as! Int, h["to"] as! Int) }
        let q1 = try await ask(e, "days", ["from": "2026-10-26", "days": 42]); XCTAssertEqual(list(q1, "days").count, 42)
        for k in ["settings", "themes", "art", "glance", "reminders", "sharing", "look"] { try await ask(e, k) }
        let q2 = try await ask(e, "themes"); XCTAssertGreaterThan(list(q2, "themes").count, 20)
    }

    func testABrowsersProfilesAreNamedAndAnythingElseIsNone() async throws {
        let m = Machine(), e = try engine(m), f = m.root.appendingPathComponent("Local State ü")
        try Data(#"{"profile":{"info_cache":{"Default":{"name":"Me","user_name":"me@example.org"},"Profile 2":{"name":"School","user_name":"student@school.example"}}}}"#.utf8).write(to: f)
        let all = list(try await ask(e, "profiles", ["path": f.path]), "profiles"); XCTAssertEqual(Set(all.compactMap { $0["directory"] as? String }), ["Default", "Profile 2"]); XCTAssertTrue(all.contains { $0["name"] as? String == "School" })
        try Data("not what it was".utf8).write(to: f); let bad = list(try await ask(e, "profiles", ["path": f.path]), "profiles"), gone = list(try await ask(e, "profiles", ["path": m.root.path + "/none"]), "profiles"); XCTAssertTrue(bad.isEmpty && gone.isEmpty)
    }

    /// What the extension sends for its made-up pages, the same file its own tests use: said to the bridge as a browser would, then taken in by the program.
    func testWhatTheExtensionSendsArrivesOnceAndKeepsWhatTheStudentDid() async throws {
        let m = Machine(), e = try engine(m, at: ISO8601DateFormatter().date(from: "2026-12-15T18:00:00Z")!); try await ask(e, "account.local", ["name": "My school"])
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../NexusExtension/tests/fixtures/sync-payload.js").standardizedFileURL
        let text = try String(contentsOf: file, encoding: .utf8), a = try XCTUnwrap(text.firstIndex(of: "{")), z = try XCTUnwrap(text.lastIndex(of: "}")), home = try XCTUnwrap(e.home)
        func say(_ type: String) throws -> [String: Any] {
            let d = Data("{\"type\":\"\(type)\",\"payload\":\(text[a...z])}".utf8); var n: Int32 = 0; let p = d.withUnsafeBytes { nexusBridge(home.path, $0.bindMemory(to: UInt8.self).baseAddress, Int32(d.count), &n) }; defer { nexusFree(p) }
            return try JSONSerialization.jsonObject(with: Data(bytes: try XCTUnwrap(p), count: Int(n))) as! [String: Any]
        }
        func maps() async throws -> [[String: Any]] { var r = rows(try await ask(e, "tasks")); r += rows(try await ask(e, "tasks", ["filter": "done"])); return r.filter { $0["title"] as? String == "Map quiz prep" } }
        XCTAssertEqual(try say("import")["ok"] as? Bool, true); var none = try await maps(); XCTAssertTrue(none.isEmpty, "the bridge itself changes nothing")
        var r = try await ask(e, "inbox"); XCTAssertEqual(r["changed"] as? Bool, true); none = try await maps(); XCTAssertEqual(none.count, 1)
        let known = list(try await ask(e, "courses"), "courses"); XCTAssertTrue(known.contains { ($0["fullName"] as? String ?? $0["name"] as? String)?.contains("World History") == true })
        try await ask(e, "done", ["ref": none[0]["ref"]!, "done": true]); _ = try say("import"); r = try await ask(e, "inbox"); none = try await maps(); XCTAssertEqual(none.count, 1); XCTAssertEqual(none.first?["done"] as? Bool, true)
    }

    func testDoneIsKeptAndTakenBack() async throws {
        let m = Machine(); var e = try await sample(m); let q3 = try await ask(e, "tasks"); let r = try XCTUnwrap(rows(q3).first { $0["done"] as? Bool == false }), ref = r["ref"] as! String
        func done(_ e: Engine) async throws -> Bool? { (try await ask(e, "work", ["ref": ref])["work"] as? [String: Any])?["done"] as? Bool }
        let a = try await ask(e, "done", ["refs": [ref]]); XCTAssertEqual((a["notice"] as? [String: Any])?["undo"] as? Bool, true)
        var is_ = try await done(e); XCTAssertEqual(is_, true)
        try await ask(e, "undo"); is_ = try await done(e); XCTAssertEqual(is_, false)
        try await ask(e, "done", ["refs": [ref]]); e = try engine(m); is_ = try await done(e); XCTAssertEqual(is_, true, "still done after the program was closed")
    }

    func testATaskIsUnderstoodAddedChangedMovedAndDeleted() async throws {
        let e = try await sample(Machine())
        let read = try await ask(e, "capture", ["text": "Print poem friday 4pm !high", "look": true]); XCTAssertEqual(read["title"] as? String, "Print poem"); XCTAssertEqual(read["due"] as? String, "Friday 4:00\u{202f}PM")
        let q4 = try await ask(e, "capture", ["text": "Print poem friday 4pm !high"]); let ref = try XCTUnwrap(q4["ref"] as? String)
        func it() async throws -> [String: Any] { try await ask(e, "work", ["ref": ref])["work"] as! [String: Any] }
        var w = try await it(); XCTAssertEqual(w["day"] as? String, "2026-11-20"); XCTAssertEqual(w["minute"] as? Int, 960); XCTAssertEqual(w["mine"] as? Bool, true)
        try await ask(e, "move", ["ref": ref, "day": "2026-11-23"]); w = try await it(); XCTAssertEqual(w["day"] as? String, "2026-11-23"); XCTAssertEqual(w["minute"] as? Int, 960, "the time stays")
        try await ask(e, "task.save", ["id": w["id"]!, "title": "Print the poem", "notes": "Two copies", "day": "2026-11-24", "repeats": "weekly"]); w = try await it()
        XCTAssertEqual(w["title"] as? String, "Print the poem"); XCTAssertNil(w["minute"]); XCTAssertEqual(w["repeats"] as? String, "weekly")
        try await ask(e, "task.save", ["id": w["id"]!, "title": "  "], fails: true)
        try await ask(e, "delete", ["ref": ref]); try await ask(e, "work", ["ref": ref], fails: true)
        try await ask(e, "undo"); w = try await it(); XCTAssertEqual(w["title"] as? String, "Print the poem")
    }

    func testAnEventRepeatsAndOneOfThemMoves() async throws {
        let e = try await sample(Machine())
        try await ask(e, "event.save", ["title": "Robotics", "start": "2026-11-18T16:00", "end": "2026-11-18T17:30", "repeats": "weekly", "category": "activity"])
        func at(_ day: String) async throws -> [[String: Any]] { list(list(try await ask(e, "days", ["from": day, "days": 1]), "days").first, "items").filter { $0["title"] as? String == "Robotics" } }
        var x = try await at("2026-11-25"); XCTAssertEqual(x.count, 1); let v = x[0]["event"] as! [String: Any]; XCTAssertEqual(v["start"] as? String, "2026-11-25T16:00")
        try await ask(e, "event.move", ["id": v["id"]!, "occurrence": v["occurrence"]!, "days": 1, "minutes": 0])
        x = try await at("2026-11-25"); XCTAssertTrue(x.isEmpty); x = try await at("2026-11-26"); XCTAssertEqual(x.count, 1); x = try await at("2026-12-02"); XCTAssertEqual(x.count, 1)
        try await ask(e, "event.save", ["title": "Backwards", "start": "2026-11-18T16:00", "end": "2026-11-18T15:00"], fails: true)
    }

    func testEveryThemeCanBeReadAndPutOn() async throws {
        let e = try await sample(Machine())
        for t in list(try await ask(e, "themes"), "themes") {
            func c(_ k: String) -> String { t[k] as! String }
            for g in ["ground", "panel"] { XCTAssertGreaterThanOrEqual(ThemeInk.contrast(c("ink"), c(g)), 4.5, c("name")); XCTAssertGreaterThanOrEqual(ThemeInk.contrast(c("quiet"), c(g)), 4.45, c("name")) }
            XCTAssertGreaterThanOrEqual(ThemeInk.contrast(c("onAccent"), c("accent")), 3, c("name"))
        }
        let q5 = try await ask(e, "themes", ["darkOnly": true]); let night = try XCTUnwrap(list(q5, "themes").first { $0["back"] != nil })["id"] as! String
        try await ask(e, "wear", ["theme": night, "dress": true]); let s = try await ask(e, "state")["look"] as! [String: Any]; XCTAssertEqual(s["id"] as? String, night); XCTAssertEqual(s["dark"] as? Bool, true)
        let c = list(try await ask(e, "courses"), "courses"); try await ask(e, "place", ["art": "lib:px-aurora", "courses": [c[0]["id"]!]])
        let q6 = try await ask(e, "courses"); XCTAssertEqual((list(q6, "courses")[0]["cover"] as? [String: Any])?["file"] as? String, "aurora")
    }

    func testTodayHasTheSamePartsAndSwitchesAsTheMac() async throws {
        let e = try await sample(Machine()); try await ask(e, "project.save", ["name": "Model bridge"]); let t = try await ask(e, "today"); XCTAssertEqual(list(t, "blocks").compactMap { $0["id"] as? String }, ["day", "todo", "courses", "progress", "events", "projects"])
        XCTAssertEqual(list(t, "parts").compactMap { $0["id"] as? String }, ["starred", "overdue", "near", "soon"]); XCTAssertFalse(list(t, "projects").isEmpty); XCTAssertFalse(list(t, "events").isEmpty)
        try await ask(e, "part", ["part": "projects", "on": false]); try await ask(e, "part", ["part": "events", "on": false]); try await ask(e, "part", ["part": "soon", "on": false]); try await ask(e, "column", ["on": true]); try await ask(e, "block", ["block": "courses", "to": 0])
        var n = try await ask(e, "today"); XCTAssertTrue(list(n, "projects").isEmpty); XCTAssertTrue(list(n, "events").isEmpty); XCTAssertFalse(list(n, "lists").contains { $0["kind"] as? String == "soon" }); XCTAssertEqual(n["oneColumn"] as? Bool, true); XCTAssertEqual(list(n, "blocks")[0]["id"] as? String, "courses")
        try await ask(e, "home.reset"); n = try await ask(e, "today"); XCTAssertEqual(list(n, "blocks").compactMap { $0["on"] as? Bool }, Array(repeating: true, count: 6)); XCTAssertEqual(n["oneColumn"] as? Bool, false)
        let c = list(try await ask(e, "courses"), "courses")[0]["id"]!, o = (try await ask(e, "course", ["id": c]))["course"] as? [String: Any] ?? [:]; XCTAssertNotNil(o["soon"]); XCTAssertNotNil(o["meets"])
    }
    /// Studio on Windows and Android: every screen shows what is tried, nothing is kept before Done, and Cancel leaves no trace.
    func testStudioTriesAndKeepsOnlyWithDone() async throws {
        let e = try await sample(Machine()); let all = list(try await ask(e, "themes"), "themes"), t = all[3]["id"] as! String
        func worn() async throws -> [String: Any] { let s = try await ask(e, "state"); return s["look"] as! [String: Any] }
        func cover() async throws -> String? { let c = try await ask(e, "courses"); return (list(c, "courses")[0]["cover"] as? [String: Any])?["file"] as? String }
        let was = try await worn()["id"] as? String, before = try await cover(), first = list(try await ask(e, "courses"), "courses")[0]["id"]!, today = try await ask(e, "today")
        XCTAssertFalse((today["sentence"] as? String ?? "").isEmpty); XCTAssertGreaterThan(list(today, "courses").count, 3)
        try await ask(e, "studio.open"); try await ask(e, "wear", ["theme": t]); try await ask(e, "place", ["art": "lib:px-aurora", "courses": [first]]); try await ask(e, "part", ["part": "courses", "on": false])
        var id = try await worn()["id"] as? String, c = try await cover(), now = try await ask(e, "today")
        XCTAssertEqual(id, t); XCTAssertEqual(c, "aurora"); XCTAssertTrue(list(now, "courses").isEmpty); XCTAssertEqual(e.data.preferences.look?.theme, nil)
        try await ask(e, "studio.undo"); id = try await worn()["id"] as? String; XCTAssertEqual(id, was); try await ask(e, "studio.redo")
        try await ask(e, "studio.close", ["keep": false]); id = try await worn()["id"] as? String; c = try await cover(); XCTAssertEqual(id, was); XCTAssertEqual(c, before)
        try await ask(e, "studio.open"); try await ask(e, "wear", ["theme": t]); try await ask(e, "place", ["art": "lib:px-aurora", "courses": [first]]); try await ask(e, "studio.close", ["keep": true])
        id = try await worn()["id"] as? String; c = try await cover(); now = try await ask(e, "state"); XCTAssertEqual(id, t); XCTAssertEqual(c, "aurora"); XCTAssertNil(now["studio"]); XCTAssertEqual(e.data.preferences.look?.theme, t)
    }

    /// Zones Windows has other names for: everything that writes a date in words is asked in each.
    func testAStudentAnywhereHasTasksRemindersEventsAndABackup() async throws {
        let was = SystemZone.current; defer { SystemZone.current = was }
        for (zone, clock) in [("Asia/Kolkata", "21:50"), ("Australia/Melbourne", "3:20"), ("America/Detroit", "11:20"), ("Europe/Kyiv", "18:20"), ("Etc/UTC", "16:20")] {
            let m = Machine(), e = try Engine(root: m.root, device: "Laptop", host: m.calls, zone: zone, locale: "en_GB", now: now); try await ask(e, "account.local", ["name": "My school"])
            XCTAssertEqual(e.zone.identifier, zone); XCTAssertEqual(e.clock(now), clock, zone)
            try await ask(e, "setting", ["key": "notifications", "value": true]); try await ask(e, "capture", ["text": "Water the plants tomorrow 4pm"])
            let r = list(try await ask(e, "reminders"), "reminders"); XCTAssertFalse(r.isEmpty, zone)
            for what in ["state", "today", "tasks", "settings", "glance"] { try await ask(e, what) }
            let file = m.root.appendingPathComponent("a.nexusbackup").path; try await ask(e, "backup", ["path": file]); try await ask(e, "restore", ["path": file]); let t = try await ask(e, "tasks"); XCTAssertEqual(rows(t).count, 1, zone)
        }
    }

    func testABackupComesBackWholeInANewAccount() async throws {
        let m = Machine(), e = try engine(m), file = m.root.appendingPathComponent("my.nexusbackup").path
        try await ask(e, "account.local", ["name": "First"]); let ref = try await ask(e, "capture", ["text": "Water the plants tomorrow"])["ref"] as! String
        try await ask(e, "backup", ["path": file, "password": "correct horse"]); let locked = try await ask(e, "backup.locked", ["path": file])["locked"] as? Bool; XCTAssertEqual(locked, true)
        try await ask(e, "account.local", ["name": "Second"]); try await ask(e, "work", ["ref": ref], fails: true)      // nothing of one account is seen from another
        try await ask(e, "restore", ["path": file, "password": "wrong"], fails: true); let q7 = try await ask(e, "tasks"); XCTAssertTrue(rows(q7).isEmpty)
        try await ask(e, "restore", ["path": file, "password": "correct horse"]); let w = try await ask(e, "work", ["ref": ref])["work"] as? [String: Any]; XCTAssertEqual(w?["title"] as? String, "Water the plants")
    }

    func testAnAccountIsRemovedWithItsSecretsAndNothingElse() async throws {
        let m = Machine(), e = try engine(m); try await ask(e, "account.local", ["name": "Stays"]); let stays = e.book.currentID!; try await ask(e, "capture", ["text": "Keep me"])
        try await ask(e, "account.local", ["name": "Goes"]); let goes = e.book.currentID!; m.shared = m.root.appendingPathComponent("s"); try await ask(e, "sharing.begin", ["folder": "host:x", "name": "x"]); XCTAssertEqual(m.secrets.count, 1)
        try await ask(e, "account.remove", ["id": goes.uuidString]); XCTAssertEqual(m.secrets, []); XCTAssertFalse(FileManager.default.fileExists(atPath: e.folder(of: goes).path))
        XCTAssertEqual(e.book.currentID, stays); let q8 = try await ask(e, "tasks"); XCTAssertEqual(rows(q8).count, 1)
    }
}
