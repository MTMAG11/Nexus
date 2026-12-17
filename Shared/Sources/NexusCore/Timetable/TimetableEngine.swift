import Foundation

public struct ResolvedBlock: Identifiable, Equatable, Sendable {
    /// Stable for the same timetable, day and entry, so it can be selected, shown again and given exceptions.
    public var id: String
    public var timetableID: UUID
    public var date: LocalDate
    public var block: TimetableBlock
    public var schoolClass: SchoolClass?
    public var start: Date
    public var end: Date
    /// Set for a custom entry such as Community Time.
    public var activity: TimetableActivity?
    /// The period's name ("Period 3") when the entry belongs to one.
    public var periodName: String?
    public var title: String { schoolClass?.name ?? block.label }
    public var room: String { block.room ?? schoolClass?.room ?? "" }
    public var notes: String { activity?.notes ?? schoolClass?.notes ?? "" }
    public var colorHex: String { activity?.colorHex ?? schoolClass?.colorHex ?? "#8B8D98" }
    public var isClass: Bool { block.kind == .classPeriod }
}

public struct ResolvedDay: Equatable, Sendable {
    public enum State: Equatable, Sendable { case school, closed, none }
    public var date: LocalDate
    public var state: State
    public var timetableID: UUID?
    /// "Day 2", "Week B", or the special schedule's name. Nil when there is nothing to say.
    public var label: String?
    /// The rotation position (0-based) the day is on, when it has one.
    public var rotationIndex: Int?
    public var exceptionName: String?
    public var templateName: String?
    public var templateID: UUID?
    public var blocks: [ResolvedBlock] = []
    public var hasSchool: Bool { state == .school }
}

public enum TimetableEngine {
    /// Which timetable applies to a day: the one whose term contains it, and if terms overlap, the one that began last.
    /// Academic periods nest, so a period that contains another one gives way to it on the days they share.
    public static func active(on date: LocalDate, in timetables: [Timetable]) -> Timetable? {
        let live = timetables.filter { $0.archivedAt == nil && $0.contains(date) }
        // Anything that is an ancestor of another live candidate steps aside.
        let outer = Set(live.flatMap { $0.ancestorIDs(in: timetables) })
        let inner = live.filter { !outer.contains($0.id) }
        return (inner.isEmpty ? live : inner).max { ($0.start, $0.createdAt, $0.id.uuidString) < ($1.start, $1.createdAt, $1.id.uuidString) }?
            .resolved(in: timetables)
    }

    public static func day(_ date: LocalDate, in timetables: [Timetable], zone: TimeZone) -> ResolvedDay {
        guard let t = active(on: date, in: timetables) else { return ResolvedDay(date: date, state: .none) }
        return t.resolve(date, zone: zone)
    }

    /// Class blocks overlapping a stretch of time. Generated on request; nothing is stored for future days.
    public static func blocks(from: Date, to: Date, in timetables: [Timetable], zone: TimeZone) -> [ResolvedBlock] {
        guard to > from, !timetables.isEmpty else { return [] }
        let first = LocalDate(from, zone: zone).adding(days: -1), last = LocalDate(to, zone: zone).adding(days: 1)
        guard first.days(until: last) <= 4000 else { return [] }
        var result: [ResolvedBlock] = []
        for n in first.dayNumber...last.dayNumber {
            result += day(LocalDate(dayNumber: n), in: timetables, zone: zone).blocks.filter { $0.start < to && $0.end > from }
        }
        return result.sorted { ($0.start, $0.id) < ($1.start, $1.id) }
    }

    public struct DayChange: Equatable, Sendable {
        public var date: LocalDate
        public var before: String
        public var after: String
    }

    public static func describe(_ day: ResolvedDay) -> String {
        switch day.state {
        case .none: return "No school"
        case .closed: return day.exceptionName.map { "No school (\($0))" } ?? "No school"
        case .school: return day.label ?? day.templateName ?? "School day"
        }
    }

    /// The days where a change alters what the timetable says, so the person sees the consequences first.
    public static func preview(of change: (inout Timetable) -> Void, on timetable: Timetable, from: LocalDate, days: Int, zone: TimeZone) -> [DayChange] {
        var after = timetable
        change(&after)
        return (0..<max(0, days)).compactMap { offset in
            let date = from.adding(days: offset)
            let a = describe(timetable.resolve(date, zone: zone)), b = describe(after.resolve(date, zone: zone))
            let blocksA = timetable.resolve(date, zone: zone).blocks.map(\.id), blocksB = after.resolve(date, zone: zone).blocks.map(\.id)
            return a == b && blocksA.count == blocksB.count ? nil : DayChange(date: date, before: a, after: b)
        }
    }
}

