import XCTest
@testable import NexusCore

/// V1.4.1: period mapping, autofill, reordering, copying, custom entries and special schedules.
final class ScheduleUsabilityTests: XCTestCase {
    private let la = TimeZone(identifier: "America/Los_Angeles")!
    private func d(_ s: String) -> LocalDate { LocalDate(s)! }
    private let names = ["Math", "English", "History", "Science", "Spanish", "Computer Science", "Art"]

    /// Class, Class, Class, Community Time, Lunch, Class, Class, over a three-day rotation of seven periods.
    private func plan() -> SetupPlan {
        var p = SetupPlan(start: d("2026-12-14"))
        p.periods = SetupPlan.numberedPeriods(7)
        p.classes = names.enumerated().map { SchoolClass(name: $1, colorHex: "#00\(10 + $0)00") }
        for i in p.periods.indices { p.periods[i].classID = p.classes[i].id }
        let community = TimetableActivity(name: "Community Time", kind: .other, colorHex: "#AA5500", defaultMinutes: 30)
        let lunch = TimetableActivity(name: "Lunch", kind: .lunch, defaultMinutes: 30)
        p.activities = [community, lunch]
        p.structure = [
            StructureSlot(startMinute: 8 * 60, endMinute: 8 * 60 + 50),
            StructureSlot(startMinute: 9 * 60, endMinute: 9 * 60 + 50),
            StructureSlot(startMinute: 10 * 60, endMinute: 10 * 60 + 50),
            StructureSlot(activityID: community.id, startMinute: 11 * 60, endMinute: 11 * 60 + 30),
            StructureSlot(activityID: lunch.id, startMinute: 11 * 60 + 30, endMinute: 12 * 60),
            StructureSlot(startMinute: 12 * 60 + 10, endMinute: 13 * 60),
            StructureSlot(startMinute: 13 * 60 + 10, endMinute: 14 * 60),
        ]
        p.days = ["Day 1", "Day 2", "Day 3"].map { SetupPlan.Day(label: $0) }
        let text = ["1 2 3 4 5", "6 7 1 2 3", "4 5 6 7 1"]
        for i in p.days.indices { p.days[i].sequenceText = text[i] }
        return p
    }
    private func titles(_ t: Timetable, _ date: String) -> [String] { t.resolve(d(date), zone: la).blocks.map(\.title) }

    // MARK: The motivating structure

    func testStructureWithCommunityTimeAndLunchFillsOnlyTheClassSlots() {
        let t = plan().build()
        XCTAssertEqual(titles(t, "2026-12-14"), ["Math", "English", "History", "Community Time", "Lunch", "Science", "Spanish"])
        XCTAssertEqual(titles(t, "2026-12-15"), ["Computer Science", "Art", "Math", "Community Time", "Lunch", "English", "History"])
        XCTAssertEqual(titles(t, "2026-12-16"), ["Science", "Spanish", "Computer Science", "Art", "Math"].prefix(3) + ["Community Time", "Lunch"] + ["Art", "Math"])
    }

    func testChangingTheSequenceChangesOnlyTheClassSlots() {
        var t = plan().build()
        let day1 = t.rotationDays[0].templateID!
        var template = t.template(day1)!
        let before = template.sortedBlocks
        let sequence = PeriodSequence.parse("6 7 1 2 3", periods: t.periods)
        let result = template.filled(with: sequence.periods, periods: t.periods)
        XCTAssertTrue(result.matches)
        template = result.template
        let after = template.sortedBlocks
        XCTAssertEqual(after.map(\.period), ["6", "7", "1", nil, nil, "2", "3"])
        for i in [3, 4] { XCTAssertEqual(after[i], before[i], "Community Time and Lunch are unchanged and in the same place") }
        XCTAssertEqual(after.map(\.startMinute), before.map(\.startMinute), "bell times are preserved")
        XCTAssertEqual(after.map(\.endMinute), before.map(\.endMinute))
        t.templates[t.templates.firstIndex { $0.id == day1 }!] = template
        XCTAssertEqual(titles(t, "2026-12-14"), ["Computer Science", "Art", "Math", "Community Time", "Lunch", "English", "History"])
    }

