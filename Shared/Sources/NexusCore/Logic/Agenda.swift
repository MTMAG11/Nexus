import Foundation

/// An event read live from Apple Calendar.
public struct ExternalEvent: Identifiable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var start: Date
    public var end: Date
    public var allDay: Bool
    public var calendarID: String
    public var calendarName: String
    public var colorHex: String
    public var location: String
    public var notes: String
    public var editable: Bool
    public init(id: String, title: String, start: Date, end: Date, allDay: Bool, calendarID: String = "", calendarName: String = "",
                colorHex: String = "#8B8D98", location: String = "", notes: String = "", editable: Bool = true) {
        self.id = id; self.title = title; self.start = start; self.end = end; self.allDay = allDay
        self.calendarID = calendarID; self.calendarName = calendarName; self.colorHex = colorHex
        self.location = location; self.notes = notes; self.editable = editable
    }
}

/// What the calendar and Schedule can be filtered by.
public enum CalendarCategory: String, CaseIterable, Codable, Sendable {
    case school, deadlines, personal, external, workSessions, projects
    public var label: String {
        switch self {
        case .school: return "School timetable"
        case .deadlines: return "Assignments and tasks"
        case .personal: return "Personal events"
        case .external: return "Apple Calendar"
        case .workSessions: return "Work sessions"
        case .projects: return "Project deadlines"
        }
    }
}

/// Anything that can appear on the calendar.
public struct AgendaItem: Identifiable, Equatable {
    public enum Kind: Equatable {
        case classBlock(String), event(UUID), appleEvent(String), assignment(UUID), task(UUID), projectDeadline(UUID), milestone(project: UUID, milestone: UUID), workSession(UUID)
    }
    public var kind: Kind
    public var title: String
    public var subtitle: String
    public var start: Date
    public var end: Date
    public var allDay: Bool
    public var colorHex: String
    public var completed = false
    public var isAssessment = false
    /// A to-do that was given a block of time: it happens, rather than being due.
    public var isTimedTask = false
    public var category: CalendarCategory {
        switch kind {
        case .classBlock: return .school
        case .event: return .personal
        case .appleEvent: return .external
        case .assignment, .task: return .deadlines
        case .projectDeadline, .milestone: return .projects
        case .workSession: return .workSessions
        }
    }
    public var id: String { "\(kind)@\(start.timeIntervalSince1970)" }
    /// True for things that are due, as opposed to things that happen.
    public var isDeadline: Bool {
        switch kind {
        case .classBlock, .event, .appleEvent, .workSession: return false
        case .task: return !isTimedTask
        default: return true
        }
    }
}

