import XCTest
import NexusCore
@testable import NexusMobile

@MainActor final class PhoneUnitTests: XCTestCase {
    func testOnlySchoologyAddresses() {
        for bad in ["", "example.com", "http://school.schoology.com", "schoology.com.evil.com", "evilschoology.com", "javascript:alert(1)", "lab.schoology.com"] { XCTAssertNil(SchoolSite(typed: bad), bad) }
        XCTAssertEqual(SchoolSite(typed: " https://School.schoology.com/home ")?.host, "school.schoology.com"); XCTAssertEqual(SchoolSite(typed: "app.schoology.com")?.origin, "https://app.schoology.com")
        for u in ["http://a.schoology.com/x", "https://schoology.com.evil.com", "https://docs.google.com"] { XCTAssertFalse(SchoolSession.isSchool(URL(string: u)), u) }
        XCTAssertTrue(SchoolSession.isSchool(URL(string: "https://files.schoology.com/a.pdf")))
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
    /// The account must not change while an exchange may still be writing pictures into its folder.
    func testAccountStaysPutDuringAnExchange() {
        let m = MobileModel(), was = m.book.currentID; m.startSample(.empty); let first = m.book.currentID; m.startSample(.empty); let second = m.book.currentID
        XCTAssertNotEqual(first, second); m.sync.isRunning = true; m.use(first!); XCTAssertEqual(m.book.currentID, second); XCTAssertEqual(AppPaths.home?.lastPathComponent, second!.uuidString); XCTAssertFalse(m.add(PhoneAccount(kind: .local, name: "x")))
        m.sync.isRunning = false; m.use(first!); XCTAssertEqual(m.book.currentID, first); XCTAssertEqual(AppPaths.home?.lastPathComponent, first!.uuidString)
        let done = expectation(description: "removed"); Task { await m.remove(first!); await m.remove(second!); XCTAssertFalse(FileManager.default.fileExists(atPath: AccountBook.home(first!).path)); if let was { m.use(was) }; done.fulfill() }; wait(for: [done], timeout: 15)
    }
}
