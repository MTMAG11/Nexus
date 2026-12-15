import XCTest
@testable import NexusCore

final class SyncTests: XCTestCase {
    let link = "https://school.schoology.com/assignment/7001234"

    func feed(_ due: DueValue, title: String = "English Essay", uid: String = "uid-1") -> ImportedAssignment {
        ImportedAssignment(source: .ical, title: title, icalUID: uid, due: due)
    }
    func ext(_ due: DueValue?, title: String = "English Essay", id: String? = "7001234", details: String? = "Write 800 words") -> ImportedAssignment {
        ImportedAssignment(source: .browserExtension, title: title, schoologyID: id, url: id.map { "https://school.schoology.com/assignment/\($0)" },
                           courseName: "English 11", details: details, due: due)
    }

    /// The scenario from the product specification.
    func testWeekScenarioKeepsOneRecord() {
        var data = AppData()
        data.sync([feed(T.due(18, 23))], at: T.day(14))
        data.sync([ext(T.due(18, 23))], at: T.day(15))
        XCTAssertEqual(data.assignments.count, 1)
        XCTAssertEqual(data.assignments[0].details, "Write 800 words")
        XCTAssertEqual(data.assignments[0].url, link)
        XCTAssertEqual(data.assignments[0].courseName, "English 11")
        XCTAssertEqual(data.assignments[0].icalUID, "uid-1")

        data.sync([feed(T.due(21, 23))], at: T.day(16))
        XCTAssertEqual(data.assignments[0].dueDate, T.day(21, 23))
        XCTAssertTrue(data.assignments[0].conflicts.isEmpty, "A newer change is not a conflict")

        data.sync([ext(T.due(21, 23))], at: T.day(17))
        data.sync([feed(T.due(21, 23))], at: T.day(17, 1))
        XCTAssertEqual(data.assignments.count, 1)
        XCTAssertEqual(data.assignments[0].dueDate, T.day(21, 23))
        XCTAssertTrue(data.assignments[0].conflicts.isEmpty)
    }

    func testRepeatedImportIsIdempotent() {
        var data = AppData()
        var r = Reconciler(now: T.day(14), calendar: T.calendar)
        r.apply(feed(T.due(18, 23)), to: &data)
        data.sync([ext(T.due(18, 23))], at: T.day(14))
        for hour in 1...4 {
            var again = Reconciler(now: T.day(14, hour), calendar: T.calendar)
            let a = again.apply(feed(T.due(18, 23)), to: &data)
            let b = again.apply(ext(T.due(18, 23)), to: &data)
            if case .unchanged = a {} else { XCTFail("feed reimport changed: \(a)") }
            if case .unchanged = b {} else { XCTFail("extension reimport changed: \(b)") }
        }
        XCTAssertEqual(data.assignments.count, 1)
        XCTAssertEqual(data.courses.count, 1)
    }

    func testStaleFeedAfterChangeIsFlagged() {
        var data = AppData()
        data.sync([feed(T.due(18, 23))], at: T.day(14))
        data.sync([ext(T.due(18, 23))], at: T.day(14, 1))
        data.sync([ext(T.due(21, 23))], at: T.day(16))
        XCTAssertEqual(data.assignments[0].dueDate, T.day(21, 23))
        XCTAssertTrue(data.assignments[0].conflicts.isEmpty)
        data.sync([feed(T.due(18, 23))], at: T.day(17))
        XCTAssertEqual(data.assignments[0].dueDate, T.day(21, 23), "A stale value must not win")
        XCTAssertEqual(data.assignments[0].conflicts.map(\.field), [.dueDate])
    }

    func testFirstContactDisagreementDoesNotOverwrite() {
        var data = AppData()
        data.sync([feed(T.due(18, 23))], at: T.day(14))
        data.sync([ImportedAssignment(source: .browserExtension, title: "English Essay", schoologyID: "7001234",
                                      url: link, courseName: "English 11", due: T.due(19, 23))], at: T.day(15))
        // Different days and no shared identifier: deliberately kept separate.
        XCTAssertEqual(data.assignments.count, 2)

        var linked = AppData()
        var item = feed(T.due(18, 23))
        item.schoologyID = "7001234"
        linked.sync([item], at: T.day(14))
        linked.sync([ext(T.due(19, 23))], at: T.day(15))
        XCTAssertEqual(linked.assignments.count, 1)
        XCTAssertEqual(linked.assignments[0].dueDate, T.day(18, 23))
        XCTAssertEqual(linked.assignments[0].conflicts.map(\.field), [.dueDate])
    }

    func testResolvingConflictStaysResolvedUntilSourcesChange() {
        var data = AppData()
        var item = feed(T.due(18, 23))
        item.schoologyID = "7001234"
        data.sync([item], at: T.day(14))
        data.sync([ext(T.due(19, 23))], at: T.day(15))
        let id = data.assignments[0].id
        AssignmentActions.resolve(.dueDate, choosing: .browserExtension, for: id, in: &data)
        XCTAssertEqual(data.assignments[0].dueDate, T.day(19, 23))
        data.sync([item, ext(T.due(19, 23))], at: T.day(16))
        XCTAssertTrue(data.assignments[0].conflicts.isEmpty)
        XCTAssertEqual(data.assignments[0].dueDate, T.day(19, 23))
        data.sync([ext(T.due(22, 23))], at: T.day(17))
        XCTAssertEqual(data.assignments[0].dueDate, T.day(22, 23), "Choosing a source does not lock the field")
    }

