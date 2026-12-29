import XCTest
import WebKit
import NexusCore
@testable import NexusMobile

/// The web session and readings, against the invented school of lab/server.py and against schools that answer on command.
@MainActor final class SessionTests: XCTestCase {
    private func lab(_ path: String) async throws { let (_, r) = try await URLSession.shared.data(from: URL(string: SchoolSite.lab.absoluteString + path)!); XCTAssertEqual((r as? HTTPURLResponse)?.statusCode, 200) }
    /// How much longer a slow machine may take: GitHub's Mac needed four seconds for each step of a page (PATIENCE in its workflow). What is waited for stays the same.
    private static let patience = Double(ProcessInfo.processInfo.environment["PATIENCE"] ?? "") ?? 1
    private func until(_ s: Double = 15, _ why: String = "", _ ok: () async -> Bool) async { let end = Date().addingTimeInterval(s * Self.patience); while Date() < end { if await ok() { return }; try? await Task.sleep(for: .milliseconds(50)) }; XCTFail("never: \(why)") }
    override func setUp() async throws { try await lab("/lab/reset") }

    /// Signs in on the school's page, as a person would, by its own form.
    private func signedIn(_ who: String = "alice", _ id: UUID = UUID()) async throws -> (SchoolSession, UUID) {
        let s = SchoolSession(site: SchoolSite(host: SchoolSite.labHost), session: id); s.open("login"); await until(15, "the form") { (try? await s.web.evaluateJavaScript("!!document.querySelector('[name=user]')")) as? Bool == true }
        _ = try await s.web.evaluateJavaScript("document.querySelector('[name=user]').value = '\(who)'; document.forms[0].submit(); 0"); await until(15, "signed in") { s.user != nil }; _ = try XCTUnwrap(s.user, "nobody is signed in, so the rest would only wait"); return (s, id)
    }

    // MARK: Attachments

    /// Two at once, the slow one asked for first: each arrives under its own name, whole, in the order they came, and the first stays the one shown.
    func testTwoFilesAtOnceAreNotMixedUp() async throws {
        let (s, id) = try await signedIn(); func get(_ n: Int, _ f: String) { s.web.startDownload(using: URLRequest(url: URL(string: SchoolSite.lab.absoluteString + "/attachment/\(n)/source/\(f)")!)) { s.files.take($0) } }
        get(5502, "rubric.pdf"); get(5501, "map.pdf"); get(5501, "map.pdf"); await until(5, "saving") { s.files.isSaving }
        await until(20, "all three") { s.files.files.count == 3 }; XCTAssertEqual(s.files.files.map(\.lastPathComponent), ["Map handout.pdf", "Map handout.pdf", "Rubric.pdf"]); XCTAssertEqual(Set(s.files.files).count, 3); XCTAssertEqual(s.files.shown, s.files.files[0]); XCTAssertFalse(s.files.isSaving)
        for f in s.files.files { XCTAssertGreaterThan(try Data(contentsOf: f).count, 100) }
        s.close(); await SchoolSession.forget(id)
    }
    /// Leaving the page ends what is still coming, and nothing of it stays or turns up on the next page.
    func testLeavingAPageEndsItsDownloads() async throws {
        AccountBook.clearCopies(); let (s, id) = try await signedIn()
        s.web.startDownload(using: URLRequest(url: URL(string: SchoolSite.lab.absoluteString + "/attachment/5502/source/rubric.pdf")!)) { s.files.take($0) }; await until(5, "started") { s.files.isSaving }; try await Task.sleep(for: .milliseconds(500)); s.close(); XCTAssertFalse(s.files.isSaving)
        try await Task.sleep(for: .seconds(5)); XCTAssertTrue(s.files.files.isEmpty); XCTAssertNil(s.problem, "ending it was no failure"); XCTAssertEqual((try? FileManager.default.subpathsOfDirectory(atPath: AccountBook.copies.path))?.filter { $0.hasSuffix(".pdf") } ?? [], [])
        await SchoolSession.forget(id)
    }
    func testFileNames() {
        for (a, b) in ["a.pdf": "a.pdf", "../../etc/passwd": "passwd", "": "Attachment", "..": "Attachment", "/": "Attachment", "x/": "x", "a\nb:c.pdf": "abc.pdf"] { XCTAssertEqual(Attachments.name(a), b, a) }
        let long = Attachments.name(String(repeating: "é", count: 300) + ".docx"); XCTAssertLessThan(long.utf8.count, 200); XCTAssertTrue(long.hasSuffix(".docx"))
    }

    // MARK: Signing in

    /// A page that does not answer who is signed in is asked again: one lost answer once left a student signed in at the school and not here.
    func testALostAnswerIsAskedForAgain() async throws {
        SchoolSession.unanswered = 2; defer { SchoolSession.unanswered = 0 }
        let (s, id) = try await signedIn(); XCTAssertEqual(s.user?.userId, "4242"); XCTAssertEqual(SchoolSession.unanswered, 0, "the first answers were lost")
        // The page moves on while the question about the one before is open: the answer is about the page that is there now.
        SchoolSession.unanswered = 1; s.open("home"); s.open("login"); await until(15, "nobody") { !s.isLoading && s.user == nil }; try await Task.sleep(for: .seconds(1)); XCTAssertNil(s.user)
        s.close(); await SchoolSession.forget(id)
    }

