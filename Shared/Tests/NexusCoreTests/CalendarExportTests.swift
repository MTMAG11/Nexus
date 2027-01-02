import XCTest
@testable import NexusCore

/// A calendar in memory: the student's own events, and what Nexus adds.
@CoreActor final class PaperShelf: CalendarShelf {
    struct Line { var title: String, start: Date, end: Date, day: LocalDate?, notes: String }
    var lines: [String: Line] = [:], n = 0, writes = 0, fails = false, gone = false
    func found(from: Date, to: Date, space: Set<String>) async throws -> [CalendarExport.Found] { if gone { throw ShelfTrouble.gone }; if fails { throw DriveTrouble.away }; return lines.compactMap { id, l in ExportMark.read(l.notes).flatMap { space.contains($0.mark.space) ? .init(id: id, mark: $0.mark, isPast: l.end < CalendarExportTests.now.addingTimeInterval(-86_400), tail: $0.tail) : nil } } }
    func add(_ e: CalendarEntry, _ m: ExportMark) async throws { if fails { throw DriveTrouble.away }; n += 1; writes += 1; lines["n\(n)"] = Line(title: e.title, start: e.start, end: e.end, day: e.day, notes: ExportMark.foot(e.notes, m)) }
    func change(_ id: String, _ e: CalendarEntry, _ m: ExportMark, tail: String) async throws { guard lines[id] != nil else { return }; writes += 1; lines[id] = Line(title: e.title, start: e.start, end: e.end, day: e.day, notes: ExportMark.foot(e.notes, m, tail: tail)) }
    func remove(_ id: String) async throws { writes += 1; lines[id] = nil }
    func finish() async throws {}
    var titles: [String] { lines.values.map(\.title).sorted() }
}

