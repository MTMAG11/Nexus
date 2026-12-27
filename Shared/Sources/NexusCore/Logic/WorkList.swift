import Foundation

/// One thing to do, whether Schoology set it or you did. Used by lists that show both together.
public struct WorkEntry: Identifiable, Equatable {
    public enum Ref: Hashable, Sendable { case assignment(UUID), task(UUID) }
    public var id: Ref
    public var title: String
    public var due: Date?
    public var hasTime: Bool
    public var courseID: UUID?
    public var courseName: String
    public var priority: Priority
    public var isDone: Bool
    public var isOverdue: Bool
    /// Schoology's grade report says Missing. Such work is overdue too, whatever its deadline.
    public var isMissing = false
    /// Schoology says it was handed in or graded, though you have not ticked it.
    public var isSettled: Bool
    public var isAssessment: Bool
    /// Picked for today.
    public var isStarred: Bool
    public var doneAt: Date?
    /// The day it is due, on the school's calendar.
    public var day: LocalDate?
}

public enum WorkListFilter: String, CaseIterable, Sendable { case all = "All", assignments = "Schoolwork", tasks = "My tasks", done = "Done" }

public struct WorkSection: Identifiable, Equatable {
    public enum Kind: String, CaseIterable, Sendable {
        case starred = "Priorities", overdue = "Overdue", today = "Today", tomorrow = "Tomorrow", week = "Next 7 days", later = "Later"
        case undated = "No date", settled = "Handed in", past = "Check status", done = "Done"
    }
    public var kind: Kind
    public var items: [WorkEntry]
    public var id: Kind { kind }
    public var title: String { guard kind == .overdue else { return kind.rawValue }; let m = items.filter(\.isMissing).count; return Assignment.lateTitle(missing: m, overdue: items.count - m) }
}

public enum WorkList {
    /// Everything that can be listed. Removed things are left out; work whose deadline passed without a word is in `past`.
    public static func items(_ data: AppData, now: Date, calendar: Calendar) -> [WorkEntry] {
        entries(data, data.assignments.filter { $0.deletedAt == nil && $0.archivedAt == nil || $0.deletedAt == nil && $0.isCompleted }, data.tasks.filter { $0.deletedAt == nil }, now, calendar)
    }
    /// Past work that was never ticked and has been put away. It is in no list of what to do, but its course, its folder and a search still lead to it.
    public static func filed(_ data: AppData, now: Date, calendar: Calendar) -> [WorkEntry] {
        entries(data, data.assignments.filter { $0.deletedAt == nil && $0.isArchived }, [], now, calendar)
    }
    private static func entries(_ data: AppData, _ assignments: [Assignment], _ tasks: [TaskItem], _ now: Date, _ calendar: Calendar) -> [WorkEntry] {
        let today = LocalDate(now, zone: calendar.timeZone), names = Dictionary(data.courses.map { ($0.id, $0.nickname ?? $0.name) }, uniquingKeysWith: { a, _ in a })
        func starred(_ d: Date?) -> Bool { d.map { LocalDate($0, zone: calendar.timeZone) == today } ?? false }
        func day(_ d: Date?, _ t: Bool) -> LocalDate? { d.map { DueDate.day($0, hasTime: t, calendar: calendar) } }
        let school = assignments.map { a in
            WorkEntry(id: .assignment(a.id), title: a.title, due: a.dueDate, hasTime: a.hasTime, courseID: a.courseID, courseName: a.courseID.flatMap { names[$0] } ?? a.courseName, priority: a.priority,
                     isDone: a.isCompleted, isOverdue: a.isOverdue(now: now, calendar: calendar), isMissing: a.isReportedMissing && a.isOpen, isSettled: a.isSettledBySchool && !a.isCompleted, isAssessment: a.isAssessment,
                     isStarred: starred(a.priorityDay), doneAt: a.completedAt, day: day(a.dueDate, a.hasTime))
        }
        let own = tasks.map { t in
            WorkEntry(id: .task(t.id), title: t.title, due: t.dueDate, hasTime: t.hasTime, courseID: t.courseID, courseName: t.courseID.flatMap { names[$0] } ?? "", priority: t.priority,
                     isDone: t.isCompleted, isOverdue: t.isOverdue(now: now, calendar: calendar), isSettled: false, isAssessment: false, isStarred: starred(t.priorityDay), doneAt: t.completedAt,
                     day: day(t.dueDate, t.hasTime))
        }
        return school + own
    }

    public static func groups(_ items: [WorkEntry], filter: WorkListFilter = .all, courseID: UUID? = nil, query: String = "", now: Date, calendar: Calendar) -> [WorkSection] {
        let words = TextNormalize.key(query).split(separator: " "), today = LocalDate(now, zone: calendar.timeZone)
        let chosen = items.filter { i in
            if (filter == .done) != i.isDone { return false }
            if courseID != nil, i.courseID != courseID { return false }
            switch (filter, i.id) { case (.assignments, .task), (.tasks, .assignment): return false; default: break }
            let text = TextNormalize.key(i.title + " " + i.courseName)
            return words.allSatisfy { text.contains($0) }
        }
        func kind(_ i: WorkEntry) -> WorkSection.Kind {
            if i.isDone { return .done }
            if i.isStarred { return .starred }
            if i.isSettled { return .settled }
            if i.isOverdue { return .overdue }
            guard let day = i.day else { return .undated }
            let days = today.days(until: day)
            // Its deadline has passed and nothing says it is missing, so it is not called overdue.
            if days < 0 || days == 0 && i.hasTime && i.due! < now { return .past }
            return days == 0 ? .today : days == 1 ? .tomorrow : days < 8 ? .week : .later
        }
        let grouped = Dictionary(grouping: chosen, by: kind)
        return WorkSection.Kind.allCases.compactMap { k in
            guard let list = grouped[k] else { return nil }
            func soon(_ a: WorkEntry, _ b: WorkEntry) -> Bool {
                if a.day != b.day { return (a.day ?? .init(year: 9999, month: 1, day: 1)) < (b.day ?? .init(year: 9999, month: 1, day: 1)) }
                if a.hasTime != b.hasTime { return a.hasTime }
                if a.hasTime, let x = a.due, let y = b.due, x != y { return x < y }
                return (b.priority, a.title) < (a.priority, b.title)
            }
            switch k {
            case .done: return WorkSection(kind: k, items: list.sorted { ($0.doneAt ?? .distantPast) > ($1.doneAt ?? .distantPast) })
            case .past, .settled: return WorkSection(kind: k, items: list.sorted { ($0.due ?? .distantPast) > ($1.due ?? .distantPast) })
            default: return WorkSection(kind: k, items: list.sorted(by: soon))
            }
        }
    }
}