    /// A school that signs in by passing through other pages is waited for; one that asks for something is not.
    func testPassingPagesAreNotSignedOut() async throws {
        let (a, id) = try await signedIn(); a.close(); try await lab("/lab/set?sso=silent")
        // Remembered by the other site, forgotten by the school.
        let known = HTTPCookie(properties: [.name: "IDP", .value: "alice", .domain: "localhost", .path: "/", .expires: Date().addingTimeInterval(86400)])!; await WKWebsiteDataStore(forIdentifier: id).httpCookieStore.setCookie(known)
        try await lab("/lab/expire?alice"); let s = SchoolSession(site: SchoolSite(host: SchoolSite.labHost), session: id); try await s.arrive("home"); let who = try await s.run("who", wantsGrades: false); XCTAssertEqual(who["user"] as? String, "4242"); s.close()
        try await lab("/lab/set?sso=ask"); try await lab("/lab/expire?alice"); let t = SchoolSession(site: SchoolSite(host: SchoolSite.labHost), session: id), began = Date()
        do { try await t.arrive("home"); XCTFail("nobody chose") } catch { XCTAssertEqual(error as? SchoolProblem, .signedOut) }; XCTAssertLessThan(Date().timeIntervalSince(began), 12); t.close(); await SchoolSession.forget(id)
    }
    /// While the school's first page is still coming, its address is already given for the page before it. Nobody is asked who is here until it has come (2026-12-26: now and then "signed out").
    func testASlowFirstPageIsNotSignedOut() async throws {
        let (a, id) = try await signedIn(); a.close(); try await lab("/lab/set?sso=silent&home=slow")
        let known = HTTPCookie(properties: [.name: "IDP", .value: "alice", .domain: "localhost", .path: "/", .expires: Date().addingTimeInterval(86400)])!; await WKWebsiteDataStore(forIdentifier: id).httpCookieStore.setCookie(known)
        try await lab("/lab/expire?alice"); let s = SchoolSession(site: SchoolSite(host: SchoolSite.labHost), session: id); try await s.arrive("home"); let who = try await s.run("who", wantsGrades: false); XCTAssertEqual(who["user"] as? String, "4242"); s.close(); await SchoolSession.forget(id)
    }
    func testTheReportSaysNoValues() { let c = HTTPCookie(properties: [.name: "SESS0123456789abcdef01", .value: "secret", .domain: ".app.schoology.com", .path: "/"])!, l = SignInReport.line(c); XCTAssertEqual(l, "Schoology  SESS…  until the app is closed") }

    // MARK: Readings

    @MainActor private final class Rounds: SchoolSource {
        var asked: [Bool] = [], more: Bool, each: (Int) throws -> Void, isFeed = false, wait: Duration?
        init(more: Bool = false, isFeed: Bool = false, wait: Duration? = nil, _ each: @escaping (Int) throws -> Void = { _ in }) { self.more = more; self.each = each; self.isFeed = isFeed; self.wait = wait }
        func read(wantsGrades: Bool) async throws -> SchoolReading {
            asked.append(wantsGrades); if let wait { try await Task.sleep(for: wait) }; try each(asked.count)
            var w = SampleData.payload(now: Date()); w.assignments[0].grade = "9 / 10"; var r = SchoolReading(account: SampleData.account, work: w, grades: wantsGrades ? ["7101": .init(period: "", letter: "A", pct: 95)] : [:]); r.more = more; return r
        }
    }
    private func withModel(_ body: (MobileModel) async throws -> Void) async throws {
        let m = MobileModel()
        // A run that was cut off leaves its invented accounts, and the next one would find their grades (2026-12-27).
        for a in m.book.accounts where a.kind == .school && ["demo.schoology.com", SchoolSite.labHost].contains(a.school?.host) { await m.remove(a.id) }
        let was = m.book.currentID, had = Set(m.book.accounts.map(\.id)); m.startSample(.empty)
        var failure: Error?; do { try await body(m) } catch { failure = error }
        for a in m.book.accounts where !had.contains(a.id) { await m.remove(a.id) }; if let was { m.use(was) }; if let failure { throw failure }
    }
    private func recorded(_ m: MobileModel) -> GradeSnapshot? { GradeShare.read(in: m.home!.appendingPathComponent("Grades")) }