    func testManualEditsAreProtected() {
        var data = AppData()
        data.sync([ext(T.due(18, 23))], at: T.day(14))
        var edited = data.assignments[0]
        edited.dueDate = T.day(17, 20)
        edited.details = "My outline"
        AssignmentActions.saveEdit(edited, in: &data)
        data.sync([ext(T.due(18, 23))], at: T.day(15))
        XCTAssertEqual(data.assignments[0].dueDate, T.day(17, 20))
        XCTAssertEqual(data.assignments[0].details, "My outline")
        XCTAssertTrue(data.assignments[0].conflicts.isEmpty, "An unchanged source value is not news")
        data.sync([ext(T.due(21, 23))], at: T.day(16))
        XCTAssertEqual(data.assignments[0].dueDate, T.day(17, 20))
        XCTAssertEqual(data.assignments[0].conflicts.map(\.field), [.dueDate])
        AssignmentActions.unlock(.dueDate, for: data.assignments[0].id, in: &data)
        XCTAssertEqual(data.assignments[0].dueDate, T.day(21, 23))
    }

    func testMissingFieldsDoNotErase() {
        var data = AppData()
        data.sync([ext(T.due(18, 23))], at: T.day(14))
        data.sync([ext(nil, details: nil)], at: T.day(15))
        XCTAssertEqual(data.assignments[0].details, "Write 800 words")
        XCTAssertEqual(data.assignments[0].dueDate, T.day(18, 23))
    }

    func testDifferentIdentifiersNeverMerge() {
        var data = AppData()
        data.sync([ext(T.due(18), id: "1111111"), ext(T.due(18), id: "2222222")], at: T.day(14))
        data.sync([feed(T.due(18), uid: "a"), feed(T.due(18), uid: "b")], at: T.day(14))
        XCTAssertEqual(Set(data.assignments.compactMap(\.schoologyID)), ["1111111", "2222222"])
        XCTAssertEqual(Set(data.assignments.compactMap(\.icalUID)).count, data.assignments.compactMap(\.icalUID).count)
    }

    func testSimilarTitlesAndDifferentCoursesDoNotMerge() {
        var data = AppData()
        data.sync([ext(T.due(18), title: "Essay 1", id: nil)], at: T.day(14))
        data.sync([ext(T.due(18), title: "Essay 2", id: nil)], at: T.day(14))
        var other = ext(T.due(18), title: "Essay 1", id: nil)
        other.courseName = "History"
        data.sync([other], at: T.day(14))
        XCTAssertEqual(data.assignments.count, 3)
    }

    func testDeletedAssignmentIsNotResurrected() {
        var data = AppData()
        data.sync([ext(T.due(18))], at: T.day(14))
        data.assignments[0].deletedAt = T.day(14)
        data.sync([ext(T.due(19))], at: T.day(15))
        XCTAssertEqual(data.assignments.count, 1)
        XCTAssertNotNil(data.assignments[0].deletedAt)
    }

    func testHandEnteredAssignmentAdoptsSyncedDetailsWithoutLosingEdits() {
        var data = AppData()
        var manual = Assignment(title: "english essay", dueDate: T.day(18))
        manual.courseName = "English 11"
        data.assignments = [manual]
        data.sync([ext(T.due(18, 23))], at: T.day(14))
        XCTAssertEqual(data.assignments.count, 1)
        XCTAssertEqual(data.assignments[0].title, "english essay")
        XCTAssertEqual(data.assignments[0].details, "Write 800 words")
        XCTAssertEqual(data.assignments[0].dueDate, T.day(18))
    }

    func testSavingAnOpenEditorKeepsAConcurrentSync() {
        var data = AppData()
        data.sync([ext(T.due(18, 23))], at: T.day(14))
        let base = data.assignments[0]
        data.sync([ext(T.due(21, 23))], at: T.day(15))
        var draft = base
        draft.notes = "started"
        AssignmentActions.saveEdit(draft, base: base, in: &data)
        XCTAssertEqual(data.assignments[0].dueDate, T.day(21, 23))
        XCTAssertEqual(data.assignments[0].notes, "started")
        XCTAssertTrue(data.assignments[0].lockedFields.isEmpty)
    }

    func testManualMerge() {
        var data = AppData()
        data.sync([feed(T.due(18, 23), title: "Essay draft")], at: T.day(14))
        data.sync([ext(T.due(18, 23))], at: T.day(14))
        XCTAssertEqual(data.assignments.count, 2)
        AssignmentActions.merge(data.assignments[1].id, into: data.assignments[0].id, in: &data)
        XCTAssertEqual(data.assignments.count, 1)
        data.sync([feed(T.due(18, 23), title: "Essay draft"), ext(T.due(18, 23))], at: T.day(15))
        XCTAssertEqual(data.assignments.count, 1)
    }
}
