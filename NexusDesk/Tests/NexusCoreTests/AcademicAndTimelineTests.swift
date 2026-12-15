import XCTest
@testable import NexusCore

/// V1.4.2: academic structure (years, semesters, quarters, inheritance), the day timeline and the clock.
final class AcademicAndTimelineTests: XCTestCase {
    private let la = TimeZone(identifier: "America/Los_Angeles")!
    private let ist = TimeZone(identifier: "Asia/Kolkata")!
    private func d(_ s: String) -> LocalDate { LocalDate(s)! }
    private func at(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }
    private let names = ["Math", "English", "History", "Science", "Spanish", "Computer Science", "Art"]

    /// A full-year three-day rotation of seven periods, September to June.
    private func year() -> Timetable {
        var p = SetupPlan(start: d("2026-09-01"))
        p.end = d("2027-06-15")
        p.name = "Academic year"
        p.periods = SetupPlan.numberedPeriods(7)
        p.classes = names.enumerated().map { SchoolClass(name: $1, colorHex: "#00\(10 + $0)00") }
        for i in p.periods.indices { p.periods[i].classID = p.classes[i].id }
        p.structure = SetupPlan.evenSlots(classSlots: 7, firstStart: 8 * 60, length: 50, gap: 5)
        p.days = ["Day 1", "Day 2", "Day 3"].map { SetupPlan.Day(label: $0) }
        for i in p.days.indices { p.days[i].sequenceText = ["1 2 3 4 5 6 7", "2 3 4 5 6 7 1", "3 4 5 6 7 1 2"][i] }
        return p.build()
    }
    private func titles(_ t: Timetable, _ date: String) -> [String] { t.resolve(d(date), zone: la).blocks.map(\.title) }
    /// The next school weekday on or after a date, so probes never land on a weekend.
    private func weekday(_ date: LocalDate) -> LocalDate {
        var x = date
        while x.weekday == 1 || x.weekday == 7 { x = x.adding(days: 1) }
        return x
    }
    private func all(_ ts: [Timetable], _ date: String) -> [String] {
        TimetableEngine.day(weekday(d(date)), in: ts, zone: la).blocks.map(\.title)
    }

    // MARK: Structures

    func testFullYearTimetableNeedsNoSubdivisions() {
        let y = year()
        XCTAssertEqual(TimetableEngine.active(on: d("2026-10-05"), in: [y])?.id, y.id)
        XCTAssertTrue(y.children(in: [y]).isEmpty)
        XCTAssertEqual(all([y], "2026-10-05").first, "Math")
    }

    func testTwoSemesters() {
        let y = year()
        let semesters = AcademicStarter.twoSemesters.periods(in: y)
        XCTAssertEqual(semesters.map(\.name), ["Semester 1", "Semester 2"])
        XCTAssertEqual(semesters.map(\.periodKind), ["Semester", "Semester"])
        XCTAssertEqual(semesters[0].start, y.start)
        XCTAssertEqual(semesters[1].end, y.end)
        XCTAssertEqual(semesters[0].end?.adding(days: 1), semesters[1].start, "no gap and no overlap")
        XCTAssertTrue(semesters.allSatisfy { $0.parentID == y.id && $0.isInheriting })
    }

    func testSemestersContainingQuartersNest() {
        let y = year()
        let parts = AcademicStarter.twoSemestersWithQuarters.periods(in: y)
        XCTAssertEqual(parts.map(\.name), ["Semester 1", "Quarter 1", "Quarter 2", "Semester 2", "Quarter 3", "Quarter 4"])
        let q3 = parts[4]
        XCTAssertEqual(q3.parentID, parts[3].id)
        XCTAssertEqual(q3.path(in: [y] + parts).map(\.name), ["Academic year", "Semester 2", "Quarter 3"])
        XCTAssertEqual(q3.pathName(in: [y] + parts), "Academic year › Semester 2 › Quarter 3")
        XCTAssertEqual(parts[0].children(in: [y] + parts).map(\.name), ["Quarter 1", "Quarter 2"])
        // The deepest period covering a date is the one in force.
        let probe = parts[1].start.adding(days: 3)
        XCTAssertEqual(TimetableEngine.active(on: probe, in: [y] + parts)?.name, "Quarter 1")
    }

    func testThreeTrimestersFourIndependentQuartersAndCustomStructure() {
        let y = year()
        let tri = AcademicStarter.threeTrimesters.periods(in: y)
        XCTAssertEqual(tri.count, 3)
        XCTAssertEqual(tri.map(\.name), ["Trimester 1", "Trimester 2", "Trimester 3"])
        let q = AcademicStarter.fourQuarters.periods(in: y)
        XCTAssertEqual(q.count, 4)
        // Days are fully covered once, whatever the count.
        for set in [tri, q] {
            for (a, b) in zip(set, set.dropFirst()) { XCTAssertEqual(a.end?.adding(days: 1), b.start) }
        }
        // A custom structure: two uneven pieces with names of the user's choosing.
        var a = y.subperiod(name: "Fall block", kind: "Block", start: d("2026-09-01"), end: d("2026-12-18"))
        var b = y.subperiod(name: "Spring block", kind: nil, start: d("2027-01-04"), end: d("2027-06-15"))
        a.name = "Fall block"; b.name = "Spring block"
        XCTAssertTrue(Timetable.academicProblems([y, a, b]).isEmpty)
        XCTAssertEqual(TimetableEngine.active(on: d("2026-12-25"), in: [y, a, b])?.name, "Academic year", "between blocks the year applies")
    }