    func testNonSequentialAndRepeatedPeriodsAndCustomLabels() {
        var p = plan()
        p.periods = [PeriodDef(label: "A"), PeriodDef(label: "B", name: "Block B"), PeriodDef(label: "Flex")]
        for i in p.periods.indices { p.periods[i].classID = p.classes[i].id }
        p.days[0].sequenceText = "B A B Flex A"
        let t = p.build()
        XCTAssertEqual(titles(t, "2026-12-14"), ["English", "Math", "English", "Community Time", "Lunch", "History", "Math"])
        XCTAssertEqual(t.resolve(d("2026-12-14"), zone: la).blocks[0].periodName, "Block B")
        XCTAssertEqual(t.resolve(d("2026-12-14"), zone: la).blocks[5].periodName, "Flex")
    }

    func testSequenceTextParsingAndRanges() {
        let periods = SetupPlan.numberedPeriods(7)
        XCTAssertEqual(PeriodSequence.parse("1, 2; 3\n4  5", periods: periods).periods, ["1", "2", "3", "4", "5"])
        XCTAssertEqual(PeriodSequence.parse("2-4", periods: periods).periods, ["2", "3", "4"])
        XCTAssertEqual(PeriodSequence.parse("6-3", periods: periods).periods, ["6", "7", "1", "2", "3"], "a range wraps round the list")
        XCTAssertEqual(PeriodSequence.parse("period 2 9 x", periods: periods).unknown, ["period", "9", "x"])
        XCTAssertEqual(PeriodSequence.sequential(from: "6", count: 5, periods: periods), ["6", "7", "1", "2", "3"])
        XCTAssertEqual(PeriodSequence.sequential(from: "nope", count: 3, periods: periods), [])
    }

    func testMismatchesAreReportedNotHidden() {
        let t = plan().build()
        let template = t.template(t.rotationDays[0].templateID!)!
        let excess = template.filled(with: ["1", "2", "3", "4", "5", "6", "7"], periods: t.periods)
        XCTAssertEqual(excess.excess, ["6", "7"]); XCTAssertFalse(excess.matches)
        XCTAssertEqual(excess.template.sequence.compactMap { $0 }, ["1", "2", "3", "4", "5"], "extra periods are not applied")
        let short = template.filled(with: ["7", "6"], periods: t.periods)
        XCTAssertEqual(short.unfilled, 3)
        XCTAssertEqual(short.template.sequence.compactMap { $0 }, ["7", "6", "3", "4", "5"], "slots that got nothing keep what they had")
        let unknown = template.filled(with: ["1", "99", "3", "4", "5"], periods: t.periods)
        XCTAssertEqual(unknown.unknown, ["99"])
        XCTAssertEqual(unknown.template.sequence[1], "2", "an unknown period leaves its slot alone")
    }

    func testDaysCanHaveDifferentNumbersOfClassSlots() {
        var p = plan()
        var shortDay = Array(p.structure.prefix(3))     // three class slots only
        shortDay.append(StructureSlot(activityID: p.activities[1].id, startMinute: 11 * 60, endMinute: 11 * 60 + 30))
        p.days[1].structure = shortDay
        p.days[1].sequenceText = "7 1 2"
        let t = p.build()
        XCTAssertEqual(titles(t, "2026-12-15"), ["Art", "Math", "English", "Lunch"])
        XCTAssertEqual(titles(t, "2026-12-14").count, 7)
        XCTAssertTrue(p.issues().filter(\.isError).isEmpty)
    }

    func testRotationOfAnyLengthAndSequentialFill() {
        var p = plan()
        p.rotationLength = 4
        p.resetDays(symbols: Calendar.current.shortWeekdaySymbols)
        XCTAssertEqual(p.days.map(\.label), ["Day 1", "Day 2", "Day 3", "Day 4"])
        p.fillSequentially()
        XCTAssertEqual(p.days[0].sequence, ["1", "2", "3", "4", "5"])
        XCTAssertEqual(p.days[1].sequence, ["6", "7", "1", "2", "3"], "carries on and wraps")
        XCTAssertEqual(p.days[2].sequence, ["4", "5", "6", "7", "1"])
        XCTAssertEqual(p.days[3].sequence, ["2", "3", "4", "5", "6"])
        XCTAssertEqual(p.build().rotationDays.count, 4)
    }

