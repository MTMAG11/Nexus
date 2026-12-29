import XCTest
import Foundation
@testable import NexusCore
@testable import NexusHost

/// Schoology as the program around the engine would read it: answers given in the school's place.
final class FakeSchool: @unchecked Sendable {
    private let lock = NSLock()
    private var said: [(String, [String: Any])] = [], gone: [String] = []
    var answer: (String, [String: Any]) throws -> [String: Any] = { _, _ in ["problem": "login"] }
    var asked: [(op: String, args: [String: Any])] { lock.withLock { said.map { ($0.0, $0.1) } } }
    var forgotten: [String] { lock.withLock { gone } }
    func calls(_ m: Machine) -> HostCalls {
        let rest = m.calls
        return HostCalls { [self] op, name, d in
            guard op.hasPrefix("school.") else { return try rest.call(op, name, d) }
            if op == "school.forget" { lock.withLock { gone.append(name) }; return Data() }
            var a = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] ?? [:]; a["at"] = name
            lock.withLock { said.append((op, a)) }
            return try JSONSerialization.data(withJSONObject: try answer(op, a))
        }
    }
}

@CoreActor final class SchoolTests: HostCase {
    private func engine(_ m: Machine, _ s: FakeSchool, at: Date? = nil) throws -> Engine { try Engine(root: m.root, device: "Phone", host: s.calls(m), prefix: "droid", zone: "America/Chicago", locale: "en_US", now: at ?? now) }
    private func reading(_ titles: [String], user: String = "4242", complete: Bool = true, more: Bool = false, grades: [String: Any]? = nil, score: String? = nil) -> [String: Any] {
        var o: [String: Any] = ["user": user, "status": "ok", "more": more, "payload": ["format": "nexusdesk-import", "formatVersion": 1, "complete": complete, "courses": [["id": "7100", "name": "World History"]], "assignments": titles.enumerated().map { i, t in
            var a: [String: Any] = ["schoologyId": "\(8001 + i)", "title": t, "url": "https://lab.schoology.com/assignment/\(8001 + i)", "courseName": "World History", "courseId": "7100", "due": "2026-11-20T23:59", "checkedAt": ISO8601DateFormatter().string(from: now)]; if let score { a["grade"] = score }; return a }],
            "seen": ["materials": ["7100": ["found": true, "items": [["id": "m1", "kind": "file", "title": "Silk road map", "url": "https://lab.schoology.com/course/7100/materials/gp/5"], ["id": "m2", "kind": "assignment", "title": "x", "url": "https://lab.schoology.com/assignment/8001", "work": "8001"]]]], "reports": ["7100": ["found": true, "course": ["id": "7100"]]]]]
        if let grades { o["grades"] = grades }; return o
    }
    private func join(_ e: Engine, _ user: String = "4242", session: String = "s1", grades: Bool = true) async throws { try await ask(e, "school.connect", ["host": "lab.schoology.com", "user": user, "session": session, "grades": grades, "name": "Alder High School"]) }
    private func tasks(_ e: Engine) async throws -> [String] { rows(try await ask(e, "tasks")).compactMap { $0["title"] as? String } }
    private func school(_ e: Engine) async throws -> [String: Any] { let r = try await ask(e, "state"); return try XCTUnwrap(r["school"] as? [String: Any]) }