    /// A first reading of a real school takes minutes. Every course is there after one page, also those with nothing due, and the work before its details (2026-12-25: one course of seven was shown on a winter break).
    func testAFirstReadingIsShownAsItGoes() async throws {
        let (s, id) = try await signedIn(); s.close(); var parts: [SchoolReading] = []
        var web = WebSource(site: SchoolSite(host: SchoolSite.labHost), session: id); web.part = { parts.append($0) }
        let whole = try await web.read(wantsGrades: false), all = Set((whole.work?.courses ?? []).map(\.id)); XCTAssertFalse(all.isEmpty)
        XCTAssertTrue(parts.first?.work?.assignments.isEmpty == true, "the courses first"); XCTAssertEqual(Set((parts.first?.work?.courses ?? []).map(\.id)), all); XCTAssertEqual(parts.first?.account?.userId, "4242")
        let last = try XCTUnwrap(parts.last?.work); XCTAssertEqual(Set(last.assignments.map(\.schoologyId)), Set(whole.work!.assignments.map(\.schoologyId))); XCTAssertTrue(parts.allSatisfy { $0.isPart && $0.work?.complete == false })
        parts = []; web.soon = true; let soon = try await web.read(wantsGrades: false); XCTAssertEqual(Set((soon.work?.courses ?? []).map(\.id)), all, "nothing due hides no course"); XCTAssertTrue(soon.isPart); await SchoolSession.forget(id)
        try await withModel { m in
            var w = SampleData.payload(now: Date()); w.assignments = []; let n = w.courses?.count ?? 0; XCTAssertGreaterThan(n, 1)
            @MainActor final class One: SchoolSource { let r: SchoolReading; init(_ r: SchoolReading) { self.r = r }; func read(wantsGrades: Bool) async throws -> SchoolReading { r } }
            w.complete = true; var r = SchoolReading(account: SampleData.account, work: w); r.isPart = true; m.testSources = [One(r)]; await m.readSchoology()
            XCTAssertNil(m.school.problem); XCTAssertEqual(m.data.courses.count, n); r.isPart = false; m.testSources = [One(r)]; await m.readSchoology(); XCTAssertNotNil(m.school.problem, "a whole reading without any work is a fault")
        }
    }
    /// Consent is asked of the student's present answer at every round, not of the one the reading began with.
    func testConsentTakenBackBetweenRounds() async throws {
        try await withModel { m in
            let s = Rounds(more: true); s.each = { if $0 == 2 { m.setGrades(false, erase: true) } }; m.testSources = [s]; await m.readSchoology()
            XCTAssertEqual(s.asked, [true, true, false, false]); XCTAssertNil(recorded(m)); XCTAssertTrue(m.data.assignments.allSatisfy { $0.school?.grade == nil })
            XCTAssertTrue(m.school.isUnfinished, "four rounds were not enough, and it says so"); XCTAssertTrue(m.wantsReading, "and goes on next time"); XCTAssertTrue(SchoolState.wasBrokenOff(m.home!), "also when the app is closed meanwhile"); s.more = false; await m.readSchoology(); XCTAssertFalse(m.school.isUnfinished); XCTAssertFalse(SchoolState.wasBrokenOff(m.home!))
        }
    }
    /// A school that asks for a pause gets one: what was found stays, nothing is called a failure, and it goes on later (2026-12-25, the real one did).
    func testAPauseTheSchoolAsksForIsNoFailure() async throws {
        try await withModel { m in
            @MainActor final class Busy: SchoolSource { var asked = 0; func read(wantsGrades: Bool) async throws -> SchoolReading { asked += 1; var r = SchoolReading(account: SampleData.account, work: SampleData.payload(now: Date())); r.more = asked == 1; r.wait = asked == 1; return r } }
            let s = Busy(); m.testSources = [s]; await m.readSchoology(); XCTAssertEqual(s.asked, 1, "not asked again at once"); XCTAssertNil(m.school.problem); XCTAssertTrue(m.school.isUnfinished); XCTAssertFalse(m.data.assignments.isEmpty)
            XCTAssertFalse(m.wantsReading); m.school.waitUntil = Date().addingTimeInterval(-1); XCTAssertTrue(m.wantsReading); await m.readSchoology(); XCTAssertFalse(m.school.isUnfinished)
        }
    }
    /// The calendar link working does not hide that the signed-in pages did not.
    func testOneSourceDoesNotHideAnother() async throws {
        try await withModel { m in
            let feed = Rounds(isFeed: true), again = Rounds(); m.testSources = [Rounds { _ in throw SchoolProblem.signedOut }, again, feed]; await m.readSchoology(); XCTAssertEqual(m.school.problem, .signedOut); XCTAssertEqual(feed.asked.count, 1); XCTAssertEqual(again.asked.count, 0, "the same door is not tried twice")
            m.testSources = [Rounds(), Rounds(isFeed: true) { _ in throw SchoolProblem.offline }]; await m.readSchoology(); XCTAssertEqual(m.school.problem, .offline)
        }
    }
    /// iOS ends an app that takes too long in the background. This one ends itself first, and at once when told to.
    func testTheBackgroundKeepsToItsTime() async throws {
        try await withModel { m in
            m.school.lastRead = nil; m.testSources = [Rounds(wait: .seconds(60))]; var t = Date(); await m.refreshInBackground(within: .seconds(2)); XCTAssertLessThan(Date().timeIntervalSince(t), 4); XCTAssertFalse(m.school.isReading); XCTAssertNil(m.school.problem)
            m.testSources = [Rounds { _ in throw SchoolProblem.signedOut }]; await m.refreshInBackground(); XCTAssertNil(m.school.problem, "nobody is there to sign in"); XCTAssertTrue(m.wantsReading)
            m.testSources = [Rounds(wait: .seconds(60))]; t = Date(); let run = Task { await m.refreshInBackground() }; try await Task.sleep(for: .milliseconds(300)); run.cancel(); await run.value; XCTAssertLessThan(Date().timeIntervalSince(t), 3); XCTAssertFalse(m.school.isReading)
        }
    }
    /// A real page that is reading ends at once too, not when it is finished.
    func testStoppingReachesThePage() async throws {
        let (s, id) = try await signedIn(); s.close(); let t = Date(), run = Task { try await WebSource(site: SchoolSite(host: SchoolSite.labHost), session: id).read(wantsGrades: true) }
        try await Task.sleep(for: .milliseconds(700)); run.cancel(); do { _ = try await run.value; if Date().timeIntervalSince(t) > 2 { XCTFail("went on") } } catch {}; XCTAssertLessThan(Date().timeIntervalSince(t), 3); await SchoolSession.forget(id)
    }

    /// The whole way with a real page: signing in, what comes up first, then everything, for one account and then another.
    func testConnectingReadsEverything() async throws {
        try await withModel { m in
            for who in ["alice", "bob"] {
                let (s, id) = try await signedIn(who), user = try XCTUnwrap(s.user); s.close(); await m.connect(user, session: id, grades: true)
                XCTAssertNil(m.school.problem, who); XCTAssertFalse(m.school.isUnfinished); XCTAssertTrue(m.data.assignments.contains { $0.title == "Map quiz prep" }, "\(who): \(m.data.assignments.map(\.title))"); XCTAssertEqual(m.data.syncLink?.account, user)
            }
        }
    }

    // MARK: Accounts

