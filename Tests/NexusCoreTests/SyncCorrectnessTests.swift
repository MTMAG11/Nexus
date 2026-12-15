import XCTest
@testable import NexusCore

/// What a teacher can change or remove, which course a record belongs to, and which instant it is due.
final class SyncCorrectnessTests: XCTestCase {
    private let now = ISO8601DateFormatter().date(from: "2026-12-15T12:00:00Z")!

    private func calendar(_ zone: String) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: zone)!
        return c
    }

    private func item(_ id: String = "8000002", _ change: (inout ImportPayload.Item) -> Void = { _ in }) -> ImportPayload.Item {
        var item = ImportPayload.Item(title: "Essay")
        item.schoologyId = id
        item.due = "2026-12-18T12:00"
        item.url = "https://school.schoology.com/assignment/\(id)"
        item.courseId = "7100"
        item.host = "school.schoology.com"
        change(&item)
        return item
    }

    private func payload(_ items: [ImportPayload.Item], courses: [ImportPayload.CourseInfo]? = nil) -> ImportPayload {
        ImportPayload(format: ImportPayload.formatName, formatVersion: 1,
                      courses: courses ?? [ImportPayload.CourseInfo(id: "7100", name: "World History", section: "A")], assignments: items)
    }

    private func newData(zone: String? = "America/Los_Angeles") -> AppData {
        var data = AppData()
        data.preferences.schoolTimeZone = zone
        return data
    }

    @discardableResult
    private func apply(_ p: ImportPayload, to data: inout AppData, zone: String = "America/Los_Angeles", at: Date? = nil) -> SyncRun {
        ExtensionImport.apply(p, to: &data, now: at ?? now, calendar: calendar(zone))
    }

    private let link = [ResourceLink(title: "Notes", url: "https://docs.google.com/document/d/abc")]

    // MARK: Removed information

    func testAPageReadInFullThatShowsNothingRemovesTheOldDescriptionAndAttachments() {
        var data = newData()
        apply(payload([item { $0.description = "Read pages 1 to 20."; $0.descriptionComplete = true; $0.resources = link }]), to: &data)
        XCTAssertEqual(data.assignments[0].details, "Read pages 1 to 20.")
        XCTAssertEqual(data.assignments[0].resources.count, 1)
        apply(payload([item { $0.descriptionComplete = true; $0.absent = ["description", "resources"] }]), to: &data, at: now.addingTimeInterval(3600))
        let a = data.assignments[0]
        XCTAssertEqual(a.details, "")
        XCTAssertTrue(a.resources.isEmpty)
        let proof = a.source(.browserExtension)?.absentAt
        XCTAssertNotNil(proof?["details"], "the removal keeps its evidence")
        XCTAssertNotNil(proof?["resources"])
    }

    func testMissingValuesWithoutProofRemoveNothing() {
        var data = newData()
        apply(payload([item { $0.description = "Read pages 1 to 20."; $0.descriptionComplete = true; $0.resources = link }]), to: &data)
        // An incomplete scan, a list preview and a claim without a whole page all leave things alone.
        apply(payload([item { _ in }]), to: &data)
        apply(payload([item { $0.description = "Read pa…" }]), to: &data)
        apply(payload([item { $0.absent = ["description", "resources"] }]), to: &data)
        XCTAssertEqual(data.assignments[0].details, "Read pages 1 to 20.")
        XCTAssertEqual(data.assignments[0].resources.count, 1)
    }

    func testAClaimThatContradictsItselfIsIgnored() {
        var data = newData()
        apply(payload([item { $0.description = "Whole."; $0.descriptionComplete = true; $0.resources = link }]), to: &data)
        apply(payload([item { $0.description = "Changed."; $0.descriptionComplete = true; $0.resources = link; $0.absent = ["description", "resources"] }]), to: &data)
        XCTAssertEqual(data.assignments[0].details, "Changed.")
        XCTAssertEqual(data.assignments[0].resources.count, 1)
    }

    func testWhatYouWroteYourselfSurvivesARemoval() {
        var data = newData()
        apply(payload([item { $0.description = "From the teacher."; $0.descriptionComplete = true; $0.resources = link }]), to: &data)
        data.assignments[0].details = "My own notes on it."
        data.assignments[0].lockedFields.insert(.details)
        data.assignments[0].resources = [ResourceLink(title: "Mine", url: "https://example.com/mine")]
        data.assignments[0].lockedFields.insert(.resources)
        data.assignments[0].notes = "private"
        apply(payload([item { $0.descriptionComplete = true; $0.absent = ["description", "resources"] }]), to: &data)
        XCTAssertEqual(data.assignments[0].details, "My own notes on it.")
        XCTAssertEqual(data.assignments[0].resources.map(\.title), ["Mine"])
        XCTAssertEqual(data.assignments[0].notes, "private")
    }

    func testTheFeedsOlderCopyDoesNotBringARemovedDescriptionBack() {
        var data = newData()
        var feed = Reconciler(now: now, calendar: calendar("America/Los_Angeles"))
        feed.apply(ImportedAssignment(source: .ical, title: "Essay", schoologyID: "8000002", icalUID: "u", details: "Old instructions",
                                      due: DueValue(date: now.addingTimeInterval(86400 * 3), hasTime: true)), to: &data)
        apply(payload([item { $0.description = "Old instructions"; $0.descriptionComplete = true }]), to: &data)
        apply(payload([item { $0.descriptionComplete = true; $0.absent = ["description"] }]), to: &data, at: now.addingTimeInterval(60))
        XCTAssertEqual(data.assignments.count, 1)
        XCTAssertEqual(data.assignments[0].details, "")
        // The feed repeats what it had, and still does not win.
        var again = Reconciler(now: now.addingTimeInterval(120), calendar: calendar("America/Los_Angeles"))
        again.apply(ImportedAssignment(source: .ical, title: "Essay", schoologyID: "8000002", icalUID: "u", details: "Old instructions",
                                       due: DueValue(date: now.addingTimeInterval(86400 * 3), hasTime: true)), to: &data)
        XCTAssertEqual(data.assignments[0].details, "")
        // A new description from the teacher does come through.
        apply(payload([item { $0.description = "New instructions"; $0.descriptionComplete = true }]), to: &data, at: now.addingTimeInterval(180))
        XCTAssertEqual(data.assignments[0].details, "New instructions")
    }

    func testAChangeToTheAttachmentNameAloneIsAChange() {
        var data = newData()
        apply(payload([item { $0.description = "x"; $0.descriptionComplete = true; $0.resources = link }]), to: &data)
        let renamed = [ResourceLink(title: "Notes v2", url: link[0].url)]
        let run = apply(payload([item { $0.description = "x"; $0.descriptionComplete = true; $0.resources = renamed }]), to: &data)
        XCTAssertEqual(run.updated, 1)
        XCTAssertEqual(data.assignments[0].resources.map(\.title), ["Notes v2"])
        XCTAssertNotNil(data.assignments[0].updatedBySyncAt)
    }

    // MARK: Courses

    func testTwoSectionsWithTheSameNameAndNoSectionLabelStayApartAndAreTellable() {
        var data = newData()
        let courses = [ImportPayload.CourseInfo(id: "7100", name: "Biology"), ImportPayload.CourseInfo(id: "7200", name: "Biology")]
        apply(payload([item("8000002") { $0.courseId = "7100" }, item("8000003") { $0.courseId = "7200" }], courses: courses), to: &data)
        XCTAssertEqual(data.courses.count, 2)
        XCTAssertEqual(Set(data.courses.map(\.name)).count, 2, "the names differ so lists can show which is which")
        XCTAssertNotEqual(data.assignments[0].courseID, data.assignments[1].courseID)
        // They stay that way on the next sync.
        apply(payload([item("8000002") { $0.courseId = "7100" }, item("8000003") { $0.courseId = "7200" }], courses: courses), to: &data)
        XCTAssertEqual(data.courses.count, 2)
    }

    func testARenamedSectionKeepsItsCourseThroughItsId() {
        var data = newData()
        apply(payload([item()]), to: &data)
        let renamed = [ImportPayload.CourseInfo(id: "7100", name: "World History Honors", section: "A")]
        apply(payload([item()], courses: renamed), to: &data)
        XCTAssertEqual(data.courses.count, 1)
        XCTAssertEqual(data.courses[0].name, "World History")
        XCTAssertTrue(data.courses[0].aliases.contains("World History Honors : A"), "the new name is remembered as a verified alias")
    }

    func testAnotherSchoolsSectionNeverJoinsThisOne() {
        var data = newData()
        apply(payload([item()]), to: &data)
        let other = item("8000002") { $0.host = "other.schoology.com"; $0.url = "https://other.schoology.com/assignment/8000002"; $0.title = "Different" }
        apply(payload([other], courses: [ImportPayload.CourseInfo(id: "7100", name: "World History", section: "A")]), to: &data)
        XCTAssertEqual(data.assignments.count, 2, "the same ids at another school are other records")
    }

    func testAnAssignmentFoundUnderALinkedSectionStaysInItsOwnCourse() {
        var data = newData()
        let courses = [ImportPayload.CourseInfo(id: "7100", name: "World History", section: "A"),
                       ImportPayload.CourseInfo(id: "7101", name: "World History", section: "B")]
        apply(payload([item("8000002") { $0.courseId = "7100" }, item("8000003") { $0.courseId = "7101"; $0.title = "Other" }], courses: courses), to: &data)
        let names = Dictionary(uniqueKeysWithValues: data.assignments.map { ($0.schoologyID!, $0.courseName) })
        XCTAssertNotEqual(names["8000002"], names["8000003"])
    }

    // MARK: Time

    func testADeadlineIsTheSameInstantWhereverTheMacIs() {
        var results: [Date] = []
        for zone in ["Asia/Kolkata", "America/New_York", "Pacific/Auckland", "America/Los_Angeles"] {
            var data = newData()
            apply(payload([item { $0.due = "2026-12-18T12:00" }]), to: &data, zone: zone)
            results.append(data.assignments[0].dueDate!)
        }
        XCTAssertEqual(Set(results).count, 1)
        XCTAssertEqual(results[0], ISO8601DateFormatter().date(from: "2026-12-18T20:00:00Z"))
    }

    func testAllDayWorkKeepsItsDayWhenTheMacTravels() {
        var days: [DateComponents] = []
        for zone in ["Asia/Kolkata", "America/Los_Angeles", "Pacific/Honolulu"] {
            var data = newData()
            apply(payload([item { $0.due = "2026-12-18" }]), to: &data, zone: zone)
            let due = data.assignments[0].dueDate!
            XCTAssertFalse(data.assignments[0].hasTime)
            days.append(SchoolTime.day(DueValue(date: due, hasTime: false), zone: nil, calendar: calendar(zone)))
        }
        XCTAssertEqual(Set(days.map { "\($0.month!)-\($0.day!)" }), ["12-18"])
    }

    func testDaylightSavingDoesNotShiftADeadlineByAnHour() {
        var data = newData()
        // Pacific time springs forward on 8 March 2026 and falls back on 1 November.
        apply(payload([item("8000002") { $0.due = "2026-03-09T09:00" }, item("8000003") { $0.due = "2026-03-07T09:00" },
                       item("8000004") { $0.due = "2026-11-02T09:00" }]), to: &data)
        let iso = ISO8601DateFormatter()
        XCTAssertEqual(data.assignments.map(\.dueDate), [iso.date(from: "2026-03-09T16:00:00Z"), iso.date(from: "2026-03-07T17:00:00Z"),
                                                      iso.date(from: "2026-11-02T17:00:00Z")])
    }

    func testAnExactTimestampBeatsAFeedTimeButADisagreementIsFlaggedNotGuessed() {
        var data = newData()
        apply(payload([item { $0.due = "2026-12-18T20:00:00Z"; $0.dueLocal = "2026-12-18T12:00" }]), to: &data)
        var feed = Reconciler(now: now, calendar: calendar("America/Los_Angeles"))
        feed.apply(ImportedAssignment(source: .ical, title: "Essay", schoologyID: "8000002", icalUID: "u",
                                      due: DueValue(date: ISO8601DateFormatter().date(from: "2026-12-19T20:00:00Z")!, hasTime: true)), to: &data)
        XCTAssertEqual(data.assignments[0].dueDate, ISO8601DateFormatter().date(from: "2026-12-18T20:00:00Z"))
        XCTAssertFalse(data.assignments[0].conflicts.isEmpty, "two sources that disagree and neither has changed are shown to you")
    }

    func testAChangedDeadlineIsFollowedAndRecorded() {
        var data = newData()
        apply(payload([item { $0.due = "2026-12-18T12:00" }]), to: &data)
        let run = apply(payload([item { $0.due = "2026-12-20T12:00" }]), to: &data, at: now.addingTimeInterval(3600))
        XCTAssertEqual(run.updated, 1)
        XCTAssertEqual(data.assignments[0].dueDate, ISO8601DateFormatter().date(from: "2026-12-20T20:00:00Z"))
        XCTAssertNotNil(data.assignments[0].source(.browserExtension)?.dueChangedAt)
    }

    // MARK: Safety of what arrives

    func testAnImportThatSuddenlyEmptiesManyAssignmentsIsNotBelieved() {
        var data = newData()
        let ids = (0..<20).map { String(8100000 + $0) }
        apply(payload(ids.map { id in item(id) { $0.title = "Task \(id)"; $0.description = "Instructions"; $0.descriptionComplete = true; $0.resources = link } }), to: &data)
        let run = apply(payload(ids.map { id in item(id) { $0.title = "Task \(id)"; $0.descriptionComplete = true; $0.absent = ["description", "resources"] } }), to: &data, at: now.addingTimeInterval(60))
        XCTAssertTrue(data.assignments.allSatisfy { $0.details == "Instructions" && $0.resources.count == 1 })
        XCTAssertEqual(run.status, .partial)
        XCTAssertTrue(run.message.contains("Nothing was removed"))
    }

    func testMisleadingAbsentClaimsAreBoundedAndHarmless() {
        var data = newData()
        apply(payload([item { $0.description = "Whole."; $0.descriptionComplete = true; $0.resources = link }]), to: &data)
        apply(payload([item { $0.descriptionComplete = true; $0.absent = ["title", "dueDate", "grade", "<script>", String(repeating: "x", count: 5000)] }]), to: &data)
        XCTAssertEqual(data.assignments[0].title, "Essay")
        XCTAssertNotNil(data.assignments[0].dueDate)
        XCTAssertEqual(data.assignments[0].details, "Whole.")
    }
}