    func testSetupChecksTellYouWhatIsWrong() {
        var p = plan()
        p.days[0].sequenceText = "1 2 x 4 5"
        XCTAssertTrue(p.issues().contains { $0.isError && $0.message.contains("“x”") })
        p.days[0].sequenceText = "1 2 3 4 5 6"
        XCTAssertTrue(p.issues().contains { !$0.isError && $0.message.contains("extra") })
        p.days[0].sequenceText = "1 2"
        XCTAssertTrue(p.issues().contains { !$0.isError && $0.message.contains("stay empty") })
        p.periods[1].label = "1"
        XCTAssertTrue(p.issues().contains { $0.isError && $0.message.contains("same label") })
        var q = plan(); q.structure = []
        XCTAssertTrue(q.issues().contains { $0.isError })
    }

    func testManualChangesAfterAutofillAreKept() {
        let t = plan().build()
        var template = t.template(t.rotationDays[0].templateID!)!
        let cls = t.classes[6]
        let i = template.blocks.firstIndex { $0.period == "3" }!
        template.blocks[i].classID = cls.id          // this one slot is Art, whatever period 3 is
        var edited = t; edited.templates[edited.templates.firstIndex { $0.id == template.id }!] = template
        XCTAssertEqual(titles(edited, "2026-12-14")[2], "Art")
        XCTAssertEqual(titles(edited, "2026-12-15")[6], "History", "other days still use the period's class")
    }

    func testUndoingAutofillRestoresTheDay() {
        var before = AppData(); before.timetables = [plan().build()]
        var after = before
        let day = after.timetables[0].rotationDays[0].templateID!
        let filled = after.timetables[0].template(day)!.filled(with: ["7", "6", "5", "4", "3"], periods: after.timetables[0].periods).template
        after.timetables[0] = after.timetables[0].applyingEdit(filled, scope: .allUses, zone: la)
        XCTAssertNotEqual(before.timetables, after.timetables)
        var current = after
        UndoChange(before: before, after: after).revert(&current)
        XCTAssertEqual(current.timetables, before.timetables)
    }

    // MARK: Period mapping

    func testMappingsAreEditedInOnePlace() {
        let t = plan().build()
        XCTAssertEqual(t.period("1")?.classID, t.classes[0].id)
        let renamed = { () -> Timetable in var c = t; c.classes[0].name = "Algebra"; return c }()
        XCTAssertEqual(titles(renamed, "2026-12-14")[0], "Algebra"); XCTAssertEqual(titles(renamed, "2026-12-15")[2], "Algebra")
        let moved = t.assigning(period: "1", to: t.classes[1].id)
        XCTAssertEqual(titles(moved, "2026-12-14")[0], "English", "every day that has period 1 follows")
        XCTAssertEqual(titles(moved, "2026-12-15")[2], "English")
        let unmapped = t.assigning(period: "3", to: nil)
        XCTAssertEqual(titles(unmapped, "2026-12-14")[2], "Period 3", "an unmapped period still shows what it is")
        XCTAssertEqual(unmapped.resolve(d("2026-12-14"), zone: la).blocks[2].schoolClass, nil)
        XCTAssertTrue(unmapped.problems().filter(\.isError).isEmpty)
    }

    func testAMappingCanBeOverriddenOnOneEntry() {
        var t = plan().build()
        let template = t.rotationDays[0].templateID!
        let i = t.templates.firstIndex { $0.id == template }!
        let j = t.templates[i].blocks.firstIndex { $0.period == "2" }!
        t.templates[i].blocks[j].classID = t.classes[4].id
        XCTAssertEqual(titles(t, "2026-12-14")[1], "Spanish")
        XCTAssertEqual(t.resolve(d("2026-12-14"), zone: la).blocks[1].periodName, "Period 2", "it still says which period it is")
        XCTAssertEqual(titles(t, "2026-12-15")[5], "English")
    }

    func testEachTermHasItsOwnMappings() {
        let fall = { () -> Timetable in var t = plan().build(); t.end = d("2026-12-31"); return t }()
        var spring = fall
        spring.id = UUID(); spring.start = d("2027-01-04"); spring.end = nil; spring.anchors = [RotationAnchor(date: d("2027-01-04"), position: 0)]
        spring = spring.assigning(period: "1", to: spring.classes[6].id)
        let all = [fall, spring]
        XCTAssertEqual(TimetableEngine.day(d("2026-12-14"), in: all, zone: la).blocks[0].title, "Math", "the finished term is unchanged")
        XCTAssertEqual(TimetableEngine.day(d("2027-01-04"), in: all, zone: la).blocks[0].title, "Art")
    }

