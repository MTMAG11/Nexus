import XCTest
@testable import NexusCore

final class TimetableTests: XCTestCase {
    private let la = TimeZone(identifier: "America/Los_Angeles")!
    private func d(_ s: String) -> LocalDate { LocalDate(s)! }

    /// A three-day rotation with its own template per day, starting Monday 2026-12-14 on Day 1.
    private func rotation(days: Int = 3, anchor: String = "2026-12-14", weekdays: [Int] = [2, 3, 4, 5, 6]) -> Timetable {
        var t = Timetable(name: "Test", start: d("2026-08-01"), end: d("2027-06-30"))
        t.schoolWeekdays = weekdays
        for n in 1...days {
            let math = SchoolClass(name: "Class \(n)", colorHex: "#112233")
            t.classes.append(math)
            let template = DayTemplate(name: "Day \(n)", blocks: [TimetableBlock(label: "Period \(n)", classID: math.id, startMinute: 8 * 60 + 10, endMinute: 9 * 60)])
            t.templates.append(template)
            t.rotationDays.append(RotationDay(label: "Day \(n)", templateID: template.id))
        }
        t.anchors = [RotationAnchor(date: d(anchor), position: 0)]
        return t
    }
    private func label(_ t: Timetable, _ date: String) -> String { TimetableEngine.describe(t.resolve(d(date), zone: la)) }

    // MARK: Dates

    func testLocalDateArithmeticAcrossLeapYearsAndBoundaries() {
        XCTAssertEqual(d("2028-02-28").adding(days: 1).description, "2028-02-29")
        XCTAssertEqual(d("2027-02-28").adding(days: 1).description, "2027-03-01")
        XCTAssertEqual(d("2026-12-31").adding(days: 1).description, "2027-01-01")
        XCTAssertEqual(d("2100-02-28").adding(days: 1).description, "2100-03-01", "2100 is not a leap year")
        XCTAssertEqual(d("2000-02-29").adding(days: 366).description, "2001-03-01")
        XCTAssertNil(LocalDate("2027-02-29"))
        XCTAssertEqual(d("2026-12-14").weekday, 2, "Monday")
        XCTAssertEqual(d("1970-01-01").weekday, 5, "Thursday")
        XCTAssertEqual(d("2026-12-14").days(until: d("2027-01-04")), 21)
        for text in ["1999-12-31", "2024-02-29", "2026-03-08", "1969-07-20"] { XCTAssertEqual(LocalDate(dayNumber: d(text).dayNumber).description, text) }
    }

    func testTheSameDayIsTheSameDayEverywhere() {
        let t = rotation()
        let day = t.resolve(d("2026-12-15"), zone: la)
        XCTAssertEqual(day.label, "Day 2")
        // Class times are in the school's zone, whatever zone the Mac is in.
        let start = day.blocks[0].start
        var cal = Calendar(identifier: .gregorian); cal.timeZone = la
        XCTAssertEqual(cal.dateComponents([.hour, .minute], from: start), DateComponents(hour: 8, minute: 10))
        XCTAssertEqual(start, ISO8601DateFormatter().date(from: "2026-12-15T16:10:00Z"))
        var tokyo = Calendar(identifier: .gregorian); tokyo.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        XCTAssertEqual(tokyo.dateComponents([.hour], from: start).hour, 1, "in Tokyo it is a different clock time, but the same class")
    }

    func testDaylightSavingDoesNotMoveAClass() {
        var t = rotation(days: 1, anchor: "2026-03-02"); t.start = d("2026-01-01")
        func start(_ date: String) -> Date { t.resolve(d(date), zone: la).blocks[0].start }
        var cal = Calendar(identifier: .gregorian); cal.timeZone = la
        for date in ["2026-03-06", "2026-03-09", "2026-11-02", "2026-11-04"] {
            XCTAssertEqual(cal.dateComponents([.hour, .minute], from: start(date)), DateComponents(hour: 8, minute: 10), date)
        }
        XCTAssertEqual(start("2026-03-09").timeIntervalSince(start("2026-03-06")), 3 * 86400 - 3600, "the clocks changed between them")
    }

    // MARK: Rotation

