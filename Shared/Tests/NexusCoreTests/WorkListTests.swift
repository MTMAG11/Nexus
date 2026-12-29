import XCTest
@testable import NexusCore

final class WorkListTests: XCTestCase {
    private let zone = TimeZone(identifier: "America/Los_Angeles")!
    private var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = zone; return c }
    private let day = LocalDate(year: 2026, month: 12, day: 16)
    private var now: Date { day.instant(minute: 10 * 60, in: zone) }

    private func data() -> AppData {
        var d = AppData(); d.courses = [Course(name: "Biology 2", colorHex: "#3E8EDE")]; d.courses[0].nickname = "Bio"
        func work(_ t: String, _ days: Int, _ minute: Int) -> Assignment { var a = Assignment(title: t, dueDate: day.adding(days: days).instant(minute: minute, in: zone), hasTime: true); a.courseID = d.courses[0].id; return a }
        var graded = work("Graded", -1, 600); graded.school = SchoologyInfo(); graded.school?.grade = "9/10"
        d.assignments = [work("Lab", 0, 1439), work("Late", -2, 600), graded, work("Far", 30, 600)]
        var starred = TaskItem(title: "Star", dueDate: nil); starred.priorityDay = now
        var done = TaskItem(title: "Done"); done.completedAt = now
        d.tasks = [starred, done, TaskItem(title: "Paper", dueDate: DueDate.dateOnly(day)), TaskItem(title: "Someday")]
        return d
    }
    private func names(_ g: [WorkSection]) -> [String: [String]] { Dictionary(uniqueKeysWithValues: g.map { ($0.kind.rawValue, $0.items.map(\.title)) }) }

    func testEachThingIsInOneGroup() {
        let items = WorkList.items(data(), now: now, calendar: calendar)
        XCTAssertEqual(names(WorkList.groups(items, now: now, calendar: calendar)),
                       ["Prioritized": ["Star"], "Overdue": ["Late"], "Today": ["Lab", "Paper"], "Later": ["Far"], "No date": ["Someday"], "Handed in": ["Graded"]])
        XCTAssertEqual(names(WorkList.groups(items, filter: .done, now: now, calendar: calendar)), ["Done": ["Done"]])
        XCTAssertEqual(names(WorkList.groups(items, filter: .tasks, now: now, calendar: calendar))["Today"], ["Paper"])
    }
    /// A star stays until it is taken off, and work that is done or handed in is not in the section.
    func testAStarLastsAndLeavesTheSectionWhenTheWorkIsDone() {
        var d = AppData(); let set = LocalDate(year: 2027, month: 1, day: 5).instant(minute: 720, in: zone), later = LocalDate(year: 2027, month: 1, day: 20).instant(minute: 600, in: zone)
        func work(_ t: String) -> Assignment { var a = Assignment(title: t, dueDate: LocalDate(year: 2027, month: 1, day: 18).instant(minute: 600, in: zone), hasTime: true); a.priorityDay = set; return a }
        var handed = work("Handed"); handed.school = SchoologyInfo(); handed.school?.grade = "9/10"
        var done = work("Done"); done.completedAt = later
        var old = work("Old"); old.priorityDay = LocalDate(year: 2026, month: 12, day: 1).instant(minute: 720, in: zone)
        d.assignments = [work("Lab"), handed, done, old]
        let g = names(WorkList.groups(WorkList.items(d, now: later, calendar: calendar), now: later, calendar: calendar))
        XCTAssertEqual(g["Prioritized"], ["Lab"]); XCTAssertEqual(g["Handed in"], ["Handed"])
        XCTAssertEqual(g.values.flatMap { $0 }.filter { $0 == "Lab" }.count, 1, "listed once")
        // Desk's list of a course's work says the same.
        let desk = AssignmentGroup.make(d.assignments, filter: .open, now: later, calendar: calendar)
        XCTAssertEqual(desk.first?.kind, .starred); XCTAssertEqual(desk.first?.items.map(\.title), ["Lab"]); XCTAssertEqual(desk.flatMap(\.items).filter { $0.title == "Lab" }.count, 1)
    }
    func testSearchFindsTheCourseByItsNickname() {
        let items = WorkList.items(data(), now: now, calendar: calendar)
        XCTAssertEqual(names(WorkList.groups(items, query: "bio lab", now: now, calendar: calendar)), ["Today": ["Lab"]])
    }
    /// Past work nobody ticked is put away. It left the lists, and its course page then said it was gone (2026-12-27).
    func testFiledWorkIsOutOfTheListsButStillThere() {
        var d = data(); d.assignments[1].archivedAt = now
        XCTAssertFalse(WorkList.items(d, now: now, calendar: calendar).contains { $0.title == "Late" })
        let filed = WorkList.filed(d, now: now, calendar: calendar)
        XCTAssertEqual(filed.map(\.title), ["Late"]); XCTAssertEqual(filed.first?.isOverdue, false, "put away is not overdue")
        XCTAssertEqual(names(WorkList.groups(filed, now: now, calendar: calendar)), ["Check status": ["Late"]])
        d.assignments[1].completedAt = now
        XCTAssertTrue(WorkList.filed(d, now: now, calendar: calendar).isEmpty, "a tick puts it with the done"); XCTAssertTrue(WorkList.items(d, now: now, calendar: calendar).contains { $0.title == "Late" })
        d.assignments[1].completedAt = nil; d.assignments[1].deletedAt = now; XCTAssertTrue(WorkList.filed(d, now: now, calendar: calendar).isEmpty)
    }
}
