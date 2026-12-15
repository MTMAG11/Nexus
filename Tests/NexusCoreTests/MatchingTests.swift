import XCTest
@testable import NexusCore

final class MatchingTests: XCTestCase {
    func ext(_ title: String = "Reading log", due: DueValue? = nil, id: String? = nil, course: String? = "English") -> ImportedAssignment {
        ImportedAssignment(source: .browserExtension, title: title, schoologyID: id, courseName: course, due: due)
    }
    func feed(_ title: String = "Reading log", due: DueValue, uid: String, course: String? = nil) -> ImportedAssignment {
        ImportedAssignment(source: .ical, title: title, icalUID: uid, courseName: course, due: due)
    }
    func batch(_ items: [ImportedAssignment], _ data: inout AppData, day: Int = 14) -> [String] {
        var reconciler = Reconciler(now: T.day(day), calendar: T.calendar)
        reconciler.expect(items, in: data)
        for item in items { reconciler.apply(item, to: &data) }
        return reconciler.ambiguous
    }

    func testIdenticalTitlesInOneCourseStaySeparateAndRepeatsDoNotGrow() {
        var data = AppData()
        let twins = [ext(due: T.due(18)), ext(due: T.due(18))]
        _ = batch(twins, &data)
        _ = batch(twins, &data, day: 15)
        _ = batch(twins, &data, day: 16)
        XCTAssertEqual(data.assignments.count, 2)
    }

    func testMissingDueDatesAreNeverMergedAcrossSources() {
        var data = AppData()
        data.assignments = [Assignment(title: "Reading log")]
        data.assignments[0].courseName = "English"
        _ = batch([ext()], &data)
        XCTAssertEqual(data.assignments.count, 2)
        _ = batch([ext()], &data, day: 15)
        XCTAssertEqual(data.assignments.count, 2, "But the same source repeating itself is recognised")
    }

    func testSameTitleDifferentDatesStaySeparate() {
        var data = AppData()
        _ = batch([ext(due: T.due(18)), ext(due: T.due(25))], &data)
        XCTAssertEqual(data.assignments.count, 2)
    }

    func testOneAssignmentFromBothSources() {
        var data = AppData()
        var fromFeed = feed(due: T.due(18, 23), uid: "u1")
        fromFeed.schoologyID = "7000001"
        _ = batch([fromFeed], &data)
        _ = batch([ext(due: T.due(18, 23), id: "7000001")], &data)
        XCTAssertEqual(data.assignments.count, 1)
        XCTAssertEqual(data.assignments[0].courseName, "English")
        XCTAssertEqual(data.assignments[0].sources.count, 2)
    }

    func testUnknownCourseNeedsTheExactSameTime() {
        var sameTime = AppData()
        _ = batch([feed(due: T.due(18, 23), uid: "u1")], &sameTime)
        _ = batch([ext(due: T.due(18, 23))], &sameTime)
        XCTAssertEqual(sameTime.assignments.count, 1)

        var sameDayOnly = AppData()
        _ = batch([feed(due: T.due(18), uid: "u1")], &sameDayOnly)
        _ = batch([ext(due: T.due(18))], &sameDayOnly)
        XCTAssertEqual(sameDayOnly.assignments.count, 2, "A title and a day are not enough without the course")
    }

    func testAmbiguousCandidatesAreReportedAndKeptApart() {
        var data = AppData()
        _ = batch([feed(due: T.due(18, 23), uid: "a"), feed(due: T.due(18, 23), uid: "b")], &data)
        let ambiguous = batch([ext(due: T.due(18, 23), id: "7000001")], &data)
        XCTAssertEqual(ambiguous, ["Reading log"])
        XCTAssertEqual(data.assignments.count, 3)
    }

    func testTwoIncomingTwinsDoNotClaimOneRecord() {
        var data = AppData()
        _ = batch([feed(due: T.due(18, 23), uid: "a")], &data)
        _ = batch([ext(due: T.due(18, 23), id: "7000001"), ext(due: T.due(18, 23), id: "7000002")], &data)
        XCTAssertEqual(data.assignments.count, 3)
        XCTAssertEqual(data.assignments[0].sources.count, 1)
    }

    func testStableIdentifierFollowsTitleDateAndMetadataChanges() {
        var data = AppData()
        _ = batch([ext("Essay", due: T.due(18, 23), id: "7000001")], &data)
        let record = data.assignments[0].id
        AssignmentActions.saveEdit({ var a = data.assignments[0]; a.notes = "mine"; return a }(), in: &data)
        _ = batch([ext("Essay (revised)", due: T.due(21, 23), id: "7000001", course: "English 11")], &data, day: 15)
        _ = batch([ext("Essay (revised)", due: T.due(21, 23), id: "7000001", course: "English 11")], &data, day: 16)
        XCTAssertEqual(data.assignments.count, 1)
        XCTAssertEqual(data.assignments[0].id, record)
        XCTAssertEqual(data.assignments[0].title, "Essay (revised)")
        XCTAssertEqual(data.assignments[0].dueDate, T.day(21, 23))
        XCTAssertEqual(data.assignments[0].notes, "mine")
    }
}