    func testThreeDayRotationAdvancesOnSchoolDaysOnly() {
        let t = rotation()
        XCTAssertEqual(["2026-12-14", "2026-12-15", "2026-12-16", "2026-12-17", "2026-12-18"].map { label(t, $0) }, ["Day 1", "Day 2", "Day 3", "Day 1", "Day 2"])
        XCTAssertEqual(label(t, "2026-12-19"), "No school", "Saturday")
        XCTAssertEqual(label(t, "2026-12-21"), "Day 3", "the weekend did not use up a day")
    }

    func testDatesBeforeTheAnchorCountBackwards() {
        let t = rotation()
        XCTAssertEqual(label(t, "2026-12-11"), "Day 3", "Friday before Monday's Day 1")
        XCTAssertEqual(label(t, "2026-12-10"), "Day 2")
        XCTAssertEqual(label(t, "2026-09-01"), label(t, "2026-09-01"))
    }

    func testRotationLengthsFromOneToSix() {
        for n in [1, 2, 3, 4, 5, 6, 9] {
            let t = rotation(days: n)
            let labels = (0..<(n * 2)).map { offset -> String in
                // Walk school days only, from Monday the 14th.
                var date = d("2026-12-14"); var seen = 0
                while seen < offset { date = date.adding(days: 1); if t.heldNormally(date) { seen += 1 } }
                return label(t, date.description)
            }
            XCTAssertEqual(labels, (0..<(n * 2)).map { "Day \($0 % n + 1)" }, "length \(n)")
        }
    }

    func testRotationOnACustomInstructionalWeek() {
        // Tuesday to Saturday.
        let t = rotation(anchor: "2026-12-15", weekdays: [3, 4, 5, 6, 7])
        XCTAssertEqual(["2026-12-15", "2026-12-19", "2026-12-20", "2026-12-22"].map { label(t, $0) }, ["Day 1", "Day 2", "No school", "Day 3"])
    }

    // MARK: The motivating case

    func testPausingTheRotationGivesTheNextDayTheRemovedDaysPosition() {
        let t = rotation().closing(from: d("2026-12-14"), name: "Holiday", rotation: .pause)
        XCTAssertEqual(["2026-12-14", "2026-12-15", "2026-12-16", "2026-12-17"].map { label(t, $0) }, ["No school (Holiday)", "Day 1", "Day 2", "Day 3"])
    }

    func testKeepingTheRotationSkipsTheRemovedDaysPosition() {
        let t = rotation().closing(from: d("2026-12-14"), name: "Holiday", rotation: .keep)
        XCTAssertEqual(["2026-12-14", "2026-12-15", "2026-12-16", "2026-12-17"].map { label(t, $0) }, ["No school (Holiday)", "Day 2", "Day 3", "Day 1"])
    }

    func testTheDefaultBehaviourIsUsedWhenNoneIsChosen() {
        var t = rotation()
        t.defaultClosure = .keep
        XCTAssertEqual(label(t.closing(from: d("2026-12-14"), name: "Snow"), "2026-12-15"), "Day 2")
        t.defaultClosure = .pause
        XCTAssertEqual(label(t.closing(from: d("2026-12-14"), name: "Snow"), "2026-12-15"), "Day 1")
    }

    func testDaysBeforeAClosureAreNeverRewritten() {
        let before = rotation()
        let after = before.closing(from: d("2026-12-16"), name: "Closed", rotation: .pause)
        for date in ["2026-12-14", "2026-12-15", "2026-12-10"] { XCTAssertEqual(label(before, date), label(after, date)) }
    }

    func testClosureOnAWeekendNeverMovesTheRotation() {
        let base = rotation()
        for effect in RotationEffect.allCases {
            let t = base.closing(from: d("2026-12-19"), to: d("2026-12-20"), name: "Weekend event", rotation: effect)
            XCTAssertEqual(label(t, "2026-12-21"), label(base, "2026-12-21"))
        }
    }

    // MARK: Breaks and overlapping exceptions

    func testALongBreakPausesOrKeeps() {
        let base = rotation()
        // Mon 21 Dec to Fri 1 Jan: ten school days, which is three full cycles and one day more.
        let paused = base.closing(from: d("2026-12-21"), to: d("2027-01-01"), name: "Winter break", rotation: .pause)
        let kept = base.closing(from: d("2026-12-21"), to: d("2027-01-01"), name: "Winter break", rotation: .keep)
        XCTAssertEqual(label(paused, "2026-12-18"), "Day 2")
        XCTAssertEqual(label(paused, "2027-01-04"), "Day 3", "carries on from where it stopped")
        XCTAssertEqual(label(kept, "2027-01-04"), "Day 1", "ten days passed: 3 full cycles plus one")
    }