    // MARK: Inheritance and overrides

    func testSemesterChangesAClassMappingWithoutCopyingTheTimetable() {
        let y = year()
        var parts = AcademicStarter.twoSemesters.periods(in: y)
        // Semester 2: period 7 is Computer Science instead of Art.
        var edited = parts[1].resolved(in: [y] + parts)
        let cs = edited.classes.first { $0.name == "Computer Science" }!
        edited.periods[edited.periods.firstIndex { $0.label == "7" }!].classID = cs.id
        parts[1] = Timetable.storing(edited, in: [y] + parts)
        XCTAssertEqual(parts[1].periods.map(\.label), ["7"], "only the change is stored")
        XCTAssertTrue(parts[1].templates.isEmpty && parts[1].classes.isEmpty, "no copy of the timetable")
        let ts = [y] + parts
        let s1 = parts[0].start.adding(days: 7), s2 = parts[1].start.adding(days: 7)
        XCTAssertEqual(all(ts, "\(s1)").last, all([y], "\(s1)").last)
        XCTAssertEqual(all(ts, "\(s1)").filter { $0 == "Art" }.count, 1)
        XCTAssertEqual(all(ts, "\(s2)").filter { $0 == "Art" }.count, 0)
        XCTAssertEqual(all(ts, "\(s2)").filter { $0 == "Computer Science" }.count, 2)
    }

    func testClassChangingEveryQuarter() {
        let y = year()
        var parts = AcademicStarter.fourQuarters.periods(in: y)
        let subjects = ["Art", "Music", "Drama", "Pottery"]
        for i in parts.indices {
            var e = parts[i].resolved(in: [y] + parts)
            let c = SchoolClass(name: subjects[i], colorHex: "#123456")
            e.classes.append(c)
            e.periods[e.periods.firstIndex { $0.label == "7" }!].classID = c.id
            parts[i] = Timetable.storing(e, in: [y] + parts)
        }
        let ts = [y] + parts
        for (i, q) in parts.enumerated() {
            let day = q.start.adding(days: 14)
            XCTAssertTrue(all(ts, "\(day)").contains(subjects[i]), "\(q.name) has \(subjects[i])")
            XCTAssertEqual(all(ts, "\(day)").count, 7)
        }
        XCTAssertTrue(parts.allSatisfy { $0.templates.isEmpty }, "the daily structure is shared, not copied")
    }

    func testEditingTheYearReachesSubperiodsThatDidNotOverrideIt() {
        var y = year()
        let parts = AcademicStarter.twoSemesters.periods(in: y)
        let probe = parts[1].start.adding(days: 5)
        let before = all([y] + parts, "\(probe)")
        // Rename History everywhere by changing the year.
        y.classes[y.classes.firstIndex { $0.name == "History" }!].name = "World History"
        let after = all([y] + parts, "\(probe)")
        XCTAssertEqual(before.map { $0 == "History" ? "World History" : $0 }, after)
    }

    func testAnOverriddenMappingIsNotChangedByTheYear() {
        var y = year()
        var parts = AcademicStarter.twoSemesters.periods(in: y)
        var e = parts[1].resolved(in: [y] + parts)
        let c = SchoolClass(name: "Robotics", colorHex: "#222222")
        e.classes.append(c)
        e.periods[e.periods.firstIndex { $0.label == "3" }!].classID = c.id
        parts[1] = Timetable.storing(e, in: [y] + parts)
        y.classes[y.classes.firstIndex { $0.name == "History" }!].name = "World History"
        let probe = parts[1].start.adding(days: 5)
        XCTAssertFalse(all([y] + parts, "\(probe)").contains("World History"), "period 3 is Robotics in this semester")
        XCTAssertTrue(all([y] + parts, "\(probe)").contains("Robotics"))
    }

    func testQuarterOverridesWhileSemesterDefinesTheNormalTimetable() {
        let y = year()
        var parts = AcademicStarter.twoSemestersWithQuarters.periods(in: y)   // S1, Q1, Q2, S2, Q3, Q4
        var s1 = parts[0].resolved(in: [y] + parts)
        let sem = SchoolClass(name: "Statistics", colorHex: "#334455")
        s1.classes.append(sem)
        s1.periods[s1.periods.firstIndex { $0.label == "5" }!].classID = sem.id
        parts[0] = Timetable.storing(s1, in: [y] + parts)
        var q2 = parts[2].resolved(in: [y] + parts)
        let lab = SchoolClass(name: "Lab", colorHex: "#445566")
        q2.classes.append(lab)
        q2.periods[q2.periods.firstIndex { $0.label == "1" }!].classID = lab.id
        parts[2] = Timetable.storing(q2, in: [y] + parts)
        let ts = [y] + parts
        let inQ1 = all(ts, "\(parts[1].start.adding(days: 4))"), inQ2 = all(ts, "\(parts[2].start.adding(days: 4))")
        XCTAssertTrue(inQ1.contains("Statistics") && !inQ1.contains("Lab"))
        XCTAssertTrue(inQ2.contains("Statistics") && inQ2.contains("Lab"), "Q2 inherits the semester's Statistics and adds its own change")
        XCTAssertFalse(all(ts, "\(parts[4].start.adding(days: 4))").contains("Statistics"))
    }

