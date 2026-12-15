import Foundation

// Everything here is plain data in, plain data out: the editors in the app call these, and tests check them.

// MARK: Period sequences

public enum PeriodSequence {
    public struct Parsed: Equatable, Sendable {
        public var periods: [String] = []
        /// Words that matched no period, so they can be pointed out rather than dropped.
        public var unknown: [String] = []
    }

    /// "1 2 3", "6,7,1", "A B C" and ranges such as "1-5" (a range may wrap: "6-2" in a 7-period day is 6 7 1 2).
    /// Words are matched to period labels or names without regard to case.
    public static func parse(_ text: String, periods: [PeriodDef]) -> Parsed {
        var result = Parsed()
        func match(_ word: String) -> String? {
            periods.first { $0.label.caseInsensitiveCompare(word) == .orderedSame || $0.displayName.caseInsensitiveCompare(word) == .orderedSame }?.label
        }
        let separators = CharacterSet(charactersIn: ",;\n\t ")
        for raw in text.components(separatedBy: separators) where !raw.isEmpty {
            if let label = match(raw) { result.periods.append(label); continue }
            // A range, only when the whole word is not itself a label.
            let ends = raw.split(separator: "-", maxSplits: 1).map(String.init)
            if ends.count == 2, let from = match(ends[0]), let to = match(ends[1]),
               let a = periods.firstIndex(where: { $0.label == from }), let b = periods.firstIndex(where: { $0.label == to }) {
                var i = a
                result.periods.append(periods[i].label)
                while i != b { i = (i + 1) % periods.count; result.periods.append(periods[i].label) }
                continue
            }
            result.unknown.append(raw)
        }
        return result
    }

    /// `count` periods in order from `first`, wrapping round to the start of the list. Only ever offered, never assumed.
    public static func sequential(from first: String, count: Int, periods: [PeriodDef]) -> [String] {
        guard !periods.isEmpty, count > 0, let start = periods.firstIndex(where: { $0.label == first }) else { return [] }
        return (0..<count).map { periods[(start + $0) % periods.count].label }
    }

    public static func text(_ periods: [String]) -> String { periods.joined(separator: " ") }
}

// MARK: Autofill

public struct AutofillResult: Equatable, Sendable {
    public var template: DayTemplate
    /// Class slots in the day and periods supplied.
    public var slots: Int
    public var supplied: Int
    /// Periods given beyond the last slot. They are not applied.
    public var excess: [String]
    /// Slots that got no period because too few were given. They keep what they had.
    public var unfilled: Int
    /// Periods that are not in the period list.
    public var unknown: [String]
    /// Slots that had their own class chosen, which the period now replaces.
    public var replacedOverrides: Int
    public var matches: Bool { excess.isEmpty && unfilled == 0 && unknown.isEmpty }
}

extension DayTemplate {
    /// Positions of the class slots, in time order. Lunch, Community Time and every other entry are not slots.
    public var classSlotIndices: [Int] { sortedBlocks.indices.filter { sortedBlocks[$0].kind == .classPeriod && sortedBlocks[$0].activityID == nil } }
    public var classSlotCount: Int { classSlotIndices.count }
    /// The period of each class slot in order; nil where a slot has none yet.
    public var sequence: [String?] { classSlotIndices.map { sortedBlocks[$0].period } }
    public var sortedBlocks: [TimetableBlock] { blocks.sorted { ($0.startMinute, $0.endMinute) < ($1.startMinute, $1.endMinute) } }

    /// Puts the given periods into the class slots in order. Entries that are not class slots, and every bell time, are untouched.
    /// A mismatch is reported, never papered over: too many periods are not applied, too few leave the last slots as they were.
    public func filled(with sequence: [String], periods: [PeriodDef]) -> AutofillResult {
        var copy = self
        copy.blocks = sortedBlocks
        let slots = copy.classSlotIndices
        var unknown: [String] = [], replaced = 0, applied = 0
        for (slot, label) in zip(slots, sequence) {
            guard let def = periods.first(where: { $0.label == label }) else { unknown.append(label); continue }
            if copy.blocks[slot].classID != nil { replaced += 1 }
            copy.blocks[slot].period = def.label
            copy.blocks[slot].classID = nil
            applied += 1
        }
        return AutofillResult(template: copy, slots: slots.count, supplied: sequence.count,
                              excess: Array(sequence.dropFirst(slots.count)), unfilled: max(0, slots.count - sequence.count),
                              unknown: unknown, replacedOverrides: replaced)
    }

