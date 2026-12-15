import Foundation

/// One entry in the structure of a school day: a slot for a class, or a named activity, each with its bell times.
public struct StructureSlot: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    /// Nil is a class slot: which class goes in it depends on the day's period sequence.
    public var activityID: UUID?
    public var startMinute: Int
    public var endMinute: Int
    public init(activityID: UUID? = nil, startMinute: Int, endMinute: Int) { self.activityID = activityID; self.startMinute = startMinute; self.endMinute = endMinute }
    public var isClassSlot: Bool { activityID == nil }
}

/// Everything the setup asks for, kept as a draft until the timetable is made. Plain data so a half-finished
/// setup can be kept and resumed.
public struct SetupPlan: Equatable, Sendable {
    public struct Day: Equatable, Identifiable, Sendable {
        public var id = UUID()
        public var label: String
        /// Periods for the class slots, in order.
        public var sequence: [String] = []
        /// Typed text for the sequence, kept so what you typed stays as you typed it.
        public var sequenceText = ""
        /// A day with its own structure; nil uses the shared one.
        public var structure: [StructureSlot]?
        public init(label: String) { self.label = label }
    }

    public var kind = Timetable.Starter.rotation
    public var name = "School year"
    public var start: LocalDate
    public var end: LocalDate?
    public var schoolWeekdays = [2, 3, 4, 5, 6]
    public var rotationLength = 3
    public var periods: [PeriodDef] = []
    public var classes: [SchoolClass] = []
    public var activities: [TimetableActivity] = []
    public var structure: [StructureSlot] = []
    public var days: [Day] = []
    public var anchorDate: LocalDate
    public var anchorPosition = 0
    public var closures: [ScheduleException] = []
    /// Optional: divide the year into semesters, trimesters or quarters. Nothing is divided when nil.
    public var academicStarter: AcademicStarter?
    /// Whether the rotation starts again at the first day in each new period (otherwise it carries on).
    public var restartEachPeriod = false

    public init(start: LocalDate) { self.start = start; anchorDate = start }

    /// The names of the days for the chosen kind of schedule.
    public static func dayLabels(kind: Timetable.Starter, rotationLength: Int, schoolWeekdays: [Int], symbols: [String]) -> [String] {
        func weekdays(_ prefix: String) -> [String] { schoolWeekdays.sorted { ($0 + 5) % 7 < ($1 + 5) % 7 }.map { prefix + symbols[$0 - 1] } }
        switch kind {
        case .fixedDaily: return ["Every day"]
        case .alternatingDays: return ["A day", "B day"]
        case .rotation: return (1...max(2, rotationLength)).map { "Day \($0)" }
        case .weekly: return weekdays("")
        case .alternatingWeeks: return weekdays("Week 1 ") + weekdays("Week 2 ")
        }
    }

    /// Replaces the days for the current kind, keeping what was already entered for days that still exist by position.
    public mutating func resetDays(symbols: [String]) {
        let labels = Self.dayLabels(kind: kind, rotationLength: rotationLength, schoolWeekdays: schoolWeekdays, symbols: symbols)
        var next = labels.map { Day(label: $0) }
        for i in next.indices where days.indices.contains(i) { next[i].sequence = days[i].sequence; next[i].sequenceText = days[i].sequenceText; next[i].structure = days[i].structure }
        days = next
    }

    /// `count` periods labelled "1"…"N", for a first draft. Names and mappings are yours to change.
    public static func numberedPeriods(_ count: Int) -> [PeriodDef] { (1...max(1, count)).map { PeriodDef(label: "\($0)") } }

    /// `classSlots` class slots from `firstStart`, back to back with `gap` minutes between, each `length` minutes.
    public static func evenSlots(classSlots: Int, firstStart: Int, length: Int, gap: Int) -> [StructureSlot] {
        var minute = firstStart
        return (0..<max(0, classSlots)).map { _ in
            defer { minute += length + gap }
            return StructureSlot(startMinute: minute, endMinute: min(minute + length, 24 * 60))
        }
    }

    /// Fills every day from where the previous one stopped, in order: day 1 gets periods 1…n, day 2 carries on after that, wrapping round.
    public mutating func fillSequentially() {
        var next = periods.first?.label
        for i in days.indices {
            let slots = (days[i].structure ?? structure).filter(\.isClassSlot).count
            guard let from = next else { break }
            days[i].sequence = PeriodSequence.sequential(from: from, count: slots, periods: periods)
            days[i].sequenceText = PeriodSequence.text(days[i].sequence)
            if let last = days[i].sequence.last, let at = periods.firstIndex(where: { $0.label == last }), !periods.isEmpty { next = periods[(at + 1) % periods.count].label }
        }
    }

    // MARK: Checks

    public struct Issue: Equatable, Sendable { public var message: String; public var isError: Bool }

