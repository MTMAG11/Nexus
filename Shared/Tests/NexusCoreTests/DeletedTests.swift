import XCTest
@testable import NexusCore

/// Nothing written is lost when two devices write apart, and what was deleted can be taken back.
@CoreActor final class DeletedTests: XCTestCase {
    nonisolated(unsafe) private let kit = DeviceExchangeTests.kit()
    override func tearDown() { kit.tearDown() }
    private func pair() async throws -> (DeviceExchangeTests.Device, DeviceExchangeTests.Device, DeviceExchangeTests.Memory) {
        let a = try kit.device(), b = try kit.device(), t = DeviceExchangeTests.Memory(); try a.store.mutate { d in var n = Note(title: "History"); n.body = "Start"; d.notes.append(n); d.projects.append(Project(name: "Fair")) }; try await kit.sync(a, t); try await kit.sync(b, t); XCTAssertEqual(b.store.data.notes.map(\.body), ["Start"]); return (a, b, t)
    }
    private func bodies(_ d: DeviceExchangeTests.Device) -> [String] { d.store.data.notes.map { "\($0.title): \($0.body)" }.sorted() }
    func testTwoTextsWrittenApartAreBothKept() async throws {
        let (a, b, t) = try await pair(); try a.store.mutate { $0.notes[0].body = "Start, and what A wrote on the bus" }; try await Task.sleep(for: .milliseconds(5)); try b.store.mutate { $0.notes[0].body = "Start, and what B wrote at home"; $0.projects[0].notes = "B's plan" }; try await Task.sleep(for: .milliseconds(5)); try a.store.mutate { $0.projects[0].notes = "A's plan" }
        for d in [a, b, a, b, a] { try await kit.sync(d, t) }; let want = ["Fair (other version): B's plan", "History (other version): Start, and what A wrote on the bus", "History: Start, and what B wrote at home"]; XCTAssertEqual(bodies(a), want); XCTAssertEqual(bodies(b), want); XCTAssertEqual(Set(a.store.data.notes.map { $0.id }), Set(b.store.data.notes.map { $0.id }))
        try a.store.mutate { $0.notes.removeAll { $0.title.contains("other version") } }; for d in [a, b, a, b] { try await kit.sync(d, t) }; XCTAssertEqual(bodies(a), ["History: Start, and what B wrote at home"]); XCTAssertEqual(bodies(b), bodies(a), "deleted once is enough")
    }
    /// A task renamed and written in on two devices, one of them without a connection: one title, and both texts.
    func testTaskNotesWrittenApartAreBothKept() async throws {
        let (a, b, t) = try await pair(); try a.store.mutate { $0.notes.removeAll(); $0.tasks.append(TaskItem(title: "Outline")) }; for d in [a, b, a] { try await kit.sync(d, t) }
        try b.store.mutate { $0.tasks[0].title = "Phone title"; $0.tasks[0].notes = "from phone" }; try await Task.sleep(for: .milliseconds(5)); try a.store.mutate { $0.tasks[0].title = "Mac title"; $0.tasks[0].notes = "from mac" }
        for d in [a, b, a, b] { try await kit.sync(d, t) }
        for d in [a, b] { XCTAssertEqual(d.store.data.tasks.map { "\($0.title): \($0.notes)" }, ["Mac title: from mac"]); XCTAssertEqual(bodies(d), ["Mac title (other version): from phone"]) }
        for i in 0..<3 { for d in [a, b] { try d.store.mutate { $0.tasks[0].notes = "turn \(i) \(d.home.lastPathComponent)" }; for x in [a, b, a] { try await kit.sync(x, t) } } }
        XCTAssertEqual(bodies(a).count, 1, "written in turn makes no copies"); XCTAssertEqual(bodies(a), bodies(b))
    }
    func testWritingInTurnMakesNoCopies() async throws {
        let (a, b, t) = try await pair(); for i in 0..<4 { for d in [a, b] { try d.store.mutate { $0.notes[0].body += " \(i)" }; try d.store.mutate { $0.notes[0].body += "." }; try await kit.sync(d, t); try await kit.sync(d.home == a.home ? b : a, t) } }; XCTAssertEqual(bodies(a), ["History: Start 0. 0. 1. 1. 2. 2. 3. 3."]); XCTAssertEqual(bodies(a), bodies(b))
    }
    func testDeletedOnOneDeviceTakenBackOnAnother() async throws {
        let (a, b, t) = try await pair(); try a.store.mutate { d in d.tasks.append(TaskItem(title: "Poster")); d.events.append(EventItem(title: "Club", start: Date(), end: Date())) }; try await kit.sync(a, t); try await kit.sync(b, t); try a.store.mutate { d in d.notes.removeAll(); d.projects.removeAll(); d.tasks[0].deletedAt = Date(); d.events[0].deletedAt = Date() }; try await kit.sync(a, t); try await kit.sync(b, t); XCTAssertTrue(b.store.data.notes.isEmpty)
        let l = Deleted.list(b.store.data); XCTAssertEqual(Set(l.map(\.title)), ["History", "Fair", "Poster", "Club"]); for x in l { try b.store.mutate { XCTAssertTrue(Deleted.restore(x.id, in: &$0), x.title) } }; XCTAssertTrue(Deleted.list(b.store.data).isEmpty); try await kit.sync(b, t); try await kit.sync(a, t)
        XCTAssertEqual(bodies(a), ["History: Start"]); XCTAssertEqual(a.store.data.projects.map(\.name), ["Fair"]); XCTAssertEqual(a.store.data.tasks.filter { $0.deletedAt == nil }.map(\.title), ["Poster"]); XCTAssertEqual(a.store.data.events.filter { $0.deletedAt == nil }.map(\.title), ["Club"]); XCTAssertTrue(Deleted.list(a.store.data, now: Date().addingTimeInterval(61 * 86_400)).isEmpty)
    }
}