    func testLinkedCoursesAndColoursComeFromTheClass() {
        var p = plan()
        let course = UUID()
        p.classes[0].courseID = course
        let t = p.build()
        let block = t.resolve(d("2026-12-14"), zone: la).blocks[0]
        XCTAssertEqual(block.schoolClass?.courseID, course)
        XCTAssertEqual(block.colorHex, p.classes[0].colorHex)
        XCTAssertEqual(t.resolve(d("2026-12-14"), zone: la).blocks[3].colorHex, "#AA5500", "an activity brings its own colour")
    }

    func testUnusedClassesAreNotKept() {
        var p = plan()
        p.classes.append(SchoolClass(name: "Never used", colorHex: "#123456"))
        XCTAssertFalse(p.build().classes.contains { $0.name == "Never used" })
    }

    // MARK: Custom entries

    func testACustomEntryIsReusableAcrossDaysAndSpecialSchedules() {
        var t = plan().build()
        let community = t.activities.first { $0.name == "Community Time" }!
        // The same activity placed in another day: one definition, many places.
        var extra = DayTemplate(name: "Assembly day")
        var b = TimetableBlock(label: "", kind: .other, startMinute: 9 * 60, endMinute: 9 * 60 + 40); b.activityID = community.id
        extra = extra.appending(b)
        t = t.addingTemplate(extra)
        XCTAssertEqual(t.usages(of: community.id).count, 0)
        // Renaming the activity renames it everywhere.
        t.activities[t.activities.firstIndex { $0.id == community.id }!].name = "Advisory Circle"
        XCTAssertEqual(titles(t, "2026-12-14")[3], "Advisory Circle")
        let special = t.special(from: d("2026-12-16"), name: "Assembly", templateID: extra.id, rotation: .pause)
        XCTAssertEqual(titles(special, "2026-12-16"), ["Advisory Circle"])
    }

    func testActivityDetailsAreOptional() {
        let a = TimetableActivity(name: "Chapel")
        XCTAssertNil(a.colorHex); XCTAssertNil(a.defaultMinutes); XCTAssertNil(a.location); XCTAssertNil(a.notes)
        var t = Timetable(name: "T", start: d("2026-08-01"))
        var withPlace = TimetableActivity(name: "Community Time", kind: .other, colorHex: "#FF8800", defaultMinutes: 25, location: "Auditorium", notes: "Bring a notebook")
        withPlace.kind = .other
        t.activities = [a, withPlace]
        var block = TimetableBlock(label: "", kind: .other, startMinute: 600, endMinute: 625); block.activityID = withPlace.id
        t.templates = [DayTemplate(name: "Day", blocks: [block])]
        t.rotationDays = [RotationDay(label: "Day", templateID: t.templates[0].id)]
        t.anchors = [RotationAnchor(date: d("2026-08-01"), position: 0)]
        let resolved = t.resolve(d("2026-09-02"), zone: la).blocks[0]
        XCTAssertEqual(resolved.room, "Auditorium"); XCTAssertEqual(resolved.notes, "Bring a notebook"); XCTAssertEqual(resolved.title, "Community Time")
        XCTAssertFalse(resolved.isClass)
    }

    // MARK: Reordering

    private func day() -> DayTemplate {
        let t = plan().build()
        return t.template(t.rotationDays[0].templateID!)!
    }

    func testMovingAnEntryKeepsTheTimesInPlace() {
        let original = day()
        let moved = original.moving(from: 3, to: 0)!       // Community Time to the front
        let times = moved.sortedBlocks.map { [$0.startMinute, $0.endMinute] }
        XCTAssertEqual(times, original.sortedBlocks.map { [$0.startMinute, $0.endMinute] }, "the bell times stay where they were")
        XCTAssertEqual(moved.sortedBlocks[0].label, "Community Time")
        XCTAssertEqual(moved.sortedBlocks.map(\.id).sorted { $0.uuidString < $1.uuidString }, original.blocks.map(\.id).sorted { $0.uuidString < $1.uuidString }, "nothing lost or duplicated")
        XCTAssertEqual(moved.sortedBlocks.map(\.period), [nil, "1", "2", "3", nil, "4", "5"], "each entry keeps its own information")
        XCTAssertEqual(original.moving(from: 2, to: 2), original)
    }