    /// Class slots made empty: for a structure to be reused with a new sequence.
    public func withoutPeriods() -> DayTemplate {
        var copy = self
        for i in copy.blocks.indices where copy.blocks[i].kind == .classPeriod && copy.blocks[i].activityID == nil { copy.blocks[i].period = nil; copy.blocks[i].classID = nil }
        return copy
    }
}

// MARK: Reordering and shifting

public enum ReorderMode: String, CaseIterable, Sendable {
    /// Bell times belong to the positions in the day: entries swap places and the times stay where they are.
    case keepTimes
    /// Each entry keeps its own length and the gaps stay between the same positions: the whole day is laid out again.
    case carryTimes
}

extension DayTemplate {
    /// The entry at `from` moved so it ends up at `to`. Never overlaps: both modes keep the day in time order.
    /// Returns nil when the day would run past midnight.
    public func moving(from: Int, to: Int, mode: ReorderMode = .keepTimes) -> DayTemplate? {
        var items = sortedBlocks
        guard items.indices.contains(from), (0..<items.count).contains(to), from != to else { return self }
        let slots = items.map { ($0.startMinute, $0.endMinute) }
        let moved = items.remove(at: from)
        items.insert(moved, at: to)
        switch mode {
        case .keepTimes:
            for i in items.indices { items[i].startMinute = slots[i].0; items[i].endMinute = slots[i].1 }
        case .carryTimes:
            // Gap after each position stays with that position.
            let gaps = zip(slots, slots.dropFirst()).map { max(0, $1.0 - $0.1) }
            var minute = slots[0].0
            for i in items.indices {
                let length = items[i].endMinute - items[i].startMinute
                items[i].startMinute = minute; items[i].endMinute = minute + length
                minute += length + (i < gaps.count ? gaps[i] : 0)
            }
            guard (items.last?.endMinute ?? 0) <= 24 * 60 else { return nil }
        }
        var copy = self
        copy.blocks = items
        return copy
    }

    /// Moves every entry from `index` on by `minutes` (negative for earlier). Nil if anything would leave the day.
    public func shifting(from index: Int = 0, by minutes: Int) -> DayTemplate? {
        var items = sortedBlocks
        guard index >= 0, index < items.count else { return self }
        for i in index..<items.count {
            items[i].startMinute += minutes; items[i].endMinute += minutes
            guard items[i].startMinute >= 0, items[i].endMinute <= 24 * 60 else { return nil }
        }
        if index > 0, let before = items[index - 1] as TimetableBlock?, items[index].startMinute < before.endMinute { return nil }
        var copy = self
        copy.blocks = items
        return copy
    }

    /// Adds an entry after the last one (or at `index`), keeping the day in order. The new entry gets `minutes` after the previous end.
    public func appending(_ block: TimetableBlock, at index: Int? = nil) -> DayTemplate {
        var copy = self
        copy.blocks = sortedBlocks
        copy.blocks.insert(block, at: min(max(0, index ?? copy.blocks.count), copy.blocks.count))
        return copy
    }

    public func removing(_ id: UUID) -> DayTemplate {
        var copy = self; copy.blocks.removeAll { $0.id == id }; return copy
    }

    /// A new schedule with the same content and new identities, so editing it never touches the original.
    public func copy(named name: String? = nil) -> DayTemplate {
        var copy = self
        copy.id = UUID()
        if let name { copy.name = name }
        copy.blocks = blocks.map { var b = $0; b.id = UUID(); return b }
        return copy
    }

    /// Where a new entry of `minutes` fits: right after the last one, or nil if that would pass midnight.
    public func nextSlot(minutes: Int, gap: Int = 0) -> (start: Int, end: Int)? {
        let start = (sortedBlocks.last?.endMinute).map { $0 + gap } ?? 8 * 60
        return start + minutes <= 24 * 60 ? (start, start + minutes) : nil
    }
}

// MARK: Copying

public struct CopyOptions: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    /// The entries: class slots and the lunch, Community Time and other activities between them.
    public static let entries = CopyOptions(rawValue: 1)
    /// Start and end times.
    public static let times = CopyOptions(rawValue: 2)
    /// Which period is in each class slot.
    public static let sequence = CopyOptions(rawValue: 4)
    public static let everything: CopyOptions = [.entries, .times, .sequence]
}

