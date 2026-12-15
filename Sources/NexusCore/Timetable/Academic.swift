import Foundation

// Academic structure: years, semesters, trimesters, quarters and anything else a school uses. Each one is a
// `Timetable` that may sit inside another. A period that `inherits` stores only what it changes and reads the
// rest from its parent; a period that does not is a complete timetable of its own (the V1.4 behaviour).

extension Timetable {
    public var isInheriting: Bool { inherits == true && parentID != nil }
    public var ownsDays: Bool { ownDays == true }
    public var restartsRotation: Bool { restartRotation == true }

    // MARK: Hierarchy

    /// Ids from the parent upwards, stopping at a missing parent or a loop.
    public func ancestorIDs(in all: [Timetable]) -> [UUID] {
        var result: [UUID] = []
        var next = parentID
        while let id = next, !result.contains(id), id != self.id, result.count < 8, let parent = all.first(where: { $0.id == id }) {
            result.append(id)
            next = parent.parentID
        }
        return result
    }

    /// The chain from the outermost period down to this one.
    public func path(in all: [Timetable]) -> [Timetable] {
        ancestorIDs(in: all).reversed().compactMap { id in all.first { $0.id == id } } + [self]
    }

    public func children(in all: [Timetable]) -> [Timetable] {
        all.filter { $0.parentID == id && $0.id != id }.sorted { ($0.start, $0.name) < ($1.start, $1.name) }
    }

    /// "Academic year › Semester 2 › Quarter 3", for saying which period a day belongs to.
    public func pathName(in all: [Timetable]) -> String { path(in: all).map(\.name).joined(separator: " › ") }

    /// Whether this inheriting period changes anything from its parent.
    public var hasOverrides: Bool {
        ownsDays || restartsRotation || !(periodsStored ?? []).isEmpty || !classes.isEmpty || !(activitiesStored ?? []).isEmpty
            || !templates.isEmpty || !exceptions.isEmpty || !(removedIDs ?? []).isEmpty || !(removedPeriods ?? []).isEmpty
            || !anchors.isEmpty
    }

    // MARK: Inheritance

    /// The complete timetable this period shows: its parent's configuration with its own changes on top.
    /// Same id, name and dates as the period itself. A period that does not inherit is returned as it is.
    public func resolved(in all: [Timetable]) -> Timetable { resolve(in: all, depth: 0) }

    private func resolve(in all: [Timetable], depth: Int) -> Timetable {
        guard isInheriting, depth < 8, let parent = all.first(where: { $0.id == parentID }), parent.id != id else { return self }
        let base = parent.resolve(in: all, depth: depth + 1)
        let goneIDs = Set(removedIDs ?? [])
        let gonePeriods = Set((removedPeriods ?? []).map { $0.lowercased() })
        var out = self
        out.periods = Self.merge(base.periods.filter { !gonePeriods.contains($0.label.lowercased()) }, periods) { $0.label.lowercased() }
        out.classes = Self.merge(base.classes.filter { !goneIDs.contains($0.id) }, classes) { $0.id }
        out.activities = Self.merge(base.activities.filter { !goneIDs.contains($0.id) }, activities) { $0.id }
        out.templates = Self.merge(base.templates.filter { !goneIDs.contains($0.id) }, templates) { $0.id }
        out.exceptions = Self.merge(base.exceptions.filter { !goneIDs.contains($0.id) }, exceptions) { $0.id }
        if !ownsDays {
            out.pattern = base.pattern
            out.schoolWeekdays = base.schoolWeekdays
            out.rotationDays = base.rotationDays
            out.cycleWeeks = base.cycleWeeks
            out.weeklyTemplates = base.weeklyTemplates
            out.defaultClosure = base.defaultClosure
            var anchors = base.anchors.isEmpty ? [RotationAnchor(date: base.start, position: 0)] : base.anchors
            if restartsRotation {
                var restart = RotationAnchor(date: start, position: 0)
                restart.id = id
                anchors.append(restart)
            }
            out.anchors = anchors + self.anchors
            out.cycleReference = base.cycleReference ?? base.start
        }
        return out
    }