    func testMovingWithItsLengthLaysTheDayOutAgain() {
        let original = day()
        let moved = original.moving(from: 3, to: 0, mode: .carryTimes)!
        XCTAssertEqual(moved.sortedBlocks[0].label, "Community Time")
        XCTAssertEqual(moved.sortedBlocks[0].endMinute - moved.sortedBlocks[0].startMinute, 30, "it keeps its own length")
        XCTAssertEqual(moved.sortedBlocks[0].startMinute, 8 * 60, "the day still starts when it did")
        for (a, b) in zip(moved.sortedBlocks, moved.sortedBlocks.dropFirst()) { XCTAssertLessThanOrEqual(a.endMinute, b.startMinute, "no overlaps") }
        XCTAssertEqual(moved.sortedBlocks.map(\.period), [nil, "1", "2", "3", nil, "4", "5"])
        var late = original; late.blocks[6].endMinute = 24 * 60; late.blocks[6].startMinute = 23 * 60 + 10
        XCTAssertNil(late.moving(from: 6, to: 0, mode: .carryTimes).flatMap { $0.shifting(by: 120) }, "refuses rather than run past midnight")
    }

    func testMovingUpAndDownRepeatedlyReturnsToTheStart() {
        let original = day()
        let down = original.moving(from: 1, to: 2)!, back = down.moving(from: 2, to: 1)!
        XCTAssertEqual(back.sortedBlocks, original.sortedBlocks)
    }

    func testShiftingTheTimesIsASeparateAction() {
        let original = day()
        let later = original.shifting(by: 15)!
        XCTAssertEqual(later.sortedBlocks.map(\.period), original.sortedBlocks.map(\.period), "the order is untouched")
        XCTAssertEqual(later.sortedBlocks[0].startMinute, 8 * 60 + 15)
        let partial = original.shifting(from: 5, by: 10)!
        XCTAssertEqual(partial.sortedBlocks[4].endMinute, original.sortedBlocks[4].endMinute)
        XCTAssertEqual(partial.sortedBlocks[5].startMinute, original.sortedBlocks[5].startMinute + 10)
        XCTAssertNil(original.shifting(from: 3, by: -200), "it would cross the entry before it")
        XCTAssertNil(original.shifting(by: 24 * 60))
    }

    func testReorderingIsOneUndoableChange() {
        var before = AppData(); before.timetables = [plan().build()]
        let t = before.timetables[0], id = t.rotationDays[0].templateID!
        var after = before
        after.timetables[0] = t.applyingEdit(t.template(id)!.moving(from: 4, to: 1)!, scope: .allUses, zone: la)
        var current = after
        UndoChange(before: before, after: after).revert(&current)
        XCTAssertEqual(current.timetables, before.timetables)
    }

    // MARK: Copying and linking

    func testCopyingAnotherDayWithChosenParts() {
        let t = plan().build()
        let day1 = t.template(t.rotationDays[0].templateID!)!, day2 = t.template(t.rotationDays[1].templateID!)!
        var blank = DayTemplate(name: "Blank", blocks: [])
        blank = blank.copying(from: day1, [.entries, .times])
        XCTAssertEqual(blank.blocks.count, 7)
        XCTAssertTrue(blank.blocks.allSatisfy { $0.period == nil }, "structure and times, no periods")
        XCTAssertEqual(Set(blank.blocks.map(\.id)).isDisjoint(with: day1.blocks.map(\.id)), true)
        let withSequence = blank.copying(from: day2, .sequence, periods: t.periods)
        XCTAssertEqual(withSequence.sequence.compactMap { $0 }, ["6", "7", "1", "2", "3"])
        var shifted = day1; shifted = shifted.shifting(by: 30)!
        XCTAssertEqual(day2.copying(from: shifted, .times).sortedBlocks[0].startMinute, 8 * 60 + 30)
        XCTAssertEqual(day2.copying(from: shifted, .times).sequence, day2.sequence, "only the times changed")
        XCTAssertEqual(day2.copying(from: day1, .everything).sequence.compactMap { $0 }, ["1", "2", "3", "4", "5"])
        let keepsOwnTimes = shifted.copying(from: day2, .entries)
        XCTAssertEqual(keepsOwnTimes.sortedBlocks.map(\.startMinute), shifted.sortedBlocks.map(\.startMinute))
    }

    func testACopiedDayIsIndependent() {
        let t = plan().build()
        let original = t.template(t.rotationDays[0].templateID!)!
        var clone = original.copy(named: "Copy")
        clone.blocks[0].period = "7"
        XCTAssertEqual(original.blocks[0].period, "1")
        XCTAssertNotEqual(clone.id, original.id)
        XCTAssertTrue(Set(clone.blocks.map(\.id)).isDisjoint(with: original.blocks.map(\.id)))
    }

