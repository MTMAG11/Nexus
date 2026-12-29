import XCTest
import Foundation
@testable import NexusCore
@testable import NexusHost

/// Grades, timer, projects, notes, class times and days off, asked the way a program asks.
@CoreActor final class ToolTests: HostCase {
    private var scripts: [String: String] {
        let src = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../NexusExtension/src/core").standardizedFileURL
        return Dictionary(uniqueKeysWithValues: (GradeMath.files + ["timetable"]).map { ($0, (try? String(contentsOf: src.appendingPathComponent($0 + ".js"), encoding: .utf8)) ?? "") })
    }
    private func obj(_ a: Any?, _ k: String) -> [String: Any] { (a as? [String: Any])?[k] as? [String: Any] ?? [:] }
    private func word(_ a: Any?, _ k: String) -> String? { (a as? [String: Any])?[k] as? String }

    func testAGradeSheetAndWhatWouldBe() async throws {
        let e = try await sample(Machine()); try await ask(e, "scripts", ["files": scripts])
        let c = try XCTUnwrap(e.courses.first { !$0.sections.isEmpty }), n = c.sections[0]; let home = try XCTUnwrap(e.home)
        HostShelf(home).keep(["found": true, "course": ["id": n, "grade": ["percent": 90], "periods": [["id": "p", "name": "S1", "grade": ["percent": 90], "items": [], "categories": [["id": "c", "name": "Work", "weight": 100, "grade": ["percent": 90, "letter": "A-"],
            "items": [["id": "1", "title": "Quiz", "score": 9, "max": 10, "graded": true, "comment": "Well done"], ["id": "2", "title": "Essay", "max": 10], ["id": "3", "title": "Late one", "max": 5, "missing": true]]]]]]]], "grades-" + n, at: now)
        let s = try await ask(e, "sheet", ["id": c.id.uuidString]), g = list(s, "groups"); XCTAssertEqual(g.count, 1); XCTAssertEqual(word(g[0], "weight"), "100%"); XCTAssertEqual(word(g[0], "mark"), "A-  90%")
        XCTAssertEqual(list(g[0], "items").map { word($0, "shown") }, ["9 / 10", "– / 10", "Missing"]); XCTAssertEqual(s["canTry"] as? Bool, true); XCTAssertNil(s["would"])
        let t = try await ask(e, "sheet", ["id": c.id.uuidString, "entries": ["g2": ["score": 5, "max": 10]]]); XCTAssertEqual(word(obj(t, "would"), "percent"), "70%"); XCTAssertEqual(word(obj(t, "would"), "from"), "90%")
        let again = try await ask(e, "sheet", ["id": c.id.uuidString]); XCTAssertNil(again["would"], "what was tried is not kept")
    }
    /// Whatever the student has, none of it is in what a tester sends.
    func testAReportOfTroubleNamesNobodyAndNothing() async throws {
        let e = try await sample(Machine()); try await ask(e, "capture", ["text": "Talk to Zebulon tomorrow"]); try await ask(e, "note.save", ["title": "Secret diary", "body": "Quagmire"]); _ = await e.handle(Data(#"{"do":"task.save","id":"Zebulon"}"#.utf8)); _ = await e.handle(Data(#"{"do":"Zebulon 123","x":1}"#.utf8))
        let said = try await ask(e, "trouble", ["app": "0.5.0 (9)", "system": "Android 16", "more": ["Ended: crash in Reader.kt 12", "naïve <b>"]]), t = try XCTUnwrap(word(said, "text"))
        XCTAssertTrue(t.contains("0.5.0 (9)")); XCTAssertTrue(t.contains("Android 16")); XCTAssertTrue(t.contains("crash in Reader.kt 12")); XCTAssertTrue(t.contains("task.save 1")); XCTAssertFalse(t.contains("<"))
        let d = e.data; var own: [String] = ["Quagmire", "schoology.com", "Sample student", d.syncLink?.account.userId ?? "", d.syncLink?.account.host ?? ""]
        for c in d.courses { own.append(c.name) }; for a in d.assignments { own += [a.title, a.schoologyID ?? "", a.details] }; for x in d.tasks { own.append(x.title) }; for x in d.events { own.append(x.title) }
        for g in e.grades.values { if let p = g.pct { own.append("\(p)") }; if g.letter.count > 1 { own.append(g.letter) } }
        for x in own where x.count > 1 { XCTAssertFalse(t.localizedCaseInsensitiveContains(x), "“\(x)” is in it:\n\(t)") }
    }
    func testTheGPAKeepsItsSetupAndNotWhatWasTried() async throws {
        let e = try await sample(Machine()); try await ask(e, "scripts", ["files": scripts]); let a = try await ask(e, "gpa"), c = try XCTUnwrap(list(a, "courses").first), id = try XCTUnwrap(word(c, "id"))
        XCTAssertNotNil(a["unweighted"]); XCTAssertNil(a["weighted"])
        try await ask(e, "gpa.set", ["id": id, "level": "ap", "credits": 0.5]); let b = try await ask(e, "gpa"); XCTAssertNotNil(b["weighted"]); XCTAssertEqual(word(list(b, "courses")[0], "words"), "AP · 0.5 credits")
        let t = try await ask(e, "gpa", ["tried": [id: "F"]]); XCTAssertEqual(t["tried"] as? Bool, true); let after = try await ask(e, "gpa"); XCTAssertEqual(word(after, "unweighted"), word(b, "unweighted"))
        try await ask(e, "gpa.set", ["id": id, "level": "regular", "credits": 1]); XCTAssertNil(e.data.preferences.gpa)
    }
    func testTheTimerIsRightAfterARestartAndFilesItsWorkOnce() async throws {
        let m = Machine(), e = try await sample(m); let t = try await ask(e, "tasks"), r = try XCTUnwrap(word(rows(t).first, "ref")), before = e.data.workSessions.count
        let s = try await ask(e, "focus.start", ["ref": r, "minutes": 25]); XCTAssertEqual(obj(obj(s, "focus"), "on")["left"] as? Double, 1500)
        let later = try engine(m, at: now.addingTimeInterval(600)), l = try await ask(later, "focus"); XCTAssertEqual(obj(obj(l, "focus"), "on")["left"] as? Double, 900); try await ask(later, "focus.pause")
        let much = try engine(m, at: now.addingTimeInterval(7200)); try await ask(much, "focus.resume"); let u = try await ask(much, "focus"); XCTAssertEqual(obj(obj(u, "focus"), "on")["left"] as? Double, 900)
        let over = try engine(m, at: now.addingTimeInterval(9000)); let o = try await ask(over, "focus"); XCTAssertEqual(obj(obj(o, "focus"), "on")["over"] as? Bool, true); try await ask(over, "focus"); try await ask(over, "focus.rest")
        XCTAssertEqual(over.data.workSessions.count, before + 1); XCTAssertEqual(over.data.workSessions.last?.actualMinutes, 25)
        let end = try await ask(over, "focus.stop"); XCTAssertNil(obj(end, "focus")["on"])
    }
    func testProjectsStepsAndNotes() async throws {
        let e = try await sample(Machine()); try await ask(e, "project.save", ["name": " "], fails: true)
        let p = try await ask(e, "project.save", ["name": "Science fair", "day": "2026-12-04"]), id = try XCTUnwrap(word(p, "id"))
        try await ask(e, "step.add", ["id": id, "text": "Build the ramp friday"]); try await ask(e, "capture", ["text": "Buy wood", "project": id]); try await ask(e, "note.save", ["title": "Idea", "body": "Use marbles", "project": id])
        var v = try await ask(e, "project", ["id": id]); XCTAssertEqual(list(v, "steps").map { word($0, "due") }, ["Friday"]); XCTAssertEqual(list(v, "tasks").map { word($0, "title") }, ["Buy wood"]); XCTAssertEqual(list(v, "notes").count, 1); XCTAssertEqual(obj(v, "project")["all"] as? Int, 2)
        try await ask(e, "step.done", ["id": id, "step": word(list(v, "steps")[0], "id") ?? ""]); v = try await ask(e, "project", ["id": id]); XCTAssertEqual(obj(v, "project")["done"] as? Int, 1)
        try await ask(e, "project.delete", ["id": id]); v = try await ask(e, "project", ["id": id]); XCTAssertEqual(v["gone"] as? Bool, true)
        let t = try await ask(e, "tasks"); XCTAssertTrue(rows(t).contains { word($0, "title") == "Buy wood" }, "what was in it stays"); try await ask(e, "undo"); v = try await ask(e, "project", ["id": id]); XCTAssertEqual(list(v, "tasks").count, 1)
    }
    func testTimeSetAsideIsOfferedInFreeTimeAndShown() async throws {
        let e = try await sample(Machine()), t = try await ask(e, "tasks", ["filter": "all"]), r = try XCTUnwrap(rows(t).first { ($0["day"] as? String ?? "") > "2026-11-18" && $0["done"] as? Bool != true }.flatMap { word($0, "ref") })
        let o = try await ask(e, "plan.offer", ["ref": r, "minutes": 45]), f = try XCTUnwrap(list(o, "offers").first); try await ask(e, "plan.save", ["ref": r, "day": f["day"]!, "minute": f["minute"]!, "minutes": 45])
        let w = try await ask(e, "work", ["ref": r]), p = list(obj(w, "work"), "plans"); XCTAssertEqual(p.count, 1); try await ask(e, "plan.done", ["id": word(p[0], "id") ?? ""]); let x = try await ask(e, "work", ["ref": r]); XCTAssertEqual(list(obj(x, "work"), "plans")[0]["done"] as? Bool, true)
    }
    func testClassTimesFromAShortFormAndTheirChanges() async throws {
        let m = Machine(), e = try engine(m); try await ask(e, "account.local"); try await ask(e, "scripts", ["files": scripts])
        try await ask(e, "timetable.new", ["count": 12, "length": 180], fails: true); try await ask(e, "timetable.new", ["kind": "rotation", "cycle": 3, "count": 2])
        try await ask(e, "timetable.class", ["name": "Chemistry", "room": "Lab 2"]); var t = obj(try await ask(e, "timetable"), "table"); let days = list(t, "days"); XCTAssertEqual(days.count, 3); XCTAssertEqual(word(t, "todayIs"), "Day 1")
        let b = list(days[0], "blocks"), day = word(days[0], "id") ?? "", cl = word(list(t, "classes")[0], "id") ?? ""
        try await ask(e, "timetable.block", ["day": day, "id": word(b[0], "id") ?? "", "class": cl, "start": 490, "end": 560]); try await ask(e, "timetable.block", ["day": day, "id": word(b[1], "id") ?? "", "start": 600, "end": 590], fails: true)
        t = obj(try await ask(e, "timetable"), "table"); let now0 = list(list(t, "days")[0], "blocks"); XCTAssertEqual(word(now0[0], "className"), "Chemistry"); XCTAssertEqual(word(now0[0], "times")?.replacingOccurrences(of: "\u{202F}", with: " "), "8:10 AM – 9:20 AM"); XCTAssertEqual(word(now0[1], "clash"), "Overlaps with Chemistry")
        try await ask(e, "timetable.copy", ["from": day, "day": word(days[1], "id") ?? ""]); t = obj(try await ask(e, "timetable"), "table"); let two = list(list(t, "days")[1], "blocks"); XCTAssertEqual(two[0]["start"] as? Int, 490); XCTAssertNil(two[0]["class"], "another day's class is its own")
        try await ask(e, "timetable.today", ["position": 2]); t = obj(try await ask(e, "timetable"), "table"); XCTAssertEqual(word(t, "todayIs"), "Day 3")
        try await ask(e, "timetable.delete"); let none = try await ask(e, "timetable"); XCTAssertNil(none["table"]); try await ask(e, "undo"); let back = try await ask(e, "timetable"); XCTAssertNotNil(back["table"])
    }
    func testASchoolsOwnTimetable() async throws {
        let e = try engine(Machine()); try await ask(e, "account.local"); try await ask(e, "scripts", ["files": scripts]); let p = list(try await ask(e, "timetable"), "presets"); XCTAssertEqual(p.count, 2)
        try await ask(e, "timetable.new", ["preset": word(p[0], "id") ?? ""]); let t = obj(try await ask(e, "timetable"), "table"); XCTAssertEqual(list(t, "days").count, 3); XCTAssertEqual(word(t, "start"), "2026-09-02")
        let d = try await ask(e, "daysoff"); XCTAssertTrue(list(d, "ahead").contains { word($0, "name") == "Winter break" })
        let on = try await ask(e, "timetable"), b = list(list(obj(on, "table"), "days")[0], "blocks"); try await ask(e, "timetable.class", ["name": "Physics"]); let c = word(list(obj(try await ask(e, "timetable"), "table"), "classes")[0], "id") ?? ""
        try await ask(e, "timetable.block", ["day": word(list(t, "days")[0], "id") ?? "", "id": word(b.first { word($0, "period") == "4" }, "id") ?? "", "class": c])
        let all = list(obj(try await ask(e, "timetable"), "table"), "days").flatMap { list($0, "blocks") }.filter { word($0, "period") == "4" }; XCTAssertEqual(all.compactMap { word($0, "className") }, ["Physics", "Physics"], "a period is the same class on every day")
    }
    func testDaysOffShortDaysAndTheSchoolsCalendar() async throws {
        let e = try await sample(Machine()); try await ask(e, "daysoff.add", ["kind": "off", "name": "Snow day", "from": "2026-11-19"]); try await ask(e, "daysoff.add", ["kind": "short", "from": "2026-11-20", "minute": 750])
        var d = try await ask(e, "daysoff"); XCTAssertEqual(list(d, "ahead").prefix(2).map { word($0, "name") }, ["Snow day", "Early dismissal"]); let look = try await ask(e, "daysoff.look", ["from": "2026-11-23", "to": "2026-11-27"]); XCTAssertNotNil(look["back"])
        e.feedFetch = { _ in "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//x\r\nBEGIN:VEVENT\r\nUID:1\r\nSUMMARY:No School - Teacher Workday\r\nDTSTART;VALUE=DATE:20261130\r\nDTEND;VALUE=DATE:20261201\r\nEND:VEVENT\r\nBEGIN:VEVENT\r\nUID:2\r\nSUMMARY:Fall concert\r\nDTSTART;VALUE=DATE:20261202\r\nDTEND;VALUE=DATE:20261203\r\nEND:VEVENT\r\nEND:VCALENDAR" }
        let f = try await ask(e, "daysoff.find", ["link": "https://example.com/c.ics"]); XCTAssertEqual(list(f, "days").count, 1); try await ask(e, "daysoff.take", ["ids": list(f, "days").compactMap { word($0, "id") }]); d = try await ask(e, "daysoff"); XCTAssertEqual(list(d, "ahead").count >= 3, true)
        try await ask(e, "daysoff.take", ["ids": ["x"]], fails: true)
    }
}
