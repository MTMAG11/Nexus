import XCTest
@testable import NexusCore

/// Several years of school in one account. Every step here happens while a student waits, so each has a limit; the limits are wide, for a debug build on a
/// busy Mac, and are there to notice work that grows with the square of what there is. `scripts/perf-core.sh` prints the times of an optimised build.
final class LargeAccountTests: XCTestCase {
    static func large(now: Date) -> AppData {
        var d = AppData(); d.courses = (0..<24).map { Course(name: "Course \($0)", colorHex: "#336699") }
        d.assignments = (0..<6000).map { i in
            var a = Assignment(title: "Invented task \(i)", dueDate: now.addingTimeInterval(Double(i % 900 - 800) * 86_400), hasTime: i % 3 == 0); a.courseID = d.courses[i % 24].id; a.notes = "Read the pages and answer the questions."
            if i % 900 < 780 { a.completedAt = now.addingTimeInterval(Double(i % 900 - 800) * 86_400) }; return a
        }
        d.tasks = (0..<1500).map { i in var t = TaskItem(title: "To-do \(i)"); t.dueDate = now.addingTimeInterval(Double(i % 300 - 250) * 86_400); if i % 300 < 240 { t.completedAt = now }; return t }
        return d
    }
    private var home = FileManager.default.temporaryDirectory.appendingPathComponent("large-" + UUID().uuidString, isDirectory: true)
    override func setUpWithError() throws { try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true) }
    override func tearDown() { try? FileManager.default.removeItem(at: home) }
    @discardableResult private func timed<T>(_ name: String, within limit: Double, _ work: () throws -> T) rethrows -> T {
        let t = Date(), r = try work(), s = Date().timeIntervalSince(t)
        print(String(format: "LARGE %@: %.0f ms", name.padding(toLength: 34, withPad: " ", startingAt: 0), s * 1000)); XCTAssertLessThan(s, limit, name); return r
    }

    func testAVeryLargeAccountStaysQuick() throws {
        let now = Date(timeIntervalSince1970: 1_797_350_400), file = home.appendingPathComponent("n.sqlite"); var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let store = try Store(url: file), d = Self.large(now: now)
        try timed("first save of everything", within: 30) { try store.mutate { $0 = d } }
        let id = store.data.assignments[3000].id
        try timed("one edit", within: 3) { try store.mutate { x in let i = x.assignments.firstIndex { $0.id == id }!; x.assignments[i].notes = "changed" } }
        let again = try timed("opening", within: 10) { try Store(url: file) }
        XCTAssertEqual(again.data.assignments.count, 6000); XCTAssertEqual(again.data.tasks.count, 1500); XCTAssertEqual(again.data.assignments.first { $0.id == id }?.notes, "changed")
        let data = again.data
        XCTAssertFalse(timed("list of work", within: 3) { WorkList.items(data, now: now, calendar: cal) }.isEmpty)
        _ = timed("filed work", within: 3) { WorkList.filed(data, now: now, calendar: cal) }
        _ = timed("today", within: 3) { DaySnapshot.make(data, now: now, calendar: cal) }
        _ = timed("widgets", within: 3) { Glance.make(data, now: now, calendar: cal, look: nil) }
        _ = timed("reminders", within: 3) { NotificationPlanner.plan(data, external: []) }
        _ = timed("a month of the calendar", within: 3) { Agenda.items(data, external: [], from: now, to: now.addingTimeInterval(31 * 86_400), calendar: cal) }
    }
}
