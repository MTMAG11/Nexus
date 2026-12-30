import XCTest
@testable import NexusCore

/// School schedules, themes and feedback through the Nexus service. The parts that ask it run with `NEXUS_SERVICE` only, as in NexusAccountTests.
final class CommunityTests: XCTestCase {
    private struct V: Decodable {
        struct Day: Decodable, Equatable { var state: String, day: String, blocks: [String] }; struct Later: Decodable { var today: String, start: String, end: String, exceptions: Int }
        struct Good: Decodable { var plan: JSONValue, read: JSONValue, title: String, year: String, today: String, days: [String: Day], later: Later }; struct Bad: Decodable { var plan: JSONValue, error: String }
        var good: [Good], bad: [Bad]
    }
    private func vectors() throws -> V { try JSONDecoder().decode(V.self, from: Data(contentsOf: URL(fileURLWithPath: here(#filePath)).deletingLastPathComponent().appendingPathComponent("../../../Contracts/school-plan-vectors.json"))) }

    func testASchoolScheduleReadsAsInTheExtension() throws {
        let v = try vectors(), zone = TimeZone(identifier: "America/Chicago")!; XCTAssertEqual(v.good.count, 2)
        for g in v.good {
            let p = try SchoolPlan.read(g.plan); XCTAssertEqual(p.json, g.read); XCTAssertEqual(p.title, g.title); XCTAssertEqual(p.year, g.year)
            let t = p.timetable(today: LocalDate(g.today)!)
            for (d, want) in g.days {
                let r = TimetableEngine.day(LocalDate(d)!, in: [t], zone: zone); XCTAssertEqual(["\(r.state)"], [want.state], d); XCTAssertEqual(r.blocks.map { "\($0.block.label) \($0.block.startMinute)-\($0.block.endMinute)" }, want.blocks, d)
                if !p.weekly { XCTAssertEqual(r.label ?? "", want.day, d) }
            }
            let old = p.timetable(today: LocalDate(g.later.today)!); XCTAssertEqual([old.start.description, old.end?.description, "\(old.exceptions.count)"], [g.later.start, g.later.end, "\(g.later.exceptions)"])
            XCTAssertEqual(try SchoolPlan(t, school: p.school, closed: Set(t.exceptions.map(\.id)))?.checked(), p, "out again as it came in")
        }
        for b in v.bad { XCTAssertThrowsError(try SchoolPlan.read(b.plan), b.error) { XCTAssertEqual(($0 as? StoreError)?.message, b.error) } }
    }
    func testWhatIsTheStudentsOwnStaysHere() throws {
        let p = try SchoolPlan.read(vectors().good[0].plan); var mine = p.timetable(today: LocalDate("2026-09-10")!)
        mine.name = "Mine"; let c = SchoolClass(name: "Secret class", colorHex: "#aa5500"); mine.classes = [c]; mine.periods[0].classID = c.id; mine.exceptions.append(ScheduleException(start: LocalDate("2027-02-03")!, name: "Dentist", kind: .closed))
        let out = try XCTUnwrap(SchoolPlan(mine, school: p.school, closed: Set(mine.exceptions.filter(SchoolPlan.looksShared).map(\.id)))), text = String(decoding: try JSONEncoder().encode(out.json), as: UTF8.self)
        for w in ["Secret", "Dentist", "Mine", c.id.uuidString] { XCTAssertFalse(text.contains(w), w) }; XCTAssertEqual(out.closed.map(\.name), ["Winter break"])
        let again = p.timetable(today: LocalDate("2026-09-10")!, over: mine); XCTAssertEqual(again.id, mine.id); XCTAssertEqual(again.name, "Mine"); XCTAssertEqual(again.periods[0].classID, c.id); XCTAssertEqual(again.exceptions.filter { $0.name == "Winter break" }.count, 1); XCTAssertTrue(again.exceptions.contains { $0.name == "Dentist" })
        mine.pattern = .weekly; mine.cycleWeeks = 2; XCTAssertNil(SchoolPlan(mine, school: p.school, closed: []))
    }
    func testAThemeFromOthersIsDataOnly() throws {
        let x: JSONValue = .object(["id": .string("abc"), "rev": .number(2), "by": .string("Ana <b>"), "license": .string("mine"), "theme": .object(["name": .string("Dusk"), "base": .string("dark"), "colors": .object(["bg": .string("#101820"), "accent": .string("url(https://x)")]), "script": .string("alert(1)")])])
        if let t = Community.theme(x) { XCTAssertEqual(t.by, "Ana b"); XCTAssertEqual(t.license, ""); XCTAssertNil(t.value["script"]); XCTAssertFalse("\(t.value)".contains("https://x")) }
        XCTAssertNil(Community.theme(.object(["id": .string("abc")])))
    }
    func testTheWholeWay() async throws {
        guard let s = NexusService(ProcessInfo.processInfo.environment["NEXUS_SERVICE"]) else { throw XCTSkip("no service here") }
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("nx-\(UUID().uuidString)", isDirectory: true); try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true); defer { try? FileManager.default.removeItem(at: home) }
        var f = Feedback(product: "desk", version: "1.5.0"); f.text = "The clock is wrong."; f.about = ["screen": "900 x 600"]; f.platform = "macOS 14"; XCTAssertEqual(f.facts, ["System: macOS 14", "Window: 900 x 600"])
        try await f.send(to: s, facts: true, home: home); try await f.send(to: s, facts: true, home: home); XCTAssertEqual(Feedback.sent(home).count, 1); let l = try await Feedback.check(at: s, home: home); XCTAssertEqual(l.first?.state, "Sent")
        try await Feedback.takeBack(l[0], at: s, home: home); XCTAssertTrue(Feedback.sent(home).isEmpty)
        let before = try await Community.schools(at: s, "invented").count + Community.themes(at: s, "harbor & more?").items.count
        let a = try await NexusAccount.make(at: s, name: "Test Mac", kind: "mac").account, p = try SchoolPlan.read(vectors().good[1].plan)
        try await Community.publish(p, as: a); let spec = Themes.builtin.first { $0.id == "midnight" }!; try await Community.publish(ThemePreset(presetID: "p1", name: "Harbor", theme: XCTUnwrap(PresetTools.themeValue(spec))), by: "", tags: "calm", license: "CC0", as: a)
        let mine = try await Community.mine(a); XCTAssertEqual(Set(mine.map(\.title)), ["Invented High School", "Harbor"]); XCTAssertEqual(Set(mine.map(\.state)), ["Being looked at"])
        let seen = try await Community.schools(at: s, "invented"), themes = try await Community.themes(at: s, "harbor & more?"); XCTAssertEqual(seen.count + themes.items.count, before, "nobody sees it before it was looked at")
        for m in mine { try await Community.withdraw(m, as: a) }; let gone = try await Community.mine(a); XCTAssertTrue(gone.isEmpty); try await a.erase()
    }
}
