import XCTest
import WebKit
import NexusCore
@testable import NexusMobile

/// The web session and readings, against the invented school of lab/server.py and against schools that answer on command.
@MainActor final class SessionTests: XCTestCase {
    private func lab(_ path: String) async throws { let (_, r) = try await URLSession.shared.data(from: URL(string: SchoolSite.lab.absoluteString + path)!); XCTAssertEqual((r as? HTTPURLResponse)?.statusCode, 200) }
    private func until(_ s: Double = 15, _ why: String = "", _ ok: () async -> Bool) async { let end = Date().addingTimeInterval(s); while Date() < end { if await ok() { return }; try? await Task.sleep(for: .milliseconds(50)) }; XCTFail("never: \(why)") }
    override func setUp() async throws { try await lab("/lab/reset") }

    /// Signs in on the school's page, as a person would, by its own form.
    private func signedIn(_ who: String = "alice", _ id: UUID = UUID()) async throws -> (SchoolSession, UUID) {
        let s = SchoolSession(site: SchoolSite(host: SchoolSite.labHost), session: id); s.open("login"); await until(15, "the form") { (try? await s.web.evaluateJavaScript("!!document.querySelector('[name=user]')")) as? Bool == true }
        _ = try await s.web.evaluateJavaScript("document.querySelector('[name=user]').value = '\(who)'; document.forms[0].submit(); 0"); await until(15, "signed in") { s.user != nil }; return (s, id)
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

    /// A school that signs in by passing through other pages is waited for; one that asks for something is not.
    func testPassingPagesAreNotSignedOut() async throws {
        let (a, id) = try await signedIn(); a.close(); try await lab("/lab/set?sso=silent")
        // Remembered by the other site, forgotten by the school.
        let known = HTTPCookie(properties: [.name: "IDP", .value: "alice", .domain: "localhost", .path: "/", .expires: Date().addingTimeInterval(86400)])!; await WKWebsiteDataStore(forIdentifier: id).httpCookieStore.setCookie(known)
        try await lab("/lab/expire?alice"); let s = SchoolSession(site: SchoolSite(host: SchoolSite.labHost), session: id); try await s.arrive("home"); let who = try await s.run("who", wantsGrades: false); XCTAssertEqual(who["user"] as? String, "4242"); s.close()
        try await lab("/lab/set?sso=ask"); try await lab("/lab/expire?alice"); let t = SchoolSession(site: SchoolSite(host: SchoolSite.labHost), session: id), began = Date()
        do { try await t.arrive("home"); XCTFail("nobody chose") } catch { XCTAssertEqual(error as? SchoolProblem, .signedOut) }; XCTAssertLessThan(Date().timeIntervalSince(began), 12); t.close(); await SchoolSession.forget(id)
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
        let m = MobileModel(), was = m.book.currentID, had = Set(m.book.accounts.map(\.id)); m.startSample(.empty)
        var failure: Error?; do { try await body(m) } catch { failure = error }
        for a in m.book.accounts where !had.contains(a.id) { await m.remove(a.id) }; if let was { m.use(was) }; if let failure { throw failure }
    }
    private func recorded(_ m: MobileModel) -> GradeSnapshot? { GradeShare.read(in: m.home!.appendingPathComponent("Grades")) }

    /// Consent is asked of the student's present answer at every round, not of the one the reading began with.
    func testConsentTakenBackBetweenRounds() async throws {
        try await withModel { m in
            let s = Rounds(more: true); s.each = { if $0 == 2 { m.setGrades(false, erase: true) } }; m.testSources = [s]; await m.readSchoology()
            XCTAssertEqual(s.asked, [true, true, false, false]); XCTAssertNil(recorded(m)); XCTAssertTrue(m.data.assignments.allSatisfy { $0.school?.grade == nil })
            XCTAssertTrue(m.school.isUnfinished, "four rounds were not enough, and it says so"); XCTAssertTrue(m.wantsReading, "and goes on next time"); s.more = false; await m.readSchoology(); XCTAssertFalse(m.school.isUnfinished)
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
            m.testSources = [Rounds()]; let alice = SyncAccount(host: "demo.schoology.com", userId: "4242"), k = PairingKey(), c = SetupCode(account: alice, school: "Demo", key: k, folder: "Nexus")
            let no = await m.takeSetup(c); XCTAssertFalse(no, "the sample student is somebody else"); XCTAssertNil(m.pairingKey); XCTAssertNoThrow(try m.readSetup(c.text), "not used up by that")
            await m.connect(alice, session: UUID(), grades: false); let yes = await m.takeSetup(c); XCTAssertTrue(yes); XCTAssertEqual(m.pairingKey, k); XCTAssertEqual(m.folderToChoose, "Nexus"); XCTAssertFalse(m.sync.isOn)
            XCTAssertThrowsError(try m.readSetup(c.text)) { XCTAssertEqual($0 as? SetupCode.Problem, .used) }
            let f = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true); try FileManager.default.createDirectory(at: f, withIntermediateDirectories: true); XCTAssertTrue(m.startSync(folder: f, code: "")); XCTAssertEqual(m.pairingKey, k, "the Mac's key, not a new one"); XCTAssertNil(m.folderToChoose); await m.stopSync(); XCTAssertNil(m.folderToChoose)
        }
    }
    func testOnlyATestCopyMayErase() { for id in ["dev.nexus.abc.mobile", "com.nexusdesk.mobile", "dev.nexus.test.abc.mobile", nil] { XCTAssertFalse(TestCopy.isOne(id), id ?? "none") }; XCTAssertTrue(TestCopy.isOne("dev.nexus.abc.test.mobile")) }

    // MARK: Restoring

    /// A backup of an account that is on the phone already does not make a second copy of it. One made without an account joins the open one.
    func testRestoringIntoTheRightAccount() async throws {
        try await withModel { m in
            m.testSources = [Rounds()]; let alice = SyncAccount(host: "demo.schoology.com", userId: "4242"); await m.connect(alice, session: UUID(), grades: true); let a = m.book.currentID!, made = try m.exportBackup(password: nil), mine = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).nexusbackup"); try FileManager.default.copyItem(at: made, to: mine)       // copies go with an account that is removed
            XCTAssertTrue(m.add(PhoneAccount(kind: .local, name: "My school"))); do { try await m.restoreBackup(mine, password: nil); XCTFail("two of one account") } catch {}; XCTAssertNil(m.book.current?.school); XCTAssertNil(m.data.syncLink)
            m.change { $0.tasks = [TaskItem(title: "From before")] }; let nobody = try m.exportBackup(password: nil), local = m.book.currentID!; m.use(a); await until(5, "open") { m.book.currentID == a }; try await m.restoreBackup(nobody, password: nil)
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
}
