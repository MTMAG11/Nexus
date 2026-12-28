import XCTest
@testable import NexusCore

/// Course-page imports: what they add, what they must never overwrite, and the whole path into the database.
final class SchoologySyncTests: XCTestCase {
    private let now = ISO8601DateFormatter().date(from: "2026-12-15T12:00:00Z")!
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return c
    }()

    private func item(_ id: String, _ title: String = "Essay", _ change: (inout ImportPayload.Item) -> Void = { _ in }) -> ImportPayload.Item {
        var item = ImportPayload.Item(title: title)
        item.schoologyId = id
        item.due = "2026-12-18"
        item.url = "https://school.schoology.com/assignment/\(id)"
        item.courseId = "7100"
        item.host = "school.schoology.com"
        change(&item)
        return item
    }

    private func payload(_ items: [ImportPayload.Item], courses: [ImportPayload.CourseInfo] = [
        ImportPayload.CourseInfo(id: "7100", name: "World History", section: "HIST1-S1-A")
    ]) -> ImportPayload {
        ImportPayload(format: ImportPayload.formatName, formatVersion: 1, courses: courses, assignments: items)
    }

    @discardableResult
    private func apply(_ payload: ImportPayload, to data: inout AppData, at time: Date? = nil) -> SyncRun {
        ExtensionImport.apply(payload, to: &data, now: time ?? now, calendar: calendar)
    }

    private func feedRecord(_ data: inout AppData, id: String = "8000002", title: String = "Essay", details: String? = nil) {
        var reconciler = Reconciler(now: now, calendar: calendar)
        let feed = ImportedAssignment(source: .ical, title: title, schoologyID: id, icalUID: "uid-\(id)", details: details,
                                      due: DueValue(date: SchoolTime.parse("2026-12-18", zone: nil)!.due.date, hasTime: false))
        reconciler.apply(feed, to: &data)
    }

    func testCoursePagesEnrichTheFeedRecordInsteadOfAddingAnother() {
        var data = AppData()
        feedRecord(&data)
        XCTAssertEqual(data.assignments[0].courseName, "")
        let run = apply(payload([item("8000002") {
            $0.folder = ["Unit 1", "Homework"]
            $0.category = "Major Assessment"
            $0.period = "S1"
            $0.submission = "submitted"
            $0.grade = "18/20"
            $0.description = "The whole thing."
            $0.descriptionComplete = true
        }]), to: &data)
        XCTAssertEqual(data.assignments.count, 1)
        XCTAssertEqual(run.added, 0)
        let a = data.assignments[0]
        XCTAssertEqual(a.courseName, "World History")
        XCTAssertEqual(a.school?.folder, ["Unit 1", "Homework"])
        XCTAssertEqual(a.school?.submission, .submitted)
        XCTAssertEqual(a.school?.grade, "18/20")
        XCTAssertTrue(a.isAssessment)
        XCTAssertFalse(a.isCompleted, "Schoology's status never completes work unless you ask for that")
        XCTAssertTrue(a.awaitingYourTick)
    }

    func testRepeatedSyncsChangeNothing() {
        var data = AppData()
        let sync = payload([item("8000002") { $0.category = "Homework"; $0.checkedAt = "2026-12-15T12:00:00Z" }])
        XCTAssertEqual(apply(sync, to: &data).added, 1)
        var again = sync
        again.assignments[0].checkedAt = "2026-12-16T09:00:00Z"
        let run = apply(again, to: &data, at: now.addingTimeInterval(86400))
        XCTAssertEqual([run.added, run.updated, run.unchanged], [0, 0, 1])
        XCTAssertEqual(data.courses.count, 1)
        XCTAssertNil(data.assignments[0].updatedBySyncAt)
        XCTAssertEqual(ExtensionImport.preview(again, against: data, now: now, calendar: calendar), ["synced"])
    }

    func testAPreviewNeverReplacesTheWholeDescription() {
        var data = AppData()
        apply(payload([item("8000002") { $0.description = "Read pages 1 to 20. Answer."; $0.descriptionComplete = true }]), to: &data)
        apply(payload([item("8000002") { $0.description = "Read pages…" }]), to: &data)
        XCTAssertEqual(data.assignments[0].details, "Read pages 1 to 20. Answer.")
        XCTAssertFalse(data.assignments[0].hasPreviewOnly)

        var other = AppData()
        feedRecord(&other, details: "The feed gives the full instructions for this one.")
        apply(payload([item("8000002") { $0.description = "The feed gives…" }]), to: &other)
        XCTAssertEqual(other.assignments[0].details, "The feed gives the full instructions for this one.")
    }

    func testMissingValuesEraseNothing() {
        var data = AppData()
        apply(payload([item("8000002") { $0.submission = "late"; $0.grade = "5/10"; $0.category = "Tests" }]), to: &data)
        apply(payload([item("8000002") { $0.submission = "something new"; $0.category = "" }]), to: &data)
        XCTAssertEqual(data.assignments[0].school?.submission, .late)
        XCTAssertEqual(data.assignments[0].school?.grade, "5/10")
        XCTAssertEqual(data.assignments[0].school?.category, "Tests")
    }

    func testMarkingDoneOnHandInHappensOnceAndOnlyWhenChosen() {
        var data = AppData()
        apply(payload([item("8000002") { $0.submission = "missing" }, item("8000003", "Quiz") { $0.grade = "9/10" }]), to: &data)
        data.preferences.completeWhenSubmitted = true
        apply(payload([item("8000002") { $0.submission = "submitted" }, item("8000003", "Quiz") { $0.grade = "10/10" }]), to: &data)
        XCTAssertTrue(data.assignments[0].isCompleted)
        XCTAssertFalse(data.assignments[1].isCompleted, "a grade is not a hand-in")
        data.assignments[0].completedAt = nil
        apply(payload([item("8000002") { $0.submission = "submitted" }]), to: &data)
        XCTAssertFalse(data.assignments[0].isCompleted, "reopening it sticks")
    }

    func testHandedInWorkStaysOpenButIsNotCalledLateAndGradedWorkIsSettled() {
        var data = AppData()
        apply(payload([item("8000002") { $0.due = "2026-12-10"; $0.submission = "submitted" },
                       item("8000003", "Lab") { $0.due = "2026-12-10"; $0.submission = "missing"; $0.checkedAt = "2026-12-12T10:00:00Z" },
                       item("8000004", "Quiz") { $0.due = "2026-12-10"; $0.grade = "1/1" }]), to: &data)
        let late = Set(data.assignments.filter { $0.isOverdue(now: now, calendar: calendar) }.map(\.title))
        XCTAssertEqual(late, ["Lab"], "only an empty drop box seen after the deadline is late; handed in or graded work is not")
        XCTAssertTrue(data.assignments.first { $0.title == "Essay" }!.awaitingYourTick, "handed-in work waits for your tick, still open")
        XCTAssertTrue(data.assignments.allSatisfy { $0.isOpen }, "nothing is finished for you")
    }

    /// The rule both products share: the extension's tests run the same file.
    func testStatusVectorsMatchTheExtension() throws {
        let url = URL(fileURLWithPath: here(#filePath)).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Contracts/status-vectors.json")
        let vec = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
        let iso = ISO8601DateFormatter(); let at = iso.date(from: vec["now"] as! String)!
        for c in vec["cases"] as! [[String: Any]] {
            var data = AppData()
            let hours = { (h: Double) in iso.string(from: at.addingTimeInterval(h * 3600)) }
            let due = (c["dueHours"] as? Double).map(hours)
            apply(payload([item("9001") {
                $0.due = due
                if let s = c["submission"] as? String { $0.submission = s }
                if let g = c["grade"] as? String { $0.grade = g }
                if c["listedOverdueHoursAgo"] != nil { $0.overdue = true }
                $0.missing = c["reportedMissing"] as? Bool; $0.settled = c["reportedGraded"] as? Bool
                if let k = c["checkedHours"] as? Double { $0.checkedAt = hours(k) }
            }]), to: &data, at: at.addingTimeInterval(-3600 * 24 * 30))
            let name = c["name"] as! String
            // Read again later by a page that has no Overdue box, and once more: evidence does not wear off.
            for d in [20.0, 1] { apply(payload([item("9001") { $0.due = due }]), to: &data, at: at.addingTimeInterval(-86400 * d)) }
            if c["completed"] as? Bool == true { data.assignments[0].completedAt = at }
            if c["expect"] as? String == "unverified" { XCTAssertTrue(data.assignments[0].isUnverifiedPast, name) }; if c["overdue"] as? Bool == true { XCTAssertFalse(data.assignments[0].isUnverifiedPast, name) }
            XCTAssertEqual(data.assignments[0].isOverdue(now: at, calendar: calendar), c["overdue"] as? Bool, name)
        }
    }

    /// Every list and count that a student sees says the same about work past its deadline: missing, overdue, handed in, or not known.
    func testEveryListAgreesAboutLateWork() {
        var data = AppData()
        apply(payload([item("9101", "Reported") { $0.due = nil; $0.missing = true }, item("9102", "Listed") { $0.due = "2026-12-05"; $0.overdue = true }, item("9103", "Silent") { $0.due = "2026-12-05" },
                       item("9104", "Turned in") { $0.due = "2026-12-05"; $0.submission = "submitted" }, item("9105", "Ahead")]), to: &data, at: at("2026-12-03"))
        for d in ["2026-12-15", "2027-02-15"] {
            let when = at(d), groups = AssignmentGroup.make(data.assignments, filter: .open, now: when, calendar: calendar), list = WorkList.groups(WorkList.items(data, now: when, calendar: calendar), now: when, calendar: calendar)
            func desk(_ k: AssignmentGroup.Kind) -> [String] { groups.first { $0.kind == k }?.items.map(\.title).sorted() ?? [] }; func phone(_ k: WorkSection.Kind) -> [String] { list.first { $0.kind == k }?.items.map(\.title).sorted() ?? [] }
            XCTAssertEqual(desk(.overdue), ["Listed", "Reported"], d); XCTAssertEqual(phone(.overdue), ["Listed", "Reported"], d)
            XCTAssertTrue(desk(.unknown).contains("Silent")); XCTAssertEqual(desk(.unknown), phone(.past), d); XCTAssertEqual(desk(.settled), ["Turned in"]); XCTAssertEqual(phone(.settled), ["Turned in"]); XCTAssertEqual(desk(.today), [])
            XCTAssertEqual(groups.first { $0.kind == .overdue }?.title, "Missing or overdue"); XCTAssertEqual(list.first { $0.kind == .overdue }?.title, "Missing or overdue")
            XCTAssertEqual(MenuBarState.make(data, now: when, calendar: calendar).overdue, 2, d); XCTAssertEqual(AssignmentFilter.allCases.filter { f in data.assignments.contains { $0.title == "Reported" && f.includes($0, now: when, calendar: calendar) } }, [.open, .overdue])
        }
    }
    private func at(_ day: String) -> Date { ISO8601DateFormatter().date(from: day + "T12:00:00Z")! }

    /// Listed as overdue, then given a later deadline: what was said about the old one does not count for the new.
    func testAnOverdueListingEndsWithALaterDeadline() {
        var data = AppData(); func give(_ due: String, _ overdue: Bool?) { apply(payload([item("8000002") { $0.due = due; $0.overdue = overdue }]), to: &data) }
        give("2026-12-01", true); give("2026-12-01", nil); XCTAssertEqual(data.assignments[0].source(.browserExtension)?.outstanding, true); XCTAssertTrue(data.assignments[0].isOverdue(now: now, calendar: calendar))
        give("2026-12-08", nil); XCTAssertNil(data.assignments[0].source(.browserExtension)?.outstanding); XCTAssertFalse(data.assignments[0].isOverdue(now: now, calendar: calendar))
    }

    func testTheSchoolTimeZoneFromTheExtensionFillsAnEmptyChoiceOnly() {
        var data = AppData()
        var p = payload([item("8000002")]); p.schoolTimeZone = "America/Chicago"
        apply(p, to: &data)
        XCTAssertEqual(data.preferences.schoolTimeZone, "America/Chicago")
        p.schoolTimeZone = "Europe/Paris"; apply(p, to: &data)
        XCTAssertEqual(data.preferences.schoolTimeZone, "America/Chicago", "a zone already chosen is not replaced")
        var other = AppData(); p.schoolTimeZone = "Not/AZone"; apply(p, to: &other)
        XCTAssertNil(other.preferences.schoolTimeZone, "a name that is not a time zone is ignored")
    }

    func testCoursesJoinByIdOrNameAndSectionButSeparateSectionsStayApart() {
        var data = AppData()
        _ = CourseDirectory.findOrCreate("World History : HIST1-S1-A", in: &data, now: now)
        apply(payload([item("8000002")]), to: &data)
        XCTAssertEqual(data.courses.count, 1, "the name an older version used is the same course")
        XCTAssertEqual(data.courses[0].schoologyIDs, ["7100"])
        apply(payload([item("8000009", "Other") { $0.courseId = "7300" }],
                      courses: [ImportPayload.CourseInfo(id: "7300", name: "World History", section: "HIST1-S2-B")]), to: &data)
        XCTAssertEqual(data.courses.count, 2)
        XCTAssertNotEqual(data.assignments[0].courseID, data.assignments[1].courseID)
    }

    func testCourseCoverageIsRecorded() {
        var data = AppData()
        apply(payload([item("8000002")], courses: [ImportPayload.CourseInfo(id: "7100", name: "World History", complete: false,
                                                                           scannedAt: "2026-12-15T12:00:00Z", warnings: ["A folder was locked."])]), to: &data)
        XCTAssertEqual(data.courses[0].scanComplete, false)
        XCTAssertEqual(data.courses[0].scanWarnings, ["A folder was locked."])
        XCTAssertNotNil(data.courses[0].lastScannedAt)
    }

    func testAnotherSchoolsIdIsADifferentAssignment() {
        var data = AppData()
        apply(payload([item("8000002")]), to: &data)
        apply(payload([item("8000002", "Something else") {
            $0.host = "other.schoology.com"
            $0.url = "https://other.schoology.com/assignment/8000002"
            $0.courseId = "9900"
        }], courses: [ImportPayload.CourseInfo(id: "9900", name: "Art")]), to: &data)
        XCTAssertEqual(data.assignments.count, 2)
    }

    func testHeadingButtonTextIsRemovedFromTitles() {
        var data = AppData()
        apply(payload([item("8000002", "Final Exam 0 lesson plans")]), to: &data)
        XCTAssertEqual(data.assignments[0].title, "Final Exam")
    }

    func testAssessmentFollowsTheCategoryUnlessYouSayOtherwise() {
        func isAssessment(_ category: String?, _ override: Bool? = nil) -> Bool {
            var a = Assignment(title: "x")
            var info = SchoologyInfo()
            info.category = category
            a.school = info
            a.assessmentOverride = override
            return a.isAssessment
        }
        XCTAssertTrue(isAssessment("Summative Assessments"))
        XCTAssertTrue(isAssessment("Tests"))
        XCTAssertTrue(isAssessment("Quiz"))
        XCTAssertFalse(isAssessment("Home and Class Work"))
        XCTAssertFalse(isAssessment("Quizzes, projects and assignments"))
        XCTAssertFalse(isAssessment(nil))
        XCTAssertTrue(isAssessment("Homework", true))
        XCTAssertFalse(isAssessment("Tests", false))
    }

    func testUndoingANewAssignmentKeepsItOnceASyncHasFoundIt() {
        var before = AppData()
        var after = before
        var made = Assignment(title: "Essay", dueDate: SchoolTime.parse("2026-12-18", zone: nil)!.due.date)
        made.schoologyID = "8000002"
        after.assignments.append(made)
        var current = after
        apply(payload([item("8000002")]), to: &current)
        XCTAssertFalse(current.assignments[0].sources.isEmpty)
        UndoChange(before: before, after: after).revert(&current)
        XCTAssertEqual(current.assignments.count, 1)
        // Without a sync in between, undo still removes it.
        before.assignments = []
        var untouched = after
        UndoChange(before: before, after: after).revert(&untouched)
        XCTAssertTrue(untouched.assignments.isEmpty)
    }

    func testHostileValuesAreDropped() {
        var data = AppData()
        apply(payload([item("8000002") {
            $0.url = "https://evil.example/assignment/8000002"
            $0.host = "evil.example"
            $0.courseId = "../../x"
            $0.folder = Array(repeating: String(repeating: "a", count: 999), count: 40)
            $0.resources = [ResourceLink(title: "bad", url: "javascript:alert(1)"), ResourceLink(title: "ok", url: "https://example.com/a")]
        }]), to: &data)
        let a = data.assignments[0]
        XCTAssertNil(a.url)
        XCTAssertNil(a.school?.host)
        XCTAssertNil(a.school?.courseID)
        XCTAssertEqual(a.school?.folder?.count, 10)
        XCTAssertEqual(a.school?.folder?.first?.count, 200)
        XCTAssertEqual(a.resources.map(\.url), ["https://example.com/a"])
    }

    /// Extension payload → native messaging request → inbox → reconciliation → SQLite → the lists the app shows.
    /// The payload is the one the extension's own test produces from made-up Schoology pages.
    func testWholePipelineFromTheExtensionsPayload() throws {
        // Shared/Tests/NexusCoreTests/<this file>: four levels up is the repository root, where the extension lives.
        let root = URL(fileURLWithPath: here(#filePath)).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let script = try String(contentsOf: root.appendingPathComponent("NexusExtension/tests/fixtures/sync-payload.js"), encoding: .utf8)
        let start = try XCTUnwrap(script.range(of: "payload = "))
        let json = String(script[start.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines).dropLast()

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("nexus-pipeline-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let database = folder.appendingPathComponent("nexus.sqlite")
        let inbox = folder.appendingPathComponent("Inbox")

        let store = try Store(url: database)
        try store.mutate {
            $0.preferences.schoolTimeZone = "America/Los_Angeles"
            feedRecord(&$0, id: "8000002", title: "Read the chapter")
        }

        // A fresh bridge reads the database each time, as after a restart.
        let request = Data("{\"type\":\"import\",\"payload\":\(json)}".utf8)
        let reply = BridgeHost.handle(request, database: database, inbox: inbox, now: now)
        XCTAssertTrue(reply.ok, reply.error ?? "")
        XCTAssertEqual(reply.queued, 5)
        let batch = try XCTUnwrap(reply.batch)
        XCTAssertEqual(Inbox.receipt(for: batch, in: inbox).status, .queued)

        Inbox.process(inbox) { payload in
            try store.mutate { ExtensionImport.apply(payload, to: &$0, now: now, calendar: calendar) }
        }
        XCTAssertEqual(Inbox.receipt(for: batch, in: inbox).status, .imported)

        let saved = try Store(url: database).data
        XCTAssertEqual(saved.assignments.count, 5, "the feed's record was enriched, not duplicated")
        XCTAssertEqual(saved.courses.map(\.name), ["World History"])
        XCTAssertTrue(saved.assignments.allSatisfy { $0.courseName == "World History" })
        let chapter = try XCTUnwrap(saved.assignments.first { $0.schoologyID == "8000002" })
        XCTAssertEqual(chapter.school?.submission, .submitted)
        XCTAssertEqual(chapter.details, "Read pages 1 to 20.\nAnswer the questions.")
        XCTAssertEqual(chapter.dueDate, ISO8601DateFormatter().date(from: "2026-12-18T20:00:00Z"))
        XCTAssertTrue(chapter.conflicts.isEmpty)
        let assessments = AssignmentGroup.make(saved.assignments, filter: .open, assessmentsOnly: true, now: now, calendar: calendar)
        XCTAssertEqual(assessments.flatMap { $0.items.map(\.title) }.sorted(), ["Read the chapter", "Unit test"])

        let second = BridgeHost.handle(Data("{\"type\":\"preview\",\"payload\":\(json)}".utf8), database: database, inbox: inbox, now: now)
        XCTAssertEqual(second.statuses, Array(repeating: "synced", count: 5))
    }
}
