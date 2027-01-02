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
    func testACodeIsACodeAndNothingElse() {
        let p = CreatorPass(); XCTAssertEqual(CreatorPass(code: p.code), p); XCTAssertNotEqual(CreatorPass(), p)
        for t in ["", "nxc1", p.code + "x", p.code.uppercased(), "nxc2" + p.code.dropFirst(4), p.code.replacingOccurrences(of: p.secret, with: String(repeating: "/", count: 43))] { XCTAssertNil(CreatorPass(code: t), t) }
    }
    func testWhereAThemeCameFromStaysWithIt() throws {
        let x: JSONValue = .object(["id": .string("0123456789ab"), "by": .string("Ana"), "license": .string("CC BY-SA"), "badges": .array([.string("maker"), .string("boss")]), "theme": try XCTUnwrap(PresetTools.themeValue(Themes.builtin.first { $0.id == "midnight" }!))])
        let t = try XCTUnwrap(Community.theme(x)); XCTAssertEqual(t.badges, ["Theme maker"]); var d = AppData(); let id = try d.take(t); XCTAssertEqual(try d.take(t), id); XCTAssertEqual(d.presets.count, 1)
        let o = try XCTUnwrap(Community.origin(d.presets[0])); XCTAssertEqual(o.id, "0123456789ab.1"); XCTAssertEqual(o.license, "CC BY-SA"); XCTAssertTrue(o.words.contains("by Ana")); XCTAssertNotNil(Themes.resolve(look: d.preferences.look ?? LookState(), presets: d.presets, systemIsDark: false))
    }
    func testASchoolFromOthersChangesTheSameYearAndNothingElse() throws {
        var p = try SchoolPlan.read(vectors().good[0].plan); let today = LocalDate("2026-09-10")!, now = Date(timeIntervalSince1970: 1_788_000_000); var d = AppData(); XCTAssertNil(p.target(in: [], today: today))
        d.take(p, into: nil, today: today, now: now); XCTAssertEqual(d.timetables.map(\.name), ["Class times"]); let c = SchoolClass(name: "Mine", colorHex: "#aa5500"); d.timetables[0].classes = [c]; d.timetables[0].periods[0].classID = c.id; d.timetables[0].exceptions.append(ScheduleException(start: LocalDate("2027-02-03")!, name: "Dentist", kind: .closed))
        let id = d.timetables[0].id; XCTAssertEqual(p.target(in: d.timetables, today: today)?.id, id); d.take(p, into: id, today: today, now: now); d.take(p, into: id, today: today, now: now)
        XCTAssertEqual(d.timetables.count, 1, "twice is still one"); XCTAssertEqual(d.timetables[0].periods[0].classID, c.id); XCTAssertTrue(d.timetables[0].exceptions.contains { $0.name == "Dentist" })
        // The next year's goes beside it, in the spring and in the summer between, and this year's stays as it is.
        let was = d.timetables[0]; p.start = LocalDate("2027-09-01")!; p.end = LocalDate("2028-06-10")!; for t in ["2027-05-20", "2027-07-20"] { XCTAssertNil(p.target(in: d.timetables, today: LocalDate(t)!), t) }
        d.take(p, into: nil, today: LocalDate("2027-05-20")!, now: now); XCTAssertEqual(d.timetables.count, 2); XCTAssertEqual(d.timetables[0], was); XCTAssertEqual(d.timetables[1].name, "Class times 2027-28"); XCTAssertEqual(TimetableEngine.active(on: LocalDate("2027-05-21")!, in: d.timetables)?.id, id)
        d.timetables[0].end = nil; XCTAssertNotEqual(p.target(in: d.timetables, today: today)?.id, id, "without a last day it is still one year"); d.timetables[0].archivedAt = now; d.timetables.removeLast(); XCTAssertNil(p.target(in: d.timetables, today: today), "one that was put away is left alone")
    }
    func testWhereItCameFromIsReadStrictly() {
        func o(_ s: String) -> String? { Community.origin(ThemePreset(presetID: "a", name: "A", theme: .object(["about": .object(["source": .string(s)])])))?.id }
        XCTAssertEqual(o("nexus:0123456789ab"), "0123456789ab"); XCTAssertEqual(o("nexus:0123456789ab.12"), "0123456789ab.12"); for t in ["", "nexus:", "nexus:0123456789ab.", "nexus:0123456789ab.0", "nexus:0123456789ab.x", "nexus:0123456789ab.1.2", "nexus:0123456789aB", "https://0123456789ab"] { XCTAssertNil(o(t), t) }
    }
    func testTheWholeWay() async throws {
        guard let s = NexusService(ProcessInfo.processInfo.environment["NEXUS_SERVICE"]) else { throw XCTSkip("no service here") }
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("nx-\(UUID().uuidString)", isDirectory: true); try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true); defer { try? FileManager.default.removeItem(at: home) }
        var f = Feedback(product: "desk", version: "1.5.0"); f.text = "The clock is wrong."; f.about = ["screen": "900 x 600"]; f.platform = "macOS 14"; XCTAssertEqual(f.facts, ["Window: 900 x 600"])
        XCTAssertTrue(f.always.contains("macOS 14"))
        try await f.send(to: s, facts: true, home: home); try await f.send(to: s, facts: true, home: home); XCTAssertEqual(Feedback.sent(home).count, 1); let l = try await Feedback.check(at: s, home: home); XCTAssertEqual(l.first?.state, "Sent")
        try await Feedback.takeBack(l[0], at: s, home: home); XCTAssertTrue(Feedback.sent(home).isEmpty)
        let before = try await Community.schools(at: s, "invented").count + Community.themes(at: s, "harbor & more?").items.count
        // One's own: no account, only the pass. What was made from somebody else's theme says so.
        var kept: CreatorPass?; let keep = CreatorKeep { kept } write: { kept = $0 }; let none = try await Community.me(at: s, as: CreatorPass()); XCTAssertNil(none)
        let plan = try SchoolPlan.read(vectors().good[1].plan); try await Community.publish(plan, at: s, as: keep.own()); let p = try XCTUnwrap(kept); XCTAssertEqual(CreatorPass(code: " \(p.code)\n"), p)
        let spec = Themes.builtin.first { $0.id == "midnight" }!, mark = UUID().uuidString.prefix(6); try await Community.publish(ThemePreset(presetID: "p1", name: "Harbor \(mark)", theme: XCTUnwrap(PresetTools.themeValue(spec))), name: "Test \(mark)", tags: ["calm"], license: "CC BY", at: s, as: keep.own()); XCTAssertEqual(kept, p)
        let first = try await Community.me(at: s, as: p), me = try XCTUnwrap(first); XCTAssertEqual(Set(me.items.map(\.title)), ["Invented High School", "Harbor \(mark)"]); XCTAssertEqual(Set(me.items.map(\.state)), ["Waiting for me to look at it"]); XCTAssertEqual(me.waiting, "Test \(mark)"); XCTAssertEqual(me.name, "")
        let seen = try await Community.schools(at: s, "invented"), themes = try await Community.themes(at: s, "harbor & more?"), rows = try await Community.shelves(at: s); XCTAssertEqual(seen.count + themes.items.count, before, "nobody sees it before it was looked at"); XCTAssertFalse(rows.flatMap(\.items).contains { $0.name.contains(mark) })
        let quiet = try await Community.quiet(true, at: s, as: p); XCTAssertTrue(quiet.isQuiet)
        do { try await Community.withdraw(me.items[0], at: s, as: CreatorPass()); XCTFail("somebody else's") } catch {}
        // Changed: the same one, and two devices that do it at once do not overwrite each other.
        let mine = try XCTUnwrap(me.items.first { $0.isTheme }), e = try await Community.entry(mine.id, at: s, as: p); XCTAssertEqual([e.tags, [e.license], ["\(e.rev)"]], [["calm"], ["CC BY"], ["1"]]); XCTAssertTrue(mine.canChange); let other = ThemePreset(presetID: "p1", name: "Harbor two \(mark)", theme: try XCTUnwrap(PresetTools.themeValue(spec)))
        try await Community.publish(other, name: "Test \(mark)", tags: ["ocean"], license: "CC BY", again: e, at: s, as: p); do { try await Community.publish(other, name: "Test \(mark)", tags: [], license: "CC0", again: e, at: s, as: p); XCTFail("changed in between") } catch let x as NexusService.Refused { XCTAssertEqual(x.code, "changed") }
        let sch = try XCTUnwrap(me.items.first { !$0.isTheme }), se = try await Community.entry(sch.id, at: s, as: p); XCTAssertEqual(se.school, plan.school); try await Community.publish(plan, again: se, at: s, as: p); let now = try await Community.me(at: s, as: p); XCTAssertEqual(now?.items.count, 2)
        for m in me.items { try await Community.withdraw(m, at: s, as: p) }; let gone = try await Community.me(at: s, as: p); XCTAssertEqual(gone?.items, [])
        try await Community.leave(at: s, as: p); let over = try await Community.me(at: s, as: p); XCTAssertNil(over)
    }
}
