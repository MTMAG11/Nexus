import Foundation

public enum WeeklyReview {
    public struct Summary: Equatable {
        public var start: Date
        public var completedAssignments = 0
        public var completedTasks = 0
        public var sessionsCompleted = 0
        public var plannedMinutes = 0
        public var workedMinutes = 0
        /// Still open and past due at the end of the week.
        public var carriedOver: [String] = []
        public var missedSessions = 0
    }

    public static func weekStart(_ date: Date, calendar: Calendar) -> Date {
        calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
    }

    public static func review(_ data: AppData, weekOf date: Date, now: Date, calendar: Calendar) -> Summary {
        let start = weekStart(date, calendar: calendar)
        let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start
        var s = Summary(start: start)
        func inWeek(_ d: Date?) -> Bool { d.map { $0 >= start && $0 < end } ?? false }
        s.completedAssignments = data.assignments.filter { $0.deletedAt == nil && inWeek($0.completedAt) }.count
        s.completedTasks = data.tasks.filter { $0.deletedAt == nil && inWeek($0.completedAt) }.count
        let sessions = data.workSessions.filter { $0.deletedAt == nil && $0.start >= start && $0.start < end }
        s.sessionsCompleted = sessions.filter(\.isCompleted).count
        s.plannedMinutes = sessions.map(\.plannedMinutes).reduce(0, +)
        s.workedMinutes = sessions.map(\.workedMinutes).reduce(0, +)
        s.missedSessions = sessions.filter { !$0.isCompleted && $0.end < min(now, end) }.count
        let cutoff = min(end, now)
        s.carriedOver = data.assignments.filter { a in
            guard a.deletedAt == nil, a.isOpen, let stored = a.dueDate else { return false }
            let due = DueDate.start(stored, hasTime: a.hasTime, calendar: calendar)
            return due < cutoff && due >= start
        }.map(\.title) + data.tasks.filter { t in
            guard t.deletedAt == nil, !t.isCompleted, let stored = t.dueDate else { return false }
            let due = DueDate.start(stored, hasTime: t.hasTime, calendar: calendar)
            return due < cutoff && due >= start
        }.map(\.title)
        return s
    }

    public struct Upcoming: Equatable {
        public var dueCount = 0
        public var assessments = 0
        public var estimatedMinutes = 0
        public var unestimated = 0
        public var capacityMinutes = 0
        public var overloadedDays: [Date] = []
    }

    public static func upcoming(_ data: AppData, external: [ExternalEvent] = [], weekOf date: Date, now: Date, calendar: Calendar) -> Upcoming {
        let start = weekStart(date, calendar: calendar)
        let days = Workload.days(data, external: external, from: start, count: 7, now: now, calendar: calendar)
        var u = Upcoming()
        for day in days {
            u.dueCount += day.dueCount
            u.assessments += day.assessments
            u.estimatedMinutes += day.dueMinutes
            u.unestimated += day.unknownCount
            u.capacityMinutes += day.capacityMinutes
            if day.isOverloaded { u.overloadedDays.append(day.day) }
        }
        return u
    }
}

/// What a menu bar item shows. Computed from stored data only, so it never claims Schoology is reachable.
public struct MenuBarState: Equatable {
    public var snapshot: DaySnapshot
    public var nextDeadline: (title: String, due: Date, hasTime: Bool)?
    public var dueToday = 0
    public var overdue = 0
    public var currentSession: WorkSession?
    public var nextSession: WorkSession?
    public var nextEvent: AgendaItem?
    public var lastSync: String

    public static func == (a: MenuBarState, b: MenuBarState) -> Bool {
        a.snapshot == b.snapshot && a.nextDeadline?.title == b.nextDeadline?.title && a.nextDeadline?.due == b.nextDeadline?.due && a.dueToday == b.dueToday
            && a.overdue == b.overdue && a.currentSession == b.currentSession && a.nextSession == b.nextSession && a.nextEvent == b.nextEvent && a.lastSync == b.lastSync
    }

    /// The short text beside the icon, as chosen: "class", "deadline", "rotation" or nothing.
    public func title(_ choice: String?) -> String? {
        switch choice {
        case "class":
            if let c = snapshot.current { return "\(c.title) · \(snapshot.minutesLeft ?? 0)m" }
            if let n = snapshot.next, snapshot.nextIsToday, let m = snapshot.minutesUntilNext { return "\(n.title) in \(m < 60 ? "\(m)m" : "\(m / 60)h")" }
            return nil
        case "deadline": return nextDeadline.map { String($0.title.prefix(24)) }
        case "rotation": return snapshot.rotationLabel
        default: return nil
        }
    }

    public static func make(_ data: AppData, now: Date, calendar: Calendar) -> MenuBarState {
        let items = Workload.items(data, now: now, calendar: calendar)
        var due: [(WorkItem, Date)] = items.compactMap { item in Workload.deadline(item.due, hasTime: item.hasTime, calendar: calendar).map { (item, $0) } }
        due.sort { $0.1 < $1.1 }
        let sessions = data.workSessions.filter { $0.deletedAt == nil && !$0.isCompleted }.sorted { $0.start < $1.start }
        var sync = "Not synced yet"
        if let run = data.syncRuns.last(where: { $0.status != .failed }) {
            let f = RelativeDateTimeFormatter(); f.unitsStyle = .short
            sync = "Last import \(f.localizedString(for: run.date, relativeTo: now))"
        }
        var state = MenuBarState(snapshot: DaySnapshot.make(data, now: now, calendar: calendar), lastSync: sync)
        state.nextDeadline = due.first { $0.1 > now }.map { ($0.0.title, $0.0.due ?? $0.1, $0.0.hasTime) }
        state.overdue = due.filter { $0.1 <= now }.count
        state.dueToday = due.filter { $0.1 > now && calendar.isDate($0.1.addingTimeInterval(-1), inSameDayAs: now) }.count
        state.currentSession = sessions.first { $0.start <= now && $0.end > now }
        state.nextSession = sessions.first { $0.start > now }
        let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        state.nextEvent = Agenda.items(data, from: now, to: end, calendar: calendar).first { !$0.isDeadline && $0.category != .school && $0.category != .workSessions && !$0.allDay && $0.start > now }
        return state
    }
}
