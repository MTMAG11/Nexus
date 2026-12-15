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
        case review = "Needs review", overdue = "Overdue", today = "Today", tomorrow = "Tomorrow"
        case week = "Next 7 days", later = "Later", undated = "No due date"
        case handedIn = "Handed in — not marked done"
        case earlier = "Earlier", completed = "Completed"
    }
    public var kind: Kind
    public var items: [Assignment]
    public var id: String { kind.rawValue }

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
        let today = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!
        let dayAfter = calendar.date(byAdding: .day, value: 2, to: today)!
        let weekEnd = calendar.date(byAdding: .day, value: 8, to: today)!
        func kind(_ a: Assignment) -> Kind {
            if filter == .completed { return .completed }
            if filter == .earlier { return .earlier }
            if !a.conflicts.isEmpty && filter == .open { return .review }
            if a.isOverdue(now: now, calendar: calendar) { return .overdue }
            guard let due = a.dueDate else { return .undated }
            // Past its date but not overdue can only mean it was handed in.
            if due < today && a.awaitingYourTick { return .handedIn }
            if due < tomorrow { return .today }
            if due < dayAfter { return .tomorrow }
            return due < weekEnd ? .week : .later
        }
        let grouped = Dictionary(grouping: chosen, by: kind)
        let order: [Kind] = [.review, .overdue, .today, .tomorrow, .week, .later, .undated, .handedIn, .earlier, .completed]
        return order.compactMap { key in
            guard let items = grouped[key] else { return nil }
            // What is coming is soonest first; what is past is most recent first.
            let sorted: [Assignment]
            switch key {
            case .completed: sorted = items.sorted { $0.completedAt! > $1.completedAt! }
            case .overdue, .earlier: sorted = items.sorted { ($0.dueDate ?? .distantPast) > ($1.dueDate ?? .distantPast) }
            default: sorted = items.sorted { ($0.dueDate ?? .distantFuture, $0.title) < ($1.dueDate ?? .distantFuture, $1.title) }
            }
            return AssignmentGroup(kind: key, items: sorted)
        }
    }
}