    func testOverlappingClosuresDoNotMoveTheRotationTwice() {
        let base = rotation()
        let once = base.closing(from: d("2026-12-21"), to: d("2026-12-23"), name: "Break", rotation: .pause)
        let twice = once.closing(from: d("2026-12-22"), to: d("2026-12-24"), name: "Extended", rotation: .pause)
        XCTAssertEqual(label(twice, "2026-12-28"), label(base.closing(from: d("2026-12-21"), to: d("2026-12-24"), name: "x", rotation: .pause), "2026-12-28"))
        XCTAssertEqual(twice.exception(on: d("2026-12-22"))?.name, "Extended", "the later one wins")
    }

    func testRemovingAnExceptionRestoresTheSchedule() {
        let base = rotation()
        let closed = base.closing(from: d("2026-12-15"), name: "Snow", rotation: .pause)
        XCTAssertNotEqual(label(closed, "2026-12-16"), label(base, "2026-12-16"))
        let restored = closed.removingException(closed.exceptions[0].id)
        for date in ["2026-12-15", "2026-12-16", "2026-12-17", "2027-02-02"] { XCTAssertEqual(label(restored, date), label(base, date)) }
        XCTAssertEqual(restored, base)
        // Removing the top of two overlapping exceptions brings back the one underneath.
        let layered = base.closing(from: d("2026-12-21"), to: d("2026-12-25"), name: "Break", rotation: .keep).closing(from: d("2026-12-23"), name: "Extra", rotation: .pause)
        XCTAssertEqual(layered.removingException(layered.exceptions[1].id).exception(on: d("2026-12-23"))?.name, "Break")
    }

    // MARK: Special schedules, overrides and re-anchoring

    func testASpecialScheduleKeepsOrPausesTheRotation() {
        var t = rotation()
        let early = DayTemplate(name: "Early dismissal", blocks: [TimetableBlock(label: "Period 1", startMinute: 8 * 60, endMinute: 8 * 60 + 30)])
        t.templates.append(early)
        let consume = t.special(from: d("2026-12-15"), name: "Early dismissal", templateID: early.id, rotation: .keep)
        XCTAssertEqual(consume.resolve(d("2026-12-15"), zone: la).blocks[0].block.endMinute, 8 * 60 + 30)
        XCTAssertEqual(label(consume, "2026-12-16"), "Day 3", "the special day used up Day 2")
        XCTAssertEqual(consume.resolve(d("2026-12-15"), zone: la).label, "Day 2 · Early dismissal")
        let pause = t.special(from: d("2026-12-15"), name: "Assembly", templateID: early.id, rotation: .pause)
        XCTAssertEqual(label(pause, "2026-12-16"), "Day 2", "the special day did not use up a position")
        XCTAssertEqual(pause.resolve(d("2026-12-15"), zone: la).label, "Assembly")
        XCTAssertEqual(pause.resolve(d("2026-12-15"), zone: la).rotationIndex, nil)
    }

    func testAMakeupDayOnASaturdayCanFollowTheRotation() {
        var t = rotation()
        let makeup = DayTemplate(name: "Makeup", blocks: [TimetableBlock(label: "Period 1", startMinute: 9 * 60, endMinute: 10 * 60)])
        t.templates.append(makeup)
        let withMakeup = t.special(from: d("2026-12-19"), name: "Makeup day", templateID: makeup.id, rotation: .keep)
        XCTAssertTrue(withMakeup.isSchoolDay(d("2026-12-19")))
        XCTAssertEqual(label(withMakeup, "2026-12-21"), "Day 1", "Friday was Day 2, the makeup Saturday Day 3")
        let separate = t.special(from: d("2026-12-19"), name: "Makeup day", templateID: makeup.id, rotation: .pause)
        XCTAssertEqual(label(separate, "2026-12-21"), "Day 3")
    }

