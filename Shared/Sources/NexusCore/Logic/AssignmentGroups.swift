import Foundation

/// How assignment lists are filtered, searched and grouped.
public enum AssignmentFilter: String, CaseIterable, Sendable {
    case open = "Open", overdue = "Overdue", earlier = "Earlier", completed = "Completed"

    public func includes(_ a: Assignment, now: Date, calendar: Calendar = .current) -> Bool {
        guard a.deletedAt == nil else { return false }
        switch self {
        case .open: return a.isOpen
        case .overdue: return a.isOverdue(now: now, calendar: calendar)
        case .earlier: return a.isArchived
        case .completed: return a.isCompleted
        }
    }
}

public struct AssignmentGroup: Identifiable, Equatable {
    public enum Kind: String, Sendable {
        case review = "Needs review", starred = "Prioritized", overdue = "Overdue", today = "Today", tomorrow = "Tomorrow"
        case week = "Next 7 days", later = "Later", undated = "No due date"
        case unknown = "Check status", settled = "Handed in"
        case earlier = "Earlier", completed = "Completed"
    }
    public var kind: Kind
    public var items: [Assignment]
    public var id: String { kind.rawValue }
    public var title: String { guard kind == .overdue else { return kind.rawValue }; let m = items.filter(\.isReportedMissing).count; return Assignment.lateTitle(missing: m, overdue: items.count - m) }

    public static func make(_ assignments: [Assignment], filter: AssignmentFilter, courseID: UUID? = nil, query: String = "",
                            assessmentsOnly: Bool = false, now: Date = Date(), calendar: Calendar = .current) -> [AssignmentGroup] {
        let words = TextNormalize.key(query).split(separator: " ")
        let chosen = assignments.filter { a in
            guard filter.includes(a, now: now, calendar: calendar), courseID == nil || a.courseID == courseID,
                  !assessmentsOnly || a.isAssessment else { return false }
            if words.isEmpty { return true }
            let school = "\(a.school?.category ?? "") \(a.school?.folder?.joined(separator: " ") ?? "")"
            let text = TextNormalize.key("\(a.title) \(a.courseName) \(a.details) \(a.notes) \(school)")
            return words.allSatisfy { text.contains($0) }
        }
        let today = LocalDate(now, zone: calendar.timeZone)
        func kind(_ a: Assignment) -> Kind {
            if filter == .completed { return .completed }
            if filter == .earlier { return .earlier }
            if !a.conflicts.isEmpty && filter == .open { return .review }
            let standing = a.standing(now: now, calendar: calendar); if standing != .settled, standing != .done, Star.isOn(a.priorityDay, now: now, zone: calendar.timeZone) { return .starred }
            switch standing { case .missing, .overdue: return .overdue; case .unknown: return .unknown; case .settled: return .settled; case .open, .done: break }
            guard let due = a.dueDate else { return .undated }
            let days = today.days(until: DueDate.day(due, hasTime: a.hasTime, calendar: calendar))
            if days <= 0 { return .today }
            if days == 1 { return .tomorrow }
            return days < 8 ? .week : .later
        }
        let grouped = Dictionary(grouping: chosen, by: kind)
        let order: [Kind] = [.review, .starred, .overdue, .today, .tomorrow, .week, .later, .undated, .unknown, .settled, .earlier, .completed]
        return order.compactMap { key in
            guard let items = grouped[key] else { return nil }
            // What is coming is soonest first; what is past is most recent first.
            let sorted: [Assignment]
            switch key {
            case .completed: sorted = items.sorted { $0.completedAt! > $1.completedAt! }
            case .overdue, .unknown, .settled, .earlier: sorted = items.sorted { ($0.dueDate ?? .distantPast) > ($1.dueDate ?? .distantPast) }
            default: sorted = items.sorted { ($0.dueDate ?? .distantFuture, $0.title) < ($1.dueDate ?? .distantFuture, $1.title) }
            }
            return AssignmentGroup(kind: key, items: sorted)
        }
    }
}
