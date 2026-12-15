import XCTest
@testable import NexusCore

final class WorkloadTests: XCTestCase {
    private var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        c.firstWeekday = 2
        return c
    }()
    /// Tuesday 15 December 2026, 9:00 in Los Angeles.
    private lazy var now = at(2026, 12, 15, 9, 0)

    private func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int = 0) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }
    private func assignment(_ title: String, due: Date, minutes: Int? = nil, hasTime: Bool = true) -> Assignment {
        var a = Assignment(title: title, dueDate: due, hasTime: hasTime)
        a.estimatedMinutes = minutes
        return a
    }

    func testUnknownEffortIsNotZero() {
        var data = AppData()
        data.assignments = [assignment("A", due: at(2026, 12, 16, 12), minutes: 60), assignment("B", due: at(2026, 12, 16, 12))]
        let items = Workload.items(data, now: now, calendar: cal)
        XCTAssertEqual(items.map(\.remainingMinutes), [60, nil])
        let day = Workload.days(data, from: now, count: 3, now: now, calendar: cal)[1]
        XCTAssertEqual(day.dueMinutes, 60)
        XCTAssertEqual(day.unknownCount, 1)
        XCTAssertEqual(items.last?.estimate.basis, .unknown)
    }

    func testEstimatesComeFromYouThenHistoryThenYourDefaults() {
        var data = AppData()
        let course = Course(name: "Bio", colorHex: "#000000")
        data.courses = [course]
        func done(_ minutes: Int) -> Assignment {
            var a = assignment("done", due: at(2026, 12, 1, 12), minutes: minutes); a.courseID = course.id; a.completedAt = at(2026, 12, 1, 10); return a
        }
        var target = assignment("new", due: at(2026, 12, 20, 12)); target.courseID = course.id
        data.assignments = [done(30), done(45), target]
        XCTAssertEqual(EffortEstimator.estimate(for: target, in: data).basis, .unknown, "two samples are too few to guess from")
        data.assignments.append(done(60))
        let guess = EffortEstimator.estimate(for: target, in: data)
        XCTAssertEqual(guess.minutes, 45)
        XCTAssertEqual(guess.basis, .history(samples: 3))
        XCTAssertTrue(guess.explanation.contains("3 similar"))
        target.estimatedMinutes = 90
        XCTAssertEqual(EffortEstimator.estimate(for: target, in: data).basis, .yours)
        var other = AppData()
        other.preferences.defaultEstimates = ["assignment": 30]
        XCTAssertEqual(EffortEstimator.estimate(for: assignment("x", due: now), in: other).basis, .assumed)
    }

    func testAvailabilityIsNotJustFreeCalendarTime() {
        let data = AppData() // standard: weekdays 16:00-21:00
        let slots = Workload.freeSlots(from: at(2026, 12, 15, 0), to: at(2026, 12, 16, 0), data: data, busy: [], calendar: cal)
        XCTAssertEqual(slots.map { $0.duration / 3600 }, [5])
        let busy = [DateInterval(start: at(2026, 12, 15, 17), end: at(2026, 12, 15, 18))]
        let withEvent = Workload.freeSlots(from: at(2026, 12, 15, 0), to: at(2026, 12, 16, 0), data: data, busy: busy, calendar: cal)
        XCTAssertEqual(withEvent.map { $0.duration / 3600 }, [1, 3])
        // The window starts no earlier than now.
        let late = Workload.freeSlots(from: at(2026, 12, 15, 19), to: at(2026, 12, 16, 0), data: data, busy: [], calendar: cal)
        XCTAssertEqual(late.map { $0.duration / 3600 }, [2])
    }

    func testCustomAvailabilityAndWeekends() {
        var data = AppData()
        data.preferences.availability = WeeklyAvailability(days: [7: [.init(startMinute: 9 * 60, endMinute: 12 * 60)]])
        let saturday = Workload.freeSlots(from: at(2026, 12, 19, 0), to: at(2026, 12, 20, 0), data: data, busy: [], calendar: cal)
        XCTAssertEqual(saturday.map { $0.duration / 3600 }, [3])
        XCTAssertTrue(Workload.freeSlots(from: at(2026, 12, 15, 0), to: at(2026, 12, 16, 0), data: data, busy: [], calendar: cal).isEmpty)
    }

    func testThreeHoursAgainstTwoHoursOfAvailabilityIsExplained() {
        var data = AppData()
        data.preferences.availability = WeeklyAvailability(days: [3: [.init(startMinute: 16 * 60, endMinute: 18 * 60)]])
        data.assignments = [assignment("Essay", due: at(2026, 12, 15, 23, 59), minutes: 180)]
        let warnings = Workload.warnings(data, now: now, calendar: cal)
        let w = warnings.first { $0.kind == .notEnoughTime }
        XCTAssertNotNil(w)
        XCTAssertTrue(w!.message.contains("3 h of work"), w!.message)
        XCTAssertTrue(w!.message.contains("only 2 h"), w!.message)
        XCTAssertFalse(w!.message.contains("default working hours"), "chosen hours are not described as assumptions")
        XCTAssertTrue(Workload.days(data, from: now, count: 1, now: now, calendar: cal)[0].isOverloaded)
    }

    func testDefaultHoursAreSaidToBeDefaults() {
        var data = AppData()
        data.assignments = [assignment("Big", due: at(2026, 12, 15, 23, 59), minutes: 600)]
        XCTAssertTrue(Workload.warnings(data, now: now, calendar: cal).first { $0.kind == .notEnoughTime }!.message.contains("default working hours"))
    }

    func testAnAchievableLoadRaisesNoOverload() {
        var data = AppData()
        data.assignments = [assignment("Small", due: at(2026, 12, 16, 12), minutes: 45)]
        XCTAssertTrue(Workload.warnings(data, now: now, calendar: cal).filter { $0.kind == .notEnoughTime }.isEmpty)
    }

    func testDemandAccumulatesAcrossDeadlines() {
        var data = AppData()
        // Tuesday 5 h free, Wednesday 5 h free. 4 h due Tuesday and 7 h due Wednesday cannot both fit.
        data.assignments = [assignment("A", due: at(2026, 12, 15, 23, 59), minutes: 240), assignment("B", due: at(2026, 12, 16, 23, 59), minutes: 420)]
        let w = Workload.warnings(data, now: now, calendar: cal).filter { $0.kind == .notEnoughTime }
        XCTAssertEqual(w.count, 1)
        XCTAssertTrue(w[0].message.contains("11 h"), w[0].message)
    }

    func testAssessmentsCloseTogetherAreFlagged() {
        var data = AppData()
        var a = assignment("History exam", due: at(2026, 12, 17, 9), minutes: 120); a.assessmentOverride = true
        var b = assignment("Bio test", due: at(2026, 12, 18, 9), minutes: 120); b.assessmentOverride = true
        data.assignments = [a, b]
        XCTAssertTrue(Workload.warnings(data, now: now, calendar: cal).contains { $0.kind == .assessmentsCluster })
    }

    func testBigWorkWithNothingScheduledIsFlaggedAndScheduledWorkIsNot() {
        var data = AppData()
        let big = assignment("Project", due: at(2026, 12, 22, 12), minutes: 240)
        data.assignments = [big]
        XCTAssertTrue(Workload.warnings(data, now: now, calendar: cal).contains { $0.kind == .noPreparation })
        var session = WorkSession(start: at(2026, 12, 17, 16), end: at(2026, 12, 17, 18)); session.assignmentID = big.id
        data.workSessions = [session]
        XCTAssertFalse(Workload.warnings(data, now: now, calendar: cal).contains { $0.kind == .noPreparation })
    }

    func testOverdueWorkCompetingWithUpcomingIsExplained() {
        var data = AppData()
        data.assignments = [assignment("Late", due: at(2026, 12, 14, 9), minutes: 60), assignment("Soon", due: at(2026, 12, 16, 9), minutes: 60)]
        XCTAssertTrue(Workload.warnings(data, now: now, calendar: cal).contains { $0.kind == .overdueCompeting })
    }

    func testUnknownEffortIsReportedAsAMinimum() {
        var data = AppData()
        data.assignments = [assignment("No idea", due: at(2026, 12, 16, 9))]
        XCTAssertTrue(Workload.warnings(data, now: now, calendar: cal).contains { $0.kind == .unknownEffort })
    }

    // MARK: Sessions

    func testSeveralSessionsReduceRemainingEffortOnlyWhenCompleted() {
        var data = AppData()
        let a = assignment("Essay", due: at(2026, 12, 18, 12), minutes: 120)
        data.assignments = [a]
        var done = WorkSession(start: at(2026, 12, 14, 16), end: at(2026, 12, 14, 17)); done.assignmentID = a.id; done.completedAt = at(2026, 12, 14, 17)
        var actual = WorkSession(start: at(2026, 12, 13, 16), end: at(2026, 12, 13, 17)); actual.assignmentID = a.id; actual.completedAt = at(2026, 12, 13, 17); actual.actualMinutes = 20
        var ahead = WorkSession(start: at(2026, 12, 16, 16), end: at(2026, 12, 16, 17)); ahead.assignmentID = a.id
        data.workSessions = [done, actual, ahead]
        let item = Workload.items(data, now: now, calendar: cal)[0]
        XCTAssertEqual(item.workedMinutes, 80)
        XCTAssertEqual(item.remainingMinutes, 40)
        XCTAssertEqual(item.scheduledMinutes, 60)
    }

    func testMovingASessionNeverChangesTheDeadline() {
        var data = AppData()
        let a = assignment("Essay", due: at(2026, 12, 18, 12), minutes: 60)
        data.assignments = [a]
        var s = WorkSession(start: at(2026, 12, 16, 16), end: at(2026, 12, 16, 17)); s.assignmentID = a.id
        data.workSessions = [s]
        data.workSessions[0].start = at(2026, 12, 17, 18); data.workSessions[0].end = at(2026, 12, 17, 19)
        data.workSessions[0].deletedAt = now
        XCTAssertEqual(data.assignments[0].dueDate, at(2026, 12, 18, 12))
    }

    func testTheDeadlineStaysTheSameInstantWhenTheMacTimeZoneChanges() {
        var data = AppData()
        let due = at(2026, 12, 16, 12)
        data.assignments = [assignment("A", due: due, minutes: 60)]
        var tokyo = cal; tokyo.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        let a = Workload.items(data, now: now, calendar: cal)[0]
        let b = Workload.items(data, now: now, calendar: tokyo)[0]
        XCTAssertEqual(Workload.deadline(a.due, hasTime: true, calendar: cal), Workload.deadline(b.due, hasTime: true, calendar: tokyo))
    }

    func testADeadlineChangeMovesTheWarnings() {
        var data = AppData()
        data.assignments = [assignment("A", due: at(2026, 12, 15, 20), minutes: 360)]
        XCTAssertTrue(Workload.warnings(data, now: now, calendar: cal).contains { $0.kind == .notEnoughTime })
        data.assignments[0].dueDate = at(2026, 12, 22, 20)
        XCTAssertFalse(Workload.warnings(data, now: now, calendar: cal).contains { $0.kind == .notEnoughTime })
    }

    // MARK: Planner

    func testSuggestionsStayInFreeTimeBeforeTheDeadlineAndChangeNothing() {
        var data = AppData()
        data.assignments = [assignment("Essay", due: at(2026, 12, 17, 12), minutes: 150)]
        data.events = [EventItem(title: "Soccer", start: at(2026, 12, 15, 16), end: at(2026, 12, 15, 18))]
        let before = data
        let plan = Planner.suggest(data, now: now, calendar: cal)
        XCTAssertEqual(data, before)
        XCTAssertEqual(plan.suggestions.map(\.minutes).reduce(0, +), 150)
        XCTAssertTrue(plan.suggestions.allSatisfy { $0.minutes <= 60 && $0.start >= at(2026, 12, 15, 18) && $0.end <= at(2026, 12, 17, 12) })
        XCTAssertTrue(plan.unplaced.isEmpty)
        XCTAssertTrue(plan.suggestions[0].reason.contains("Due"))
    }

    func testSuggestionsNeverOverlapEachOtherOrYourSessions() {
        var data = AppData()
        let a = assignment("A", due: at(2026, 12, 16, 22), minutes: 240), b = assignment("B", due: at(2026, 12, 16, 22), minutes: 240)
        data.assignments = [a, b]
        var mine = WorkSession(start: at(2026, 12, 15, 16), end: at(2026, 12, 15, 17)); mine.assignmentID = a.id
        data.workSessions = [mine]
        let plan = Planner.suggest(data, now: now, calendar: cal)
        let all = (plan.suggestions.map { DateInterval(start: $0.start, end: $0.end) }) + [mine.interval]
        for (i, x) in all.enumerated() { for y in all[(i + 1)...] { XCTAssertFalse(x.intersects(y) && x.intersection(with: y)!.duration > 0, "\(x) overlaps \(y)") } }
        XCTAssertEqual(plan.suggestions.filter { $0.itemID == a.id }.map(\.minutes).reduce(0, +), 180, "what is scheduled already counts")
    }

    func testWhatCannotFitIsReportedNotSquashedIn() {
        var data = AppData()
        let a = assignment("Huge", due: at(2026, 12, 15, 23, 59), minutes: 600)
        data.assignments = [a]
        let plan = Planner.suggest(data, now: now, calendar: cal)
        XCTAssertEqual(plan.suggestions.map(\.minutes).reduce(0, +), 120, "the most one item takes in a day")
        XCTAssertEqual(plan.unplaced[a.id], 480)
    }

    func testUnestimatedWorkIsNotPlannedButSaid() {
        var data = AppData()
        data.assignments = [assignment("?", due: at(2026, 12, 17, 12))]
        let plan = Planner.suggest(data, now: now, calendar: cal)
        XCTAssertTrue(plan.suggestions.isEmpty)
        XCTAssertFalse(plan.notes.isEmpty)
    }

    func testAcceptingCreatesLinkedSessions() {
        var data = AppData()
        let a = assignment("Essay", due: at(2026, 12, 17, 12), minutes: 60)
        data.assignments = [a]
        let plan = Planner.suggest(data, now: now, calendar: cal)
        Planner.accept(plan.suggestions, into: &data, now: now)
        XCTAssertEqual(data.workSessions.count, 1)
        XCTAssertEqual(data.workSessions[0].assignmentID, a.id)
        XCTAssertEqual(data.workSessions[0].origin, .suggested)
        XCTAssertTrue(Planner.suggest(data, now: now, calendar: cal).suggestions.isEmpty, "nothing more is needed")
    }

    // MARK: Conflicts

    func testConflictsAreNamed() {
        var data = AppData()
        let a = assignment("Essay", due: at(2026, 12, 16, 12), minutes: 240)
        data.assignments = [a]
        data.events = [EventItem(title: "Dentist", start: at(2026, 12, 15, 16), end: at(2026, 12, 15, 17))]
        var s1 = WorkSession(start: at(2026, 12, 15, 16, 30), end: at(2026, 12, 15, 17, 30)); s1.assignmentID = a.id
        var s2 = WorkSession(start: at(2026, 12, 15, 17), end: at(2026, 12, 15, 18)); s2.assignmentID = a.id
        var late = WorkSession(start: at(2026, 12, 17, 9), end: at(2026, 12, 17, 10)); late.assignmentID = a.id
        data.workSessions = [s1, s2, late]
        let kinds = Set(SessionConflicts.find(data, now: now, calendar: cal).map(\.kind))
        XCTAssertTrue(kinds.isSuperset(of: [.overlapsSession, .overlapsEvent, .afterDeadline, .notEnoughScheduled]), "\(kinds)")
    }

    func testAnUnrealisticDayIsFlagged() {
        var data = AppData()
        for hour in 8..<16 { data.workSessions.append(WorkSession(start: at(2026, 12, 16, hour), end: at(2026, 12, 16, hour + 1))) }
        XCTAssertTrue(SessionConflicts.find(data, now: now, calendar: cal).contains { $0.kind == .overfullDay })
    }

    // MARK: Prioritising

    func testPrioritiesAreExplainedAndNothingIsHidden() {
        var data = AppData()
        data.assignments = [assignment("Far", due: at(2027, 1, 30, 12), minutes: 30), assignment("Today", due: at(2026, 12, 15, 20), minutes: 30), assignment("Late", due: at(2026, 12, 14, 9), minutes: 30)]
        data.tasks = [TaskItem(title: "Undated")]
        let ranked = Prioritizer.rank(data, now: now, calendar: cal)
        XCTAssertEqual(ranked.count, 4)
        XCTAssertEqual(ranked.map(\.item.title), ["Late", "Today", "Far", "Undated"])
        XCTAssertTrue(ranked[0].reasons.contains("overdue"))
        XCTAssertTrue(ranked[1].reasons.contains("due today"))
    }

    func testAManualPickWinsAndIsSaid() {
        var data = AppData()
        var pick = assignment("Pick", due: at(2027, 1, 30, 12), minutes: 30); pick.priorityDay = cal.startOfDay(for: now)
        data.assignments = [pick, assignment("Urgent", due: at(2026, 12, 15, 20), minutes: 30)]
        let ranked = Prioritizer.rank(data, now: now, calendar: cal)
        XCTAssertEqual(ranked[0].item.title, "Pick")
        XCTAssertEqual(ranked[0].reasons.first, "you picked it for today")
    }

    // MARK: Review and menu bar

    func testWeeklyReviewCountsOnlyThatWeek() {
        var data = AppData()
        var a = assignment("Done", due: at(2026, 12, 10, 9), minutes: 30); a.completedAt = at(2026, 12, 9, 10) // previous week
        var b = assignment("Done this week", due: at(2026, 12, 15, 9), minutes: 30); b.completedAt = at(2026, 12, 14, 10)
        let missed = assignment("Missed", due: at(2026, 12, 14, 12), minutes: 30)
        data.assignments = [a, b, missed]
        var s = WorkSession(start: at(2026, 12, 14, 16), end: at(2026, 12, 14, 17)); s.completedAt = at(2026, 12, 14, 17); s.actualMinutes = 45
        let skipped = WorkSession(start: at(2026, 12, 14, 18), end: at(2026, 12, 14, 19))
        data.workSessions = [s, skipped]
        let review = WeeklyReview.review(data, weekOf: now, now: now, calendar: cal)
        XCTAssertEqual(review.completedAssignments, 1)
        XCTAssertEqual(review.sessionsCompleted, 1)
        XCTAssertEqual(review.plannedMinutes, 120)
        XCTAssertEqual(review.workedMinutes, 45)
        XCTAssertEqual(review.missedSessions, 1)
        XCTAssertEqual(review.carriedOver, ["Missed"])
    }

    func testUpcomingWeekSummaryFindsOverloadedDays() {
        var data = AppData()
        data.assignments = [assignment("Huge", due: at(2026, 12, 16, 12), minutes: 900), assignment("Small", due: at(2026, 12, 18, 12), minutes: 30)]
        let up = WeeklyReview.upcoming(data, weekOf: now, now: now, calendar: cal)
        XCTAssertEqual(up.dueCount, 2)
        XCTAssertEqual(up.overloadedDays.count, 1)
        XCTAssertEqual(up.estimatedMinutes, 930)
    }

    func testMenuBarStateNeverClaimsAConnection() {
        var data = AppData()
        data.assignments = [assignment("Soon", due: at(2026, 12, 15, 20), minutes: 30), assignment("Late", due: at(2026, 12, 14, 9), minutes: 30)]
        data.workSessions = [WorkSession(start: at(2026, 12, 15, 8), end: at(2026, 12, 15, 10)), WorkSession(start: at(2026, 12, 15, 16), end: at(2026, 12, 15, 17))]
        let state = MenuBarState.make(data, now: now, calendar: cal)
        XCTAssertEqual(state.nextDeadline?.title, "Soon")
        XCTAssertEqual(state.dueToday, 1)
        XCTAssertEqual(state.overdue, 1)
        XCTAssertNotNil(state.currentSession)
        XCTAssertNotNil(state.nextSession)
        XCTAssertEqual(state.lastSync, "Not synced yet")
        XCTAssertFalse(state.lastSync.lowercased().contains("connected"))
    }

    // MARK: Storage

    func testSessionsPersistAndAnOlderAppRefusesTheFile() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("sessions-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: url) }
        let store = try Store(url: url)
        var session = WorkSession(start: at(2026, 12, 16, 16), end: at(2026, 12, 16, 17))
        session.notes = "Chapter 3"
        try store.mutate { $0.workSessions.append(session) }
        let reopened = try Store(url: url)
        XCTAssertEqual(reopened.data.workSessions.map(\.notes), ["Chapter 3"])
        XCTAssertThrowsError(try Store(url: url, migrations: Array(Migration.all.dropLast())))
    }
}
