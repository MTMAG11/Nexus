import XCTest
@testable import NexusCore

/// Notes on schoolwork, bookmarks, GPA setup and preferences between devices, and a deleted project that finds its tasks again.
@CoreActor final class KeptValuesTests: XCTestCase {
    nonisolated(unsafe) private let kit = DeviceExchangeTests.kit()
    override func tearDown() { kit.tearDown() }

    func testSharedVectors() async throws {
        struct Doc: Decodable { struct Name: Decodable { var of, name: String }; struct Value: Decodable { var value: WireValue, valid: Bool }; var names: [Name], values: [Value] }
        let file = URL(fileURLWithPath: here(#filePath)).deletingLastPathComponent().appendingPathComponent("../../../Contracts/keep-vectors.json").standardized
        let doc = try JSONDecoder().decode(Doc.self, from: Data(contentsOf: file)); XCTAssertGreaterThan(doc.values.count, 10)
        for n in doc.names { XCTAssertEqual(KeepSync.name(n.of), n.name, n.of) }
        for v in doc.values { XCTAssertEqual(KeepSync.isValid(v.value), v.valid, "\(v.value.key) \(v.value.field)") }
    }
    func testWhatIsKeptTravels() async throws {
        let a = try kit.device(), b = try kit.device(), t = DeviceExchangeTests.Memory(); let host = try XCTUnwrap(a.store.data.syncLink?.account.host)
        for d in [a, b] { try d.store.mutate { x in var c = Course(name: "Course", colorHex: "#123456"); c.schoologyIDs = ["1001"]; x.courses.append(c); var w = Assignment(title: "Lab"); w.schoologyID = "5551"; w.url = "https://\(host)/assignment/5551"; x.assignments.append(w) } }
        try a.store.mutate { d in
            d.assignments[d.assignments.count - 1].notes = "Ask about it"; let url = "https://\(host)/page/9"
            d.preferences.bookmarks = [Bookmark(id: url, title: "Guide", url: url, kind: "link", courseID: d.courses.last!.id, school: "1001", folder: nil, color: nil, path: ["Unit 1"], addedAt: Date())]
            d.preferences.gpa = [d.courses.last!.id.uuidString: GPACourse(level: "ap", credits: 0.5)]; d.preferences.showEstimates = true; d.preferences.courseSections = CourseSections(pinned: ["updates"])
            d.preferences.availability = WeeklyAvailability(days: [2: [.init(startMinute: 960, endMinute: 1080)]])
        }
        for d in [a, b, a] { try await kit.sync(d, t) }
        let d = b.store.data; XCTAssertEqual(d.assignments.last?.notes, "Ask about it"); XCTAssertEqual(d.preferences.bookmarks?.map(\.title), ["Guide"]); XCTAssertEqual(d.preferences.bookmarks?.first?.courseID, d.courses.last!.id); XCTAssertEqual(d.preferences.bookmarks?.first?.path, ["Unit 1"])
        XCTAssertEqual(d.preferences.gpa?[d.courses.last!.id.uuidString], GPACourse(level: "ap", credits: 0.5)); XCTAssertEqual(d.preferences.showEstimates, true); XCTAssertEqual(d.preferences.courseSections?.pinned, ["updates"]); XCTAssertEqual(d.preferences.availability?.days[2]?.first?.endMinute, 1080)
        try b.store.mutate { $0.preferences.bookmarks = nil; $0.assignments[$0.assignments.count - 1].notes = "" }; for d in [b, a] { try await kit.sync(d, t) }
        XCTAssertNil(a.store.data.preferences.bookmarks); XCTAssertEqual(a.store.data.assignments.last?.notes, "")
    }
    /// A course that is taken away here says nothing about its setup, and has it again when it is back.
    func testAnAbsentAssignmentKeepsItsNote() async throws {
        let a = try kit.device(), host = try XCTUnwrap(a.store.data.syncLink?.account.host); var w = Assignment(title: "Lab"); w.schoologyID = "5551"; w.url = "https://\(host)/assignment/5551"; w.notes = "Mine"
        try a.store.mutate { $0.assignments.append(w) }; try a.store.mutate { $0.assignments.removeAll() }; w.id = UUID(); w.notes = ""; try a.store.mutate { $0.assignments.append(w) }; XCTAssertEqual(a.store.data.assignments.last?.notes, "Mine")
    }
    func testAProjectPutBackFindsItsTasks() async throws {
        let a = try kit.device(), b = try kit.device(), t = DeviceExchangeTests.Memory()
        try a.store.mutate { d in let p = Project(name: "Fair"); d.projects.append(p); var k = TaskItem(title: "Poster"); k.projectID = p.id; d.tasks.append(k); var n = Note(title: "Ideas"); n.projectID = p.id; d.notes.append(n); var o = TaskItem(title: "Taken out"); o.projectID = p.id; d.tasks.append(o) }
        try a.store.mutate { $0.tasks[1].projectID = nil }; for d in [a, b] { try await kit.sync(d, t) }
        try a.store.mutate { d in let id = d.projects[0].id; d.projects.removeAll(); for i in d.tasks.indices where d.tasks[i].projectID == id { d.tasks[i].projectID = nil }; for i in d.notes.indices where d.notes[i].projectID == id { d.notes[i].projectID = nil } }
        for d in [a, b] { try await kit.sync(d, t) }; XCTAssertTrue(b.store.data.projects.isEmpty); XCTAssertTrue(b.store.data.tasks.allSatisfy { $0.projectID == nil })
        let gone = try XCTUnwrap(Deleted.list(b.store.data).first { $0.kind == .project }); try b.store.mutate { XCTAssertTrue(Deleted.restore(gone.id, in: &$0)) }; for d in [b, a] { try await kit.sync(d, t) }
        for d in [a, b] { let id = try XCTUnwrap(d.store.data.projects.first?.id); XCTAssertEqual(d.store.data.tasks.filter { $0.projectID == id }.map(\.title), ["Poster"]); XCTAssertEqual(d.store.data.notes.filter { $0.projectID == id }.map(\.title), ["Ideas"]) }
    }
}