    func testASubdivisionWithNoChangesIsJustAGradingPeriod() {
        let y = year()
        let q = AcademicStarter.fourQuarters.periods(in: y)
        XCTAssertTrue(q.allSatisfy { !$0.hasOverrides })
        let probe = weekday(q[2].start.adding(days: 9))
        XCTAssertEqual(all([y] + q, "\(probe)"), all([y], "\(probe)"))
        XCTAssertEqual(TimetableEngine.day(probe, in: [y] + q, zone: la).label, y.resolve(probe, zone: la).label, "the rotation is untouched")
    }

    func testResolvingThenStoringRoundTripsAndAddsNothingWhenUnchanged() {
        let y = year()
        let parts = AcademicStarter.twoSemestersWithQuarters.periods(in: y)
        let ts = [y] + parts
        for p in parts {
            let resolved = p.resolved(in: ts)
            let stored = Timetable.storing(resolved, in: ts)
            XCTAssertFalse(stored.hasOverrides, "\(p.name) stays a pure subdivision")
            XCTAssertEqual(stored.resolved(in: ts).templates, resolved.templates)
            XCTAssertEqual(stored.resolved(in: ts).periods, resolved.periods)
        }
    }

    func testRemovingAnInheritedItemInAPeriodHidesItOnlyThere() {
        let y = year()
        var parts = AcademicStarter.twoSemesters.periods(in: y)
        var e = parts[1].resolved(in: [y] + parts)
        e.periods.removeAll { $0.label == "7" }
        parts[1] = Timetable.storing(e, in: [y] + parts)
        XCTAssertEqual(parts[1].removedPeriods, ["7"])
        XCTAssertNil(parts[1].resolved(in: [y] + parts).period("7"))
        XCTAssertNotNil(parts[0].resolved(in: [y] + parts).period("7"))
        XCTAssertNotNil(y.period("7"))
    }

    // MARK: Rotation continuity

    func testRotationContinuesAcrossAPeriodBoundaryByDefault() {
        let y = year()
        let parts = AcademicStarter.twoSemesters.periods(in: y)
        let boundary = parts[1].start
        var probe = boundary
        while !y.isSchoolDay(probe) { probe = probe.adding(days: 1) }
        XCTAssertEqual(TimetableEngine.day(probe, in: [y] + parts, zone: la).rotationIndex, y.rotationPosition(on: probe))
    }

    func testRotationCanRestartAtTheStartOfAPeriod() {
        let y = year()
        let parts = AcademicStarter.twoSemesters.periods(in: y, restartRotation: true)
        var first = parts[1].start
        while !y.isSchoolDay(first) { first = first.adding(days: 1) }
        let day = TimetableEngine.day(first, in: [y] + parts, zone: la)
        XCTAssertEqual(day.rotationIndex, 0)
        XCTAssertEqual(day.label, "Day 1")
        // The next school day continues from there.
        var next = first.adding(days: 1)
        while !y.isSchoolDay(next) { next = next.adding(days: 1) }
        XCTAssertEqual(TimetableEngine.day(next, in: [y] + parts, zone: la).rotationIndex, 1)
        // The first semester is not affected.
        let s1 = parts[0].start.adding(days: 20)
        XCTAssertEqual(TimetableEngine.day(s1, in: [y] + parts, zone: la).rotationIndex, y.rotationPosition(on: s1))
    }

    func testHolidayPausedInTheYearStillPausesInsideASemester() {
        var y = year()
        let parts = AcademicStarter.twoSemesters.periods(in: y)
        let probe = parts[1].start.adding(days: 10)
        var school = probe
        while !y.isSchoolDay(school) { school = school.adding(days: 1) }
        let before = TimetableEngine.day(school.adding(days: 3), in: [y] + parts, zone: la).rotationIndex
        y = y.closing(from: school, name: "Snow day", rotation: .pause)
        let ts = [y] + parts
        XCTAssertEqual(TimetableEngine.day(school, in: ts, zone: la).state, .closed)
        // The pause means the rotation waits, so a later day shows one position earlier.
        let after = TimetableEngine.day(school.adding(days: 3), in: ts, zone: la).rotationIndex
        XCTAssertEqual(after, ((before ?? 0) - 1 + 3) % 3)
    }

    func testAlternatingWeeksCarryOnAcrossAPeriodStart() {
        var t = Timetable.starter(.alternatingWeeks, name: "Year", start: d("2026-09-07"))
        t.end = d("2027-06-11")
        let child = t.subperiod(name: "Semester 2", kind: "Semester", start: d("2027-01-13"), end: d("2027-06-11"))
        for probe in ["2027-01-13", "2027-01-20", "2027-02-03"].map(d) {
            XCTAssertEqual(TimetableEngine.day(probe, in: [t, child], zone: la).label, t.resolve(probe, zone: la).label, "\(probe)")
        }
    }

    // MARK: Boundaries, history and copies

