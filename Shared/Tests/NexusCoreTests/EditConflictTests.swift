import XCTest
@testable import NexusCore

/// Two devices of one person change the same thing before they have heard of each other, or one deletes what the other is editing.
/// What was typed is never lost, nothing comes back that nobody asked for, and nothing appears twice.
final class EditConflictTests: XCTestCase {
    private let account = SyncAccount(host: "a.schoology.com", userId: "101"), due = Date(timeIntervalSince1970: 1_800_000_000)
    private var folder: URL!
    override func setUp() { folder = FileManager.default.temporaryDirectory.appendingPathComponent("conflict-\(UUID().uuidString)") }
    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    private func pair(_ fill: (inout AppData) -> Void) throws -> (Store, Store) {
        let a = try Store(url: folder.appendingPathComponent("a/nexus.sqlite")), b = try Store(url: folder.appendingPathComponent("b/nexus.sqlite"))
        for s in [a, b] { try s.mutate { $0.preferences.schoolTimeZone = "America/Los_Angeles"; $0.syncLink = SyncLink(account: self.account, now: Date()) } }
        try a.mutate(fill); try tell(a, b); return (a, b)
    }
    private func tell(_ from: Store, _ to: Store) throws {
        let values = from.data.sharedValues.map { WireValue(key: $0.key, field: $0.field, value: $0.value, at: $0.at) }
        try to.mutate { _ = SharedSync.receive(SyncBatch(account: self.account, replica: from.replica, link: false, values: values), in: &$0, replica: to.replica, now: Date()) }
    }
    private func settle(_ a: Store, _ b: Store) throws { for _ in 0..<2 { try tell(a, b); try tell(b, a) } }
    private func club(_ d: inout AppData) {
        var e = EventItem(title: "Club", start: Date(), end: Date()); e.recurrence = RecurrenceRule(frequency: .weekly)
        e.wall = EventWall(start: WallTime("2027-03-01T16:00")!, end: WallTime("2027-03-01T17:00")!); EventClock.derive(&e, zone: EventClock.zone(d)); d.events = [e]
    }
    private func shown(_ s: Store) -> [String] {
        s.data.events.filter { $0.deletedAt == nil }.map { "\($0.title) \($0.wall!.start) \($0.recurrence == nil ? "once" : "weekly") \($0.location) -\(($0.wall!.skipped ?? []).map(\.day.description).sorted().joined(separator: ","))" }.sorted()
    }