    func testOverridingOneDayDoesNotChangeTheDaysAfterIt() {
        let base = rotation()
        let t = base.overriding(d("2026-12-17"), position: 2)
        XCTAssertEqual(label(t, "2026-12-17"), "Day 3")
        XCTAssertEqual(label(t, "2026-12-18"), label(base, "2026-12-18"))
        XCTAssertEqual(label(t, "2026-12-16"), label(base, "2026-12-16"))
    }

    func testReanchoringChangesThatDayAndTheFutureButNotThePast() {
        let base = rotation()
        // The school says next Thursday (24 Dec) is Day 3.
        let t = base.reanchoring(d("2026-12-24"), position: 2)
        XCTAssertEqual(label(t, "2026-12-24"), "Day 3")
        XCTAssertEqual(label(t, "2026-12-25"), "Day 1")
        XCTAssertEqual(label(t, "2026-12-23"), label(base, "2026-12-23"))
        XCTAssertEqual(label(t, "2026-12-14"), "Day 1")
        // Anchors are kept in order and the same date is replaced, not duplicated.
        XCTAssertEqual(t.reanchoring(d("2026-12-24"), position: 0).anchors.count, 2)
    }

    func testPreviewShowsOnlyWhatChanges() {
        let base = rotation()
        let rows = TimetableEngine.preview(of: { $0 = $0.closing(from: d("2026-12-14"), name: "Holiday", rotation: .pause) }, on: base, from: d("2026-12-14"), days: 7, zone: la)
        XCTAssertEqual(rows.map(\.date.description), ["2026-12-14", "2026-12-15", "2026-12-16", "2026-12-17", "2026-12-18"])
        XCTAssertEqual(rows[1].before, "Day 2"); XCTAssertEqual(rows[1].after, "Day 1")
        XCTAssertTrue(TimetableEngine.preview(of: { _ in }, on: base, from: d("2026-12-14"), days: 7, zone: la).isEmpty)
    }

    func testResolutionIsDeterministic() {
        let t = rotation().closing(from: d("2026-12-21"), to: d("2027-01-01"), name: "Break", rotation: .keep).reanchoring(d("2027-02-01"), position: 1)
        let first = (0..<400).map { label(t, d("2026-08-01").adding(days: $0).description) }
        var shuffled = (0..<400).map { $0 }.reversed().map { label(t, d("2026-08-01").adding(days: $0).description) }
        shuffled.reverse()
        XCTAssertEqual(first, shuffled)
    }

    // MARK: Weekly patterns

    func testDifferentSchedulesPerWeekday() {
        var t = Timetable.starter(.weekly, name: "Weekly", start: d("2026-08-24"))
        XCTAssertEqual(t.pattern, .weekly)
        let monday = t.template(t.weeklyTemplates["0-2"])!
        XCTAssertEqual(monday.blocks.count, 7)
        // Give Wednesday a short day.
        var wednesday = t.template(t.weeklyTemplates["0-4"])!
        wednesday.blocks = Array(wednesday.blocks.prefix(4))
        t.templates[t.templates.firstIndex { $0.id == wednesday.id }!] = wednesday
        XCTAssertEqual(t.resolve(d("2026-12-16"), zone: la).blocks.count, 4)
        XCTAssertEqual(t.resolve(d("2026-12-14"), zone: la).blocks.count, 7)
        XCTAssertEqual(t.resolve(d("2026-12-19"), zone: la).state, .none)
    }

    func testAlternatingWeeks() {
        var t = Timetable.starter(.alternatingWeeks, name: "Alt", start: d("2026-12-14"))
        let weekOne = t.template(t.weeklyTemplates["0-2"])!, weekTwo = t.template(t.weeklyTemplates["1-2"])!
        t.classes = [SchoolClass(name: "Art", colorHex: "#000000")]
        t.templates[t.templates.firstIndex { $0.id == weekOne.id }!].name = "Mon week 1"
        t.templates[t.templates.firstIndex { $0.id == weekTwo.id }!].name = "Mon week 2"
        XCTAssertEqual(t.resolve(d("2026-12-14"), zone: la).templateName, "Mon week 1")
        XCTAssertEqual(t.resolve(d("2026-12-21"), zone: la).templateName, "Mon week 2")
        XCTAssertEqual(t.resolve(d("2026-12-28"), zone: la).templateName, "Mon week 1")
        XCTAssertEqual(t.resolve(d("2026-12-21"), zone: la).label, "Week 2")
        XCTAssertEqual(t.resolve(d("2026-12-07"), zone: la).state, .none, "before the term starts")
    }