extension DayTemplate {
    /// This day with parts of `other` copied in. Always a copy: `other` is never changed and nothing stays linked to it.
    public func copying(from other: DayTemplate, _ options: CopyOptions, periods: [PeriodDef] = []) -> DayTemplate {
        var result = self
        let source = other.sortedBlocks
        if options.contains(.entries) {
            var blocks = source.map { b -> TimetableBlock in var c = b; c.id = UUID(); return c }
            let mine = sortedBlocks
            if !options.contains(.times) {
                // Keep this day's times position by position where it has them.
                for i in blocks.indices where mine.indices.contains(i) { blocks[i].startMinute = mine[i].startMinute; blocks[i].endMinute = mine[i].endMinute }
            }
            if !options.contains(.sequence) {
                for i in blocks.indices where blocks[i].kind == .classPeriod && blocks[i].activityID == nil { blocks[i].period = nil; blocks[i].classID = nil }
            }
            result.blocks = blocks
        } else {
            var mine = sortedBlocks
            if options.contains(.times) {
                for i in mine.indices where source.indices.contains(i) { mine[i].startMinute = source[i].startMinute; mine[i].endMinute = source[i].endMinute }
            }
            result.blocks = mine
            if options.contains(.sequence) {
                result = result.filled(with: other.sequence.compactMap { $0 }, periods: periods).template
            }
        }
        return result
    }
}

// MARK: Timetable-level edits

extension Timetable {
    public enum Usage: Equatable, Sendable {
        case rotationDay(String)
        case weekday(week: Int, weekday: Int)
        case exception(UUID, name: String, start: LocalDate, end: LocalDate)
    }

    /// Everything that shows this schedule. More than one means they are linked: editing it changes them all.
    public func usages(of templateID: UUID) -> [Usage] {
        var found: [Usage] = []
        for d in rotationDays where d.templateID == templateID { found.append(.rotationDay(d.label)) }
        for (key, id) in weeklyTemplates.sorted(by: { $0.key < $1.key }) where id == templateID {
            let parts = key.split(separator: "-").compactMap { Int($0) }
            if parts.count == 2 { found.append(.weekday(week: parts[0], weekday: parts[1])) }
        }
        for e in exceptions where e.kind == .special && e.templateID == templateID { found.append(.exception(e.id, name: e.name, start: e.start, end: e.end)) }
        return found
    }

    /// Saved special schedules: those not used by the rotation or the week.
    public var specialTemplates: [DayTemplate] {
        templates.filter { t in
            t.special == true || (!rotationDays.contains { $0.templateID == t.id } && !weeklyTemplates.values.contains(t.id) && t.special != false)
        }
    }

    /// Normal days that would show this schedule between two dates, so a change can say how many it reaches.
    public func dates(using templateID: UUID, from: LocalDate, through: LocalDate, zone: TimeZone) -> [LocalDate] {
        guard from <= through, from.days(until: through) <= 800 else { return [] }
        return (from.dayNumber...through.dayNumber).map { LocalDate(dayNumber: $0) }.filter { resolve($0, zone: zone).templateID == templateID }
    }

    public func addingTemplate(_ template: DayTemplate) -> Timetable {
        var copy = self; copy.templates.append(template); return copy
    }

    /// Gives a rotation day (or weekday) its own copy of a schedule shared with others, so editing it is independent.
    public func unlinkingRotationDay(_ dayID: UUID) -> Timetable {
        var copy = self
        guard let i = copy.rotationDays.firstIndex(where: { $0.id == dayID }), let source = template(copy.rotationDays[i].templateID) else { return self }
        let clone = source.copy(named: copy.rotationDays[i].label)
        copy.templates.append(clone)
        copy.rotationDays[i].templateID = clone.id
        return copy
    }

    /// Replaces a schedule. `allUses`: every day that shows it changes. `onlyOn`: just that date gets its own edited copy
    /// as a special schedule, and the original and every other date stay as they are.
    public enum EditScope: Equatable, Sendable { case allUses, onlyOn(LocalDate) }

    public func applyingEdit(_ edited: DayTemplate, scope: EditScope, zone: TimeZone) -> Timetable {
        var copy = self
        switch scope {
        case .allUses:
            if let i = copy.templates.firstIndex(where: { $0.id == edited.id }) { copy.templates[i] = edited } else { copy.templates.append(edited) }
        case .onlyOn(let date):
            var clone = edited.copy(named: "\(edited.name) · \(date)")
            clone.special = true
            copy.templates.append(clone)
            copy = copy.isolating(date)
            if let i = copy.exceptions.lastIndex(where: { $0.kind == .special && $0.covers(date) }) {
                copy.exceptions[i].templateID = clone.id
            } else {
                // It still stands in for the same rotation day, so it keeps its place in the rotation.
                let effect: RotationEffect = (pattern == .rotation && heldNormally(date)) ? .keep : .pause
                copy.exceptions.append(ScheduleException(start: date, name: edited.name, kind: .special, rotation: effect, templateID: clone.id))
            }
        }
        return copy
    }

