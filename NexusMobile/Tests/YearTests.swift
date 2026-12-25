import XCTest
import NexusCore
@testable import NexusMobile

/// A whole school year stays quick: 1,500 assignments and 500 tasks, invented.
@MainActor final class YearTests: XCTestCase {
    func testAYearOfWork() async throws {
        let m = MobileModel(), was = m.book.currentID, had = Set(m.book.accounts.map(\.id)); m.startSample(.busy)
        var said: [String] = []
        @discardableResult func time(_ name: String, within limit: Double, _ body: () -> Void) -> Double {
            let t = ContinuousClock.now; body(); let d = t.duration(to: .now), ms = Double(d.components.attoseconds) / 1e15 + Double(d.components.seconds) * 1000
            said.append("\(name) \(Int(ms)) ms"); XCTAssertLessThan(ms, limit, name); return ms
        }
        let one = try XCTUnwrap(m.data.assignments.first), courses = m.data.courses.map(\.id), start = m.now.addingTimeInterval(-200 * 86_400)
        time("adding it all", within: 6000) {
            m.change { d in
                for i in 0..<1500 { var a = one; a.id = UUID(); a.schoologyID = "year-\(i)"; a.title = "Work \(i)"; a.courseID = courses[i % courses.count]; a.dueDate = start.addingTimeInterval(Double(i) * 0.2 * 86_400); d.assignments.append(a) }
                for i in 0..<500 { var t = TaskItem(title: "Task \(i)"); t.dueDate = start.addingTimeInterval(Double(i) * 0.6 * 86_400); d.tasks.append(t) }
            }
        }
        XCTAssertGreaterThan(m.data.assignments.count, 1500)
        time("reading it again", within: 1500) { m.reload() }
        let id = try XCTUnwrap(m.data.tasks.last?.id)
        time("marking one done", within: 700) { m.setDone(.task(id), true) }
        time("undo", within: 700) { m.undo() }
        time("opening the app", within: 2500) { _ = MobileModel() }
        print("YEAR: " + said.joined(separator: ", "))
        for a in m.book.accounts where !had.contains(a.id) { await m.remove(a.id) }
        if let was { m.use(was) }
    }
}
