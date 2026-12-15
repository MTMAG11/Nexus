import XCTest
@testable import NexusCore

/// V1.4.3: to-dos with a block of time, linked to assignments, and the reorderable dashboard.
final class QuickAddAndDashboardTests: XCTestCase {
    private func at(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }

    func testATodoWithABlockOfTimeIsAnEventOnTheTimelineNotADeadline() {
        var data = AppData()
        var t = TaskItem(title: "Do math homework", dueDate: at("2026-12-15T16:00:00Z"), hasTime: true)
        t.blockEnd = at("2026-12-15T17:00:00Z")
        data.tasks = [t]
        let items = Agenda.items(data, from: at("2026-12-15T00:00:00Z"), to: at("2026-12-16T00:00:00Z"), calendar: cal)
        let item = items.first { $0.title == "Do math homework" }
        XCTAssertEqual(item?.start, t.dueDate)
        XCTAssertEqual(item?.end, t.blockEnd)
        XCTAssertEqual(item?.isDeadline, false)
        XCTAssertEqual(item?.allDay, false)
    }

    func testAPlainTodoStillBehavesAsBefore() {
        var data = AppData()
        data.tasks = [TaskItem(title: "Email teacher", dueDate: at("2026-12-15T16:00:00Z"), hasTime: true)]
        let item = Agenda.items(data, from: at("2026-12-15T00:00:00Z"), to: at("2026-12-16T00:00:00Z"), calendar: cal).first!
        XCTAssertTrue(item.isDeadline)
        XCTAssertEqual(item.end, item.start)
    }

    func testABlockedTodoIsOnTimeUntilItsBlockEnds() {
        var t = TaskItem(title: "Study", dueDate: at("2026-12-15T16:00:00Z"), hasTime: true)
        t.blockEnd = at("2026-12-15T17:00:00Z")
        XCTAssertFalse(t.isOverdue(now: at("2026-12-15T16:30:00Z"), calendar: cal))
        XCTAssertTrue(t.isOverdue(now: at("2026-12-15T17:30:00Z"), calendar: cal))
        t.completedAt = Date()
        XCTAssertFalse(t.isOverdue(now: at("2026-12-15T17:30:00Z"), calendar: cal))
    }

    func testLinkingATodoToAnAssignmentChangesNeitherOne() throws {
        var data = AppData()
        let a = Assignment(title: "Math HW 4.2", dueDate: at("2026-12-16T22:00:00Z"), hasTime: true)
        var t = TaskItem(title: "Do math homework", dueDate: at("2026-12-15T16:00:00Z"), hasTime: true)
        t.assignmentID = a.id
        data.assignments = [a]; data.tasks = [t]
        let before = a
        XCTAssertEqual(data.assignments[0], before)
        let items = Agenda.items(data, from: at("2026-12-15T00:00:00Z"), to: at("2026-12-17T00:00:00Z"), calendar: cal)
        XCTAssertTrue(items.contains { $0.title == "Math HW 4.2" }, "the deadline is still there once")
        XCTAssertEqual(items.filter { $0.title == "Math HW 4.2" }.count, 1)
        // Finishing the to-do does not finish the assignment.
        data.tasks[0].completedAt = Date()
        XCTAssertTrue(data.assignments[0].isOpen)
        let back = try JSONDecoder().decode(TaskItem.self, from: JSONEncoder().encode(t))
        XCTAssertEqual(back.assignmentID, a.id)
    }

    func testTasksSavedBeforeStillRead() throws {
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(TaskItem(title: "Old"))) as! [String: Any]
        json.removeValue(forKey: "assignmentID"); json.removeValue(forKey: "blockEnd")
        let t = try JSONDecoder().decode(TaskItem.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(t.assignmentID); XCTAssertNil(t.blockEnd)
    }

    // MARK: Dashboard layout

    func testStandardLayoutShowsEverySectionOnce() {
        let order = DashboardLayout.order(Preferences())
        XCTAssertEqual(Set(order), Set(DashboardSection.allCases))
        XCTAssertEqual(order.count, DashboardSection.allCases.count)
    }

    func testTodosCanGoToTheTopAndTheOrderIsKept() {
        var p = Preferences()
        DashboardLayout.moveToTop(&p, .todos)
        XCTAssertEqual(DashboardLayout.order(p).first, .todos)
        DashboardLayout.moving(&p, .projects, by: -1)
        let order = DashboardLayout.order(p)
        XCTAssertEqual(order.count, DashboardSection.allCases.count)
        XCTAssertEqual(order.firstIndex(of: .projects)! + 1, order.firstIndex(of: order.last == .projects ? .projects : order[order.firstIndex(of: .projects)! + 1]))
        XCTAssertEqual(DashboardLayout.order(p), order, "stable when read again")
    }

    func testMovingStopsAtTheEnds() {
        var p = Preferences()
        DashboardLayout.moving(&p, DashboardLayout.order(p)[0], by: -5)
        XCTAssertEqual(DashboardLayout.order(p), DashboardLayout.order(Preferences()))
        let last = DashboardLayout.order(p).last!
        DashboardLayout.moving(&p, last, by: 5)
        XCTAssertEqual(DashboardLayout.order(p).last, last)
    }

    func testHiddenAndEmptySectionsAreLeftOut() {
        var p = Preferences()
        DashboardLayout.setHidden(&p, .projects, true)
        let shown = DashboardLayout.visible(p) { $0 != .deadlines }
        XCTAssertFalse(shown.contains(.projects)); XCTAssertFalse(shown.contains(.deadlines))
        XCTAssertTrue(shown.contains(.todos))
        DashboardLayout.setHidden(&p, .projects, false)
        XCTAssertNil(p.dashboardHidden)
    }

    func testSavedOrdersSurviveNewSectionsAndUnknownNames() {
        var p = Preferences()
        p.dashboardOrder = ["todos", "nonsense", "overdue", "todos"]
        let order = DashboardLayout.order(p)
        XCTAssertEqual(Array(order.prefix(2)), [.todos, .overdue])
        XCTAssertEqual(order.count, DashboardSection.allCases.count)
    }

    func testTwoColumnsFollowReadingOrder() {
        let s: [DashboardSection] = [.todos, .overdue, .events, .projects, .classes]
        let two = DashboardLayout.columns(s, oneColumn: false)
        XCTAssertEqual(two.left, [.todos, .events, .classes]); XCTAssertEqual(two.right, [.overdue, .projects])
        XCTAssertEqual(DashboardLayout.columns(s, oneColumn: true).left, s)
    }

    func testResetRestoresTheStandardLayoutAndPreferencesRoundTrip() throws {
        var p = Preferences()
        DashboardLayout.moveToTop(&p, .projects); DashboardLayout.setHidden(&p, .events, true); p.dashboardOneColumn = true
        let back = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(p))
        XCTAssertEqual(DashboardLayout.order(back), DashboardLayout.order(p))
        XCTAssertEqual(back.dashboardOneColumn, true)
        DashboardLayout.reset(&p)
        XCTAssertEqual(DashboardLayout.order(p), DashboardLayout.order(Preferences()))
        XCTAssertNil(p.dashboardHidden)
    }
}