    /// Splits a multi-day exception so `date` stands alone. Others are untouched.
    public func isolating(_ date: LocalDate) -> Timetable {
        var copy = self
        guard let i = copy.exceptions.lastIndex(where: { $0.covers(date) }), copy.exceptions[i].start != copy.exceptions[i].end else { return self }
        let original = copy.exceptions[i]
        var pieces: [ScheduleException] = []
        if original.start < date { var p = original; p.id = UUID(); p.end = date.adding(days: -1); pieces.append(p) }
        var middle = original; middle.start = date; middle.end = date; pieces.append(middle)
        if date < original.end { var p = original; p.id = UUID(); p.start = date.adding(days: 1); pieces.append(p) }
        copy.exceptions.remove(at: i)
        copy.exceptions.insert(contentsOf: pieces, at: i)
        return copy
    }

    /// A special schedule for one date starting from a copy of what that date shows now (or from nothing), already in place.
    public func customizing(_ date: LocalDate, name: String, zone: TimeZone) -> (Timetable, templateID: UUID) {
        let base = template(resolve(date, zone: zone).templateID) ?? DayTemplate(name: name)
        var clone = base.copy(named: name)
        clone.special = true
        let copy = addingTemplate(clone).applyingEdit(clone, scope: .allUses, zone: zone)
        let effect: RotationEffect = (pattern == .rotation && heldNormally(date)) ? .keep : .pause
        var result = copy.isolating(date)
        result.exceptions.append(ScheduleException(start: date, name: name, kind: .special, rotation: effect, templateID: clone.id))
        return (result, clone.id)
    }

    /// Mapping a period to a class, creating the class if it is new.
    public func assigning(period label: String, to classID: UUID?) -> Timetable {
        var copy = self
        if let i = copy.periods.firstIndex(where: { $0.label == label }) { copy.periods[i].classID = classID }
        else { copy.periods.append(PeriodDef(label: label, classID: classID)) }
        return copy
    }

    /// A new activity that can be used in any day.
    public func addingActivity(_ activity: TimetableActivity) -> Timetable {
        var copy = self; copy.activities.append(activity); return copy
    }
}

extension Timetable {
    /// What each entry of a schedule shows, in time order: the class, activity or period name.
    public func entryTitles(_ template: DayTemplate) -> [String] {
        template.sortedBlocks.map { raw in
            let r = effective(raw)
            return r.schoolClass?.name ?? r.block.label
        }
    }

    /// The schedule that normally applies to a date, ignoring any special schedule on it.
    public func recurringTemplateID(on date: LocalDate) -> UUID? {
        switch pattern {
        case .rotation:
            let position: Int
            if let e = exception(on: date), e.kind == .positionOverride, let p = e.position { position = min(max(0, p), rotationLength - 1) }
            else { position = rotationPosition(on: date) }
            return rotationDays.indices.contains(position) ? rotationDays[position].templateID : nil
        case .weekly:
            return weeklyTemplates[Timetable.weeklyKey(week: weekIndex(of: date), weekday: date.weekday)]
        }
    }
}

extension SetupPlan {
    /// The shared day structure as a schedule that can be edited with the ordinary entry editor.
    public var structureTemplate: DayTemplate {
        DayTemplate(name: "Daily structure", blocks: structure.map { s in
            var b = TimetableBlock(label: "Class", kind: .classPeriod, startMinute: s.startMinute, endMinute: s.endMinute)
            b.id = s.id
            if let a = activities.first(where: { $0.id == s.activityID }) { b.label = a.name; b.kind = a.kind; b.activityID = a.id }
            return b
        })
    }

    public mutating func setStructure(_ template: DayTemplate) {
        structure = template.sortedBlocks.map { b in
            var s = StructureSlot(activityID: b.activityID, startMinute: b.startMinute, endMinute: b.endMinute)
            s.id = b.id
            return s
        }
    }

    /// A timetable holding only the periods, classes and activities, so shared editors can look things up.
    public var context: Timetable {
        get {
            var t = Timetable(name: name, start: start)
            t.periods = periods; t.classes = classes; t.activities = activities
            return t
        }
        set { periods = newValue.periods; classes = newValue.classes; activities = newValue.activities }
    }
}
