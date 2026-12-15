import Foundation

/// How long a piece of work is expected to take, and why we think so. Unknown is a state of its own and
/// is never counted as zero.
public struct EffortEstimate: Equatable, Sendable {
    public enum Basis: Equatable, Sendable {
        case yours                    // you entered it
        case history(samples: Int)    // the median of similar work you finished
        case assumed                  // a default you configured for this kind of work
        case unknown
    }
    public var minutes: Int?
    public var basis: Basis
    public var explanation: String
    public var isKnown: Bool { minutes != nil }
}

/// Something with a deadline that takes time, whether an assignment or a task.
public struct WorkItem: Identifiable, Equatable, Sendable {
    public enum Kind: String, Sendable { case assignment, task }
    public var id: UUID
    public var kind: Kind
    public var title: String
    public var courseID: UUID?
    public var due: Date?
    public var hasTime: Bool
    public var priority: Priority
    public var isAssessment: Bool
    public var estimate: EffortEstimate
    /// Minutes already worked, from completed sessions.
    public var workedMinutes: Int
    /// Minutes in sessions that are still ahead.
    public var scheduledMinutes: Int
    public var priorityDay: Date?

    /// Estimate less what is worked; nil while there is no estimate.
    public var remainingMinutes: Int? { estimate.minutes.map { max(0, $0 - workedMinutes) } }
    public var hasEstimate: Bool { estimate.isKnown }
}

public enum EffortEstimator {
    public static let presets = [15, 30, 45, 60, 90, 120, 180]

    /// Kinds of work a default can be set for. Keys are stored in preferences.
    public static func kind(of assignment: Assignment) -> String { assignment.isAssessment ? "assessment" : "assignment" }

    public static func estimate(for assignment: Assignment, in data: AppData) -> EffortEstimate {
        if let minutes = assignment.estimatedMinutes { return EffortEstimate(minutes: minutes, basis: .yours, explanation: "Your estimate.") }
        // Similar finished work: the same course and kind, with a time you recorded.
        let samples = data.assignments.compactMap { other -> Int? in
            guard other.id != assignment.id, other.deletedAt == nil, other.isCompleted, other.courseID == assignment.courseID,
                  other.isAssessment == assignment.isAssessment, other.school?.category == assignment.school?.category else { return nil }
            return other.estimatedMinutes
        }
        if samples.count >= 3 {
            return EffortEstimate(minutes: median(samples), basis: .history(samples: samples.count),
                                  explanation: "The median of \(samples.count) similar assignments you estimated and finished.")
        }
        if let fallback = data.preferences.defaultEstimates?[kind(of: assignment)] {
            return EffortEstimate(minutes: fallback, basis: .assumed, explanation: "Your default for \(kind(of: assignment))s.")
        }
        return EffortEstimate(minutes: nil, basis: .unknown, explanation: "No estimate yet.")
    }

    public static func estimate(for task: TaskItem, in data: AppData) -> EffortEstimate {
        if let minutes = task.estimatedMinutes { return EffortEstimate(minutes: minutes, basis: .yours, explanation: "Your estimate.") }
        if let fallback = data.preferences.defaultEstimates?["task"] { return EffortEstimate(minutes: fallback, basis: .assumed, explanation: "Your default for tasks.") }
        return EffortEstimate(minutes: nil, basis: .unknown, explanation: "No estimate yet.")
    }

    static func median(_ values: [Int]) -> Int {
        let sorted = values.sorted()
        let middle = sorted.count / 2
        let value = sorted.count % 2 == 1 ? Double(sorted[middle]) : Double(sorted[middle - 1] + sorted[middle]) / 2
        return Int((value / 5).rounded()) * 5
    }
}