    /// `own` replaces entries of `base` with the same key and adds the rest, keeping the parent's order.
    private static func merge<T, K: Hashable>(_ base: [T], _ own: [T], key: (T) -> K) -> [T] {
        var result = base
        for item in own {
            if let i = result.firstIndex(where: { key($0) == key(item) }) { result[i] = item } else { result.append(item) }
        }
        return result
    }

    /// What to save for a period whose complete (resolved) form has been edited: only the differences from
    /// what its parent provides. A period that does not inherit is saved whole.
    public static func storing(_ edited: Timetable, in all: [Timetable]) -> Timetable {
        guard edited.isInheriting, let parent = all.first(where: { $0.id == edited.parentID }), parent.id != edited.id else { return edited }
        let base = parent.resolved(in: all)
        var s = edited
        func differs<T: Equatable, K: Hashable>(_ items: [T], from baseItems: [T], key: (T) -> K) -> [T] {
            items.filter { item in baseItems.first(where: { key($0) == key(item) }).map { $0 != item } ?? true }
        }
        s.periods = differs(edited.periods, from: base.periods) { $0.label.lowercased() }
        s.classes = differs(edited.classes, from: base.classes) { $0.id }
        s.activities = differs(edited.activities, from: base.activities) { $0.id }
        s.templates = differs(edited.templates, from: base.templates) { $0.id }
        s.exceptions = differs(edited.exceptions, from: base.exceptions) { $0.id }
        let editedPeriods = Set(edited.periods.map { $0.label.lowercased() })
        s.removedPeriods = base.periods.map(\.label).filter { !editedPeriods.contains($0.lowercased()) }
        if s.removedPeriods?.isEmpty == true { s.removedPeriods = nil }
        func missing<T>(_ baseItems: [T], _ items: [T], _ id: (T) -> UUID) -> [UUID] {
            let kept = Set(items.map(id))
            return baseItems.map(id).filter { !kept.contains($0) }
        }
        let gone = missing(base.classes, edited.classes) { $0.id } + missing(base.activities, edited.activities) { $0.id }
            + missing(base.templates, edited.templates) { $0.id } + missing(base.exceptions, edited.exceptions) { $0.id }
        s.removedIDs = gone.isEmpty ? nil : gone
        if !edited.ownsDays {
            s.pattern = .rotation; s.schoolWeekdays = [2, 3, 4, 5, 6]; s.rotationDays = []; s.cycleWeeks = 1; s.weeklyTemplates = [:]
            s.defaultClosure = .pause
            let inherited = Set(base.anchors.map(\.id))
            s.anchors = edited.anchors.filter { !inherited.contains($0.id) && $0.id != edited.id }
        }
        return s
    }

    /// An independent complete copy of what this period shows, to become a new period (the parent can be kept
    /// for nesting without inheriting). Later changes to either never reach the other.
    public func detachedCopy(in all: [Timetable], name: String, start: LocalDate, end: LocalDate?, parentID: UUID?) -> Timetable {
        var copy = resolved(in: all)
        copy.id = UUID()
        copy.name = name; copy.start = start; copy.end = end
        copy.parentID = parentID; copy.inherits = nil; copy.ownDays = nil; copy.restartRotation = nil
        copy.removedIDs = nil; copy.removedPeriods = nil; copy.cycleReference = nil
        copy.archivedAt = nil
        copy.exceptions = copy.exceptions.filter { e in e.end >= start && (end.map { e.start <= $0 } ?? true) }
        copy.createdAt = Date(); copy.modifiedAt = Date()
        // Keep the rotation going into the copy: anchor its first day at the position it would have had.
        if copy.pattern == .rotation {
            let position = resolved(in: all).rotationPosition(on: start)
            copy.anchors = [RotationAnchor(date: start, position: position)]
        }
        return copy
    }

    /// A new period inside this one that takes everything from it until told otherwise.
    public func subperiod(name: String, kind: String?, start: LocalDate, end: LocalDate?, restartRotation: Bool = false) -> Timetable {
        var child = Timetable(name: name, start: start, end: end)
        child.parentID = id
        child.periodKind = kind
        child.inherits = true
        child.restartRotation = restartRotation ? true : nil
        child.schoolWeekdays = schoolWeekdays
        return child
    }