    /// Whose page it is has to be known, not merely not contradicted. A page that names nobody was taken for the open account's (review of 2026-12-27).
    func testAPageThatNamesNobodyIsNotKept() async throws {
        let alice = SyncAccount(host: SchoolSite.labHost, userId: "4242")
        for (user, what) in [(nil, "nothing"), ("", "empty"), (4242, "a number")] as [(Any?, String)] { XCTAssertThrowsError(try CoursePages.check(user, is: alice), what) }
        XCTAssertThrowsError(try CoursePages.check("5353", is: alice)) { XCTAssertEqual($0 as? SchoolProblem, .otherAccount) }; XCTAssertNoThrow(try CoursePages.check("4242", is: alice))
        try await withModel { m in
            let (s, id) = try await signedIn(); s.close(); m.testSources = []; await m.connect(alice, session: id, grades: true)
            let url = "https://\(SchoolSite.labHost)/course/7100/materials", name = PageShelf.materials("7100", nil); @MainActor func kept() -> Bool { m.pages.shelf?.read(name, MaterialPage.self) != nil }
            @MainActor func show() async -> PageOnScreen<MaterialPage> { let p = PageOnScreen<MaterialPage>(); await p.show(name, "materials", url, m.pages, force: true) { $0.found }; return p }
            try await lab("/lab/set?names=off"); var p = await show(); XCTAssertNil(p.page); XCTAssertNotNil(p.problem); XCTAssertFalse(kept())
            try await lab("/lab/set?names=on"); p = await show(); XCTAssertNotNil(p.page); XCTAssertNil(p.problem); XCTAssertTrue(kept())
            // The page that asks is open and known to be alice's. What it is given from now on has to say so itself.
            try FileManager.default.removeItem(at: m.pages.shelf!.folder)
            try await lab("/lab/set?names=off"); p = await show(); XCTAssertNil(p.page, "the name was there at first and is no more"); XCTAssertFalse(kept())
            try await lab("/lab/set?names=on"); p = await show(); XCTAssertTrue(kept()); try FileManager.default.removeItem(at: m.pages.shelf!.folder)
            let (b, _) = try await signedIn("bob", id); b.close(); p = await show(); XCTAssertNil(p.page, "bob signed in where alice was"); XCTAssertEqual(p.problem, .otherAccount); XCTAssertFalse(kept())
        }
    }

    // MARK: Pages that are still on their way

    /// Holds every answer back until the test lets it go.
    @MainActor private final class Gate {
        private var open: [CheckedContinuation<Void, Never>] = []; var asked = 0, percent = 91.0, problem: String?, isShut = true
        func answer(_ kind: String, _ url: String) async throws -> String {
            asked += 1; let mine = percent, bad = problem; if isShut { await withCheckedContinuation { open.append($0) } }
            if let bad { return "{\"problem\":\"\(bad)\"}" }
            if kind == "submission" { return "{\"found\":true,\"when\":\"\",\"status\":\"\",\"items\":[{\"id\":\"c1\",\"who\":\"Dana Okafor\",\"text\":\"\(Int(mine)) of 100\"}]}" }
            if kind == "notifications" { return "{\"found\":true,\"unread\":0,\"items\":[" + ["grade", "materials"].map { "{\"id\":\"\($0)\",\"text\":\"About \($0)\",\"when\":\"\",\"day\":\"\",\"url\":\"\",\"kind\":\"\($0)\"}" }.joined(separator: ",") + "]}" }
            return kind == "grades" ? "{\"found\":true,\"course\":{\"id\":\"7101\",\"grade\":{\"percent\":\(mine)},\"periods\":[]}}" : "{\"found\":true,\"items\":[],\"unread\":\(Int(mine))}"
        }
        func letGo() { isShut = false; let o = open; open = []; for c in o { c.resume() } }
    }
    private static let alice = SyncAccount(host: "demo.schoology.com", userId: "4242"), bob = SyncAccount(host: "demo.schoology.com", userId: "5353"), report = PageShelf.grades("7101")
    private func withGate(_ body: (MobileModel, Gate) async throws -> Void) async throws {
        try await withModel { m in let g = Gate(); m.testSources = []; await m.connect(Self.alice, session: UUID(), grades: true); m.pages.testAnswer = { try await g.answer($0, $1) }; try await body(m, g); g.letGo() }
    }
    private func start<T: Codable>(_ p: PageOnScreen<T>, _ name: String, _ kind: String, _ m: MobileModel, _ g: Gate) async -> Task<Void, Never> {
        g.isShut = true; let n = g.asked, t = Task { await p.show(name, kind, "https://demo.schoology.com/x", m.pages, force: true) { _ in true } }; await until(5, "asked") { g.asked > n }; return t
    }
    private func keptGrades(_ home: URL) -> Double? { PageShelf(home).read(Self.report, GradePage.self)?.page.course?.grade.percent }