@CoreActor final class CalendarExportTests: XCTestCase {
    nonisolated static let now = Date(timeIntervalSince1970: 1_798_900_000)
    let now = CalendarExportTests.now
    var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "America/Los_Angeles")!; return c }

    func testTheSharedCases() async throws {
        let url = URL(fileURLWithPath: here(#filePath)).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Contracts/calendar-export-vectors.json")
        let cases = (try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any])["cases"] as! [[String: Any]]; XCTAssertGreaterThan(cases.count, 12)
        for c in cases {
            let name = c["name"] as! String, k = c["book"] as! [String: Any], then = c["then"] as! [String: Any]; var b = CalendarExport.Book(writer: "m"); b.turn = k["turn"] as? Int ?? 1; b.written = k["written"] as? [String: String] ?? [:]; b.heldAt = (k["heldAt"] as? NSNumber)?.doubleValue
            let found = (c["found"] as! [[Any]]).map { f in CalendarExport.Found(id: f[0] as! String, mark: ExportMark(space: "s", key: f[1] as! String, writer: f[2] as! String, turn: f[3] as! Int, print: f[4] as! String), isPast: f[5] as! Bool) }
            let p = CalendarExport.plan((c["want"] as! [[String]]).map { ($0[0], $0[1]) }, found, b, now: 1_000_000, sure: c["sure"] as? Bool ?? false)
            if let v = then["standing"] as? String { XCTAssertEqual(p.standing.rawValue, v, name) }; if let v = then["add"] as? [String] { XCTAssertEqual(p.add, v, name) }; if let v = then["change"] as? [String: String] { XCTAssertEqual(p.change, v, name) }; if let v = then["remove"] as? [String] { XCTAssertEqual(p.remove, v, name) }
            if let v = then["out"] as? [String] { XCTAssertEqual(p.book.out.sorted(), v, name) }; if let v = then["written"] as? [String] { XCTAssertEqual(p.book.written.keys.sorted(), v, name) }; if let v = then["heldAt"] as? NSNumber { XCTAssertEqual(p.book.heldAt, v.doubleValue, name) }
        }
    }

    private func school() -> AppData {
        var d = AppData(); d.preferences.schoolTimeZone = "America/Los_Angeles"; var c = Course(name: "Biology", colorHex: "#112233"); c.nickname = "Bio"; d.courses = [c, Course(name: "Art", colorHex: "#445566")]
        func work(_ t: String, _ days: Double, _ course: Int, id: String, test: Bool = false) -> Assignment { var a = Assignment(title: t); a.courseID = d.courses[course].id; a.dueDate = now.addingTimeInterval(days * 86_400); a.hasTime = true; a.schoologyID = id; a.assessmentOverride = test; a.url = "https://demo.schoology.com/assignment/\(id)"; return a }
        d.assignments = [work("Cells", 2, 0, id: "1"), work("Quiz", 3, 0, id: "2", test: true), work("Poster", 4, 1, id: "3"), work("Long ago", -60, 1, id: "4")]
        d.tasks = [TaskItem(title: "Bring the atlas", dueDate: DueDate.dateOnly(LocalDate(now, zone: cal.timeZone).adding(days: 1)))]
        d.events = [EventItem(title: "Piano", start: now.addingTimeInterval(86_400), end: now.addingTimeInterval(90_000))]
        return d
    }
    private func exporter(_ shelf: PaperShelf, _ d: @escaping @CoreActor () -> AppData, file: URL? = nil) -> CalendarExporter { CalendarExporter(file: file, here: { (d(), self.now, self.cal) }, shelf: { _ in shelf }) }

    func testWhatGoesIn() async throws {
        var s = CalendarExportSettings(); let d = school(); func titles() -> Set<String> { Set(CalendarExport.entries(d, s, now: now, calendar: cal).map(\.title)) }
        XCTAssertEqual(titles(), ["Cells", "Quiz", "Poster", "Bring the atlas"]); s.kinds = [.work]; XCTAssertEqual(titles(), ["Cells", "Poster"]); s.without = [d.courses[1].id]; XCTAssertEqual(titles(), ["Cells"])
        let c = try XCTUnwrap(CalendarExport.entries(d, s, now: now, calendar: cal).first); XCTAssertEqual(c.notes, "Bio"); XCTAssertEqual(c.url, "https://demo.schoology.com/assignment/1"); XCTAssertEqual(c.start, c.end); XCTAssertTrue(c.isFree); XCTAssertNil(c.day)
        s.allDay = true; XCTAssertEqual(CalendarExport.entries(d, s, now: now, calendar: cal).first?.day, LocalDate(now.addingTimeInterval(2 * 86_400), zone: cal.timeZone)); s.kinds = [.events]; XCTAssertEqual(titles(), ["Piano"]); XCTAssertNil(CalendarExport.entries(d, s, now: now, calendar: cal).first?.day)
    }

    /// A term with the student's own events in the same calendar: none of them is ever touched, and nothing is there twice.
    func testAnOrdinaryTerm() async throws {
        let shelf = PaperShelf(), own = PaperShelf.Line(title: "Grandma’s birthday", start: now, end: now, day: nil, notes: "Bring cake"); shelf.lines["own"] = own; var d = school(), x: CalendarExporter! = exporter(shelf, { d }, file: FileManager.default.temporaryDirectory.appendingPathComponent("export-\(UUID()).json")); defer { x.forget() }
        await x.run(); XCTAssertEqual(shelf.writes, 0, "off until it is turned on"); await x.start("c", title: "School"); XCTAssertEqual(shelf.titles, ["Bring the atlas", "Cells", "Grandma’s birthday", "Poster", "Quiz"]); XCTAssertNil(x.words)
        var w = shelf.writes; await x.run(); XCTAssertEqual(shelf.writes, w)
        // A deadline moves, and what the student wrote under the event stays.
        let cells = try XCTUnwrap(shelf.lines.first { $0.value.title == "Cells" }?.key); shelf.lines[cells]!.notes += "\nAsk Sam"; d.assignments[0].dueDate = now.addingTimeInterval(5 * 86_400); await x.run()
        XCTAssertEqual(shelf.lines[cells]?.start, now.addingTimeInterval(5 * 86_400)); XCTAssertTrue(shelf.lines[cells]!.notes.hasSuffix("\nAsk Sam")); XCTAssertEqual(shelf.lines.count, 5)
        // Done, deleted at school, taken out by hand.
        d.assignments[0].completedAt = now; d.assignments[2].deletedAt = now; let quiz = try XCTUnwrap(shelf.lines.first { $0.value.title == "Quiz" }?.key); shelf.lines[quiz] = nil; await x.run()
        XCTAssertEqual(shelf.titles, ["Bring the atlas", "Grandma’s birthday", "✓ Cells"]); XCTAssertEqual(x.takenOut, 1); d.assignments[1].title = "Quiz, moved"; await x.run(); XCTAssertEqual(shelf.lines.count, 3)
        // No connection, and then it catches up.
        shelf.fails = true; d.assignments[0].title = "Cells 2"; await x.run(); XCTAssertNotNil(x.words); shelf.fails = false; await x.run(); XCTAssertNil(x.words); XCTAssertTrue(shelf.titles.contains("✓ Cells 2"))
        // The app starts again. Then less is chosen, and then it is turned off.
        var s = x.settings; s.kinds = [.work]; x.set(s); await x.run(); XCTAssertEqual(shelf.titles, ["Grandma’s birthday", "✓ Cells 2"]); w = shelf.writes; await x.run(); XCTAssertEqual(shelf.writes, w)
        let ok = await x.stop(takeOut: true); XCTAssertTrue(ok); XCTAssertEqual(shelf.lines.count, 1); XCTAssertEqual(shelf.lines["own"]?.notes, own.notes); XCTAssertFalse(x.isOn)
    }

    /// Two devices and one calendar: one writes, the other says so, and it can be handed over.
    func testTwoDevices() async throws {
        let shelf = PaperShelf(), d = school(), a = exporter(shelf, { d }), b = exporter(shelf, { d }); await a.start("c", title: "School"); await b.start("c", title: "School")
        let (one, two) = a.standing == .fine && { Set(shelf.lines.values.compactMap { ExportMark.read($0.notes)?.mark.writer }).contains(a.kept!.book.writer) }() && b.standing == .other ? (a, b) : (b, a)
        XCTAssertEqual(shelf.lines.count, 4); await a.run(); await b.run(); XCTAssertEqual(shelf.lines.count, 4); XCTAssertEqual([a.standing, b.standing].filter { $0 == .other }.count, 1); let w = shelf.writes; await a.run(); await b.run(); XCTAssertEqual(shelf.writes, w)
        await two.takeOver(); XCTAssertEqual(two.standing, .fine); await one.run(); XCTAssertEqual(one.standing, .other); XCTAssertEqual(shelf.lines.count, 4)
        // The one that stepped back takes nothing of the other's with it.
        _ = await one.stop(takeOut: true); XCTAssertEqual(shelf.lines.count, 4)
        shelf.lines = [:]; await two.run(); XCTAssertEqual(two.standing, .emptied); XCTAssertTrue(shelf.lines.isEmpty); await two.takeOver(); XCTAssertEqual(shelf.lines.count, 4); shelf.gone = true; await two.run(); XCTAssertNotNil(two.words)
    }
    /// Apple's way: nothing is in the calendar before it is all said to be done.
    @CoreActor final class SlowShelf: CalendarShelf {
        let paper = PaperShelf(); var waiting: [() async throws -> Void] = [], failsAt = -1, failsEnd = false, added = 0, onFound: (@CoreActor () async -> Void)?
        func found(from: Date, to: Date, space: Set<String>) async throws -> [CalendarExport.Found] { let f = try await paper.found(from: from, to: to, space: space); await onFound?(); return f }
        func add(_ e: CalendarEntry, _ m: ExportMark) async throws { added += 1; if added == failsAt { throw DriveTrouble.away }; waiting.append { [paper] in try await paper.add(e, m) } }
        func change(_ id: String, _ e: CalendarEntry, _ m: ExportMark, tail: String) async throws { waiting.append { [paper] in try await paper.change(id, e, m, tail: tail) } }
        func remove(_ id: String) async throws { waiting.append { [paper] in try await paper.remove(id) } }
        func finish() async throws { let w = waiting; waiting = []; if failsEnd { throw DriveTrouble.away }; for x in w { try await x() } }
    }
    private func slow(_ s: SlowShelf, _ d: @escaping @CoreActor () -> AppData) -> CalendarExporter { CalendarExporter(file: nil, here: { (d(), self.now, self.cal) }, shelf: { _ in s }) }
    /// Something goes wrong in the middle or at the very end: nothing counts as taken out by hand, and the next visit brings the rest.
    func testWhatWasNeverWrittenIsNotTakenOut() async {
        for end in [false, true] {
            let s = SlowShelf(), d = school(), x = slow(s, { d }); s.failsAt = end ? -1 : 3; s.failsEnd = end; await x.start("c", title: "School"); XCTAssertNotNil(x.words); XCTAssertEqual(s.paper.lines.count, end ? 0 : 2)
            s.failsEnd = false; await x.run(); XCTAssertNil(x.words); XCTAssertEqual(s.paper.lines.count, 4, "\(end)"); XCTAssertEqual(x.takenOut, 0)
        }
    }
    /// A change that arrives while everything is taken out puts nothing back, and another calendar is not begun before the old one is empty.
    func testNothingComesBackWhileItIsTakenOut() async {
        let s = SlowShelf(), d = school(), x = slow(s, { d }); await x.start("c", title: "School"); XCTAssertEqual(s.paper.lines.count, 4)
        s.onFound = { [weak x] in s.onFound = nil; await x?.run() }; let ok = await x.stop(takeOut: true); XCTAssertTrue(ok); XCTAssertTrue(s.paper.lines.isEmpty); XCTAssertFalse(x.isOn); XCTAssertTrue(s.waiting.isEmpty)
        await x.start("c", title: "School"); s.failsEnd = true; await x.start("other", title: "Other"); XCTAssertEqual(x.calendarID, "c"); XCTAssertNotNil(x.words); s.failsEnd = false; await x.start("other", title: "Other"); XCTAssertEqual(x.calendarID, "other"); XCTAssertEqual(s.paper.lines.count, 4)
    }
    func testAMarkIsReadAgain() async {
        let m = ExportMark(space: "ab12", key: "cd", writer: "ef", turn: 3, print: "99"); XCTAssertEqual(ExportMark.read(ExportMark.foot("Bio", m, tail: " x"))?.mark, m); XCTAssertEqual(ExportMark.read(ExportMark.foot("", m, tail: " x"))?.tail, " x"); XCTAssertNil(ExportMark.read("Added by Nexus")); XCTAssertNil(ExportMark("a.b.c.0.d")); XCTAssertNil(ExportMark("a..c.1.d"))
        XCTAssertTrue(ExportMark.id("s", "k").allSatisfy { "0123456789abcdefghijklmnopqrstuv".contains($0) }); XCTAssertTrue(ExportMark.isOurs(uid: ExportMark.id("s", "k") + "@google.com", notes: nil)); XCTAssertFalse(ExportMark.isOurs(uid: "x", notes: "Bring cake"))
    }
}