    // MARK: deleted on the other device
    func testATaskEditedHereAndDeletedThereStays() throws {
        let (a, b) = try pair { $0.tasks = [TaskItem(title: "Read", dueDate: self.due, hasTime: true)] }
        let opened = b.data.tasks[0]; try a.mutate { $0.tasks[0].deletedAt = Date() }; try tell(a, b); XCTAssertNotNil(b.data.tasks[0].deletedAt)
        try b.mutate { TaskActions.saveEdit(opened, base: opened, in: &$0) }; XCTAssertNotNil(b.data.tasks[0].deletedAt, "nothing was changed, so nothing comes back")
        var mine = opened; mine.notes = "Pages 4 to 9"; try b.mutate { TaskActions.saveEdit(mine, base: opened, in: &$0) }
        try settle(a, b)
        for s in [a, b] { XCTAssertEqual(s.data.tasks.count, 1); XCTAssertNil(s.data.tasks[0].deletedAt); XCTAssertEqual(s.data.tasks[0].notes, "Pages 4 to 9"); XCTAssertEqual(s.data.tasks[0].title, "Read") }
    }
    func testANoteAProjectAndASessionEditedHereAndDeletedThere() throws {
        let (a, b) = try pair { d in d.notes = [Note(title: "Plan")]; d.projects = [Project(name: "Bridge")]; d.workSessions = [WorkSession(start: self.due, end: self.due.addingTimeInterval(3600))] }
        let note = b.data.notes[0], project = b.data.projects[0], session = b.data.workSessions[0]
        try a.mutate { $0.notes = []; $0.projects = []; $0.workSessions[0].deletedAt = Date() }; try tell(a, b)
        XCTAssertTrue(b.data.notes.isEmpty && b.data.projects.isEmpty); XCTAssertNotNil(b.data.workSessions[0].deletedAt)
        try b.mutate { Note.saveEdit(note, base: note, in: &$0); Project.saveEdit(project, base: project, in: &$0); WorkSession.saveEdit(session, base: session, in: &$0) }
        XCTAssertTrue(b.data.notes.isEmpty && b.data.projects.isEmpty, "opened and closed: not brought back"); XCTAssertNotNil(b.data.workSessions[0].deletedAt)
        var n = note, p = project, s = session; n.body = "Glue"; p.name = "The bridge"; s.title = "Essay"
        try b.mutate { Note.saveEdit(n, base: note, in: &$0); Project.saveEdit(p, base: project, in: &$0); WorkSession.saveEdit(s, base: session, in: &$0) }
        try settle(a, b)
        for x in [a, b] {
            XCTAssertEqual(x.data.notes.map(\.body), ["Glue"]); XCTAssertEqual(x.data.projects.map(\.name), ["The bridge"])
            XCTAssertEqual(x.data.workSessions.filter { $0.deletedAt == nil }.map(\.title), ["Essay"])
        }
        // A new one is still simply added.
        var d = AppData(); Note.saveEdit(note, base: note, isNew: true, in: &d); Project.saveEdit(project, base: project, isNew: true, in: &d); WorkSession.saveEdit(session, base: session, isNew: true, in: &d)
        XCTAssertEqual(d.notes.count + d.projects.count + d.workSessions.count, 3)
    }
    func testAnEventEditedHereAndDeletedThereStays() throws {
        let (a, b) = try pair { d in var e = EventItem(title: "Match", start: self.due, end: self.due.addingTimeInterval(3600)); EventClock.settle(&e, was: e, zone: EventClock.zone(d)); d.events = [e] }
        let id = b.data.events[0].id; try a.mutate { EventSeries.delete(id, occurrence: nil, scope: .all, in: &$0) }; try tell(a, b)
        try b.mutate { EventSeries.change(id, occurrence: nil, scope: .all, in: &$0) { _ in } }; XCTAssertNotNil(b.data.events[0].deletedAt)
        try b.mutate { EventSeries.change(id, occurrence: nil, scope: .all, in: &$0) { $0.location = "North field" } }
        try settle(a, b)
        for s in [a, b] { XCTAssertEqual(s.data.events.count, 1); XCTAssertNil(s.data.events[0].deletedAt); XCTAssertEqual(s.data.events[0].location, "North field") }
    }