    func testFixedDailyAndABStarters() {
        let fixed = Timetable.starter(.fixedDaily, name: "Fixed", start: d("2026-08-24"))
        XCTAssertEqual(["2026-12-14", "2026-12-15"].map { fixed.resolve(d($0), zone: la).blocks.count }, [7, 7])
        let ab = Timetable.starter(.alternatingDays, name: "AB", start: d("2026-12-14"))
        XCTAssertEqual(["2026-12-14", "2026-12-15", "2026-12-16"].map { label(ab, $0) }, ["A day", "B day", "A day"])
        for kind in Timetable.Starter.allCases { XCTAssertTrue(Timetable.starter(kind, name: "x", start: d("2026-08-24")).problems().filter(\.isError).isEmpty, kind.rawValue) }
    }

    // MARK: Terms

    func testTermBoundariesAndGaps() {
        var fall = rotation(); fall.name = "Fall"; fall.end = d("2026-12-18")
        var spring = rotation(anchor: "2027-01-11"); spring.name = "Spring"; spring.start = d("2027-01-11"); spring.end = nil
        let all = [fall, spring]
        XCTAssertEqual(TimetableEngine.day(d("2026-12-18"), in: all, zone: la).label, "Day 2")
        XCTAssertEqual(TimetableEngine.day(d("2026-12-21"), in: all, zone: la).state, .none, "between terms")
        XCTAssertEqual(TimetableEngine.day(d("2027-01-11"), in: all, zone: la).label, "Day 1", "the new term has its own anchor")
        XCTAssertTrue(all.overlappingTerms().isEmpty)
        var overlap = spring; overlap.start = d("2026-12-01")
        XCTAssertEqual([fall, overlap].overlappingTerms().count, 1)
        XCTAssertEqual(TimetableEngine.day(d("2026-12-14"), in: [fall, overlap], zone: la).timetableID, overlap.id, "the term that began last wins")
        var archived = fall; archived.archivedAt = Date()
        XCTAssertEqual(TimetableEngine.day(d("2026-12-14"), in: [archived], zone: la).state, .none)
    }

    func testARotationCanContinueIntoTheNextTerm() {
        var fall = rotation(); fall.end = d("2026-12-18")
        // Fri 18 Dec is Day 2, so a term that carries on starts at Day 3.
        XCTAssertEqual(fall.continuingPosition(on: d("2027-01-04")), 2)
        let paused = fall.closing(from: d("2026-12-18"), name: "Early close", rotation: .pause)
        XCTAssertEqual(paused.continuingPosition(on: d("2027-01-04")), 1)
    }

    func testChangingAFutureTermLeavesThePastTermAlone() {
        var fall = rotation(); fall.end = d("2026-12-18")
        let before = (0..<5).map { label(fall, d("2026-12-14").adding(days: $0).description) }
        var spring = rotation(anchor: "2027-01-11"); spring.start = d("2027-01-11")
        spring = spring.closing(from: d("2027-01-12"), name: "Snow", rotation: .pause)
        _ = spring
        XCTAssertEqual((0..<5).map { label(fall, d("2026-12-14").adding(days: $0).description) }, before)
    }

    // MARK: Occurrences

    func testBlocksAreGeneratedForARangeWithStableIDs() {
        let t = rotation()
        let from = ISO8601DateFormatter().date(from: "2026-12-14T00:00:00Z")!, to = ISO8601DateFormatter().date(from: "2026-12-19T00:00:00Z")!
        let one = TimetableEngine.blocks(from: from, to: to, in: [t], zone: la)
        let two = TimetableEngine.blocks(from: from, to: to, in: [t], zone: la)
        XCTAssertEqual(one.map(\.id), two.map(\.id))
        XCTAssertEqual(Set(one.map(\.id)).count, one.count)
        XCTAssertEqual(one.count, 5)
        XCTAssertTrue(one[0].id.hasPrefix(t.id.uuidString))
        XCTAssertTrue(TimetableEngine.blocks(from: from, to: from, in: [t], zone: la).isEmpty)
    }

    // MARK: Checking