extension Timetable {
    // MARK: Which days count

    /// The exception that applies to a day. If several overlap, the one added last wins, so removing it
    /// brings back what was there before. A day never has two.
    public func exception(on date: LocalDate) -> ScheduleException? { exceptions.last { $0.covers(date) } }

    func heldNormally(_ date: LocalDate) -> Bool { schoolWeekdays.contains(date.weekday) }

    public func isSchoolDay(_ date: LocalDate) -> Bool {
        guard contains(date) else { return false }
        switch exception(on: date)?.kind {
        case .closed?: return false
        case .special?: return true
        default: return heldNormally(date)
        }
    }

    /// Whether the day uses up a rotation position. A paused day does not, so the next school day gets its position.
    func consumes(_ date: LocalDate) -> Bool {
        // An inherited period counts from where its parent began, so the rotation carries on across its start.
        guard date >= (cycleReference ?? start), end.map({ date <= $0 }) ?? true else { return false }
        guard let e = exception(on: date) else { return heldNormally(date) }
        switch e.kind {
        case .closed: return heldNormally(date) && e.rotation == .keep
        case .special: return e.rotation == .keep
        case .positionOverride: return heldNormally(date)
        }
    }

    // MARK: Rotation

    /// 0-based rotation position on a date. Counts the days that really use up a position from the nearest
    /// anchor, forwards or backwards. It is never the date taken modulo the length of the rotation.
    public func rotationPosition(on date: LocalDate) -> Int {
        let n = rotationLength
        let sorted = (anchors.isEmpty ? [RotationAnchor(date: start, position: 0)] : anchors).sorted { $0.date < $1.date }
        let anchor = sorted.last { $0.date <= date } ?? sorted[0]
        var count = 0
        if date >= anchor.date {
            for d in anchor.date.dayNumber..<date.dayNumber where consumes(LocalDate(dayNumber: d)) { count += 1 }
            return ((anchor.position + count) % n + n) % n
        }
        for d in date.dayNumber..<anchor.date.dayNumber where consumes(LocalDate(dayNumber: d)) { count += 1 }
        return ((anchor.position - count) % n + n) % n
    }

    func weekIndex(of date: LocalDate) -> Int {
        let reference = (cycleReference ?? start).adding(days: -((cycleReference ?? start).weekday - 1))
        let weeks = Int((Double(reference.days(until: date)) / 7).rounded(.down))
        let cycle = max(1, cycleWeeks)
        return ((weeks % cycle) + cycle) % cycle
    }

    public func resolve(_ date: LocalDate, zone: TimeZone) -> ResolvedDay {
        guard contains(date) else { return ResolvedDay(date: date, state: .none) }
        let exception = exception(on: date)
        if exception?.kind == .closed { return ResolvedDay(date: date, state: .closed, timetableID: id, exceptionName: exception?.name) }
        if exception == nil || exception?.kind == .positionOverride, !heldNormally(date) { return ResolvedDay(date: date, state: .none, timetableID: id) }

        var day = ResolvedDay(date: date, state: .school, timetableID: id, exceptionName: exception?.kind == .special ? exception?.name : nil)
        var chosen: DayTemplate?
        switch pattern {
        case .rotation:
            let position: Int
            if let e = exception, e.kind == .positionOverride, let p = e.position { position = min(max(0, p), rotationLength - 1) }
            else { position = rotationPosition(on: date) }
            let rotationDay = rotationDays.indices.contains(position) ? rotationDays[position] : nil
            // A day that does not take up a position has none to show.
            let positioned = exception?.kind != .special || exception?.rotation == .keep
            if positioned { day.rotationIndex = position; day.label = rotationDay?.label }
            chosen = template(rotationDay?.templateID)
        case .weekly:
            let key = Timetable.weeklyKey(week: weekIndex(of: date), weekday: date.weekday)
            chosen = template(weeklyTemplates[key])
            if cycleWeeks > 1 { day.label = "Week \(weekIndex(of: date) + 1)" }
        }
        if let e = exception, e.kind == .special {
            chosen = template(e.templateID) ?? chosen
            day.label = [day.label, e.name].compactMap { $0 }.joined(separator: " · ")
        }
        day.templateName = chosen?.name
        day.templateID = chosen?.id
        day.blocks = (chosen?.blocks ?? []).sorted { ($0.startMinute, $0.endMinute) < ($1.startMinute, $1.endMinute) }.map { raw in
            let r = effective(raw)
            return ResolvedBlock(id: "\(id.uuidString)|\(date)|\(raw.id.uuidString)", timetableID: id, date: date, block: r.block,
                                 schoolClass: r.schoolClass, start: date.instant(minute: raw.startMinute, in: zone),
                                 end: date.instant(minute: raw.endMinute, in: zone), activity: r.activity, periodName: r.periodName)
        }
        return day
    }