    /// What a teacher writes on handed-in work often names the grade. It was read and kept without permission, and stayed when it was taken back (review of 2026-12-28).
    func testFeedbackFollowsThePermissionForGrades() async throws {
        try await withGate { m, g in
            let home = m.home!, p = PageOnScreen<SubmissionPage>(), n = PageOnScreen<NotePage>()
            @MainActor func said() -> String? { PageShelf(home).read("handed-1", SubmissionPage.self)?.page.items.first?.text }
            @MainActor func kinds() -> [String]? { PageShelf(home).read("notifications", NotePage.self)?.page.items.map(\.kind) }
            var t = await start(p, "handed-1", "submission", m, g); g.letGo(); await t.value; XCTAssertEqual(said(), "91 of 100")
            t = await start(n, "notifications", "notifications", m, g); g.letGo(); await t.value; XCTAssertEqual(kinds(), ["grade", "materials"])
            // Taken back while it is on its way, and with what was kept before.
            t = await start(p, "handed-1", "submission", m, g); m.setGrades(false); XCTAssertNil(said()); XCTAssertEqual(kinds(), ["materials"], "the other lines stay"); g.letGo(); await t.value
            XCTAssertNil(said()); XCTAssertNil(p.problem)
            // Without permission the school is not asked, and nothing kept is shown; notifications come without the line about a grade.
            let asked = g.asked; await p.show("handed-1", "submission", "https://demo.schoology.com/x", m.pages, force: true) { _ in true }; XCTAssertEqual(g.asked, asked); XCTAssertNil(p.page)
            t = await start(n, "notifications", "notifications", m, g); g.letGo(); await t.value; XCTAssertEqual(n.page?.items.map(\.kind), ["materials"]); XCTAssertEqual(kinds(), ["materials"])
            // What an older version kept without permission is gone when the account is opened again.
            PageShelf(home).keep(SubmissionPage(found: true, items: [Talk(id: "c", who: "Dana Okafor", text: "18 of 20")]), "handed-2", at: Date()); let me = m.book.currentID!
            m.startLocal(); m.use(me); XCTAssertNil(PageShelf(home).read("handed-2", SubmissionPage.self))
            m.setGrades(true); g.percent = 70; t = await start(p, "handed-1", "submission", m, g); g.letGo(); await t.value; XCTAssertEqual(said(), "70 of 100")
        }
    }
    /// Two students of one school: the feedback, a discussion, a rubric and messages asked for as one are never the other's.
    func testWhatPeopleWroteStaysWithItsAccount() async throws {
        try await withGate { m, g in
            let a = m.home!, first = m.book.currentID!, talk = PageOnScreen<SubmissionPage>()
            var t = await start(m.messages, "messages", "messages", m, g); g.letGo(); await t.value; XCTAssertNotNil(m.messages.page)
            t = await start(talk, "handed-1", "submission", m, g)
            m.startLocal(); XCTAssertNil(m.messages.page, "not for a moment"); let b = m.home!; XCTAssertNotEqual(a, b); await m.connect(Self.bob, session: UUID(), grades: true); m.pages.testAnswer = { try await g.answer($0, $1) }
            g.letGo(); await t.value
            for h in [a, m.home!] { XCTAssertNil(PageShelf(h).read("handed-1", SubmissionPage.self)) }; XCTAssertNil(talk.page); XCTAssertNil(talk.problem)
            g.percent = 40; t = await start(talk, "handed-1", "submission", m, g); g.letGo(); await t.value; XCTAssertEqual(talk.page?.items.first?.text, "40 of 100")
            m.use(first); await talk.show("handed-1", "submission", nil, m.pages) { _ in true }; XCTAssertNil(talk.page, "the same name, another student")
        }
    }

