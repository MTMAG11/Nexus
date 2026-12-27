import XCTest
import NexusCore
@testable import NexusMobile

@MainActor final class PhoneUnitTests: XCTestCase {
    func testOnlySchoologyAddresses() {
        for u in ["http://a.schoology.com/x", "https://schoology.com.evil.com", "https://docs.google.com"] { XCTAssertFalse(SchoolSession.isSchool(URL(string: u)), u) }
        XCTAssertTrue(SchoolSession.isSchool(URL(string: "https://files.schoology.com/a.pdf")))
        XCTAssertTrue(SchoolSession.isSchoolsGoogle(URL(string: "https://docs.google.com/document/d/1/edit")))
        for u in ["http://docs.google.com/a", "https://docs.google.com.evil.com/a", "https://accounts.google.com/a", "https://www.google.com/a"] { XCTAssertFalse(SchoolSession.isSchoolsGoogle(URL(string: u)), u) }
    }
    func testProblemsAreNamedHonestly() {
        XCTAssertEqual(SchoolProblem(URLError(.notConnectedToInternet)), .offline); XCTAssertEqual(SchoolProblem(SchoolProblem.otherAccount), .otherAccount)
        if case .failed = SchoolProblem(URLError(.badServerResponse)) {} else { XCTFail("a server's mistake is not being offline") }
    }
    /// The same day gives the same sample, so a repeated reading adds nothing.
    func testSampleIsTheSameEachTime() throws {
        let now = ISO8601DateFormatter().date(from: "2026-12-16T18:20:00Z")!, store = try Store(url: nil)
        try SampleData.fill(store, scene: .busy, now: now); let first = store.data
        try store.mutate { d in ExtensionImport.apply(SampleData.payload(now: now), to: &d, now: now) }
        XCTAssertEqual(store.data.assignments.map(\.id), first.assignments.map(\.id)); XCTAssertEqual(store.data.courses.count, 6); XCTAssertEqual(store.data.tasks, first.tasks)
    }
    /// The extension's own arithmetic, asked from Swift.
    func testWhatIf() throws {
        func item(_ id: String, _ s: Double?, _ m: Double) -> CourseReport.Item { .init(id: id, title: id, score: s, max: m, graded: s != nil) }
        let tests = CourseReport.Category(id: "t", name: "Tests", weight: 60, grade: .init(percent: 90.5), items: [item("1", 92, 100), item("2", 89, 100)]), labs = CourseReport.Category(id: "l", name: "Labs", weight: 40, grade: .init(percent: 92.75), items: [item("3", 18, 20), item("4", 19.1, 20), item("5", nil, 20)])
        var course = CourseReport(id: "1", grade: .init(percent: 91.4), periods: [.init(id: "p", name: "S1", grade: .init(percent: 91.4), categories: [tests, labs], items: [])])
        let same = try XCTUnwrap(WhatIf.work(course, [:])); XCTAssertEqual(same.percent ?? 0, 91.4, accuracy: 0.01)
        let low = try XCTUnwrap(WhatIf.work(course, ["g5": .init(score: 10, max: 20)])); XCTAssertEqual(low.percent ?? 0, 85.7, accuracy: 0.01); XCTAssertEqual(low.before ?? 0, 91.4, accuracy: 0.01)
        // Two periods without weights: no made-up course grade. The newer one with work answers for itself.
        course.periods.append(.init(id: "q", name: "S2", grade: .init(), categories: [], items: [item("6", 5, 10)])); XCTAssertEqual(WhatIf.work(course, [:])?.percent ?? 0, 50, accuracy: 0.01)
    }
    func testPagesOfGradesGoWithTheAnswer() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), shelf = PageShelf(home); defer { try? FileManager.default.removeItem(at: home) }
        shelf.keep(GradePage(found: true), PageShelf.grades("7"), at: Date()); shelf.keep(MaterialPage(found: true), PageShelf.materials("7", "../9"), at: Date())
        shelf.forgetGrades(); XCTAssertNil(shelf.read(PageShelf.grades("7"), GradePage.self)); XCTAssertNotNil(shelf.read(PageShelf.materials("7", "../9"), MaterialPage.self)); XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: home.path), ["Pages"], "a name cannot lead out of its folder")
    }
    func testMaterialsAreFoundThroughEveryFolder() {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), shelf = PageShelf(home); defer { try? FileManager.default.removeItem(at: home) }
        func item(_ id: String, _ kind: String, _ t: String, _ f: String? = nil) -> MaterialItem { MaterialItem(id: id, kind: kind, title: t, url: "https://demo.schoology.com/x/\(id)", folder: f) }
        shelf.keep(MaterialPage(found: true, items: [item("1", "folder", "Unit 1", "11"), item("2", "file", "Syllabus.pdf")]), PageShelf.materials("100", nil), at: Date())
        shelf.keep(MaterialPage(found: true, items: [item("3", "folder", "Maps", "12"), item("4", "folder", "Never opened", "13")]), PageShelf.materials("100", "11"), at: Date())
        shelf.keep(MaterialPage(found: true, items: [item("5", "link", "River atlas"), item("6", "folder", "Back to the top", "11")]), PageShelf.materials("100", "12"), at: Date())      // a circle ends
        shelf.keep(MaterialPage(found: true, items: [item("7", "file", "Someone else's")]), PageShelf.materials("999", nil), at: Date())
        var c = Course(name: "World History", colorHex: "#8866cc"); c.schoologyIDs = ["100"]
        let all = MaterialFound.all(shelf, [c, Course(name: "Without pages", colorHex: "#8866cc")])
        XCTAssertEqual(Set(all.map(\.item.title)), ["Unit 1", "Syllabus.pdf", "Maps", "Never opened", "River atlas", "Back to the top"])
        let atlas = all.first { $0.item.id == "5" }; XCTAssertEqual(atlas?.begins(with: ["atl", "RIV"]), true); XCTAssertEqual(atlas?.begins(with: ["las"]), false)
        XCTAssertEqual(all.first { $0.item.id == "5" }?.place.path, ["Unit 1", "Maps"]); XCTAssertEqual(Set(all.map(\.id)).count, all.count)
    }
    func testDueWords() {
        let now = ISO8601DateFormatter().date(from: "2026-12-16T18:20:00Z")!, clock = CalendarClock(zone: SampleData.zone, now: now), today = clock.today
        func e(_ days: Int, _ minute: Int?) -> WorkEntry { var t = TaskItem(title: "x", dueDate: minute.map { today.adding(days: days).instant(minute: $0, in: SampleData.zone) } ?? DueDate.dateOnly(today.adding(days: days)), hasTime: minute != nil); t.createdAt = now; var d = AppData(); d.preferences.schoolTimeZone = SampleData.zone.identifier; d.tasks = [t]; var c = Calendar.current; c.timeZone = SampleData.zone; return WorkList.items(d, now: now, calendar: c)[0] }
        XCTAssertEqual(Due.text(e(0, 1439), today: today, clock: clock), "Tonight"); XCTAssertEqual(Due.text(e(1, nil), today: today, clock: clock), "Tomorrow"); XCTAssertEqual(Due.text(e(1, nil), today: today, clock: clock, saysDay: false), "")
        XCTAssertEqual(Due.text(e(-1, nil), today: today, clock: clock), "Yesterday"); XCTAssertEqual(Due.text(e(9, nil), today: today, clock: clock), "Dec 25")
    }
    func testEveryPictureNamedIsInTheApp() { for g in Scenes.groups { for (id, name) in g.1 { XCTAssertNotNil(Bundle.main.url(forResource: id, withExtension: "gif"), name) } } }
    func testCopiesDoNotOutliveAnAccount() throws {
        let f = try AccountBook.newCopy(named: "handout.pdf"); try Data("x".utf8).write(to: f); XCTAssertTrue(FileManager.default.fileExists(atPath: f.path)); AccountBook.clearCopies(); XCTAssertFalse(FileManager.default.fileExists(atPath: f.path))
    }

    // MARK: Things that happen while something else is under way (review of 42413f9)

    /// A school that answers when it is told to.
    private final class SlowSchool: SchoolSource {
        var answer: SchoolReading, wait: CheckedContinuation<Void, Never>?, asked = 0
        init(_ a: SchoolReading) { answer = a }
        func read(wantsGrades: Bool) async throws -> SchoolReading { asked += 1; await withCheckedContinuation { wait = $0 }; return answer }
        func reply() async { while wait == nil { await Task.yield() }; wait?.resume(); wait = nil }
    }
    /// A folder that is slow to list, and says when something is written.
    private final class SlowFolder: SyncTransport, @unchecked Sendable {
        var wait: CheckedContinuation<Void, Never>?, holds = true, written: [String] = []
        func names() async throws -> [String] { if holds { await withCheckedContinuation { wait = $0 } }; return [] }
        func read(_ n: String) async throws -> Data { Data() }
        func write(_ n: String, _ d: Data) async throws { written.append(n) }
        func remove(_ n: String) async throws {}
        @MainActor func reply() async { while wait == nil { await Task.yield() }; wait?.resume(); wait = nil }
    }
    private func withModel(_ body: (MobileModel) async throws -> Void) async throws {
        let m = MobileModel(), was = m.book.currentID, had = Set(m.book.accounts.map(\.id))
        m.startSample(.empty)
        var failure: Error?; do { try await body(m) } catch { failure = error }
        for a in m.book.accounts where !had.contains(a.id) { await m.remove(a.id) }
        if let was { m.use(was) }; if let failure { throw failure }
    }
    private func reading(_ m: MobileModel) -> SchoolReading {
        var w = SampleData.payload(now: m.now); w.assignments[0].grade = "9 / 10"
        return SchoolReading(account: SampleData.account, work: w, grades: ["7101": .init(period: "", letter: "A", pct: 95)])
    }
    private func recorded(_ m: MobileModel) -> GradeSnapshot? { GradeShare.read(in: m.home!.appendingPathComponent("Grades")) }

    /// A big school, read in rounds: time runs out twice, then the signal goes. What each round found is kept.
    @MainActor private final class BigSchool: SchoolSource {
        let whole: ImportPayload; var rounds = 0; init(_ p: ImportPayload) { whole = p }
        func read(wantsGrades: Bool) async throws -> SchoolReading {
            rounds += 1; if rounds == 3 { throw SchoolProblem.offline }
            var w = whole; w.complete = false; w.assignments = Array(whole.assignments.prefix(rounds * 2)); var r = SchoolReading(account: SampleData.account, work: w); r.more = true; return r
        }
    }
    /// Buttons on the Lock Screen and widgets reach the app through this.
    func testWhatIsAskedFromOutsideIsDoneOnce() async throws {
        try await withModel { m in
            m.startSample(.busy); let e = try XCTUnwrap(m.work.first { if case .assignment = $0.id { return !$0.isDone }; return false }); guard case .assignment(let id) = e.id else { return }
            await m.obey(.done("assignment/\(id)")); XCTAssertEqual(m.entry(e.id)?.isDone, true); await m.obey(.done("nothing/at-all")); await m.obey(.done("assignment/\(UUID())"))
            m.setFocus(FocusTimer.on(.assignment(id), in: m.data, minutes: 25, now: Date().addingTimeInterval(-3600))); let before = m.data.workSessions.count
            m.settleFocus(); m.settleFocus(); await m.obey(.rest); XCTAssertEqual(m.data.workSessions.count, before + 1); XCTAssertEqual(m.data.workSessions.last?.actualMinutes, 25, "not the hour it lay there")
            XCTAssertEqual(m.focus?.phase, .rest); XCTAssertEqual(FocusTimer.load(m.home!), m.focus); await m.obey(.stop); XCTAssertNil(m.focus); XCTAssertNil(FocusTimer.load(m.home!)); XCTAssertEqual(m.data.workSessions.count, before + 1)
        }
    }
    /// Past work put away without a tick is in no list, but its folder leads to it: it must open (2026-12-27, on a real school).
    func testWorkThatWasPutAwayStillOpens() async throws {
        try await withModel { m in
            m.startSample(.busy); let id = try XCTUnwrap(m.data.assignments.first { $0.isOpen }?.id)
            m.change { d in let i = d.assignments.firstIndex { $0.id == id }!; d.assignments[i].archivedAt = m.now }
            XCTAssertFalse(m.work.contains { $0.id == .assignment(id) }); XCTAssertNotNil(m.entry(.assignment(id)))
            m.setDone(.assignment(id), true); XCTAssertEqual(m.entry(.assignment(id))?.isDone, true); XCTAssertTrue(m.filed.isEmpty)
        }
    }
    func testABigSchoolIsReadInRoundsAndKept() async throws {
        try await withModel { m in
            let s = BigSchool(SampleData.payload(now: m.now)); m.testSources = [s]; await m.readSchoology()
            XCTAssertEqual(s.rounds, 3); XCTAssertEqual(m.data.assignments.filter { $0.schoologyID != nil }.count, 4); XCTAssertEqual(m.school.problem, .offline); XCTAssertNotNil(m.school.lastRead)
        }
    }
    func testTurningGradesOffDuringAReadingKeepsThemOut() async throws {
        try await withModel { m in
            let s = SlowSchool(reading(m)); m.testSources = [s]; m.setGrades(false, erase: true); m.setGrades(true)
            let run = Task { await m.readSchoology() }; while s.wait == nil { await Task.yield() }
            m.setGrades(false); await s.reply(); await run.value
            XCTAssertNil(recorded(m)); XCTAssertFalse(m.data.assignments.isEmpty, "the work itself is filed"); XCTAssertTrue(m.data.assignments.allSatisfy { $0.school?.grade == nil })
        }
    }
    func testStoppingGradesKeepsWhatWasRecordedUnlessAsked() async throws {
        try await withModel { m in
            let s = SlowSchool(reading(m)); m.testSources = [s]; let run = Task { await m.readSchoology() }; await s.reply(); await run.value
            let was = recorded(m); XCTAssertEqual(was?.courses["7101"]?.pct, 95); m.setGrades(false); XCTAssertEqual(recorded(m), was)
            let again = Task { await m.readSchoology() }; await s.reply(); await again.value; XCTAssertEqual(recorded(m), was)
            m.setGrades(false, erase: true); XCTAssertNil(recorded(m)); XCTAssertTrue(m.grades.isEmpty)
        }
    }
    /// Grades that cannot be read back are set aside, not written over.
    func testUnreadableGradesAreSetAside() async throws {
        try await withModel { m in
            let f = m.home!.appendingPathComponent("Grades"); try FileManager.default.createDirectory(at: f, withIntermediateDirectories: true); try Data("{half".utf8).write(to: f.appendingPathComponent("grades.json"))
            let s = SlowSchool(reading(m)); m.testSources = [s]; let run = Task { await m.readSchoology() }; await s.reply(); await run.value
            XCTAssertNotNil(recorded(m)); let aside = try XCTUnwrap(FileManager.default.contentsOfDirectory(atPath: f.path).first { $0.hasPrefix("unreadable-") }); XCTAssertEqual(try Data(contentsOf: f.appendingPathComponent(aside)), Data("{half".utf8))
        }
    }
    /// A reading overtaken by another account files nothing there, and does not end the new account's own reading.
    func testAReadingOvertakenByAnotherAccountIsDropped() async throws {
        try await withModel { m in
            let first = m.book.currentID!, s = SlowSchool(reading(m)); m.testSources = [s]
            let old = Task { await m.readSchoology() }; while s.wait == nil { await Task.yield() }; let held = s.wait; s.wait = nil
            m.startSample(.empty); let fresh = Task { await m.readSchoology() }; while s.wait == nil { await Task.yield() }
            held?.resume(); await old.value; XCTAssertTrue(m.school.isReading); XCTAssertTrue(m.data.assignments.isEmpty)
            await s.reply(); await fresh.value; XCTAssertFalse(m.school.isReading); XCTAssertFalse(m.data.assignments.isEmpty)
            m.use(first); XCTAssertTrue(m.data.assignments.isEmpty)
        }
    }
    private func folder() throws -> URL { let u = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true); try FileManager.default.createDirectory(at: u, withIntermediateDirectories: true); return u }
    private func link(_ m: MobileModel) { m.change { d in SharedSync.link(SampleData.account, in: &d, replica: m.store!.replica, now: m.now) } }

    /// Stopping waits for the exchange to end, and it writes nothing after that. Until then the account stays open.
    func testStoppingAnExchangeReallyEndsIt() async throws {
        try await withModel { m in
            link(m); let t = SlowFolder(); m.transport = t; XCTAssertTrue(m.startSync(folder: try folder()))
            let run = Task { await m.syncDevices() }; while t.wait == nil { await Task.yield() }
            var over = false; let stop = Task { await m.stopSync(); over = true }; for _ in 0..<50 { await Task.yield() }
            XCTAssertFalse(over); XCTAssertTrue(m.exchange.isBusy); XCTAssertFalse(m.add(PhoneAccount(kind: .local, name: "x")), "not while it may still write")
            await t.reply(); await stop.value; await run.value; XCTAssertTrue(t.written.isEmpty); XCTAssertFalse(m.exchange.isBusy); XCTAssertFalse(m.sync.isRunning)
        }
    }
    /// Choosing another account ends the exchange first, then switches.
    func testSwitchingAccountsEndsTheExchangeFirst() async throws {
        try await withModel { m in
            let first = m.book.currentID!; m.startSample(.empty); let second = m.book.currentID!; link(m)
            let t = SlowFolder(); m.transport = t; XCTAssertTrue(m.startSync(folder: try folder())); let run = Task { await m.syncDevices() }; while t.wait == nil { await Task.yield() }
            m.use(first); for _ in 0..<50 { await Task.yield() }; XCTAssertEqual(m.book.currentID, second); XCTAssertEqual(AppPaths.home?.lastPathComponent, second.uuidString)
            await t.reply(); await run.value; for _ in 0..<500 where m.book.currentID != first { try await Task.sleep(for: .milliseconds(10)) }
            XCTAssertEqual(m.book.currentID, first); XCTAssertEqual(AppPaths.home?.lastPathComponent, first.uuidString); XCTAssertTrue(t.written.isEmpty)
        }
    }

    // MARK: Backups and sums

    /// Everything comes back in another place: data, recorded grades, pictures, settings. Values are compared, not counts.
    func testABackupBringsEverythingBack() async throws {
        try await withModel { m in
            m.startSample(.busy); let s = SlowSchool(reading(m)); m.testSources = [s]; let run = Task { await m.readSchoology() }; await s.reply(); await run.value
            let p = "data:image/png;base64," + (Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) + Data(repeating: 3, count: 60)).base64EncodedString(); XCTAssertEqual(AssetStore.store(p), .stored)
            m.change { d in d.courses[0].cover = "asset:" + AssetStore.id(of: p); d.preferences.gpa = [d.courses[0].id.uuidString: GPACourse(level: "ap", credits: 2)]; d.preferences.leadHours = 48 }
            let was = m.data, grades = recorded(m), history = try GradeHistory.read(in: m.home!.appendingPathComponent("Grades")); XCTAssertFalse(history.isEmpty)
            for lock in [nil, "a long password"] {
                let f = try await m.exportBackup(password: lock); m.startSample(.empty); XCTAssertTrue(m.data.assignments.isEmpty)
                if lock != nil { do { try await m.restoreBackup(f, password: "the wrong one"); XCTFail() } catch { XCTAssertTrue(m.data.assignments.isEmpty) } }
                try await m.restoreBackup(f, password: lock)
                XCTAssertEqual(m.data.courses, was.courses); XCTAssertEqual(m.data.assignments, was.assignments); XCTAssertEqual(m.data.tasks, was.tasks); XCTAssertEqual(m.data.events, was.events); XCTAssertEqual(m.data.timetables, was.timetables)
                XCTAssertEqual(m.data.preferences.gpa, was.preferences.gpa); XCTAssertEqual(m.data.preferences.leadHours, 48); XCTAssertEqual(recorded(m), grades)
                XCTAssertEqual(try GradeHistory.read(in: m.home!.appendingPathComponent("Grades")), history); XCTAssertEqual(AssetStore.read(AssetStore.id(of: p)), p)
                m.use(m.book.accounts[m.book.accounts.count - 2].id); if m.data.assignments.isEmpty { m.startSample(.busy) }
            }
        }
    }
    func testABackupOfSomeoneElseIsRefused() async throws {
        try await withModel { m in
            let other = try Store(url: nil); try other.mutate { $0.syncLink = SyncLink(account: SyncAccount(host: "demo.schoology.com", userId: "77"), now: Date()); $0.tasks = [TaskItem(title: "Not yours")] }
            let f = try AccountBook.newCopy(named: "x.nexusbackup"); try Backup.export(other, to: f); do { try await m.restoreBackup(f, password: nil); XCTFail("taken") } catch {}; XCTAssertTrue(m.data.tasks.isEmpty)
        }
    }
    /// The figures are the extension's: its own file does the sums.
    func testGPA() {
        func row(_ l: String, _ level: String = "regular", _ credits: Double = 1, _ counts: Bool = true) -> GPAEngine.Row { .init(id: UUID().uuidString, letter: l, level: level, credits: credits, counts: counts) }
        XCTAssertEqual(GPAEngine.calculate([row("A"), row("B")]), .init(weighted: 3.5, unweighted: 3.5, counted: 2)); XCTAssertEqual(GPAEngine.calculate([row("A", "ap", 2), row("B", "honors"), row("F", "ap", 1, false), row("")]), .init(weighted: 4.5, unweighted: 3.667, counted: 2))
        XCTAssertEqual(GPAEngine.calculate([]), .init(weighted: nil, unweighted: nil, counted: 0)); XCTAssertEqual(GPAEngine.letters.first, "A+")
    }
}