    /// What an entry shows once its period, class and activity are looked up.
    public func effective(_ raw: TimetableBlock) -> (block: TimetableBlock, schoolClass: SchoolClass?, activity: TimetableActivity?, periodName: String?) {
        var block = raw
        if let activity = activity(raw.activityID) {
            block.label = activity.name; block.kind = activity.kind
            if block.room == nil { block.room = activity.location }
            return (block, nil, activity, nil)
        }
        guard raw.kind == .classPeriod else { return (block, nil, nil, nil) }
        let period = period(raw.period)
        let cls = schoolClass(raw.classID) ?? schoolClass(period?.classID)
        if let raw = raw.period { block.label = period?.displayName ?? "Period \(raw)" }
        return (block, cls, nil, raw.period == nil ? nil : block.label)
    }

    // MARK: Changes
    // Each returns a changed copy, so a change is one edit to the configuration however many days it touches.

    public func closing(from: LocalDate, to: LocalDate? = nil, name: String, rotation: RotationEffect? = nil) -> Timetable {
        var copy = self
        copy.exceptions.append(ScheduleException(start: from, end: to, name: name, kind: .closed, rotation: rotation ?? defaultClosure))
        return copy
    }

    public func special(from: LocalDate, to: LocalDate? = nil, name: String, templateID: UUID, rotation: RotationEffect) -> Timetable {
        var copy = self
        copy.exceptions.append(ScheduleException(start: from, end: to, name: name, kind: .special, rotation: rotation, templateID: templateID))
        return copy
    }

    /// Only this day shows `position`; later days are unchanged.
    public func overriding(_ date: LocalDate, position: Int, name: String = "Corrected day") -> Timetable {
        var copy = self
        copy.exceptions.append(ScheduleException(start: date, name: name, kind: .positionOverride, rotation: .keep, position: position))
        return copy
    }

    /// From this date on the rotation counts from `position`. Earlier days keep their old positions.
    public func reanchoring(_ date: LocalDate, position: Int) -> Timetable {
        var copy = self
        copy.anchors.removeAll { $0.date == date }
        copy.anchors.append(RotationAnchor(date: date, position: min(max(0, position), rotationLength - 1)))
        copy.anchors.sort { $0.date < $1.date }
        return copy
    }

    public func removingException(_ id: UUID) -> Timetable {
        var copy = self
        copy.exceptions.removeAll { $0.id == id }
        return copy
    }

    /// The position the rotation would be at on the first day of a following term that carries on from this one.
    public func continuingPosition(on date: LocalDate) -> Int {
        guard let last = end ?? exceptions.map(\.end).max() else { return rotationPosition(on: date) }
        return (rotationPosition(on: last) + (consumes(last) ? 1 : 0)) % rotationLength
    }

    // MARK: Checking

    public struct Problem: Equatable, Sendable {
        public var message: String
        public var isError: Bool
    }