    /// The student takes back "read my grades" while the page is on its way: it was written after everything had been erased (review of 2026-12-27).
    func testGradesOnTheirWayAreNotKeptOnceTakenBack() async throws {
        try await withGate { m, g in
            let home = m.home!, p = PageOnScreen<GradePage>(); var t = await start(p, Self.report, "grades", m, g); g.letGo(); await t.value; XCTAssertEqual(keptGrades(home), 91, "with permission it is kept")
            for erase in [false, true] {
                m.setGrades(true); g.percent = 50; t = await start(p, Self.report, "grades", m, g); m.setGrades(false, erase: erase); XCTAssertNil(keptGrades(home)); g.letGo(); await t.value
                XCTAssertNil(keptGrades(home), "erase \(erase)"); XCTAssertNotEqual(p.page?.course?.grade.percent, 50); XCTAssertNil(p.problem, "nothing went wrong")
            }
            // Taken back and given again before the answer comes: that answer was asked for under the old yes.
            m.setGrades(true); g.percent = 60; t = await start(p, Self.report, "grades", m, g); m.setGrades(false, erase: true); m.setGrades(true); g.letGo(); await t.value; XCTAssertNil(keptGrades(home))
            g.percent = 70; t = await start(p, Self.report, "grades", m, g); g.letGo(); await t.value; XCTAssertEqual(keptGrades(home), 70, "the new yes counts")
            // Without permission the school is not even asked.
            m.setGrades(false); let n = g.asked; await p.show(Self.report, "grades", "https://demo.schoology.com/x", m.pages, force: true) { _ in true }; XCTAssertEqual(g.asked, n)
        }
    }
    /// Another account is opened while a page is on its way: it is in neither account's folder and not on the screen, whatever the answer was.
    func testAPageOnItsWayBelongsToNobodyAfterASwitch() async throws {
        try await withGate { m, g in
            let a = m.book.currentID!, homeA = m.home!; await m.connect(Self.bob, session: UUID(), grades: true); let b = m.book.currentID!, homeB = m.home!; XCTAssertNotEqual(a, b); m.use(a)
            let p = PageOnScreen<GradePage>()
            for problem in [nil, "login", "status"] as [String?] {
                m.use(a); g.problem = problem; g.percent = 33; let t = await start(p, Self.report, "grades", m, g), n = g.asked; m.use(b); g.letGo(); await t.value
                XCTAssertNil(keptGrades(homeA)); XCTAssertNil(keptGrades(homeB)); XCTAssertNil(p.page); XCTAssertNil(p.problem); XCTAssertEqual(g.asked, n, "not asked again as the other one")
            }
            g.problem = nil; m.use(a); let t = await start(p, Self.report, "grades", m, g); m.use(b); m.use(a); m.setGrades(false); m.use(b); g.letGo(); await t.value; XCTAssertNil(keptGrades(homeA)); XCTAssertNil(keptGrades(homeB))
            // One course, two students: the page has the same name, and the first one's is not shown to the second.
            m.use(a); m.setGrades(true); g.percent = 88; let q = PageOnScreen<GradePage>(); let first = await start(q, Self.report, "grades", m, g); g.letGo(); await first.value; XCTAssertEqual(q.page?.course?.grade.percent, 88)
            m.use(b); g.percent = 44; let second = await start(q, Self.report, "grades", m, g); XCTAssertNil(q.page, "still a's page"); g.letGo(); await second.value; XCTAssertEqual(q.page?.course?.grade.percent, 44); XCTAssertEqual(keptGrades(homeA), 88); XCTAssertEqual(keptGrades(homeB), 44)
        }
    }
    /// Signed out, or signed in anew without grades, while one is on its way.
    func testSigningOutOrInAgainEndsWhatIsOnItsWay() async throws {
        try await withGate { m, g in
            let home = m.home!, p = PageOnScreen<GradePage>(); var t = await start(p, Self.report, "grades", m, g); await m.signOut(); g.letGo(); await t.value; XCTAssertNil(keptGrades(home)); XCTAssertNil(p.page)
            await m.connect(Self.alice, session: UUID(), grades: true); t = await start(p, Self.report, "grades", m, g); g.letGo(); await t.value; XCTAssertNotNil(keptGrades(home))
            t = await start(p, Self.report, "grades", m, g); await m.connect(Self.alice, session: UUID(), grades: false); XCTAssertNil(keptGrades(home), "signed in again without grades"); g.letGo(); await t.value; XCTAssertNil(keptGrades(home))
        }
    }
    /// The whole reading as well: what it read for the old yes is not filed under a new one.
    func testAReadingAskedUnderTheOldYesBringsNoGrades() async throws {
        try await withModel { m in m.testSources = [Rounds { _ in m.setGrades(false, erase: true); m.setGrades(true) }]; await m.readSchoology(); XCTAssertNil(recorded(m)); XCTAssertTrue(m.data.assignments.allSatisfy { $0.school?.grade == nil }) }
    }
    /// WebKit may take very long to remove a store, and signing out or in again waited for all of it: seven minutes on GitHub's Mac (2026-12-27).
    func testRemovingASessionDoesNotKeepAnybodyWaiting() async throws {
        let real = WebStores.erase, patience = WebStores.patience, empty = WebStores.empty; defer { WebStores.erase = real; WebStores.patience = patience; WebStores.empty = empty }
        // Only the waiting for the removal is measured: emptying is WebKit's work and took four seconds on a busy Mac (GitHub, 2026-12-29). Stores of other
        // tests are still being tried behind, as one is here on purpose, so only this one's tries count.
        let id = UUID(), other = UUID(); var tries: [UUID: Int] = [:]; WebStores.empty = { _ in }; WebStores.patience = .milliseconds(500)
        WebStores.erase = { tries[$0, default: 0] += 1; if $0 == id { try await Task.sleep(for: .seconds(3)) }; throw StoreError("held") }
        await WebStores.remove(other); XCTAssertGreaterThan(tries[other] ?? 0, 0)
        let t = Date(), done = await WebStores.remove(id); XCTAssertFalse(done); XCTAssertEqual(tries[id], 1); XCTAssertLessThan(Date().timeIntervalSince(t), 3)
        WebStores.erase = { _ in }; let quick = await WebStores.remove(UUID()); XCTAssertTrue(quick)
    }
    /// WebKit refused twenty times within four seconds, and the empty store stayed on the phone for good (GitHub's Mac, 2026-12-28).
    func testAStoreThatWouldNotGoIsRemovedLater() async throws {
        let real = WebStores.erase, patience = WebStores.patience, pause = WebStores.pause; defer { WebStores.erase = real; WebStores.patience = patience; WebStores.pause = pause }
        let id = UUID(), again = UUID(); WebStores.erase = { _ in throw StoreError("held") }; WebStores.pause = .milliseconds(1)
        let one = await WebStores.remove(id), two = await WebStores.remove(again); XCTAssertFalse(one); XCTAssertFalse(two); XCTAssertTrue(Set(WebStores.leftovers).isSuperset(of: [id, again]))
        // At the next start: what an account uses again is taken off the list and never removed behind anybody's back.
        var erased: [UUID] = []; WebStores.erase = { erased.append($0) }; await WebStores.finish(keeping: [again])
        XCTAssertTrue(erased.contains(id)); XCTAssertFalse(erased.contains(again)); XCTAssertTrue(Set(WebStores.leftovers).isDisjoint(with: [id, again]))
    }
    /// Opened again while it was being emptied, a session lost its store, and with it the new sign-in; the next start would have removed it too (review of 2026-12-28).
    func testASessionOpenedAgainWhileItIsEmptiedStays() async throws {
        let real = WebStores.erase, empty = WebStores.empty; defer { WebStores.erase = real; WebStores.empty = empty }
        let id = UUID(), before = WebStores.count; var erased: [UUID] = [], going = false      // of this store: those of other tests may still be tried behind
        var goOn = false
        WebStores.erase = { if $0 == id { erased.append($0) } }; WebStores.empty = { await empty($0); going = true; while !goOn { try? await Task.sleep(for: .milliseconds(10)) } }
        let removing = Task { await WebStores.remove(id) }; await until(10, "emptied") { going }
        let again = WebStores.open(id); await again.httpCookieStore.setCookie(HTTPCookie(properties: [.name: "SESSinvented", .value: "new", .domain: "example.schoology.com", .path: "/"])!)
        goOn = true; let gone = await removing.value; XCTAssertFalse(gone); XCTAssertEqual(erased, []); XCTAssertTrue(WebStores.open(id) === again); XCTAssertEqual(WebStores.count, before + 1)
        await WebStores.finish(keeping: [id]); let left = await WebStores.open(id).httpCookieStore.allCookies().map(\.value); XCTAssertEqual(left, ["new"]); XCTAssertFalse(erased.contains(id)); XCTAssertFalse(WebStores.leftovers.contains(id))
        WebStores.empty = empty; WebStores.erase = real; await WebStores.remove(id)
    }