public enum Workload {
    /// A deadline as an instant: the moment itself, or the end of the day for a date without a time.
    public static func deadline(_ due: Date?, hasTime: Bool, calendar: Calendar) -> Date? {
        guard let due else { return nil }
        return hasTime ? due : calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: due))
    }

    /// Everything still to do, with its effort, sorted by deadline.
    public static func items(_ data: AppData, now: Date, calendar: Calendar) -> [WorkItem] {
        func sums(_ match: (WorkSession) -> Bool) -> (worked: Int, ahead: Int) {
            data.workSessions.filter { $0.deletedAt == nil && match($0) }.reduce(into: (0, 0)) { total, session in
                total.0 += session.workedMinutes
                if !session.isCompleted && session.end > now { total.1 += session.plannedMinutes }
            }
        }
        var result: [WorkItem] = []
        for a in data.assignments where a.deletedAt == nil && a.isOpen {
            let s = sums { $0.assignmentID == a.id }
            result.append(WorkItem(id: a.id, kind: .assignment, title: a.title, courseID: a.courseID, due: a.dueDate, hasTime: a.hasTime,
                                   priority: a.priority, isAssessment: a.isAssessment, estimate: EffortEstimator.estimate(for: a, in: data),
                                   workedMinutes: s.worked, scheduledMinutes: s.ahead, priorityDay: a.priorityDay))
        }
        for t in data.tasks where t.deletedAt == nil && !t.isCompleted {
            let s = sums { $0.taskID == t.id }
            result.append(WorkItem(id: t.id, kind: .task, title: t.title, courseID: t.courseID, due: t.dueDate, hasTime: t.hasTime,
                                   priority: t.priority, isAssessment: false, estimate: EffortEstimator.estimate(for: t, in: data),
                                   workedMinutes: s.worked, scheduledMinutes: s.ahead, priorityDay: t.priorityDay))
        }
        return result.sorted {
            let a = deadline($0.due, hasTime: $0.hasTime, calendar: calendar) ?? .distantFuture
            let b = deadline($1.due, hasTime: $1.hasTime, calendar: calendar) ?? .distantFuture
            return a == b ? $0.title < $1.title : a < b
        }
    }

    // MARK: Time you can work

    /// Free working time between two moments: your windows, less anything already on the calendar.
    /// Sessions are not subtracted here; they are the plan being measured.
    public static func freeSlots(from: Date, to: Date, data: AppData, busy: [DateInterval], calendar: Calendar) -> [DateInterval] {
        guard to > from else { return [] }
        let availability = data.preferences.availability ?? .standard
        var slots: [DateInterval] = []
        var day = calendar.startOfDay(for: from)
        while day < to {
            for window in availability.windows(on: day, calendar: calendar) {
                let start = max(window.start, from), end = min(window.end, to)
                if end > start { slots += subtract(DateInterval(start: start, end: end), busy) }
            }
            day = calendar.date(byAdding: .day, value: 1, to: day) ?? to
        }
        return slots
    }

    static func subtract(_ slot: DateInterval, _ busy: [DateInterval]) -> [DateInterval] {
        var pieces = [slot]
        for block in busy where block.end > slot.start && block.start < slot.end {
            pieces = pieces.flatMap { piece -> [DateInterval] in
                guard block.end > piece.start, block.start < piece.end else { return [piece] }
                var out: [DateInterval] = []
                if block.start > piece.start { out.append(DateInterval(start: piece.start, end: block.start)) }
                if block.end < piece.end { out.append(DateInterval(start: block.end, end: piece.end)) }
                return out
            }
        }
        return pieces
    }

    /// Places on your calendar that block work: timed events, local and from Apple Calendar.
    public static func busyIntervals(_ data: AppData, external: [ExternalEvent] = [], from: Date, to: Date) -> [DateInterval] {
        var result = data.events.filter { $0.deletedAt == nil && !$0.allDay && $0.end > from && $0.start < to }.map { DateInterval(start: $0.start, end: $0.end) }
        result += external.filter { !$0.allDay && $0.end > from && $0.start < to }.map { DateInterval(start: $0.start, end: max($0.end, $0.start)) }
        return result
    }

    // MARK: Days

    public struct Day: Identifiable, Equatable {
        public var id: Date { day }
        public var day: Date
        /// Remaining effort of work with a known estimate that is due this day.
        public var dueMinutes: Int
        public var dueCount: Int
        public var unknownCount: Int
        public var assessments: Int
        /// Time in sessions planned for the day, not counting completed ones.
        public var plannedMinutes: Int
        public var workedMinutes: Int
        public var capacityMinutes: Int
        public var isOverloaded: Bool { dueMinutes > capacityMinutes }
    }

    public static func days(_ data: AppData, external: [ExternalEvent] = [], from: Date, count: Int, now: Date, calendar: Calendar) -> [Day] {
        let start = calendar.startOfDay(for: from)
        guard let end = calendar.date(byAdding: .day, value: count, to: start) else { return [] }
        let items = items(data, now: now, calendar: calendar)
        let busy = busyIntervals(data, external: external, from: start, to: end)
        return (0..<count).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: start), let next = calendar.date(byAdding: .day, value: 1, to: day) else { return nil }
            let due = items.filter { item in
                guard let d = item.due else { return false }
                return calendar.isDate(d, inSameDayAs: day) || (offset == 0 && calendar.startOfDay(for: d) < day)
            }
            let sessions = data.workSessions.filter { $0.deletedAt == nil && $0.start >= day && $0.start < next }
            let slots = freeSlots(from: max(day, offset == 0 ? now : day), to: next, data: data, busy: busy, calendar: calendar)
            return Day(day: day, dueMinutes: due.compactMap(\.remainingMinutes).reduce(0, +), dueCount: due.count,
                       unknownCount: due.filter { !$0.hasEstimate }.count, assessments: due.filter(\.isAssessment).count,
                       plannedMinutes: sessions.filter { !$0.isCompleted }.map(\.plannedMinutes).reduce(0, +),
                       workedMinutes: sessions.map(\.workedMinutes).reduce(0, +),
                       capacityMinutes: Int(slots.map(\.duration).reduce(0, +) / 60))
        }
    }

    // MARK: Overload

    public struct Warning: Identifiable, Equatable {
        public enum Kind: String { case notEnoughTime, assessmentsCluster, noPreparation, overdueCompeting, unknownEffort }
        public var kind: Kind
        public var message: String
        public var itemIDs: [UUID]
        public var id: String { "\(kind.rawValue)-\(itemIDs.map(\.uuidString).sorted().joined(separator: ","))-\(message.hashValue)" }
    }

    public static func hours(_ minutes: Int) -> String {
        if minutes < 60 { return "\(minutes) min" }
        let h = Double(minutes) / 60
        return h == h.rounded() ? "\(Int(h)) h" : String(format: "%.1f h", h)
    }

    /// Where the plan cannot work, with the reason in plain words. Looks at the next `horizonDays` days.
    public static func warnings(_ data: AppData, external: [ExternalEvent] = [], now: Date, horizonDays: Int = 14, calendar: Calendar) -> [Warning] {
        var result: [Warning] = []
        let all = items(data, now: now, calendar: calendar)
        let horizon = calendar.date(byAdding: .day, value: horizonDays, to: calendar.startOfDay(for: now)) ?? now
        let busy = busyIntervals(data, external: external, from: now, to: horizon)
        let dated = all.compactMap { item -> (WorkItem, Date)? in
            deadline(item.due, hasTime: item.hasTime, calendar: calendar).map { (item, $0) }
        }.filter { $0.1 <= horizon }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.setLocalizedDateFormatFromTemplate("EEEMMMd")

        // Cumulative demand against cumulative capacity, by deadline (earliest deadline first).
        var demand = 0
        var contributors: [UUID] = []
        var flagged = Set<Int>()
        for (index, entry) in dated.enumerated() {
            guard let minutes = entry.0.remainingMinutes else { continue }
            demand += minutes
            contributors.append(entry.0.id)
            // Late work still needs time; it is counted against what is coming, not reported on its own.
            if entry.1 <= now { continue }
            let sameDeadlineFollows = index + 1 < dated.count && dated[index + 1].1 == entry.1
            if sameDeadlineFollows { continue }
            let capacity = Int(freeSlots(from: now, to: max(entry.1, now), data: data, busy: busy, calendar: calendar).map(\.duration).reduce(0, +) / 60)
            if demand > capacity && !flagged.contains(Int(entry.1.timeIntervalSince1970 / 86400)) {
                flagged.insert(Int(entry.1.timeIntervalSince1970 / 86400))
                let assumed = (data.preferences.availability?.isDefault ?? true) ? " (the default working hours; change them in Settings)" : ""
                result.append(Warning(kind: .notEnoughTime, message: "\(hours(demand)) of work is due by \(formatter.string(from: entry.1.addingTimeInterval(-1))), but only \(hours(capacity)) of working time is available before then\(assumed).", itemIDs: contributors))
            }
        }

        // Several major assessments close together.
        let assessments = dated.filter { $0.0.isAssessment }
        for (i, first) in assessments.enumerated() {
            let group = assessments[i...].prefix { $0.1.timeIntervalSince(first.1) <= 3 * 86400 }
            if group.count >= 2, !result.contains(where: { $0.kind == .assessmentsCluster && $0.itemIDs.contains(first.0.id) }) {
                result.append(Warning(kind: .assessmentsCluster, message: "\(group.count) major assessments fall within three days of \(formatter.string(from: first.1.addingTimeInterval(-1))): \(group.map { $0.0.title }.joined(separator: ", ")).", itemIDs: group.map { $0.0.id }))
            }
        }

        // A large piece of work with nothing set aside for it.
        for (item, due) in dated where (item.remainingMinutes ?? 0) >= 120 && item.scheduledMinutes == 0 && due.timeIntervalSince(now) > 0 {
            result.append(Warning(kind: .noPreparation, message: "“\(item.title)” needs about \(hours(item.remainingMinutes ?? 0)) and has no time scheduled.", itemIDs: [item.id]))
        }

        // Late work competing with what is coming.
        let overdue = dated.filter { $0.1 <= now }
        let upcoming = dated.filter { $0.1 > now && $0.1 <= now.addingTimeInterval(3 * 86400) }
        if !overdue.isEmpty, !upcoming.isEmpty {
            result.append(Warning(kind: .overdueCompeting, message: "\(overdue.count) overdue (about \(hours(overdue.compactMap { $0.0.remainingMinutes }.reduce(0, +)))) and \(upcoming.count) due in the next three days are competing for the same time.", itemIDs: (overdue + upcoming).map { $0.0.id }))
        }

        let unknown = all.filter { !$0.hasEstimate }
        if !unknown.isEmpty, !dated.isEmpty {
            let count = dated.filter { !$0.0.hasEstimate }.count
            if count > 0 { result.append(Warning(kind: .unknownEffort, message: "\(count) upcoming \(count == 1 ? "item has" : "items have") no estimate, so the totals above are a minimum.", itemIDs: dated.filter { !$0.0.hasEstimate }.map { $0.0.id })) }
        }
        return result
    }
}