    func testHistoryIsKeptWhenALaterPeriodChanges() {
        let y = year()
        var parts = AcademicStarter.twoSemesters.periods(in: y)
        let past = parts[0].start.adding(days: 12)
        let before = TimetableEngine.day(past, in: [y] + parts, zone: la).blocks.map(\.title)
        var e = parts[1].resolved(in: [y] + parts)
        let c = SchoolClass(name: "Robotics", colorHex: "#222222")
        e.classes.append(c)
        for i in e.periods.indices { e.periods[i].classID = c.id }
        parts[1] = Timetable.storing(e, in: [y] + parts)
        XCTAssertEqual(TimetableEngine.day(past, in: [y] + parts, zone: la).blocks.map(\.title), before)
    }

    func testIndependentCopyIntoANewPeriodSharesNothing() {
        let y = year()
        var copy = y.detachedCopy(in: [y], name: "Spring", start: d("2027-01-11"), end: d("2027-06-15"), parentID: y.id)
        XCTAssertFalse(copy.isInheriting)
        XCTAssertEqual(copy.parentID, y.id)
        XCTAssertNotEqual(copy.id, y.id)
        // Rotation keeps going into the copy.
        var school = d("2027-01-11")
        while !y.isSchoolDay(school) { school = school.adding(days: 1) }
        XCTAssertEqual(copy.rotationPosition(on: school), y.rotationPosition(on: school))
        copy.classes[0].name = "Changed"
        XCTAssertEqual(y.classes[0].name, "Math")
    }

    func testBoundaryDayUsesTheNewPeriodAndPersonalEventsAreUntouched() {
        let y = year()
        let parts = AcademicStarter.twoSemesters.periods(in: y)
        var data = AppData()
        data.preferences.schoolTimeZone = la.identifier
        data.timetables = [y] + parts
        let event = EventItem(title: "Dentist", start: at("2027-01-09T00:00:00Z"), end: at("2027-01-09T01:00:00Z"))
        data.events = [event]
        let a = TimetableEngine.active(on: parts[0].end!, in: data.timetables)
        let b = TimetableEngine.active(on: parts[1].start, in: data.timetables)
        XCTAssertEqual(a?.id, parts[0].id)
        XCTAssertEqual(b?.id, parts[1].id)
        XCTAssertEqual(data.events, [event])
    }

    // MARK: Conflicting and invalid structures

    func testOverlappingSiblingsAreReportedAndResolvedDeterministically() {
        let y = year()
        var a = y.subperiod(name: "Fall", kind: nil, start: d("2026-09-01"), end: d("2026-12-31"))
        var b = y.subperiod(name: "Late fall", kind: nil, start: d("2026-11-01"), end: d("2027-01-31"))
        a.createdAt = Date(timeIntervalSince1970: 1); b.createdAt = Date(timeIntervalSince1970: 2)
        let problems = Timetable.academicProblems([y, a, b])
        XCTAssertTrue(problems.contains { $0.message.contains("cover some of the same days") && !$0.isError })
        XCTAssertEqual(TimetableEngine.active(on: d("2026-11-15"), in: [y, a, b])?.name, "Late fall")
        XCTAssertEqual(TimetableEngine.active(on: d("2026-11-15"), in: [b, y, a])?.name, "Late fall", "order does not matter")
    }

    func testInvalidRangesMissingParentsAndLoopsAreReported() {
        let y = year()
        var backwards = y.subperiod(name: "Backwards", kind: nil, start: d("2026-12-01"), end: d("2026-10-01"))
        backwards.end = d("2026-10-01")
        let outside = y.subperiod(name: "Outside", kind: nil, start: d("2026-08-01"), end: d("2026-12-01"))
        var orphan = y.subperiod(name: "Orphan", kind: nil, start: d("2026-09-01"), end: d("2026-10-01"))
        orphan.parentID = UUID()
        var a = y.subperiod(name: "A", kind: nil, start: d("2026-09-01"), end: d("2026-10-01"))
        var b = y.subperiod(name: "B", kind: nil, start: d("2026-11-01"), end: d("2026-12-01"))
        a.parentID = b.id; b.parentID = a.id
        let messages = Timetable.academicProblems([y, backwards, outside, orphan, a, b]).map(\.message)
        XCTAssertTrue(messages.contains { $0.contains("Backwards") && $0.contains("ends before") })
        XCTAssertTrue(messages.contains { $0.contains("Outside") && $0.contains("outside the dates") })
        XCTAssertTrue(messages.contains { $0.contains("Orphan") && $0.contains("no longer exists") })
        // A loop never hangs or crashes; the engine still answers.
        XCTAssertNotNil(TimetableEngine.active(on: d("2026-09-15"), in: [y, a, b]))
        XCTAssertEqual(a.resolved(in: [a, b]).id, a.id)
    }

    func testOlderTermsThatOverlapStillUseTheOneThatStartedLast() {
        var a = Timetable.starter(.rotation, name: "Old", start: d("2026-09-01")); a.end = d("2026-12-31")
        var b = Timetable.starter(.rotation, name: "New", start: d("2026-12-01"))
        a.createdAt = Date(timeIntervalSince1970: 1); b.createdAt = Date(timeIntervalSince1970: 2)
        XCTAssertEqual(TimetableEngine.active(on: d("2026-12-10"), in: [a, b])?.name, "New")
        XCTAssertEqual(TimetableEngine.active(on: d("2026-11-10"), in: [a, b])?.name, "Old")
    }

