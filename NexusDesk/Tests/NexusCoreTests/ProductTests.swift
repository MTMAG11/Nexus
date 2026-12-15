import XCTest
@testable import NexusCore

/// Undo, bulk changes, list grouping and time-zone suggestions.
final class ProductTests: XCTestCase {
    func assignment(_ title: String, _ due: Date?, timed: Bool = true) -> Assignment {
        Assignment(title: title, dueDate: due, hasTime: timed)
    }

    func testUndoKeepsWhatASyncChangedSince() {
        var data = AppData()
        data.assignments = [assignment("Essay", T.day(20))]
        let before = data
        AssignmentActions.apply(.complete, to: [data.assignments[0].id], in: &data, now: T.day(14))
        let change = UndoChange(before: before, after: data)
        // A sync lands afterwards.
        data.assignments[0].details = "New description"
        data.assignments[0].lastSyncedAt = T.day(15)
        change.revert(&data)
        XCTAssertNil(data.assignments[0].completedAt)
        XCTAssertEqual(data.assignments[0].details, "New description")
        XCTAssertEqual(data.assignments[0].lastSyncedAt, T.day(15))
    }

    func testUndoLeavesALaterDecisionAlone() {
        var data = AppData()
        data.assignments = [assignment("Essay", T.day(20))]
        let before = data
        data.assignments[0].priority = .high
        let change = UndoChange(before: before, after: data)
        data.assignments[0].priority = .low
        change.revert(&data)
        XCTAssertEqual(data.assignments[0].priority, .low)
    }

    func testUndoAndRedoOfDeletionsAndAdditions() {
        var data = AppData()
        var project = Project(name: "Rocket")
        project.milestones = [Milestone(title: "Launch")]
        var task = TaskItem(title: "Order parts")
        task.projectID = project.id
        data.projects = [project]
        data.tasks = [task]
        let before = data
        data.projects = []
        data.tasks[0].projectID = nil
        let delete = UndoChange(before: before, after: data)
        let deleted = data
        delete.revert(&data)
        XCTAssertEqual(data.projects, before.projects)
        XCTAssertEqual(data.tasks[0].projectID, project.id)
        UndoChange(before: deleted, after: data).revert(&data)   // Redo.
        XCTAssertTrue(data.projects.isEmpty)
        XCTAssertNil(data.tasks[0].projectID)
    }

    func testUndoOfProtectedFieldsAndRecurringTasks() {
        var data = AppData()
        var a = assignment("Essay", T.day(20))
        a.sources["ical"] = SourceState(firstSeen: T.day(14))
        data.assignments = [a]
        var before = data
        AssignmentActions.apply(.course("Biology"), to: [a.id], in: &data)
        XCTAssertEqual(data.assignments[0].lockedFields, [.courseName])
        UndoChange(before: before, after: data).revert(&data)
        XCTAssertEqual(data.assignments[0].courseName, "")
        XCTAssertNil(data.assignments[0].courseID)
        XCTAssertTrue(data.assignments[0].lockedFields.isEmpty)
        XCTAssertTrue(data.courses.isEmpty)

        var task = TaskItem(title: "Water plants", dueDate: T.day(14))
        task.recurrence = RecurrenceRule(frequency: .daily)
        data.tasks = [task]
        before = data
        TaskActions.setCompleted(true, task: task.id, in: &data)
        XCTAssertEqual(data.tasks.count, 2)
        UndoChange(before: before, after: data).revert(&data)
        XCTAssertEqual(data.tasks.count, 1)
        XCTAssertFalse(data.tasks[0].isCompleted)
    }

    func testBulkChanges() {
        var data = AppData()
        data.assignments = [assignment("A", T.day(1)), assignment("B", T.day(2)), assignment("C", T.day(3))]
        let two = Set(data.assignments.prefix(2).map(\.id))
        AssignmentActions.apply(.course("History"), to: two, in: &data)
        XCTAssertEqual(data.courses.map(\.name), ["History"])
        XCTAssertEqual(data.assignments.map(\.courseName), ["History", "History", ""])
        AssignmentActions.apply(.complete, to: two, in: &data, now: T.day(14))
        XCTAssertEqual(data.assignments.map(\.isCompleted), [true, true, false])
        AssignmentActions.apply(.delete, to: two, in: &data, now: T.day(14))
        XCTAssertEqual(data.assignments.map { $0.deletedAt != nil }, [true, true, false])
    }

    func testGrouping() {
        let now = T.day(14, 12)
        var review = assignment("Review me", T.day(18))
        review.conflicts = [FieldConflict(field: .dueDate, values: [:], detectedAt: now)]
        var done = assignment("Done", T.day(10))
        done.completedAt = now
        var old = assignment("Old", T.day(1))
        old.archivedAt = now
        var gone = assignment("Deleted", T.day(14))
        gone.deletedAt = now
        let list = [assignment("Later", T.day(30)), assignment("Today", T.day(14, 20)), assignment("Late", T.day(13)),
                    assignment("Tomorrow", T.day(15)), assignment("Week", T.day(18)), assignment("Undated", nil), review, done, old, gone]
        func titles(_ filter: AssignmentFilter, _ query: String = "") -> [String] {
            AssignmentGroup.make(list, filter: filter, query: query, now: now, calendar: T.calendar)
                .map { "\($0.kind.rawValue): \($0.items.map(\.title).joined(separator: ","))" }
        }
        XCTAssertEqual(titles(.open), ["Needs review: Review me", "Overdue: Late", "Today: Today", "Tomorrow: Tomorrow",
                                       "Next 7 days: Week", "Later: Later", "No due date: Undated"])
        XCTAssertEqual(titles(.overdue), ["Overdue: Late"])
        XCTAssertEqual(titles(.earlier), ["Earlier: Old"])
        XCTAssertEqual(titles(.completed), ["Completed: Done"])
        XCTAssertEqual(titles(.open, "TOMOR"), ["Tomorrow: Tomorrow"])
    }

    /// The same deadline as an instant and as printed gives the school's offset.
    func testTimeZoneSuggestionAndConflictCleanup() throws {
        var data = AppData()
        XCTAssertEqual(SchoolTime.suggestedZones(for: data), [])
        var a = assignment("Essay", nil)
        var page = SourceState(firstSeen: T.day(14))
        page.due = DueValue(date: try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-16T23:59:00Z")), hasTime: true)
        page.exact = true
        page.wall = "2026-12-16T15:59"
        var feed = SourceState(firstSeen: T.day(14))
        feed.due = DueValue(date: try XCTUnwrap(SchoolTime.dayAnchor(year: 2026, month: 12, day: 16)), hasTime: false)
        a.sources = ["browserExtension": page, "ical": feed]
        a.dueDate = feed.due!.date
        a.conflicts = [FieldConflict(field: .dueDate, values: ["x": "y"], detectedAt: T.day(14))]
        data.assignments = [a]
        XCTAssertEqual(SchoolTime.suggestedZones(for: data).first, "America/Los_Angeles")
        SchoolTime.setZone("America/Los_Angeles", in: &data, calendar: T.calendar)
        XCTAssertTrue(data.assignments[0].conflicts.isEmpty)
        XCTAssertEqual(data.assignments[0].dueDate, page.due!.date)
    }
}
