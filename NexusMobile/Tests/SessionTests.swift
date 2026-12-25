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
        let m = MobileModel(), was = m.book.currentID, had = Set(m.book.accounts.map(\.id)); m.startSample(.empty)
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
        await SchoolSession.forget(a); XCTAssertEqual(WebStores.count, before + 1); let left = await WKWebsiteDataStore.allDataStoreIdentifiers; XCTAssertFalse(left.contains(a)); XCTAssertTrue(left.contains(b))
        let gone = await values(a), kept = await values(b); XCTAssertEqual(gone, []); XCTAssertEqual(kept, ["bob"]); await SchoolSession.forget(a); await SchoolSession.forget(b); XCTAssertEqual(WebStores.count, before)
    }
    /// Signing out while a page of the account is still open must not leave its cookies behind.
    func testSigningOutWithAPageStillOpen() async throws {
        let id = UUID(), page = SchoolSession(site: SchoolSite(host: "example.schoology.com"), session: id); page.web.loadHTMLString("<p>x", baseURL: nil); try await Task.sleep(for: .seconds(1))
        await WebStores.open(id).httpCookieStore.setCookie(HTTPCookie(properties: [.name: "SESSinvented", .value: "1", .domain: "example.schoology.com", .path: "/"])!)
        await SchoolSession.forget(id); let left = await WKWebsiteDataStore(forIdentifier: id).httpCookieStore.allCookies(); XCTAssertEqual(left, []); page.close()
    }
}