    func testSharedSchedulesAreVisibleAndCanBeUnlinked() {
        var t = plan().build()
        // Make Day 3 share Day 1's schedule: linked, not copied.
        t.rotationDays[2].templateID = t.rotationDays[0].templateID
        let shared = t.rotationDays[0].templateID!
        XCTAssertEqual(t.usages(of: shared), [.rotationDay("Day 1"), .rotationDay("Day 3")])
        let unlinked = t.unlinkingRotationDay(t.rotationDays[2].id)
        XCTAssertNotEqual(unlinked.rotationDays[2].templateID, shared)
        XCTAssertEqual(titles(unlinked, "2026-12-16"), titles(t, "2026-12-16"), "same days to begin with")
        var edited = unlinked.template(unlinked.rotationDays[2].templateID!)!
        edited.blocks[0].period = "7"
        let changed = unlinked.applyingEdit(edited, scope: .allUses, zone: la)
        XCTAssertEqual(titles(changed, "2026-12-14")[0], "Math", "Day 1 did not move")
        XCTAssertNotEqual(titles(changed, "2026-12-16")[0], "Math")
    }

    // MARK: Special schedules

    private func assembly() -> DayTemplate {
        var s = DayTemplate(name: "Assembly")
        s = s.appending(TimetableBlock(label: "Class", kind: .classPeriod, startMinute: 9 * 60, endMinute: 9 * 60 + 30))
        s = s.appending(TimetableBlock(label: "Class", kind: .classPeriod, startMinute: 9 * 60 + 35, endMinute: 10 * 60 + 5))
        s.special = true
        return s.filled(with: ["3", "1"], periods: SetupPlan.numberedPeriods(7)).template
    }

    func testASpecialScheduleCanBeBuiltFromScratch() {
        var t = plan().build()
        let special = assembly()
        t = t.addingTemplate(special)
        XCTAssertEqual(t.specialTemplates.map(\.name), ["Assembly"])
        t = t.special(from: d("2026-12-15"), name: "Assembly", templateID: special.id, rotation: .keep)
        XCTAssertEqual(titles(t, "2026-12-15"), ["History", "Math"])
        XCTAssertEqual(t.resolve(d("2026-12-15"), zone: la).blocks[0].end.timeIntervalSince(t.resolve(d("2026-12-15"), zone: la).blocks[0].start), 30 * 60)
        XCTAssertEqual(titles(t, "2026-12-16"), titles(plan().build(), "2026-12-16"), "kept: the next day is still Day 3")
        XCTAssertEqual(t.resolve(d("2026-12-15"), zone: la).label, "Day 2 · Assembly")
    }

    func testPausingOrKeepingStillDecidesTheRotation() {
        var t = plan().build(); let s = assembly(); t = t.addingTemplate(s)
        let kept = t.special(from: d("2026-12-14"), name: "A", templateID: s.id, rotation: .keep)
        let paused = t.special(from: d("2026-12-14"), name: "A", templateID: s.id, rotation: .pause)
        XCTAssertEqual(kept.resolve(d("2026-12-15"), zone: la).label, "Day 2")
        XCTAssertEqual(paused.resolve(d("2026-12-15"), zone: la).label, "Day 1")
        // And a holiday, as before.
        XCTAssertEqual(plan().build().closing(from: d("2026-12-14"), name: "x", rotation: .pause).resolve(d("2026-12-15"), zone: la).label, "Day 1")
        XCTAssertEqual(plan().build().closing(from: d("2026-12-14"), name: "x", rotation: .keep).resolve(d("2026-12-15"), zone: la).label, "Day 2")
    }

    func testEditingOnlyOneDateLeavesTheRecurringDayAlone() {
        let t = plan().build()
        let day2 = t.template(t.rotationDays[1].templateID!)!
        var edited = day2
        edited.blocks[0].endMinute -= 20        // a shorter first class, on this date only
        let one = t.applyingEdit(edited, scope: .onlyOn(d("2026-12-15")), zone: la)
        XCTAssertEqual(one.resolve(d("2026-12-15"), zone: la).blocks[0].end.timeIntervalSince(one.resolve(d("2026-12-15"), zone: la).blocks[0].start), 30 * 60)
        XCTAssertEqual(one.resolve(d("2026-12-15"), zone: la).label, "Day 2 · Day 2", "still Day 2")
        XCTAssertEqual(one.template(one.rotationDays[1].templateID)?.blocks, day2.blocks, "the recurring day is untouched")
        let next = d("2026-12-18")          // the following Day 2
        XCTAssertEqual(one.resolve(next, zone: la).blocks[0].end.timeIntervalSince(one.resolve(next, zone: la).blocks[0].start), 50 * 60)
        XCTAssertEqual(one.resolve(d("2026-12-16"), zone: la).label, "Day 3", "the rotation did not move")
        // Removing the one-day exception restores normal.
        XCTAssertEqual(titles(one.removingException(one.exceptions[0].id), "2026-12-15"), titles(t, "2026-12-15"))
    }