    // MARK: Saving and migration

    func testAcademicFieldsRoundTripAndOlderRecordsStillRead() throws {
        let y = year()
        var q = AcademicStarter.fourQuarters.periods(in: y)[1]
        q.restartRotation = true; q.removedPeriods = ["7"]
        let back = try JSONDecoder().decode(Timetable.self, from: JSONEncoder().encode(q))
        XCTAssertEqual(back, q)
        // A V1.4.1 timetable has none of the new keys.
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(y)) as! [String: Any]
        for key in ["parentID", "periodKind", "inherits", "ownDays", "restartRotation", "removedIDs", "removedPeriods"] { json.removeValue(forKey: key) }
        let old = try JSONDecoder().decode(Timetable.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(old, y)
        XCTAssertNil(old.parentID)
        XCTAssertEqual(old.resolved(in: [old]), old)
    }

    func testPeriodsSurviveBackupAndRestore() throws {
        let y = year()
        var parts = AcademicStarter.twoSemesters.periods(in: y)
        var e = parts[1].resolved(in: [y] + parts)
        e.periods[0].name = "Homeroom"
        parts[1] = Timetable.storing(e, in: [y] + parts)
        var data = AppData(); data.timetables = [y] + parts
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = try Store(url: dir.appendingPathComponent("a.sqlite"))
        try store.mutate { $0.timetables = data.timetables }
        let file = dir.appendingPathComponent("b.nexusbackup")
        try Backup.export(store, to: file)
        try store.mutate { $0.timetables = [] }
        _ = try Backup.restore(file, into: store, password: nil, safetyDirectory: dir.appendingPathComponent("safety"))
        XCTAssertEqual(store.data.timetables.count, 3)
        XCTAssertEqual(store.data.timetables.first { $0.name == "Semester 2" }?.periods.first?.name, "Homeroom")
    }

    func testUndoOfAnAcademicChangeRestoresTheOldStructure() {
        var before = AppData(); before.timetables = [year()]
        var after = before
        after.timetables += AcademicStarter.twoSemesters.periods(in: before.timetables[0])
        var live = after
        UndoChange(before: before, after: after).revert(&live)
        XCTAssertEqual(live.timetables, before.timetables)
    }

    // MARK: Custom entries

    func testCustomEntryNeedsOnlyAName() {
        var t = year()
        let entry = TimetableActivity(name: "Community Time")
        XCTAssertEqual(entry.kind, .other)
        XCTAssertNil(entry.colorHex); XCTAssertNil(entry.defaultMinutes); XCTAssertNil(entry.location)
        t = t.addingActivity(entry)
        var template = t.template(t.rotationDays[0].templateID!)!
        var b = TimetableBlock(label: entry.name, kind: entry.kind, startMinute: 11 * 60, endMinute: 11 * 60 + 30)
        b.activityID = entry.id
        template.blocks.append(b)
        t.templates[0] = template
        XCTAssertTrue(t.problems().filter(\.isError).isEmpty)
        XCTAssertTrue(titles(t, "2026-09-01").contains("Community Time"))
    }

    func testExistingCategorisedEntriesAreKeptAndQuietIsOptional() throws {
        var lunch = TimetableActivity(name: "Lunch", kind: .lunch, defaultMinutes: 30)
        XCTAssertFalse(lunch.isQuiet)
        var free = TimetableActivity(name: "Study hall", kind: .free)
        XCTAssertTrue(free.isQuiet)
        free.isQuiet = false
        XCTAssertEqual(free.kind, .other)
        lunch.isQuiet = false
        XCTAssertEqual(lunch.kind, .lunch, "turning nothing on or off leaves the stored kind alone")
        lunch.isQuiet = true
        XCTAssertEqual(lunch.kind, .breakTime)
        let old = TimetableActivity(name: "Advisory", kind: .advisory)
        let back = try JSONDecoder().decode(TimetableActivity.self, from: JSONEncoder().encode(old))
        XCTAssertEqual(back.kind, .advisory)
    }

    func testCustomEntriesShowInCalendarAndSurviveAutofill() {
        var data = AppData()
        data.preferences.schoolTimeZone = la.identifier
        var p = SetupPlan(start: d("2026-09-01"))
        p.periods = SetupPlan.numberedPeriods(3)
        let community = TimetableActivity(name: "Community Time", colorHex: "#AA5500")
        p.activities = [community]
        p.structure = [StructureSlot(startMinute: 480, endMinute: 530), StructureSlot(activityID: community.id, startMinute: 540, endMinute: 570), StructureSlot(startMinute: 580, endMinute: 630)]
        p.days = [SetupPlan.Day(label: "Every day")]
        p.days[0].sequenceText = "3 1"
        p.kind = .fixedDaily
        let t = p.build()
        data.timetables = [t]
        var cal = Calendar(identifier: .gregorian); cal.timeZone = la
        let from = cal.date(from: DateComponents(year: 2026, month: 9, day: 2))!
        let items = Agenda.items(data, from: from, to: from.addingTimeInterval(86400), calendar: cal)
        XCTAssertEqual(items.filter { $0.category == .school }.map(\.title).count, 3)
        XCTAssertTrue(items.contains { $0.title == "Community Time" })
        let template = t.template(t.rotationDays[0].templateID!)!
        let refilled = template.filled(with: ["2", "1"], periods: t.periods).template
        XCTAssertTrue(refilled.sortedBlocks.contains { $0.activityID == community.id && $0.startMinute == 540 })
    }

