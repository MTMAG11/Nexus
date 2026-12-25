import XCTest
import UserNotifications
import NexusCore
@testable import NexusMobile

/// A phone that is full, files that are damaged, an app that is ended and started again. Invented data; every account made here is removed again.
@MainActor final class StressTests: XCTestCase {
    private let center = UNUserNotificationCenter.current(), fm = FileManager.default
    private struct Says: SchoolSource { var it: SchoolReading; func read(wantsGrades: Bool) async throws -> SchoolReading { it } }
    private func withModel(_ body: (MobileModel) async throws -> Void) async throws {
        let m = MobileModel(), was = m.book.currentID, had = Set(m.book.accounts.map(\.id)); m.startSample(.busy)
        var failure: Error?; do { try await body(m) } catch { failure = error }
        let end = MobileModel(); for a in end.book.accounts where !had.contains(a.id) { await end.remove(a.id) }
        if let was { end.use(was) }; if let failure { throw failure }
    }
    private func reading(_ m: MobileModel, more: String? = nil) -> SchoolReading {
        var w = SampleData.payload(now: m.now); if let more { w.assignments[0].title = more }
        return SchoolReading(account: SampleData.account, work: w, grades: ["7101": .init(period: "", letter: "A", pct: 95)])
    }
    /// Nothing can be written into this folder meanwhile, as when there is no room left.
    private func full(_ u: URL, _ body: () async throws -> Void) async throws {
        try fm.setAttributes([.posixPermissions: 0o500], ofItemAtPath: u.path); defer { try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: u.path) }; try await body()
    }
    private func later(_ link: URL, _ id: String) async throws {
        let c = UNMutableNotificationContent(); c.title = "x"; c.categoryIdentifier = "work"; c.userInfo = ["link": link.absoluteString]
        try await center.add(UNNotificationRequest(identifier: id, content: c, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 3600, repeats: false)))
    }
    private func waiting() async -> Set<String> { Set(await center.pendingNotificationRequests().map(\.identifier)) }

    /// Starting the app again took away what the student had asked for in an hour, and the end of a running timer (found 2026-12-25).
    func testWhatWasAskedForLaterOutlivesTheApp() async throws {
        guard (try? await center.requestAuthorization(options: [.alert, .provisional])) == true else { throw XCTSkip("this simulator was told never to notify") }
        try await Task.sleep(for: .seconds(1))                     // what the test before this one still had planned
        try await withModel { m in
            m.change { $0.preferences.notificationsEnabled = true }; let open = try XCTUnwrap(m.data.assignments.first { a in m.entry(.assignment(a.id))?.isDone == false }), id = "later-" + open.id.uuidString
            try await later(DeepLink.assignment(open.id).url, id); m.startFocus(nil, minutes: 50); try await Task.sleep(for: .milliseconds(300))
            let before = await waiting(), again = MobileModel(); await again.reminders.planNow(again)
            var now = await waiting(); XCTAssertTrue(now.contains(id), "asked for in an hour: \(now), wanted: \(NotificationPlanner.isWanted(.assignment(open.id), in: again.data)), before: \(before.contains(id))"); XCTAssertTrue(now.contains(FocusAlert.id), "the timer still says when it is over"); XCTAssertNotNil(again.focus)
            // Done meanwhile: nothing to be reminded of. Another account: none of this one's.
            again.setDone(.assignment(open.id), true); await again.reminders.planNow(again); now = await waiting(); XCTAssertFalse(now.contains(id)); XCTAssertTrue(now.contains(FocusAlert.id))
            let first = again.book.currentID!; again.undo(); try await later(DeepLink.assignment(open.id).url, id); again.startSample(.empty); again.change { $0.preferences.notificationsEnabled = true }; await again.reminders.planNow(again); now = await waiting()
            XCTAssertTrue(now.isEmpty, "\(now)"); XCTAssertNil(again.focus)
            // A button of the first account's that was touched too late says nothing here.
            // So does a reminder of the first account's that is answered too late, or one that iOS still had.
            let left = UNMutableNotificationContent(); left.title = "x"; left.categoryIdentifier = "work"; left.userInfo = ["link": DeepLink.assignment(open.id).url.absoluteString, Reminders.owner: first.uuidString]
            await again.reminders.answered("later", UNNotificationRequest(identifier: "due", content: left, trigger: nil)); now = await waiting(); XCTAssertTrue(now.isEmpty, "not an hour later either: \(now)")
            let calendar = left.mutableCopy() as! UNMutableNotificationContent; calendar.userInfo["link"] = DeepLink.today.url.absoluteString; calendar.categoryIdentifier = "other"
            try await center.add(UNNotificationRequest(identifier: "later-class", content: calendar, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 3600, repeats: false))); await again.reminders.planNow(again); now = await waiting(); XCTAssertTrue(now.isEmpty, "\(now)")
            await again.reminders.answered("done", UNNotificationRequest(identifier: "due", content: left, trigger: nil))
            await again.obey(.done("assignment/\(open.id)")); again.use(first); XCTAssertEqual(again.entry(.assignment(open.id))?.isDone, false)
            now = await waiting(); XCTAssertTrue(now.contains(FocusAlert.id), "back in the account whose timer runs"); XCTAssertNotNil(again.focus); again.stopFocus()
            await again.reminders.answered("later", UNNotificationRequest(identifier: "due", content: left, trigger: nil)); now = await waiting(); XCTAssertTrue(now.contains("later-due"), "in its own account it does: \(now)"); center.removeAllPendingNotificationRequests()
        }
    }
    /// What says or changes something of the student's asks for an unlocked phone.
    func testNothingIsToldByALockedPhone() {
        XCTAssertEqual(NextClassIntent.authenticationPolicy, .requiresAuthentication); XCTAssertEqual(WhatsDueIntent.authenticationPolicy, .requiresAuthentication); XCTAssertEqual(TickWork.authenticationPolicy, .requiresAuthentication)
    }
    /// No room for a new account: what was open stays open, and nothing of the new one is left lying.
    func testNoRoomForAnotherAccount() async throws {
        try await withModel { m in
            let was = m.book, data = m.data, homes = try fm.contentsOfDirectory(atPath: AccountBook.root.appendingPathComponent("Accounts").path).count
            try await full(AccountBook.root) {
                XCTAssertFalse(m.add(PhoneAccount(kind: .local, name: "x"))); XCTAssertNil(m.problem, "nobody is locked out of what is here"); XCTAssertNotNil(m.notice)
                XCTAssertEqual(m.book.currentID, was.currentID); XCTAssertEqual(m.book.accounts, was.accounts); XCTAssertEqual(m.data, data); XCTAssertEqual(AppPaths.home, m.home)
                if let other = was.accounts.first(where: { $0.id != was.currentID }) { m.use(other.id); XCTAssertEqual(m.book.currentID, was.currentID); XCTAssertEqual(m.data, data) }
            }
            XCTAssertEqual(try fm.contentsOfDirectory(atPath: AccountBook.root.appendingPathComponent("Accounts").path).count, homes)
            XCTAssertTrue(m.change { $0.tasks.append(TaskItem(title: "Still works")) }); XCTAssertTrue(MobileModel().data.tasks.contains { $0.title == "Still works" })
        }
    }
    /// The work could be saved and the grades could not: the work shows, the failure is said, the next reading makes it good.
    func testNoRoomForTheGrades() async throws {
        try await withModel { m in
            m.setGrades(false, erase: true); m.setGrades(true); let grades = m.home!.appendingPathComponent("Grades"); try fm.createDirectory(at: grades, withIntermediateDirectories: true)
            m.testSources = [Says(it: reading(m, more: "A new name"))]; let old = try GradeHistory.read(in: grades)
            try await full(grades) { await m.readSchoology() }
            XCTAssertNotNil(m.school.problem); XCTAssertTrue(m.data.assignments.contains { $0.title == "A new name" }, "what was saved is shown"); XCTAssertEqual(m.data, m.store?.data); XCTAssertEqual(try GradeHistory.read(in: grades), old)
            await m.readSchoology(); XCTAssertNil(m.school.problem); XCTAssertEqual(m.grades["7101"]?.pct, 95); XCTAssertEqual(try GradeHistory.read(in: grades).filter { $0.course == "7101" }.count, 1)
        }
    }
    /// Saved data that cannot be opened is said, and stays byte for byte as it is.
    func testDamagedFilesAreLeftAlone() async throws {
        try await withModel { m in
            let id = m.book.currentID!, home = AccountBook.home(id), db = home.appendingPathComponent("nexus.sqlite"), book = AccountBook.root.appendingPathComponent("accounts.json")
            m.startSample(.empty); let elsewhere = m.book.currentID!
            for f in [db, book] {
                let good = try Data(contentsOf: f), bad = Data("not what it was".utf8) + good.prefix(4000).reversed(); try bad.write(to: f)
                if f == db { m.use(id); XCTAssertEqual(m.book.currentID, elsewhere, "the open one stays"); XCTAssertNotNil(m.notice); XCTAssertNil(m.problem) }
                else { let n = MobileModel(); XCTAssertNotNil(n.problem); XCTAssertNil(n.store); XCTAssertFalse(n.change { $0.tasks = [] }); n.tick(); await n.syncDevices(); await n.readSchoology() }
                XCTAssertEqual(try Data(contentsOf: f), bad, "\(f.lastPathComponent) was not written over"); try good.write(to: f)
            }
            m.use(id); XCTAssertEqual(m.book.currentID, id); XCTAssertFalse(m.data.assignments.isEmpty)
        }
    }
    /// To and fro between two people while each is being read and their buttons are pressed: each keeps exactly their own.
    func testSwitchingManyTimes() async throws {
        try await withModel { m in
            let a = m.book.currentID!; m.change { $0.tasks.append(TaskItem(title: "only a")) }; m.startSample(.empty); let b = m.book.currentID!; m.change { $0.tasks.append(TaskItem(title: "only b")) }
            for i in 0..<40 {
                let mine = i % 2 == 0 ? a : b; m.use(mine); XCTAssertEqual(m.book.currentID, mine); m.testSources = [Says(it: reading(m))]
                let r = Task { await m.readSchoology() }; if i % 3 == 0 { m.use(mine == a ? b : a) }; if i % 5 == 0 { m.setGrades(i % 10 == 0) }
                m.change { $0.tasks.append(TaskItem(title: m.book.currentID == a ? "a \(i)" : "b \(i)")) }; await r.value
            }
            for (id, n, other) in [(a, "a", "b"), (b, "b", "a")] { m.use(id); XCTAssertTrue(m.data.tasks.contains { $0.title == "only " + n }); XCTAssertFalse(m.data.tasks.contains { $0.title.hasPrefix(other + " ") || $0.title == "only " + other }); let s = m.data.assignments.compactMap(\.schoologyID); XCTAssertEqual(s.count, Set(s).count, "nothing twice") }
        }
    }
    /// A backup is cut off, spoiled in the middle, or put back again and again.
    func testBackupsThatAreCutOffOrRepeated() async throws {
        try await withModel { m in
            m.testSources = [Says(it: reading(m))]; await m.readSchoology(); let file = try await m.exportBackup(password: nil), good = try Data(contentsOf: file), was = m.data, grades = m.home!.appendingPathComponent("Grades"), history = try GradeHistory.read(in: grades)
            for cut in [0, 1, good.count / 3, good.count / 2, good.count - 1] { let f = try AccountBook.newCopy(named: "cut.nexusbackup"); try good.prefix(cut).write(to: f); do { try await m.restoreBackup(f, password: nil); XCTFail("taken at \(cut)") } catch {}; XCTAssertEqual(m.data, was); XCTAssertEqual(try GradeHistory.read(in: grades), history) }
            for _ in 0..<3 { m.change { $0.tasks.append(TaskItem(title: "since")) }; try await m.restoreBackup(file, password: nil); XCTAssertEqual(m.data.assignments, was.assignments); XCTAssertEqual(m.data.tasks, was.tasks); XCTAssertEqual(try GradeHistory.read(in: grades), history) }
            // No room for the copy that is kept first: nothing is touched.
            m.change { $0.tasks.append(TaskItem(title: "since")) }; let now = m.data
            try await full(m.home!) { do { try await m.restoreBackup(file, password: nil); XCTFail("restored without a copy") } catch {} }
            XCTAssertEqual(m.data, now); XCTAssertEqual(try GradeHistory.read(in: grades), history); try await m.restoreBackup(file, password: nil); XCTAssertEqual(m.data.tasks, was.tasks)
        }
    }
}
