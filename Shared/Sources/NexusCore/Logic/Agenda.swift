import Foundation

/// An event read from another calendar on this device: Apple's, or Google's.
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
    /// The same event on another clock. Apple gives an all-day event as the device's midnights; it is a date, so it is the same date on any clock.
    public func onClock(_ shown: TimeZone, device: TimeZone) -> ExternalEvent {
        guard allDay else { return self }
        var e = self; let first = LocalDate(start, zone: device), last = LocalDate(max(start, end.addingTimeInterval(-1)), zone: device)
        e.start = first.instant(minute: 0, in: shown); e.end = last.adding(days: 1).instant(minute: 0, in: shown); return e
    }
    /// One of a repeating series in its own calendar.
    public var repeats = false
    /// The number calendars give an event so that it is known in all of them (iCalendar's UID), and its page, where it is only shown here.
    public var uid: String?, link: String?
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
    /// The color of a to-do that belongs to no course and no project: not a color anybody can choose, so a screen can tell, and draw its theme's accent.
    public static let plain = "#0091FE"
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
    /// For an event you made: the written start of this repeat. It identifies the repeat on every device, in every zone.
    public var occurrence: WallTime?
    public var courseID: UUID?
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
    public var id: String { occurrence.map { "\(kind)@\($0)" } ?? "\(kind)@\(start.timeIntervalSince1970)" }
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
    /// All items overlapping [from, to), with copies of the same event from several sources removed. `calendar` is the clock being shown;
    /// written times are on the school's, and a date is the same date on both.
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
            var item = AgendaItem(kind: .assignment(a.id), title: a.title, subtitle: course?.name ?? "Assignment",
                                  start: due, end: due, allDay: !a.hasTime, colorHex: course?.colorHex ?? "#5B5BD6",
                                  completed: a.isCompleted, isAssessment: a.isAssessment)
            item.courseID = a.courseID
            result.append(item)
        }

        let written = SchoolTime.zone(data.preferences) ?? calendar.timeZone
        for e in data.events where e.deletedAt == nil && !e.missingFromFeed {
            for (start, end, occurrence) in occurrences(e, from: from, to: to, zone: e.allDay ? calendar.timeZone : written) {
                guard known.insert(signature(e.title, start, e.allDay)).inserted else { continue }
                var item = AgendaItem(kind: .event(e.id), title: e.title,
                                      subtitle: e.location.isEmpty ? e.category.label : e.location,
                                      start: start, end: end, allDay: e.allDay, colorHex: e.category.colorHex)
                item.occurrence = occurrence
                result.append(item)
            }
        }

        // School classes are worked out for the dates asked for; none are stored.
        let zone = SchoolTime.zone(data.preferences) ?? calendar.timeZone
        for b in TimetableEngine.blocks(from: from, to: to, in: data.timetables, zone: zone) where ![.free, .passing, .breakTime].contains(b.block.kind) {
            let day = TimetableEngine.day(b.date, in: data.timetables, zone: zone)
            let detail = [b.block.label == b.title ? nil : b.block.label, day.label, b.room.isEmpty ? nil : b.room].compactMap { $0 }.joined(separator: " · ")
            var item = AgendaItem(kind: .classBlock(b.id), title: b.title, subtitle: detail.isEmpty ? "Class" : detail,
                                  start: b.start, end: b.end, allDay: false, colorHex: b.colorHex)
            item.courseID = b.schoolClass?.courseID
            result.append(item)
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
                                      start: due, end: end, allDay: false, colorHex: course?.colorHex ?? project?.colorHex ?? AgendaItem.plain, completed: t.isCompleted)
                item.isTimedTask = true
                item.courseID = t.courseID
                result.append(item)
                continue
            }
            guard overlaps(due, due) else { continue }
            var item = AgendaItem(kind: .task(t.id), title: t.title, subtitle: project?.name ?? "Task", start: due, end: due,
                                  allDay: !t.hasTime, colorHex: project?.colorHex ?? AgendaItem.plain, completed: t.isCompleted)
            item.courseID = t.courseID
            result.append(item)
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

    /// The repeats of an event that touch [from, to) as moments, with written times read on `zone`. An all-day event ends at the
    /// midnight after its last day.
    static func occurrences(_ e: EventItem, from: Date, to: Date, zone: TimeZone) -> [(Date, Date, WallTime?)] {
        func overlaps(_ s: Date, _ f: Date) -> Bool { s < to && (f > from || s >= from) }
        guard EventClock.isWritten(e) else { return overlaps(e.start, e.end) ? [(e.start, e.end, nil)] : [] }
        let wall = e.wall ?? EventClock.wall(of: e, zone: zone)
        // A day more either side: moments and written minutes differ by an hour around a clock change.
        let found = EventClock.occurrences(e, wall, from: WallTime(from, zone: zone).total - 1440, to: WallTime(to, zone: zone).total + 1440)
        return found.compactMap { o in
            let start = o.start.instant(in: zone)
            let end = e.allDay ? o.end.day.adding(days: 1).instant(minute: 0, in: zone) : max(start, o.end.instant(in: zone))
            return overlaps(start, end) ? (start, end, o.start) : nil
        }
    }
}

public extension AgendaItem {
    /// Work due at the very same minute, `atLeast` or more of it, leaves one item standing for all: side by side in a narrow column none could be
    /// read. Says how many each one stands for. Everything else is returned as it was.
    static func dueTogether(_ items: [AgendaItem], atLeast: Int = 3) -> (shown: [AgendaItem], counts: [String: Int]) {
        let groups = Dictionary(grouping: items.filter(\.isDeadline), by: \.start).filter { $0.value.count >= atLeast }
        var counts: [String: Int] = [:]
        let shown = items.filter { i in
            guard i.isDeadline, let g = groups[i.start], let first = g.map(\.id).min() else { return true }
            if i.id == first { counts[first] = g.count; return true }
            return false
        }
        return (shown, counts)
    }
}