    // MARK: Timeline

    private func entry(_ id: String, _ s: String, _ e: String) -> TimelineEntry { TimelineEntry(id: id, start: at(s), end: at(e)) }

    func testEntriesArePositionedByWallClockTimeInTheSchoolZone() {
        let day = d("2026-12-15")
        // 08:00–08:50 and 09:00–10:00 in Los Angeles (UTC−8).
        let placed = DayTimeline.place([entry("a", "2026-12-15T16:00:00Z", "2026-12-15T16:50:00Z"),
                                        entry("b", "2026-12-15T17:00:00Z", "2026-12-15T18:00:00Z")], on: day, zone: la)
        XCTAssertEqual(placed.map(\.startMinute), [480, 540])
        XCTAssertEqual(placed.map(\.endMinute), [530, 600])
        XCTAssertEqual(placed.map(\.minutes), [50, 60], "height follows duration")
        XCTAssertEqual(placed.map(\.laneCount), [1, 1])
        // The same instants on the Mac's wall clock land elsewhere; Schedule never uses that for school bells.
        let onMac = DayTimeline.place([entry("a", "2026-12-15T16:00:00Z", "2026-12-15T16:50:00Z")], on: d("2026-12-15"), zone: ist)
        XCTAssertEqual(onMac.first?.startMinute, 21 * 60 + 30)
    }

    func testGapsBetweenEntriesAreVisible() {
        let placed = DayTimeline.place([entry("a", "2026-12-15T16:00:00Z", "2026-12-15T16:50:00Z"),
                                        entry("b", "2026-12-15T17:10:00Z", "2026-12-15T18:00:00Z")], on: d("2026-12-15"), zone: la)
        let gaps = DayTimeline.gaps(placed, from: 480, to: 660)
        XCTAssertEqual(gaps.map { [$0.start, $0.end] }, [[530, 550], [600, 660]])
    }

    func testOverlappingEntriesShareWidthAndNothingIsHidden() {
        let placed = DayTimeline.place([entry("class", "2026-12-15T16:00:00Z", "2026-12-15T17:00:00Z"),
                                        entry("event", "2026-12-15T16:30:00Z", "2026-12-15T17:30:00Z"),
                                        entry("third", "2026-12-15T16:45:00Z", "2026-12-15T17:15:00Z"),
                                        entry("later", "2026-12-15T19:00:00Z", "2026-12-15T20:00:00Z")], on: d("2026-12-15"), zone: la)
        XCTAssertEqual(placed.count, 4)
        let cluster = placed.filter { $0.id != "later" }
        XCTAssertEqual(Set(cluster.map(\.lane)), [0, 1, 2])
        XCTAssertTrue(cluster.allSatisfy { $0.laneCount == 3 })
        XCTAssertEqual(placed.first { $0.id == "later" }?.laneCount, 1)
    }

    func testEntriesThatOnlyTouchDoNotShareWidth() {
        let placed = DayTimeline.place([entry("a", "2026-12-15T16:00:00Z", "2026-12-15T16:50:00Z"),
                                        entry("b", "2026-12-15T16:50:00Z", "2026-12-15T17:40:00Z")], on: d("2026-12-15"), zone: la)
        XCTAssertEqual(placed.map(\.laneCount), [1, 1])
        XCTAssertEqual(placed.map(\.lane), [0, 0])
    }

    func testShortEntriesAreKeptWithTheirTrueLength() {
        let placed = DayTimeline.place([entry("pass", "2026-12-15T16:50:00Z", "2026-12-15T16:55:00Z"),
                                        entry("zero", "2026-12-15T17:00:00Z", "2026-12-15T17:00:00Z")], on: d("2026-12-15"), zone: la)
        XCTAssertEqual(placed.first { $0.id == "pass" }?.minutes, 5)
        XCTAssertEqual(placed.first { $0.id == "zero" }?.minutes, 1, "never invisible")
    }

    func testVisibleRangeFollowsTheDayAndIncludesBeforeAndAfterSchool() {
        let school = DayTimeline.place([entry("a", "2026-12-15T16:00:00Z", "2026-12-15T22:00:00Z")], on: d("2026-12-15"), zone: la)
        XCTAssertEqual(DayTimeline.visibleRange(school).start, 7 * 60)
        XCTAssertEqual(DayTimeline.visibleRange(school).end, 14 * 60 + 60, "08:00–14:00 plus padding, whole hours")
        let withPractice = DayTimeline.place([entry("practice", "2026-12-15T14:00:00Z", "2026-12-15T15:00:00Z"),
                                              entry("a", "2026-12-15T16:00:00Z", "2026-12-15T22:00:00Z"),
                                              entry("club", "2026-12-16T00:00:00Z", "2026-12-16T02:00:00Z")], on: d("2026-12-15"), zone: la)
        let range = DayTimeline.visibleRange(withPractice)
        XCTAssertEqual(range.start, 5 * 60, "an early practice is visible")
        XCTAssertEqual(range.end, 18 * 60 + 60 - 0, "and so is an evening club")
        XCTAssertGreaterThan(range.start, 0)
        XCTAssertLessThan(range.end, 24 * 60, "no empty overnight hours")
    }