    public func problems() -> [Problem] {
        var found: [Problem] = []
        func add(_ message: String, error: Bool = true) { found.append(Problem(message: message, isError: error)) }
        if let end, end < start { add("The term ends before it starts.") }
        if schoolWeekdays.isEmpty { add("No school days are selected.") }
        if !schoolWeekdays.allSatisfy({ (1...7).contains($0) }) { add("A school weekday is not valid.") }
        if pattern == .rotation {
            if rotationDays.isEmpty { add("The rotation has no days.") }
            for day in rotationDays where template(day.templateID) == nil { add("“\(day.label)” has no schedule.", error: false) }
            if let bad = anchors.first(where: { !(0..<rotationLength).contains($0.position) }) { add("The rotation position for \(bad.date) is outside the rotation.") }
        } else if cycleWeeks < 1 { add("The week cycle must be at least one week.") }
        for t in templates {
            for b in t.blocks {
                if b.startMinute < 0 || b.endMinute > 24 * 60 || b.endMinute <= b.startMinute { add("“\(b.label)” in \(t.name) has an invalid time.") }
            }
            let sorted = t.blocks.sorted { $0.startMinute < $1.startMinute }
            for (a, b) in zip(sorted, sorted.dropFirst()) where b.startMinute < a.endMinute && a.endMinute > a.startMinute {
                add("“\(a.label)” and “\(b.label)” overlap in \(t.name).", error: false)
            }
            if t.blocks.contains(where: { $0.classID != nil && schoolClass($0.classID) == nil }) { add("\(t.name) refers to a class that no longer exists.") }
            if let b = t.blocks.first(where: { $0.activityID != nil && activity($0.activityID) == nil }) { add("“\(b.label)” in \(t.name) uses an entry that no longer exists.") }
            if let b = t.blocks.first(where: { $0.period != nil && period($0.period) == nil }) { add("\(t.name) uses period \(b.period ?? "") which is not in your period list.") }
        }
        let labels = periods.map { $0.label.lowercased() }
        if Set(labels).count != labels.count { add("Two periods have the same label.") }
        if periods.contains(where: { $0.classID != nil && schoolClass($0.classID) == nil }) { add("A period is assigned to a class that no longer exists.") }
        if let e = exceptions.first(where: { $0.kind == .special && template($0.templateID) == nil }) { add("“\(e.name)” uses a schedule that no longer exists.") }
        return found
    }
}

extension Array where Element == Timetable {
    /// Terms that cover some of the same days. Allowed (the later one wins) but worth telling the person.
    public func overlappingTerms() -> [(Timetable, Timetable)] {
        let live = filter { $0.archivedAt == nil }
        var pairs: [(Timetable, Timetable)] = []
        for (i, a) in live.enumerated() {
            for b in live[(i + 1)...] where a.start <= (b.end ?? .init(year: 9999, month: 12, day: 31)) && b.start <= (a.end ?? .init(year: 9999, month: 12, day: 31)) {
                pairs.append((a, b))
            }
        }
        return pairs
    }
}

// MARK: Starting points

extension Timetable {
    public enum Starter: String, CaseIterable, Sendable {
        case fixedDaily, weekly, alternatingDays, rotation, alternatingWeeks
        public var label: String {
            switch self {
            case .fixedDaily: return "Same every day"
            case .weekly: return "Different each weekday"
            case .alternatingDays: return "A / B days"
            case .rotation: return "Rotating days"
            case .alternatingWeeks: return "Alternating weeks"
            }
        }
    }

    /// A blank, editable skeleton: periods labelled in order with evenly spaced times. Not any school's timetable.
    public static func starter(_ kind: Starter, name: String, start: LocalDate, rotationLength: Int = 3, periods: Int = 7,
                               firstStartMinute: Int = 8 * 60, periodMinutes: Int = 50, gapMinutes: Int = 5,
                               schoolWeekdays: [Int] = [2, 3, 4, 5, 6]) -> Timetable {
        var t = Timetable(name: name, start: start)
        t.schoolWeekdays = schoolWeekdays.sorted()
        func template(_ title: String) -> DayTemplate {
            var blocks: [TimetableBlock] = []
            var minute = firstStartMinute
            for p in 1...max(1, periods) {
                blocks.append(TimetableBlock(label: "Period \(p)", startMinute: minute, endMinute: minute + periodMinutes))
                minute += periodMinutes + gapMinutes
            }
            return DayTemplate(name: title, blocks: blocks)
        }
        switch kind {
        case .fixedDaily:
            let day = template("Every day")
            t.templates = [day]; t.rotationDays = [RotationDay(label: "Every day", templateID: day.id)]
        case .alternatingDays, .rotation:
            let count = kind == .alternatingDays ? 2 : max(2, rotationLength)
            let labels = kind == .alternatingDays ? ["A day", "B day"] : (1...count).map { "Day \($0)" }
            for label in labels {
                let day = template(label)
                t.templates.append(day)
                t.rotationDays.append(RotationDay(label: label, templateID: day.id))
            }
            t.anchors = [RotationAnchor(date: start, position: 0)]
        case .weekly, .alternatingWeeks:
            t.pattern = .weekly
            t.cycleWeeks = kind == .weekly ? 1 : 2
            for week in 0..<t.cycleWeeks {
                for weekday in t.schoolWeekdays {
                    let day = template("Week \(week + 1) \(Calendar.current.shortWeekdaySymbols[weekday - 1])")
                    t.templates.append(day)
                    t.weeklyTemplates[weeklyKey(week: week, weekday: weekday)] = day.id
                }
            }
        }
        return t
    }
}