    /// The sign-in cannot be filed because the account does not open: nothing is written into the one that is open.
    func testASignInIsNeverFiledUnderTheOpenAccount() async throws {
        try await withModel { m in
            let bob = SyncAccount(host: "demo.schoology.com", userId: "5353"); XCTAssertTrue(m.add(PhoneAccount(kind: .school, name: "Bob", school: bob))); let b = m.book.currentID!; m.startSample(.empty); let mine = m.book.current!
            try FileManager.default.removeItem(at: AccountBook.home(b).appendingPathComponent("nexus.sqlite")); try FileManager.default.createDirectory(at: AccountBook.home(b).appendingPathComponent("nexus.sqlite"), withIntermediateDirectories: true)
            m.testSources = [Rounds()]; await m.connect(bob, session: UUID(), grades: true); XCTAssertEqual(m.book.current, mine)
        }
    }
    /// Somebody else signed in where alice did: the sign-in moves to them.
    func testASessionBelongsToOneAccount() async throws {
        try await withModel { m in
            m.testSources = [Rounds()]; let w = UUID(), alice = SyncAccount(host: "demo.schoology.com", userId: "4242"), bob = SyncAccount(host: "demo.schoology.com", userId: "5353")
            await m.connect(alice, session: w, grades: false); let a = m.book.currentID!; await m.connect(bob, session: w, grades: false); XCTAssertNotEqual(m.book.currentID, a); XCTAssertEqual(m.book.current?.webSession, w); XCTAssertNil(m.book.accounts.first { $0.id == a }?.webSession); XCTAssertEqual(m.data.syncLink?.account, bob)
            await m.connect(alice, session: w, grades: false); XCTAssertEqual(m.book.currentID, a, "back, not a second one"); XCTAssertEqual(m.book.accounts.filter { $0.webSession == w }.count, 1)
        }
    }
    /// The Mac's code counts only for the account it names, keeps its key, and only once.
    func testTheMacsCode() async throws {
        try await withModel { m in
            m.testSources = [Rounds()]; let alice = SyncAccount(host: "demo.schoology.com", userId: "4242"), k = PairingKey(), c = SetupCode(account: alice, school: "Demo", folder: "Nexus")
            let no = m.takeSetup(c); XCTAssertFalse(no, "the sample student is somebody else"); XCTAssertNil(m.pairingKey); XCTAssertNoThrow(try m.readSetup(c.text), "not used up by that")
            await m.connect(alice, session: UUID(), grades: false); let yes = m.takeSetup(c); XCTAssertTrue(yes); XCTAssertNil(m.pairingKey, "only asked for"); XCTAssertTrue(m.isJoining); XCTAssertEqual(m.folderToChoose, "Nexus"); XCTAssertFalse(m.sync.isOn)
            XCTAssertThrowsError(try m.readSetup(c.text)) { XCTAssertEqual($0 as? SetupCode.Problem, .used) }
            let f = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true); try FileManager.default.createDirectory(at: f, withIntermediateDirectories: true); XCTAssertTrue(m.startSync(folder: f)); XCTAssertNil(m.pairingKey, "no key of its own"); XCTAssertNil(m.folderToChoose)
            await until(5, "asked") { ((try? FileManager.default.contentsOfDirectory(atPath: f.path)) ?? []).count == 1 }; await m.syncDevices(); XCTAssertFalse(try FileManager.default.contentsOfDirectory(atPath: f.path).contains { $0.hasSuffix(".nexus-sync") }, "shares nothing yet")
            // The app is closed and opened before the Mac answers.
            let id = m.book.currentID!; m.startSample(.empty); let other = m.book.currentID!; XCTAssertNotEqual(id, other); XCTAssertFalse(m.isJoining); m.use(id); await until(5, "back") { m.book.currentID == id }; XCTAssertTrue(m.isJoining)
            var offers = [JoinOffer(c)]; let mac = Device(replica: "desk-test1", name: "Mac"), given = try await Joining.answer(&offers, with: k, as: mac, via: FolderTransport(folder: f)); XCTAssertEqual(given.map(\.name), [UIDevice.current.name])
            await until(12, "the key") { m.pairingKey == k }; XCTAssertFalse(m.isJoining); XCTAssertEqual(m.sync.partner, mac); XCTAssertFalse(m.sync.foundPartner, "it has the key, and nothing of the Mac's was read yet")
            await m.stopSync(); XCTAssertNil(m.folderToChoose); XCTAssertNil(m.pairingKey)
        }
    }
    /// The Mac gave the key to somebody else, or never answered. A new phone is back at the start; one that shared before goes on with its own key.
    func testACodeThatLeadsNowhere() async throws {
        try await withModel { m in
            m.testSources = [Rounds()]; let alice = SyncAccount(host: "demo.schoology.com", userId: "4242"); await m.connect(alice, session: UUID(), grades: false)
            func folder() throws -> URL { let f = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true); try FileManager.default.createDirectory(at: f, withIntermediateDirectories: true); return f }
            func takeAway(_ c: SetupCode, _ f: URL) async throws { let t = FolderTransport(folder: f); try await Joining.ask(JoinRequest(c, me: Device(replica: "phone-other", name: "Other")), via: t); var o = [JoinOffer(c)]; _ = try await Joining.answer(&o, with: PairingKey(), as: Device(replica: "desk-test1", name: "Mac"), via: t) }
            let f = try folder(), c = SetupCode(account: alice, school: "Demo", folder: nil); try await takeAway(c, f); XCTAssertTrue(m.takeSetup(c)); XCTAssertTrue(m.startSync(folder: f))
            await until(8, "told") { m.sync.problem == Introductions.takenText }; XCTAssertFalse(m.sync.isOn); XCTAssertNil(m.pairingKey); XCTAssertNil(m.folderToChoose)
            let g = try folder(); XCTAssertTrue(m.startSync(folder: g)); let own = try XCTUnwrap(m.pairingKey), again = SetupCode(account: alice, school: "Demo", folder: g.lastPathComponent); try await takeAway(again, g); XCTAssertTrue(m.hasFolder(for: again)); XCTAssertTrue(m.takeSetup(again))
            await until(8, "told") { m.sync.problem == Introductions.takenText }; XCTAssertTrue(m.sync.isOn); XCTAssertEqual(m.pairingKey, own)
            // Removing the others: a new key, and an empty folder but for this phone's own file.
            await m.removeOtherDevices(); XCTAssertNotEqual(m.pairingKey, own); XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: g.path).filter { $0.hasPrefix("a-") || $0.hasPrefix("j-") }, []); await m.stopSync()
        }
    }
    func testOnlyATestCopyMayErase() { for id in ["dev.nexus.abc.mobile", "com.nexusdesk.mobile", "dev.nexus.test.abc.mobile", nil] { XCTAssertFalse(TestCopy.isOne(id), id ?? "none") }; XCTAssertTrue(TestCopy.isOne("dev.nexus.abc.test.mobile")) }

    // MARK: Restoring

    /// A backup of an account that is on the phone already does not make a second copy of it. One made without an account joins the open one.
    func testRestoringIntoTheRightAccount() async throws {
        try await withModel { m in
            m.testSources = [Rounds()]; let alice = SyncAccount(host: "demo.schoology.com", userId: "4242"); await m.connect(alice, session: UUID(), grades: true); let a = m.book.currentID!, made = try await m.exportBackup(password: nil), mine = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).nexusbackup"); try FileManager.default.copyItem(at: made, to: mine)       // copies go with an account that is removed
            XCTAssertTrue(m.add(PhoneAccount(kind: .local, name: "My school"))); do { try await m.restoreBackup(mine, password: nil); XCTFail("two of one account") } catch {}; XCTAssertNil(m.book.current?.school); XCTAssertNil(m.data.syncLink)
            m.change { $0.tasks = [TaskItem(title: "From before")] }; let nobody = try await m.exportBackup(password: nil), local = m.book.currentID!; m.use(a); await until(5, "open") { m.book.currentID == a }; try await m.restoreBackup(nobody, password: nil)
            XCTAssertEqual(m.data.syncLink?.account, alice); XCTAssertEqual(m.book.current?.school, alice); XCTAssertTrue(m.data.tasks.contains { $0.title == "From before" })
            await m.remove(a); m.use(local); try await m.restoreBackup(mine, password: nil); XCTAssertEqual(m.book.current?.school, alice); XCTAssertEqual(m.book.current?.kind, .school); XCTAssertEqual(m.data.syncLink?.account, alice)
        }
    }

    /// Schoology's own sign-in is a cookie with no date: it lives as long as the store that holds it. Each reading opens a page of its own and lets go of it.
    func testASessionOutlivesThePageThatMadeIt() async throws {
        let id = UUID()
        func cookies(_ s: SchoolSession) async -> [HTTPCookie] { await s.web.configuration.websiteDataStore.httpCookieStore.allCookies() }
        func open() async -> SchoolSession { let s = SchoolSession(site: SchoolSite(host: "example.schoology.com"), session: id); s.web.loadHTMLString("<p>x", baseURL: nil); try? await Task.sleep(for: .seconds(1)); return s }
        var s: SchoolSession? = await open()
        await s!.web.configuration.websiteDataStore.httpCookieStore.setCookie(HTTPCookie(properties: [.name: "SESSinvented", .value: "1", .domain: "example.schoology.com", .path: "/"])!)
        let before = await cookies(s!).map(\.name); XCTAssertEqual(before, ["SESSinvented"])
        s!.close(); s = nil; try await Task.sleep(for: .seconds(5))
        let next = await open(), after = await cookies(next).map(\.name)
        XCTAssertEqual(after, ["SESSinvented"], "the next page is signed in too")
    }

    /// Two people on one phone, then one signs out: only that one's session goes, the store is not kept in memory, and signing in again starts from nothing.
    func testSessionsStayApartAndEnd() async throws {
        let a = UUID(), b = UUID(), before = WebStores.count
        func cookie(_ v: String) -> HTTPCookie { HTTPCookie(properties: [.name: "SESSinvented", .value: v, .domain: "example.schoology.com", .path: "/"])! }
        func values(_ id: UUID) async -> [String] { await WebStores.open(id).httpCookieStore.allCookies().map(\.value) }
        for (id, v) in [(a, "alice"), (b, "bob")] { await WebStores.open(id).httpCookieStore.setCookie(cookie(v)) }
        XCTAssertTrue(WebStores.open(a) === WebStores.open(a)); XCTAssertEqual(WebStores.count, before + 2, "one for each account, however often it is opened")
        let one = await values(a), two = await values(b); XCTAssertEqual(one, ["alice"]); XCTAssertEqual(two, ["bob"])
        await SchoolSession.forget(a); XCTAssertEqual(WebStores.count, before + 1); // Emptied at once; WebKit takes the empty store away in its own time, on a busy Mac later than Nexus waits for it (2026-12-28).
        var left = await WKWebsiteDataStore.allDataStoreIdentifiers; let end = Date() + 20; while left.contains(a), Date() < end { try await Task.sleep(for: .milliseconds(300)); left = await WKWebsiteDataStore.allDataStoreIdentifiers }
        // Nexus's promise is not WebKit's hour (over 100 seconds on GitHub's Mac, 2026-12-29): the store is gone, or noted to be taken away at the next launch; and either way empty, below.
        XCTAssertTrue(!left.contains(a) || WebStores.leftovers.contains(a), "neither gone nor noted"); XCTAssertTrue(left.contains(b))
        let gone = await values(a), kept = await values(b); XCTAssertEqual(gone, []); XCTAssertEqual(kept, ["bob"]); await SchoolSession.forget(a); await SchoolSession.forget(b); XCTAssertEqual(WebStores.count, before)
    }
    /// Signing out while a page of the account is still open must not leave its cookies behind.
    func testSigningOutWithAPageStillOpen() async throws {
        let id = UUID(), page = SchoolSession(site: SchoolSite(host: "example.schoology.com"), session: id); page.web.loadHTMLString("<p>x", baseURL: nil); try await Task.sleep(for: .seconds(1))
        await WebStores.open(id).httpCookieStore.setCookie(HTTPCookie(properties: [.name: "SESSinvented", .value: "1", .domain: "example.schoology.com", .path: "/"])!)
        await SchoolSession.forget(id); let left = await WKWebsiteDataStore(forIdentifier: id).httpCookieStore.allCookies(); XCTAssertEqual(left, []); page.close()
    }
}