    func testEditingTheRecurringDayChangesEveryDateOfIt() {
        let t = plan().build()
        var day2 = t.template(t.rotationDays[1].templateID!)!
        day2.blocks[0].endMinute -= 20
        let all = t.applyingEdit(day2, scope: .allUses, zone: la)
        for date in ["2026-12-15", "2026-12-18", "2027-01-05"] {
            let b = all.resolve(d(date), zone: la).blocks[0]
            XCTAssertEqual(b.end.timeIntervalSince(b.start), 30 * 60, date)
        }
        XCTAssertTrue(all.exceptions.isEmpty)
        XCTAssertEqual(all.dates(using: day2.id, from: d("2026-12-14"), through: d("2026-12-31"), zone: la).count, 5)
    }

    func testEditingASavedSpecialScheduleDistinguishesTemplateFromDate() {
        var t = plan().build(); let s = assembly(); t = t.addingTemplate(s)
        t = t.special(from: d("2026-12-15"), name: "Assembly", templateID: s.id, rotation: .keep)
        t = t.special(from: d("2027-01-05"), name: "Assembly", templateID: s.id, rotation: .keep)
        XCTAssertEqual(t.usages(of: s.id).count, 2)
        var edited = s; edited.blocks[0].endMinute = 9 * 60 + 20
        let template = t.applyingEdit(edited, scope: .allUses, zone: la)
        for date in ["2026-12-15", "2027-01-05"] { let b = template.resolve(d(date), zone: la).blocks[0]; XCTAssertEqual(b.end.timeIntervalSince(b.start), 20 * 60) }
        let single = t.applyingEdit(edited, scope: .onlyOn(d("2026-12-15")), zone: la)
        let first = single.resolve(d("2026-12-15"), zone: la).blocks[0], other = single.resolve(d("2027-01-05"), zone: la).blocks[0]
        XCTAssertEqual(first.end.timeIntervalSince(first.start), 20 * 60)
        XCTAssertEqual(other.end.timeIntervalSince(other.start), 30 * 60, "the other date still uses the saved schedule")
        XCTAssertEqual(single.template(s.id)?.blocks, s.blocks)
    }

    func testAMultiDayExceptionIsSplitToEditOneOfItsDays() {
        var t = plan().build(); let s = assembly(); t = t.addingTemplate(s)
        t = t.special(from: d("2026-12-14"), to: d("2026-12-16"), name: "Exams", templateID: s.id, rotation: .keep)
        var edited = s; edited.blocks[0].endMinute += 10
        let split = t.applyingEdit(edited, scope: .onlyOn(d("2026-12-15")), zone: la)
        XCTAssertEqual(split.exceptions.count, 3)
        XCTAssertEqual(split.exceptions.map(\.start), [d("2026-12-14"), d("2026-12-15"), d("2026-12-16")])
        func length(_ date: String) -> TimeInterval { let b = split.resolve(d(date), zone: la).blocks[0]; return b.end.timeIntervalSince(b.start) }
        XCTAssertEqual([length("2026-12-14"), length("2026-12-15"), length("2026-12-16")], [1800, 2400, 1800])
        XCTAssertEqual(split.isolating(d("2026-12-15")), split, "already alone")
    }

    func testStartingACustomDayFromTheDayItReplaces() {
        let t = plan().build()
        let (custom, id) = t.customizing(d("2026-12-15"), name: "Pep rally", zone: la)
        XCTAssertEqual(custom.template(id)?.blocks.map(\.period), t.template(t.rotationDays[1].templateID!)?.blocks.map(\.period), "begins as a copy of Day 2")
        XCTAssertNotEqual(id, t.rotationDays[1].templateID)
        XCTAssertEqual(custom.template(id)?.special, true)
        XCTAssertEqual(titles(custom, "2026-12-16"), titles(t, "2026-12-16"))
        XCTAssertEqual(custom.resolve(d("2026-12-15"), zone: la).exceptionName, "Pep rally")
    }