    func testEmptyAndTinyDaysStillShowAUsefulRange() {
        let empty = DayTimeline.visibleRange([])
        XCTAssertEqual(empty.start, 8 * 60); XCTAssertEqual(empty.end, 17 * 60)
        let one = DayTimeline.place([entry("a", "2026-12-15T17:00:00Z", "2026-12-15T17:30:00Z")], on: d("2026-12-15"), zone: la)
        let r = DayTimeline.visibleRange(one)
        XCTAssertGreaterThanOrEqual(r.end - r.start, 6 * 60)
        XCTAssertTrue(r.start <= 9 * 60 && r.end >= 10 * 60)
    }

    func testEntriesRunningPastMidnightAreClippedAndFlagged() {
        let placed = DayTimeline.place([entry("late", "2026-12-16T05:00:00Z", "2026-12-16T09:00:00Z")], on: d("2026-12-15"), zone: la)
        XCTAssertEqual(placed.first?.startMinute, 21 * 60)
        XCTAssertEqual(placed.first?.endMinute, 24 * 60)
        XCTAssertEqual(placed.first?.continuesAfter, true)
        let next = DayTimeline.place([entry("late", "2026-12-16T05:00:00Z", "2026-12-16T09:00:00Z")], on: d("2026-12-16"), zone: la)
        XCTAssertEqual(next.first?.startMinute, 0)
        XCTAssertEqual(next.first?.continuesFromBefore, true)
    }

    func testCurrentTimeIndicatorOnlyAppearsOnTodayInTheSchoolZone() {
        let now = at("2026-12-15T23:30:00Z")   // 15:30 in Los Angeles, 05:00 next day on a Mac in India
        XCTAssertEqual(DayTimeline.nowMinute(now, on: d("2026-12-15"), zone: la), 15 * 60 + 30)
        XCTAssertNil(DayTimeline.nowMinute(now, on: d("2026-12-16"), zone: la), "no line on tomorrow")
        XCTAssertNil(DayTimeline.nowMinute(now, on: d("2026-12-14"), zone: la), "or yesterday")
        XCTAssertEqual(DayTimeline.nowMinute(now, on: d("2026-12-16"), zone: ist), 5 * 60, "the Mac's clock would disagree")
        XCTAssertNil(DayTimeline.nowMinute(now, on: d("2026-12-15"), zone: ist))
    }

    func testWallClockPositionsHoldAcrossDaylightSavingChanges() {
        // US spring forward: 2027-03-14. 10:00 PDT is 17:00 UTC; 08:00 PDT is 15:00 UTC.
        let day = d("2027-03-14")
        let placed = DayTimeline.place([entry("a", "2027-03-14T15:00:00Z", "2027-03-14T15:50:00Z")], on: day, zone: la)
        XCTAssertEqual(placed.first?.startMinute, 480)
        XCTAssertEqual(DayTimeline.nowMinute(at("2027-03-14T17:00:00Z"), on: day, zone: la), 600)
        // The class from the timetable engine lands at the same wall time.
        let t = Timetable.starter(.fixedDaily, name: "Y", start: d("2027-03-01"), schoolWeekdays: [1, 2, 3, 4, 5, 6, 7])
        let block = t.resolve(day, zone: la).blocks[0]
        XCTAssertEqual(DayTimeline.minute(of: block.start, on: day, zone: la), 480)
        // Fall back: 2026-11-01.
        let fall = d("2026-11-01")
        let t2 = Timetable.starter(.fixedDaily, name: "Y", start: d("2026-10-01"), schoolWeekdays: [1, 2, 3, 4, 5, 6, 7])
        XCTAssertEqual(DayTimeline.minute(of: t2.resolve(fall, zone: la).blocks[0].start, on: fall, zone: la), 480)
    }

    func testNavigatingDatesNeverMovesTheNowLine() {
        let now = at("2026-12-15T18:00:00Z")
        var found = 0
        for offset in -3...3 {
            if DayTimeline.nowMinute(now, on: d("2026-12-15").adding(days: offset), zone: la) != nil { found += 1 }
        }
        XCTAssertEqual(found, 1)
    }

    // MARK: Current and next

    private func status(_ now: String, t: Timetable? = nil, zone: TimeZone? = nil) -> ScheduleStatus {
        let zone = zone ?? la
        let t = t ?? Timetable.starter(.fixedDaily, name: "Y", start: d("2026-09-01"), periods: 3)
        let when = at(now)
        let day = t.resolve(LocalDate(when, zone: zone), zone: zone)
        return ScheduleStatus.make(day: day, now: when, zone: zone, hasTimetable: true)
    }