    public func issues() -> [Issue] {
        var found: [Issue] = []
        let labels = periods.map { $0.label.lowercased() }
        if periods.isEmpty { found.append(Issue(message: "Add at least one period.", isError: true)) }
        if labels.contains("") { found.append(Issue(message: "A period has no label.", isError: true)) }
        if Set(labels).count != labels.count { found.append(Issue(message: "Two periods have the same label.", isError: true)) }
        if schoolWeekdays.isEmpty { found.append(Issue(message: "Choose at least one school day.", isError: true)) }
        if structure.isEmpty && days.allSatisfy({ $0.structure == nil }) { found.append(Issue(message: "The day has no entries yet.", isError: true)) }
        for day in days {
            let slots = (day.structure ?? structure).filter(\.isClassSlot).count
            let parsed = PeriodSequence.parse(day.sequenceText, periods: periods)
            if !parsed.unknown.isEmpty { found.append(Issue(message: "\(day.label): “\(parsed.unknown.joined(separator: ", "))” is not one of your periods.", isError: true)) }
            if parsed.periods.count > slots { found.append(Issue(message: "\(day.label): \(parsed.periods.count) periods for \(slots) class slots. The extra ones will not be used.", isError: false)) }
            if parsed.periods.count < slots && !day.sequenceText.isEmpty { found.append(Issue(message: "\(day.label): \(parsed.periods.count) periods for \(slots) class slots. The last \(slots - parsed.periods.count) stay empty.", isError: false)) }
            if day.sequenceText.isEmpty && slots > 0 { found.append(Issue(message: "\(day.label) has no period sequence yet.", isError: false)) }
        }
        for slot in structure + days.flatMap({ $0.structure ?? [] }) where slot.startMinute < 0 || slot.endMinute > 24 * 60 || slot.endMinute <= slot.startMinute {
            found.append(Issue(message: "An entry has an invalid time.", isError: true)); break
        }
        let ordered = structure.sorted { $0.startMinute < $1.startMinute }
        for (a, b) in zip(ordered, ordered.dropFirst()) where b.startMinute < a.endMinute { found.append(Issue(message: "Two entries overlap.", isError: false)); break }
        if academicStarter != nil {
            if end == nil { found.append(Issue(message: "Give the year an end date to divide it into semesters or quarters.", isError: true)) }
            else if let end, start.days(until: end) < 60 { found.append(Issue(message: "The year is too short to divide.", isError: true)) }
        }
        return found
    }

    /// The year and, when a starter is chosen, the periods inside it. The periods take everything from the year
    /// until they are changed, so nothing is copied.
    public func buildAll() -> [Timetable] {
        let year = build()
        guard let academicStarter, year.end != nil else { return [year] }
        return [year] + academicStarter.periods(in: year, restartRotation: restartEachPeriod)
    }

    // MARK: Building

    /// The timetable this plan describes. Class slots are filled from each day's sequence; everything else is carried over as given.
    public func build() -> Timetable {
        var t = Timetable(name: name, start: start, end: end)
        t.schoolWeekdays = schoolWeekdays.sorted()
        t.periods = periods
        t.activities = activities
        let used = Set(periods.compactMap(\.classID))
        t.classes = classes.filter { used.contains($0.id) }
        func template(_ day: Day) -> DayTemplate {
            var blocks: [TimetableBlock] = []
            let slots = (day.structure ?? structure).sorted { ($0.startMinute, $0.endMinute) < ($1.startMinute, $1.endMinute) }
            for s in slots {
                if let a = activities.first(where: { $0.id == s.activityID }) {
                    var b = TimetableBlock(label: a.name, kind: a.kind, startMinute: s.startMinute, endMinute: s.endMinute)
                    b.activityID = a.id
                    blocks.append(b)
                } else {
                    blocks.append(TimetableBlock(label: "Class", kind: .classPeriod, startMinute: s.startMinute, endMinute: s.endMinute))
                }
            }
            let shell = DayTemplate(name: day.label, blocks: blocks)
            let parsed = day.sequence.isEmpty ? PeriodSequence.parse(day.sequenceText, periods: periods).periods : day.sequence
            return shell.filled(with: parsed, periods: periods).template
        }
        switch kind {
        case .fixedDaily, .alternatingDays, .rotation:
            t.pattern = .rotation
            for day in days {
                let tpl = template(day)
                t.templates.append(tpl)
                t.rotationDays.append(RotationDay(label: day.label, templateID: tpl.id))
            }
            t.anchors = [RotationAnchor(date: anchorDate, position: min(max(0, anchorPosition), max(0, t.rotationDays.count - 1)))]
        case .weekly, .alternatingWeeks:
            t.pattern = .weekly
            t.cycleWeeks = kind == .weekly ? 1 : 2
            let ordered = schoolWeekdays.sorted { ($0 + 5) % 7 < ($1 + 5) % 7 }
            for (i, day) in days.enumerated() {
                let tpl = template(day)
                t.templates.append(tpl)
                let week = ordered.isEmpty ? 0 : i / ordered.count
                let weekday = ordered.isEmpty ? 2 : ordered[i % ordered.count]
                t.weeklyTemplates[Timetable.weeklyKey(week: week, weekday: weekday)] = tpl.id
            }
        }
        t.exceptions = closures
        return t
    }
}