    // MARK: Checking the structure

    public static func academicProblems(_ all: [Timetable]) -> [Problem] {
        var found: [Problem] = []
        let live = all.filter { $0.archivedAt == nil }
        for t in live {
            if let end = t.end, end < t.start { found.append(Problem(message: "“\(t.name)” ends before it starts.", isError: true)) }
            if let pid = t.parentID {
                guard let parent = all.first(where: { $0.id == pid }) else {
                    found.append(Problem(message: "“\(t.name)” sits inside a period that no longer exists.", isError: true)); continue
                }
                if t.ancestorIDs(in: all).contains(t.id) || pid == t.id { found.append(Problem(message: "“\(t.name)” is inside itself.", isError: true)); continue }
                let farEnd = LocalDate(year: 9999, month: 12, day: 31)
                if t.start < parent.start || (t.end ?? farEnd) > (parent.end ?? farEnd) {
                    found.append(Problem(message: "“\(t.name)” goes outside the dates of “\(parent.name)”.", isError: false))
                }
            }
        }
        for (i, a) in live.enumerated() {
            for b in live[(i + 1)...] where a.parentID == b.parentID && a.overlaps(b) {
                found.append(Problem(message: "“\(a.name)” and “\(b.name)” cover some of the same days. The one that starts later is used on those days.", isError: false))
            }
        }
        return found
    }

    func overlaps(_ other: Timetable) -> Bool {
        let far = LocalDate(year: 9999, month: 12, day: 31)
        return start <= (other.end ?? far) && other.start <= (end ?? far)
    }
}

/// Common ways schools divide a year, as a starting point. Names and dates can all be changed afterwards.
public enum AcademicStarter: String, CaseIterable, Sendable {
    case twoSemesters, twoSemestersWithQuarters, threeTrimesters, fourQuarters

    public var label: String {
        switch self {
        case .twoSemesters: return "Two semesters"
        case .twoSemestersWithQuarters: return "Two semesters, each with two quarters"
        case .threeTrimesters: return "Three trimesters"
        case .fourQuarters: return "Four quarters"
        }
    }

    /// The new periods inside `parent`, dividing its dates evenly. Nothing is stored; the caller adds them.
    public func periods(in parent: Timetable, restartRotation: Bool = false) -> [Timetable] {
        guard let end = parent.end else { return [] }
        func split(_ from: LocalDate, _ to: LocalDate, _ n: Int) -> [(LocalDate, LocalDate)] {
            let days = from.days(until: to) + 1
            guard days >= n, n > 0 else { return [] }
            return (0..<n).map { i in (from.adding(days: i * days / n), from.adding(days: (i + 1) * days / n - 1)) }
        }
        func make(_ name: String, _ kind: String, _ range: (LocalDate, LocalDate), in container: Timetable) -> Timetable {
            container.subperiod(name: name, kind: kind, start: range.0, end: range.1, restartRotation: restartRotation)
        }
        switch self {
        case .twoSemesters:
            return split(parent.start, end, 2).enumerated().map { make("Semester \($0 + 1)", "Semester", $1, in: parent) }
        case .threeTrimesters:
            return split(parent.start, end, 3).enumerated().map { make("Trimester \($0 + 1)", "Trimester", $1, in: parent) }
        case .fourQuarters:
            return split(parent.start, end, 4).enumerated().map { make("Quarter \($0 + 1)", "Quarter", $1, in: parent) }
        case .twoSemestersWithQuarters:
            var result: [Timetable] = []
            for (i, half) in split(parent.start, end, 2).enumerated() {
                let semester = make("Semester \(i + 1)", "Semester", half, in: parent)
                result.append(semester)
                for (j, quarter) in split(half.0, half.1, 2).enumerated() {
                    result.append(make("Quarter \(i * 2 + j + 1)", "Quarter", quarter, in: semester))
                }
            }
            return result
        }
    }
}

extension TimetableActivity {
    /// Whether the entry is kept off Calendar (breaks and free time). Everything else shows there.
    public var isQuiet: Bool {
        get { [.free, .passing, .breakTime].contains(kind) }
        set { if newValue != isQuiet { kind = newValue ? .breakTime : .other } }
    }
}