    func testSigningInReadsInRoundsAndKeepsEveryOne() async throws {
        let m = Machine(), s = FakeSchool(), e = try engine(m, s); var full = 0
        s.answer = { [self] _, a in
            if a["mode"] as? String == "discover" { return reading(["Read the chapter"], complete: false) }
            full += 1; return full == 1 ? reading(["Read the chapter", "Map quiz"], complete: false, more: true) : reading(["Read the chapter", "Map quiz", "Essay"], grades: ["7100": ["period": "", "letter": "A-", "pct": 91.5]])
        }
        try await join(e); var v = try await school(e); XCTAssertEqual(v["signedIn"] as? Bool, true); XCTAssertEqual(v["due"] as? Bool, true)
        try await ask(e, "school.read"); v = try await school(e)
        XCTAssertEqual(s.asked.map { $0.args["mode"] as? String }, ["discover", "full", "full"]); XCTAssertEqual(s.asked[0].args["at"] as? String, "s1\nlab.schoology.com")
        XCTAssertEqual((s.asked[2].args["known"] as? [String: Any])?.count, 2, "what was read is not asked for again")
        XCTAssertNil(v["problem"]); XCTAssertEqual(v["due"] as? Bool, false); XCTAssertEqual(v["unfinished"] as? Bool, false)
        let t1 = try await ask(e, "tasks"); XCTAssertEqual(Set(rows(t1).compactMap { $0["title"] as? String }), ["Read the chapter", "Map quiz", "Essay"])
        let all = try await ask(e, "courses"), c = try XCTUnwrap(list(all, "courses").first); XCTAssertEqual(c["letter"] as? String, "A-"); XCTAssertEqual(c["percent"] as? String, "91.5%")
        // Kept over a restart, session and all.
        let again = try engine(m, s); v = try await school(again); XCTAssertEqual(v["signedIn"] as? Bool, true); XCTAssertEqual(v["session"] as? String, "s1"); let t2 = try await tasks(again); XCTAssertEqual(t2.count, 3)
    }
    func testAnEndedSessionOrNoNetworkLeavesEverything() async throws {
        let m = Machine(), s = FakeSchool(), e = try engine(m, s); s.answer = { [self] _, _ in reading(["Read the chapter"]) }
        try await join(e); try await ask(e, "school.read")
        s.answer = { _, _ in ["problem": "login"] }; try await ask(e, "school.read"); var v = try await school(e)
        XCTAssertEqual(v["signedOut"] as? Bool, true); XCTAssertEqual(v["unfinished"] as? Bool, false); let t3 = try await tasks(e); XCTAssertEqual(t3.count, 1)
        s.answer = { _, _ in ["problem": "offline"] }; try await ask(e, "school.read"); v = try await school(e); XCTAssertEqual(v["offline"] as? Bool, true); let t4 = try await tasks(e); XCTAssertEqual(t4.count, 1)
        s.answer = { _, _ in throw HostCalls.Failure.failed("The page stopped.") }; try await ask(e, "school.read"); v = try await school(e); XCTAssertEqual(v["problemText"] as? String, "The page stopped.")
        s.answer = { [self] _, _ in reading([], complete: true) }; try await ask(e, "school.read"); let t5 = try await tasks(e); XCTAssertEqual(t5.count, 1, "an empty answer removes nothing")
    }
    func testAReadingOfSomeoneElseChangesNothing() async throws {
        let m = Machine(), s = FakeSchool(), e = try engine(m, s); s.answer = { [self] _, _ in reading(["Not mine"], user: "5353") }
        try await join(e); try await ask(e, "school.read"); let v = try await school(e)
        XCTAssertEqual(v["problem"] as? String, "Signed in as someone else"); let t6 = try await tasks(e); XCTAssertEqual(t6.count, 0)
    }
    func testAReadingOvertakenByAnotherAccountIsDropped() async throws {
        let m = Machine(), s = FakeSchool(), e = try engine(m, s), gate = DispatchSemaphore(value: 0)
        s.answer = { [self] _, _ in gate.wait(); return reading(["Alice's work"]) }
        try await join(e); async let r = ask(e, "school.read"); while s.asked.isEmpty { try await Task.sleep(nanoseconds: 5_000_000) }
        try await join(e, "5353", session: "s2"); gate.signal(); gate.signal(); _ = try await r
        let t7 = try await tasks(e); XCTAssertEqual(t7.count, 0, "Bob does not see Alice's work"); let v = try await school(e); XCTAssertEqual(v["user"] as? String, "5353"); XCTAssertEqual(v["reading"] as? Bool, false)
        // Each has a folder and a session; removing one forgets only its own.
        let a = list(try await ask(e, "state"), "accounts"); XCTAssertEqual(a.count, 2)
        try await ask(e, "account.remove", ["id": a.first { $0["current"] as? Bool == true }!["id"]!]); for _ in 0..<100 where s.forgotten.isEmpty { try await Task.sleep(nanoseconds: 5_000_000) }; XCTAssertEqual(s.forgotten, ["s2"])
        let back = try await school(e); XCTAssertEqual(back["user"] as? String, "4242"); XCTAssertEqual(back["session"] as? String, "s1")
    }
    func testNoGradesWithoutAYesAndNoneAfterItIsTakenBack() async throws {
        let m = Machine(), s = FakeSchool(), e = try engine(m, s), g: [String: Any] = ["7100": ["period": "S1", "letter": "B", "pct": 84]]
        s.answer = { [self] op, a in op == "school.page" ? ["found": true, "course": ["id": "7100"]] : reading(["Read the chapter"], grades: g, score: "18 / 20") }
        try await join(e, grades: false); try await ask(e, "school.read")
        XCTAssertTrue(s.asked.allSatisfy { $0.args["wantsGrades"] as? Bool == false }); XCTAssertTrue(e.data.assignments.allSatisfy { $0.school?.grade == nil }); XCTAssertTrue(e.grades.isEmpty)
        let id = e.data.courses[0].id.uuidString; let off = try await ask(e, "school.page", ["kind": "grades", "course": id]); XCTAssertEqual(off["off"] as? Bool, true); XCTAssertFalse(s.asked.contains { $0.op == "school.page" })
        let pages = try XCTUnwrap(e.home).appendingPathComponent("Pages"); XCTAssertFalse(FileManager.default.fileExists(atPath: pages.appendingPathComponent("grades-7100.json").path))
        try await ask(e, "school.grades", ["on": true]); try await ask(e, "school.read"); XCTAssertEqual(e.grades["7100"]?.letter, "B"); XCTAssertTrue(FileManager.default.fileExists(atPath: pages.appendingPathComponent("grades-7100.json").path))
        // Taken back while a reading is on its way: what comes is filed without a score.
        try await ask(e, "school.grades", ["on": false, "erase": true]); XCTAssertTrue(e.grades.isEmpty); XCTAssertFalse(FileManager.default.fileExists(atPath: pages.appendingPathComponent("grades-7100.json").path))
        let gate = DispatchSemaphore(value: 0); try await ask(e, "school.grades", ["on": true]); let before = s.asked.count
        s.answer = { [self] _, _ in gate.wait(); return reading(["Read the chapter"], grades: g, score: "18 / 20") }
        async let r = ask(e, "school.read"); while s.asked.count == before { try await Task.sleep(nanoseconds: 5_000_000) }
        try await ask(e, "school.grades", ["on": false, "erase": true]); try await ask(e, "school.grades", ["on": true]); gate.signal(); _ = try await r
        XCTAssertTrue(e.grades.isEmpty, "read for the old yes"); XCTAssertTrue(e.data.assignments.allSatisfy { $0.school?.grade == nil })
    }
    func testGradeHistoryIsOnlyAddedTo() async throws {
        let m = Machine(), s = FakeSchool(); var day = now
        for p in [90.0, 90.0, 87.5, 93.0] {
            let e = try engine(m, s, at: day); s.answer = { [self] _, _ in reading(["Read the chapter"], grades: ["7100": ["period": "", "letter": "A", "pct": p]]) }
            if e.book.current == nil { try await join(e) }; try await ask(e, "school.read"); day += 86_400
        }
        let e = try engine(m, s, at: day); XCTAssertEqual(e.grades["7100"]?.series.compactMap(\.last), [90, 87.5, 93])
        XCTAssertEqual(try GradeHistory.read(in: XCTUnwrap(e.home).appendingPathComponent("Grades")).compactMap(\.pct), [90, 87.5, 93])
    }
    func testPagesAreKeptAndOnlyTheSchoolsOwnAreAsked() async throws {
        let m = Machine(), s = FakeSchool(), e = try engine(m, s); s.answer = { [self] op, a in op == "school.run" ? reading(["Read the chapter"]) : a["kind"] as? String == "notifications" ? ["found": true, "items": [["id": "1", "kind": "grade", "text": "A grade was posted"], ["id": "2", "kind": "event", "text": "Trip"]]] : ["problem": "offline"] }
        try await join(e); try await ask(e, "school.read"); let id = e.data.courses[0].id.uuidString
        let p = try await ask(e, "school.page", ["kind": "materials", "course": id]); XCTAssertFalse(s.asked.contains { $0.op == "school.page" }, "read a moment ago")
        XCTAssertNotNil(list(p["page"], "items").first { $0["work"] as? String == "8001" }?["row"]); XCTAssertEqual(list(p["page"], "items").count, 2)
        let forced = try await ask(e, "school.page", ["kind": "materials", "course": id, "force": true]); XCTAssertEqual(forced["problem"] as? String, "You’re offline"); XCTAssertEqual(list(forced["page"], "items").count, 2, "kept while offline")
        let t8 = try await ask(e, "search", ["text": "silk"]); XCTAssertEqual(list(t8, "results").first?["title"] as? String, "Silk road map")
        let t9 = try await ask(e, "school.page", ["kind": "notifications"]); XCTAssertEqual(list(t9["page"], "items").count, 2)
        try await ask(e, "school.grades", ["on": false]); let t10 = try await ask(e, "school.page", ["kind": "notifications", "kept": true]); XCTAssertEqual(list(t10["page"], "items").count, 1)
        let n = s.asked.count; for u in ["https://evil.example/course/7100", "http://lab.schoology.com/x", "https://lab.schoology.com@evil.example/"] { try await ask(e, "school.page", ["kind": "discussion", "url": u], fails: true) }; XCTAssertEqual(s.asked.count, n)
    }
    func testSigningOutKeepsTheWork() async throws {
        let m = Machine(), s = FakeSchool(), e = try engine(m, s); s.answer = { [self] _, _ in reading(["Read the chapter"]) }
        try await join(e); try await ask(e, "school.read"); try await ask(e, "school.signout"); let v = try await school(e)
        XCTAssertEqual(v["signedIn"] as? Bool, false); XCTAssertEqual(v["signedOut"] as? Bool, true); let t11 = try await tasks(e); XCTAssertEqual(t11.count, 1)
        // In again, with a new session: the same account, nothing twice.
        try await join(e, session: "s9"); try await ask(e, "school.read"); let t12 = try await tasks(e); XCTAssertEqual(t12.count, 1); let t13 = try await ask(e, "state"); XCTAssertEqual(list(t13, "accounts").count, 1)
    }
    func testTheCalendarLinkNeedsNoSignIn() async throws {
        let m = Machine(), e = try engine(m, FakeSchool()); try await ask(e, "account.local"); try await ask(e, "capture", ["text": "my own"])
        let ics = "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//x\r\nBEGIN:VEVENT\r\nUID:assignment-8001\r\nSUMMARY:Lab report\r\nDTSTART:20261119T235900Z\r\nDTEND:20261119T235900Z\r\nURL:https://lab.schoology.com/assignment/8001\r\nEND:VEVENT\r\nEND:VCALENDAR"
        e.feedFetch = { _ in ics }
        try await ask(e, "feed.set", ["link": "http://127.0.0.1/x"], fails: true); try await ask(e, "feed.set", ["link": "webcal://lab.schoology.com/calendar/feed/ical/1/x/ical.ics"])
        let t14 = try await ask(e, "tasks"); XCTAssertTrue(rows(t14).contains { $0["title"] as? String == "Lab report" }); let v = try await school(e); XCTAssertEqual(v["feed"] as? Bool, true); XCTAssertEqual(v["due"] as? Bool, false)
        XCTAssertFalse(String(decoding: try Data(contentsOf: m.root.appendingPathComponent("accounts.json")), as: UTF8.self).contains("ical.ics"), "the link is a secret")
        e.feedFetch = { _ in throw StoreError("The calendar feed could not be reached.") }; try await ask(e, "school.read"); let w = try await school(e); XCTAssertNotNil(w["problem"]); let t15 = try await tasks(e); XCTAssertEqual(t15.count, 2)
        try await ask(e, "feed.set", ["link": ""]); let x = try await school(e); XCTAssertEqual(x["feed"] as? Bool, false); XCTAssertNil(x["problem"])
    }
    func testTheSumsAreTheExtensions() throws {
        let src = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../NexusExtension/src/core").standardizedFileURL
        let g = GradeMath(try GradeMath.files.map { try String(contentsOf: src.appendingPathComponent($0 + ".js"), encoding: .utf8) })
        func row(_ l: String, _ level: String = "regular", _ c: Double = 1) -> GradeMath.Row { .init(id: UUID().uuidString, letter: l, level: level, credits: c, counts: true) }
        let r = try XCTUnwrap(g.gpa([row("A"), row("B")])); XCTAssertEqual(r.unweighted, 3.5); XCTAssertEqual(r.counted, 2); XCTAssertEqual(r.letters.first, "A+"); XCTAssertNil(g.gpa([])?.unweighted)
        let course: [String: Any] = ["id": "7100", "grade": [:], "periods": [["id": "p", "name": "S1", "grade": [:], "items": [], "categories": [["id": "c", "name": "Work", "grade": [:], "items": [["id": "1", "title": "a", "score": 9, "max": 10], ["id": "2", "title": "b", "max": 10]]]]]]]
        let w = try XCTUnwrap(g.whatIf(course: course, entries: ["g2": ["score": 5, "max": 10]])); XCTAssertEqual(try XCTUnwrap(w.percent), 70, accuracy: 0.01); XCTAssertEqual(try XCTUnwrap(w.before), 90, accuracy: 0.01)
    }
}