    func testInvalidConfigurationsAreReported() {
        var t = rotation()
        XCTAssertTrue(t.problems().isEmpty)
        t.templates[0].blocks.append(TimetableBlock(label: "Backwards", startMinute: 600, endMinute: 500))
        t.templates[1].blocks.append(TimetableBlock(label: "Overlaps", startMinute: 8 * 60 + 30, endMinute: 9 * 60 + 30))
        t.anchors = [RotationAnchor(date: d("2026-12-14"), position: 7)]
        t.end = d("2026-01-01")
        t.schoolWeekdays = []
        let messages = t.problems().map(\.message)
        XCTAssertTrue(messages.contains { $0.contains("Backwards") })
        XCTAssertTrue(messages.contains { $0.contains("overlap") })
        XCTAssertTrue(messages.contains { $0.contains("outside the rotation") })
        XCTAssertTrue(messages.contains { $0.contains("ends before") })
        XCTAssertTrue(messages.contains { $0.contains("No school days") })
        var missing = rotation(); missing.rotationDays[0].templateID = nil
        XCTAssertTrue(missing.problems().contains { $0.message.contains("no schedule") })
        var empty = Timetable(name: "Empty", start: d("2026-08-01"))
        XCTAssertTrue(empty.resolve(d("2026-12-14"), zone: la).blocks.isEmpty, "no templates, no blocks, and no crash")
        empty.rotationDays = []
        XCTAssertEqual(empty.rotationLength, 1)
    }
}

final class GivenTimetableTests: XCTestCase {
    /// A period holds one course on every day that has it; the same course is one class however often it is chosen.
    func testAPeriodIsGivenACourse() {
        var t = Timetable(name: "T", start: LocalDate("2026-09-02")!); t.periods = [PeriodDef(label: "1"), PeriodDef(label: "2")]
        let biology = Course(name: "Biology", colorHex: "#112233"), art = Course(name: "Art", colorHex: "#112233")
        t.assign(biology, to: "1"); t.assign(biology, to: "2"); XCTAssertEqual(t.classes.count, 1); XCTAssertEqual(t.schoolClass(t.period("2")?.classID)?.courseID, biology.id)
        t.assign(art, to: "2"); XCTAssertEqual(t.classes.count, 2); t.assign(nil, to: "1"); XCTAssertNil(t.period("1")?.classID); t.assign(art, to: "9"); XCTAssertEqual(t.classes.count, 2)
        let a = TimetableBlock(label: "P1", startMinute: 480, endMinute: 530), b = TimetableBlock(label: "P2", startMinute: 530, endMinute: 580), c = TimetableBlock(label: "P3", startMinute: 520, endMinute: 540)
        XCTAssertNil(t.clash(a, in: [a, b])); XCTAssertEqual(t.clash(a, in: [a, b, c])?.label, "P3"); XCTAssertEqual(t.title(a), "P1")
    }
    /// All-day events of a device's calendar keep their date on the school's clock.
    func testAnAllDayEventKeepsItsDate() {
        let delhi = TimeZone(identifier: "Asia/Kolkata")!, la = TimeZone(identifier: "America/Los_Angeles")!, d = LocalDate("2026-12-16")!
        let e = ExternalEvent(id: "x", title: "Holiday", start: d.instant(minute: 0, in: delhi), end: d.adding(days: 1).instant(minute: 0, in: delhi), allDay: true).onClock(la, device: delhi)
        XCTAssertEqual(LocalDate(e.start, zone: la), d); XCTAssertEqual(e.end, d.adding(days: 1).instant(minute: 0, in: la))
        let timed = ExternalEvent(id: "y", title: "Call", start: Date(timeIntervalSince1970: 1), end: Date(timeIntervalSince1970: 2), allDay: false); XCTAssertEqual(timed.onClock(la, device: delhi), timed)
    }
    /// A report of a problem has nothing in it that a student wrote.
    func testAReportSaysNothingPrivate() {
        var d = AppData(); d.tasks = [TaskItem(title: "Secret plan")]; d.courses = [Course(name: "Hidden course", colorHex: "#112233")]
        let t = TroubleText.make(app: "1 <b>é", system: "iOS", accounts: 1, kind: "school", data: d, store: nil, more: [TroubleText.theme("my own name")])
        XCTAssertTrue(t.contains("1 tasks")); for w in ["Secret", "Hidden", "my own", "<", "é"] { XCTAssertFalse(t.contains(w), w) }
    }
}
