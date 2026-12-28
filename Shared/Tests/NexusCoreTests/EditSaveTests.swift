import XCTest
@testable import NexusCore

/// An editor is open while something arrives from another device: both changes stay.
final class EditSaveTests: XCTestCase {
    private let due = Date(timeIntervalSince1970: 1_800_000_000)

    func testATaskEditedInTwoPlacesKeepsBoth() {
        var d = AppData(); let base = TaskItem(title: "Read", dueDate: due, hasTime: true); d.tasks = [base]
        d.tasks[0].dueDate = due.addingTimeInterval(86_400)
        var mine = base; mine.title = "Read chapter 2"
        TaskActions.saveEdit(mine, base: base, in: &d)
        XCTAssertEqual(d.tasks[0].title, "Read chapter 2"); XCTAssertEqual(d.tasks[0].dueDate, due.addingTimeInterval(86_400))
    }
    func testATasksBlockAndAssignmentAreSaved() {
        var d = AppData(); let base = TaskItem(title: "Read", dueDate: due, hasTime: true), work = UUID(); d.tasks = [base]
        var mine = base; mine.blockEnd = due.addingTimeInterval(3600); mine.assignmentID = work
        TaskActions.saveEdit(mine, base: base, in: &d)
        XCTAssertEqual(d.tasks[0].blockEnd, due.addingTimeInterval(3600)); XCTAssertEqual(d.tasks[0].assignmentID, work)
        // The block goes along when the task is moved, and goes when its time does.
        let later = d.tasks[0]; mine = later; mine.dueDate = due.addingTimeInterval(7200)
        TaskActions.saveEdit(mine, base: later, in: &d)
        XCTAssertEqual(d.tasks[0].blockEnd, due.addingTimeInterval(10_800))
        let timed = d.tasks[0]; mine = timed; mine.hasTime = false
        TaskActions.saveEdit(mine, base: timed, in: &d)
        XCTAssertNil(d.tasks[0].blockEnd)
    }
    func testANoteAndAProjectKeepWhatArrived() {
        var d = AppData(); let project = UUID(); var note = Note(title: "Plan"); note.body = "One"; d.notes = [note]
        d.notes[0].body = "One\nTwo"
        var mine = note; mine.projectID = project
        Note.saveEdit(mine, base: note, in: &d)
        XCTAssertEqual(d.notes[0].body, "One\nTwo"); XCTAssertEqual(d.notes[0].projectID, project)

        let p = Project(name: "Bridge"); d.projects = [p]
        d.projects[0].deadline = due; d.projects[0].milestones = [Milestone(title: "Cut", dueDate: nil)]; d.projects[0].notes = "Glue"
        var q = p; q.name = "The bridge"
        Project.saveEdit(q, base: p, in: &d)
        XCTAssertEqual(d.projects[0].name, "The bridge"); XCTAssertEqual(d.projects[0].deadline, due); XCTAssertEqual(d.projects[0].milestones.count, 1); XCTAssertEqual(d.projects[0].notes, "Glue")
    }
    func testAWorkSessionKeepsWhatArrivedAndItsTimesTogether() {
        var d = AppData(); let s = WorkSession(start: due, end: due.addingTimeInterval(3600)); d.workSessions = [s]
        d.workSessions[0].notes = "Room 4"; d.workSessions[0].start = due.addingTimeInterval(7200); d.workSessions[0].end = due.addingTimeInterval(9000)
        var mine = s; mine.title = "Essay"
        WorkSession.saveEdit(mine, base: s, in: &d)
        XCTAssertEqual(d.workSessions[0].title, "Essay"); XCTAssertEqual(d.workSessions[0].notes, "Room 4"); XCTAssertEqual(d.workSessions[0].start, due.addingTimeInterval(7200))
        mine.start = due.addingTimeInterval(600)
        WorkSession.saveEdit(mine, base: s, in: &d)
        XCTAssertEqual(d.workSessions[0].start, due.addingTimeInterval(600)); XCTAssertEqual(d.workSessions[0].end, due.addingTimeInterval(3600))
    }
    func testAnEventKeepsWhatArrived() {
        let base = EventItem(title: "Match", start: due, end: due.addingTimeInterval(3600)); var now = base; now.location = "North field"
        var mine = base; mine.notes = "Bring water"
        now.takeEdit(mine, base: base)
        XCTAssertEqual(now.location, "North field"); XCTAssertEqual(now.notes, "Bring water")
    }
}