    func testCalendarShowsTheEditedDayAndNothingElseMoves() {
        var data = AppData()
        data.preferences.schoolTimeZone = la.identifier
        var t = plan().build()
        var edited = t.template(t.rotationDays[1].templateID!)!
        edited.blocks = edited.sortedBlocks.reversed().enumerated().map { i, b in var c = b; c.startMinute = edited.sortedBlocks[i].startMinute; c.endMinute = edited.sortedBlocks[i].endMinute; return c }
        t = t.applyingEdit(edited, scope: .onlyOn(d("2026-12-15")), zone: la)
        data.timetables = [t]
        data.events = [EventItem(title: "Soccer", start: ISO8601DateFormatter().date(from: "2026-12-16T01:00:00Z")!, end: ISO8601DateFormatter().date(from: "2026-12-16T02:00:00Z")!)]
        var cal = Calendar(identifier: .gregorian); cal.timeZone = la
        let from = cal.date(from: DateComponents(year: 2026, month: 12, day: 15))!
        let items = Agenda.items(data, from: from, to: from.addingTimeInterval(86400), calendar: cal)
        let classes = items.filter { $0.category == .school }.map(\.title)
        XCTAssertEqual(classes, t.resolve(d("2026-12-15"), zone: la).blocks.filter { ![.free, .passing, .breakTime].contains($0.block.kind) }.map(\.title), "Calendar shows exactly what Schedule resolves")
        XCTAssertTrue(items.contains { $0.title == "Soccer" })
        XCTAssertEqual(data.events.count, 1)
    }

    // MARK: Existing data

    func testTimetablesSavedByV14StillReadAndResolveTheSame() throws {
        // What V1.4 wrote: no periods or activities keys.
        var t = Timetable.starter(.rotation, name: "Old", start: d("2026-08-24"))
        t.anchors = [RotationAnchor(date: d("2026-12-14"), position: 0)]
        t.classes = [SchoolClass(name: "Biology", colorHex: "#00AA00")]
        t.templates[0].blocks[0].classID = t.classes[0].id
        let json = try JSONEncoder().encode(t)
        let object = try JSONSerialization.jsonObject(with: json) as! [String: Any]
        XCTAssertNil(object["periods"]); XCTAssertNil(object["activities"])
        let decoded = try JSONDecoder().decode(Timetable.self, from: json)
        XCTAssertEqual(decoded, t)
        XCTAssertEqual(decoded.resolve(d("2026-12-14"), zone: la).blocks[0].title, "Biology")
        XCTAssertEqual(decoded.resolve(d("2026-12-14"), zone: la).blocks[1].title, "Period 2")
        XCTAssertTrue(decoded.periods.isEmpty)
    }

    func testNewFieldsRoundTripAndBackUp() throws {
        let t = plan().build()
        let decoded = try JSONDecoder().decode(Timetable.self, from: JSONEncoder().encode(t))
        XCTAssertEqual(decoded, t)
        XCTAssertEqual(decoded.periods.count, 7); XCTAssertEqual(decoded.activities.count, 2)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("usab-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = try Store(url: dir.appendingPathComponent("a.sqlite"))
        try store.mutate { $0.timetables = [t] }
        let file = dir.appendingPathComponent("b.nexusbackup")
        try Backup.export(store, to: file)
        try store.mutate { $0.timetables = [] }
        _ = try Backup.restore(file, into: store, password: nil, safetyDirectory: dir.appendingPathComponent("safety"))
        XCTAssertEqual(store.data.timetables, [t])
        XCTAssertEqual(try Store(url: dir.appendingPathComponent("a.sqlite")).data.timetables, [t])
    }

    func testChecksFindBrokenReferences() {
        var t = plan().build()
        t.templates[0].blocks[0].period = "42"
        XCTAssertTrue(t.problems().contains { $0.message.contains("period 42") })
        t = plan().build(); t.activities.removeAll()
        XCTAssertTrue(t.problems().contains { $0.message.contains("no longer exists") })
        t = plan().build(); t.periods[0].classID = UUID()
        XCTAssertTrue(t.problems().contains { $0.message.contains("period is assigned") })
        XCTAssertTrue(plan().build().problems().filter(\.isError).isEmpty)
    }
}