    func testStatusThroughTheDay() {
        // Starter: 08:00–08:50, 08:55–09:45, 09:50–10:40 (Pacific, December 16 is a Wednesday).
        XCTAssertEqual(status("2026-12-16T15:00:00Z").phase, .beforeSchool)            // 07:00
        XCTAssertEqual(status("2026-12-16T15:00:00Z").minutesUntilNext, 60)
        let during = status("2026-12-16T16:30:00Z")                                    // 08:30
        XCTAssertEqual(during.phase, .inEntry)
        XCTAssertEqual(during.minutesLeft, 20)
        XCTAssertEqual(during.next?.block.label, "Period 2")
        XCTAssertEqual(status("2026-12-16T16:52:00Z").phase, .between)                  // 08:52
        XCTAssertEqual(status("2026-12-16T16:52:00Z").minutesUntilNext, 3)
        XCTAssertEqual(status("2026-12-16T19:00:00Z").phase, .afterSchool)             // 11:00
        XCTAssertNil(status("2026-12-16T19:00:00Z").minutesUntilNext, "no countdown when nothing is left today")
    }

    func testStatusOnWeekendsHolidaysAndOtherDates() {
        XCTAssertEqual(status("2026-12-19T17:00:00Z").phase, .noSchool)                // Saturday
        var t = Timetable.starter(.fixedDaily, name: "Y", start: d("2026-09-01"))
        t = t.closing(from: d("2026-12-16"), name: "Snow day")
        XCTAssertEqual(status("2026-12-16T17:00:00Z", t: t).phase, .closed("Snow day"))
        let tomorrow = t.resolve(d("2026-12-17"), zone: la)
        let s = ScheduleStatus.make(day: tomorrow, now: at("2026-12-16T17:00:00Z"), zone: la, hasTimetable: true)
        XCTAssertEqual(s.phase, .notToday)
        XCTAssertNil(s.minutesLeft); XCTAssertNil(s.minutesUntilNext)
        XCTAssertEqual(ScheduleStatus.make(day: ResolvedDay(date: d("2026-12-16"), state: .none), now: at("2026-12-16T17:00:00Z"), zone: la, hasTimetable: false).phase, .noTimetable)
    }

    func testLunchAndFreePeriodsCountAsWhatIsOnNow() {
        var t = Timetable(name: "Y", start: d("2026-09-01"))
        var day = DayTemplate(name: "Every day")
        day.blocks = [TimetableBlock(label: "Lunch", kind: .lunch, startMinute: 12 * 60, endMinute: 12 * 60 + 30),
                      TimetableBlock(label: "Free", kind: .free, startMinute: 13 * 60, endMinute: 14 * 60)]
        t.templates = [day]; t.rotationDays = [RotationDay(label: "Every day", templateID: day.id)]
        XCTAssertEqual(status("2026-12-16T20:10:00Z", t: t).current?.block.label, "Lunch")      // 12:10
        XCTAssertEqual(status("2026-12-16T20:40:00Z", t: t).phase, .between)                    // 12:40
        XCTAssertEqual(status("2026-12-16T21:00:00Z", t: t).current?.block.label, "Free")       // 13:00
    }

    func testTheCountdownYouSawWasTheSchoolsClockNotABug() {
        // The school is on Pacific time; the Mac is on India time. When the Mac says 15:00 on Dec 15 it is
        // 09:30 UTC, which is 01:30 in Los Angeles, so the first class at 08:00 really is 6 h 30 min away.
        let now = at("2026-12-15T09:30:00Z")
        XCTAssertEqual(DayTimeline.nowMinute(now, on: d("2026-12-15"), zone: ist), 15 * 60)
        var data = AppData()
        data.preferences.schoolTimeZone = la.identifier
        data.timetables = [Timetable.starter(.fixedDaily, name: "Y", start: d("2026-09-01"))]
        let snapshot = DaySnapshot.make(data, now: now, calendar: Calendar(identifier: .gregorian))
        XCTAssertEqual(snapshot.minutesUntilNext, 6 * 60 + 30)
        XCTAssertTrue(snapshot.nextIsToday)
        let s = status("2026-12-15T09:30:00Z")
        XCTAssertEqual(s.phase, .beforeSchool)
        XCTAssertEqual(s.minutesUntilNext, snapshot.minutesUntilNext, "Schedule and the dashboard agree")
        let note = ZoneNote(school: la, device: ist, at: now)
        XCTAssertTrue(note.differs)
        XCTAssertEqual(note.offsetMinutes(at: now), -13 * 60 - 30)
        XCTAssertFalse(ZoneNote(school: la, device: la, at: now).differs)
    }

    func testTravellingChangesTheMacButNotTheSchoolDay() {
        var data = AppData()
        data.preferences.schoolTimeZone = la.identifier
        data.timetables = [Timetable.starter(.fixedDaily, name: "Y", start: d("2026-09-01"))]
        let now = at("2026-12-16T16:30:00Z")
        var tokyo = Calendar(identifier: .gregorian); tokyo.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        var paris = Calendar(identifier: .gregorian); paris.timeZone = TimeZone(identifier: "Europe/Paris")!
        let a = DaySnapshot.make(data, now: now, calendar: tokyo), b = DaySnapshot.make(data, now: now, calendar: paris)
        XCTAssertEqual(a.current?.block.label, b.current?.block.label)
        XCTAssertEqual(a.minutesLeft, b.minutesLeft)
        XCTAssertEqual(a.day.date, d("2026-12-16"))
    }
}