public enum Agenda {
    /// All items overlapping [from, to), with copies of the same event from several sources removed.
    public static func items(_ data: AppData, external: [ExternalEvent] = [], from: Date, to: Date,
                             calendar: Calendar = .current) -> [AgendaItem] {
        var result: [AgendaItem] = []
        var known = Set<String>()
        func signature(_ title: String, _ start: Date, _ allDay: Bool) -> String {
            let time = allDay ? calendar.startOfDay(for: start) : start
            return "\(TextNormalize.key(title))|\(Int(time.timeIntervalSince1970 / 60))"
        }
        func overlaps(_ start: Date, _ end: Date) -> Bool { start < to && (end > from || start >= from) }

        for a in data.assignments where a.deletedAt == nil {
            guard let stored = a.dueDate else { continue }
            let due = DueDate.start(stored, hasTime: a.hasTime, calendar: calendar)
            known.insert(signature(a.title, due, !a.hasTime))
            guard overlaps(due, due) else { continue }
            let course = data.courses.first { $0.id == a.courseID }
            result.append(AgendaItem(kind: .assignment(a.id), title: a.title, subtitle: course?.name ?? "Assignment",
                                     start: due, end: due, allDay: !a.hasTime, colorHex: course?.colorHex ?? "#5B5BD6",
                                     completed: a.isCompleted, isAssessment: a.isAssessment))
        }

        for e in data.events where e.deletedAt == nil && !e.missingFromFeed {
            for (start, end) in occurrences(e, from: from, to: to, calendar: calendar) {
                guard known.insert(signature(e.title, start, e.allDay)).inserted else { continue }
                result.append(AgendaItem(kind: .event(e.id), title: e.title,
                                         subtitle: e.location.isEmpty ? e.category.label : e.location,
                                         start: start, end: end, allDay: e.allDay, colorHex: e.category.colorHex))
            }
        }

        // School classes are worked out for the dates asked for; none are stored.
        let zone = SchoolTime.zone(data.preferences) ?? calendar.timeZone
        for b in TimetableEngine.blocks(from: from, to: to, in: data.timetables, zone: zone) where ![.free, .passing, .breakTime].contains(b.block.kind) {
            let day = TimetableEngine.day(b.date, in: data.timetables, zone: zone)
            let detail = [b.block.label == b.title ? nil : b.block.label, day.label, b.room.isEmpty ? nil : b.room].compactMap { $0 }.joined(separator: " · ")
            result.append(AgendaItem(kind: .classBlock(b.id), title: b.title, subtitle: detail.isEmpty ? "Class" : detail,
                                     start: b.start, end: b.end, allDay: false, colorHex: b.colorHex))
        }

        // Planned time to work. Shown with what it is for; never a second copy of the deadline.
        for s in data.workSessions where s.deletedAt == nil && overlaps(s.start, s.end) {
            let a = data.assignments.first { $0.id == s.assignmentID }, t = data.tasks.first { $0.id == s.taskID }
            let course = a.flatMap { x in data.courses.first { $0.id == x.courseID } }
            let name = s.title.isEmpty ? (a?.title ?? t?.title ?? "Work session") : s.title
            result.append(AgendaItem(kind: .workSession(s.id), title: name, subtitle: s.isCompleted ? "Work session · done" : "Work session",
                                     start: s.start, end: s.end, allDay: false, colorHex: course?.colorHex ?? "#2E9E83", completed: s.isCompleted))
        }

        for e in external {
            // e.g. the same Schoology feed also subscribed in Apple Calendar.
            guard known.insert(signature(e.title, e.start, e.allDay)).inserted, overlaps(e.start, e.end) else { continue }
            result.append(AgendaItem(kind: .appleEvent(e.id), title: e.title,
                                     subtitle: e.location.isEmpty ? e.calendarName : e.location,
                                     start: e.start, end: e.end, allDay: e.allDay, colorHex: e.colorHex))
        }

        for t in data.tasks where t.deletedAt == nil {
            guard let stored = t.dueDate else { continue }
            let due = DueDate.start(stored, hasTime: t.hasTime, calendar: calendar)
            let project = data.projects.first { $0.id == t.projectID }
            let course = data.courses.first { $0.id == t.courseID }
            if t.hasTime, let end = t.blockEnd, end > due {
                guard overlaps(due, end) else { continue }
                var item = AgendaItem(kind: .task(t.id), title: t.title, subtitle: data.assignments.first { $0.id == t.assignmentID }.map { "To-do · for \($0.title)" } ?? "To-do",
                                      start: due, end: end, allDay: false, colorHex: course?.colorHex ?? project?.colorHex ?? "#0090FF", completed: t.isCompleted)
                item.isTimedTask = true
                result.append(item)
                continue
            }
            guard overlaps(due, due) else { continue }
            result.append(AgendaItem(kind: .task(t.id), title: t.title, subtitle: project?.name ?? "Task", start: due, end: due,
                                     allDay: !t.hasTime, colorHex: project?.colorHex ?? "#0090FF", completed: t.isCompleted))
        }

        for p in data.projects where !p.archived {
            if let d = p.deadline.map({ DueDate.start($0, hasTime: false, calendar: calendar) }), overlaps(d, d) {
                result.append(AgendaItem(kind: .projectDeadline(p.id), title: "\(p.name) deadline", subtitle: "Project",
                                         start: d, end: d, allDay: true, colorHex: p.colorHex))
            }
            for m in p.milestones {
                guard let d = m.dueDate.map({ DueDate.start($0, hasTime: false, calendar: calendar) }), overlaps(d, d) else { continue }
                result.append(AgendaItem(kind: .milestone(project: p.id, milestone: m.id), title: m.title, subtitle: p.name,
                                         start: d, end: d, allDay: true, colorHex: p.colorHex, completed: m.completedAt != nil))
            }
        }

        return result.sorted {
            if $0.allDay != $1.allDay && calendar.isDate($0.start, inSameDayAs: $1.start) { return $0.allDay }
            return ($0.start, $0.title) < ($1.start, $1.title)
        }
    }

    static func occurrences(_ e: EventItem, from: Date, to: Date, calendar: Calendar) -> [(Date, Date)] {
        let duration = e.end.timeIntervalSince(e.start)
        func overlaps(_ s: Date) -> Bool { s < to && (s.addingTimeInterval(duration) > from || s >= from) }
        guard let rule = e.recurrence else { return overlaps(e.start) ? [(e.start, e.end)] : [] }
        var result: [(Date, Date)] = []
        var start = e.start
        var count = 0
        let skipped = Set((e.skipped ?? []).map { $0.timeIntervalSince1970 })
        // Selected weekdays: each week in the cycle has one occurrence per chosen weekday.
        if rule.frequency == .weekly, let days = rule.weekdays, !days.isEmpty {
            let weekStart = calendar.dateInterval(of: .weekOfYear, for: e.start)?.start ?? e.start
            var week = 0
            while count < 5000 {
                guard let base = calendar.date(byAdding: .weekOfYear, value: week * rule.interval, to: weekStart), base < to else { break }
                for weekday in days.sorted() {
                    guard let day = calendar.date(byAdding: .day, value: (weekday - calendar.firstWeekday + 7) % 7, to: base) else { continue }
                    let parts = calendar.dateComponents([.hour, .minute, .second], from: e.start)
                    guard let s = calendar.date(bySettingHour: parts.hour ?? 0, minute: parts.minute ?? 0, second: parts.second ?? 0, of: day),
                          s >= e.start, rule.until.map({ s <= $0 }) ?? true, !skipped.contains(s.timeIntervalSince1970) else { continue }
                    if overlaps(s) { result.append((s, s.addingTimeInterval(duration))) }
                    count += 1
                }
                week += 1
            }
            return result.sorted { $0.0 < $1.0 }
        }
        while start < to && count < 5000 {
            if let until = rule.until, start > until { break }
            if overlaps(start), !skipped.contains(start.timeIntervalSince1970) { result.append((start, start.addingTimeInterval(duration))) }
            count += 1
            // Monthly and yearly steps are measured from the first date so the 31st doesn't drift.
            switch rule.frequency {
            case .monthly: start = calendar.date(byAdding: .month, value: count * rule.interval, to: e.start)!
            case .yearly: start = calendar.date(byAdding: .year, value: count * rule.interval, to: e.start)!
            default: start = rule.next(after: start, calendar: calendar)
            }
        }
        return result
    }
}