    // MARK: repeating events
    func testOneRepeatChangedOnBothIsOneEvent() throws {
        let (a, b) = try pair { self.club(&$0) }; let id = a.data.events[0].id, at = WallTime("2027-03-15T16:00")!
        try a.mutate { EventSeries.change(id, occurrence: at, scope: .this, in: &$0) { $0.title = "Club final" } }
        try b.mutate { EventSeries.change(id, occurrence: at, scope: .this, in: &$0) { $0.location = "Gym" } }
        try settle(a, b)
        for s in [a, b] { XCTAssertEqual(shown(s), ["Club 2027-03-01T16:00 weekly  -2027-03-15", "Club final 2027-03-15T16:00 once Gym -"]) }
    }
    func testOneRepeatWhoseOtherEditArrivedWhileTheEditorWasOpen() throws {
        let (a, b) = try pair { self.club(&$0) }; let id = a.data.events[0].id, at = WallTime("2027-03-15T16:00")!
        try a.mutate { EventSeries.change(id, occurrence: at, scope: .this, in: &$0) { $0.title = "Club final" } }; try tell(a, b)
        try b.mutate { EventSeries.change(id, occurrence: at, scope: .this, in: &$0) { $0.location = "Gym" } }
        try settle(a, b)
        for s in [a, b] { XCTAssertEqual(shown(s), ["Club 2027-03-01T16:00 weekly  -2027-03-15", "Club final 2027-03-15T16:00 once Gym -"]) }
    }
    func testThisAndFollowingOnBothIsOneSeries() throws {
        let (a, b) = try pair { self.club(&$0) }; let id = a.data.events[0].id, at = WallTime("2027-03-15T16:00")!
        try a.mutate { EventSeries.change(id, occurrence: at, scope: .following, in: &$0) { $0.title = "Chess" } }
        try b.mutate { EventSeries.change(id, occurrence: at, scope: .following, in: &$0) { $0.location = "Gym" } }
        try settle(a, b)
        for s in [a, b] { XCTAssertEqual(shown(s), ["Chess 2027-03-15T16:00 weekly Gym -", "Club 2027-03-01T16:00 weekly  -"]) }
    }
    func testOneRepeatKeepsTheTimeTheSeriesGotMeanwhile() throws {
        let (a, b) = try pair { self.club(&$0) }; let id = a.data.events[0].id
        try a.mutate { EventSeries.move(id, occurrence: nil, days: 0, minutes: 30, scope: .all, in: &$0) }; try tell(a, b)
        try b.mutate { EventSeries.change(id, occurrence: WallTime("2027-03-15T16:00")!, scope: .this, in: &$0) { $0.title = "Club final" } }
        XCTAssertEqual(shown(b), ["Club 2027-03-01T16:30 weekly  -2027-03-15", "Club final 2027-03-15T16:30 once  -"])
    }
    func testOneRepeatOfASeriesDeletedThereStaysAlone() throws {
        let (a, b) = try pair { self.club(&$0) }; let id = a.data.events[0].id
        try a.mutate { EventSeries.delete(id, occurrence: nil, scope: .all, in: &$0) }; try tell(a, b)
        try b.mutate { EventSeries.change(id, occurrence: WallTime("2027-03-15T16:00")!, scope: .this, in: &$0) { $0.title = "Club final" } }
        try settle(a, b); for s in [a, b] { XCTAssertEqual(shown(s), ["Club final 2027-03-15T16:00 once  -"]) }
    }
    /// A series moved by a week has another repeat on the day of one that was taken out: they are two, and stay two.
    func testAnotherRepeatOnTheSameDayIsNotTheSame() throws {
        var d = AppData(); d.preferences.schoolTimeZone = "America/Los_Angeles"; club(&d); let id = d.events[0].id, at = WallTime("2027-03-15T16:00")!
        let one = EventSeries.change(id, occurrence: at, scope: .this, in: &d) { $0.title = "First" }
        EventSeries.move(id, occurrence: nil, days: 7, minutes: 0, scope: .all, in: &d)
        let two = EventSeries.change(id, occurrence: at, scope: .this, in: &d) { $0.title = "Second" }
        XCTAssertNotEqual(one, two); XCTAssertEqual(d.events.map(\.title).sorted(), ["Club", "First", "Second"])
    }
    /// The series was cut in two on the other device while this one's editor was open on a repeat of the later part.
    func testOneRepeatOfASeriesCutThere() throws {
        let (a, b) = try pair { self.club(&$0) }; let id = a.data.events[0].id
        try a.mutate { EventSeries.change(id, occurrence: WallTime("2027-03-15T16:00")!, scope: .following, in: &$0) { $0.title = "Chess" } }; try tell(a, b)
        try b.mutate { EventSeries.change(id, occurrence: WallTime("2027-03-22T16:00")!, scope: .this, in: &$0) { $0.location = "Gym" } }
        try settle(a, b)
        for s in [a, b] { XCTAssertEqual(shown(s), ["Chess 2027-03-15T16:00 weekly  -2027-03-22", "Chess 2027-03-22T16:00 once Gym -", "Club 2027-03-01T16:00 weekly  -"]) }
    }
    func testNamesAreTheExtensionsToo() throws {
        let url = URL(fileURLWithPath: here(#filePath)).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Contracts/event-edit-vectors.json")
        let names = (try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any])["names"] as! [[String: String]]
        XCTAssertGreaterThanOrEqual(names.count, 4)
        for n in names { XCTAssertEqual(EventSeries.name(n["kind"]!, of: UUID(uuidString: n["series"]!)!, on: LocalDate(n["day"]!)!).uuidString.lowercased(), n["id"]!) }
    }
}
