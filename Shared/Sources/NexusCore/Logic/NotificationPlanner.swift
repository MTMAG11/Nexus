import Foundation

public struct PlannedNotification: Equatable {
    public enum Kind: String, CaseIterable, Sendable { case work, tasks, events, classes, projects }
    public var id: String
    public var date: Date
    public var title: String
    public var body: String
    public var kind = Kind.work
    /// Where a touch on it leads.
    public var link: DeepLink?
    /// It comes in quiet hours and cannot wait: shown, without a sound.
    public var silent = false
    /// For saying several at once: what they have in common ("due today"), and each one's name.
    var words: String?, name = ""
    /// The moment after which it is of no use.
    var last: Date?
}

public enum NotificationPlanner {
    /// The soonest upcoming alerts. macOS keeps at most 64 pending requests per app.
    public static func plan(_ data: AppData, external: [ExternalEvent] = [], now: Date = Date(),
                            calendar: Calendar = .current, limit: Int = 60, without given: Set<PlannedNotification.Kind> = [], here: Calendar = .current) -> [PlannedNotification] {
        let prefs = data.preferences
        guard prefs.notificationsEnabled else { return [] }
        var result: [PlannedNotification] = []
        let horizon = calendar.date(byAdding: .day, value: 45, to: now)!
        let time = DateFormatter.on(calendar)
        time.dateStyle = .medium
        time.timeStyle = .short

        func morning(of day: Date) -> Date {
            calendar.date(bySettingHour: prefs.morningHour, minute: 0, second: 0, of: day)!
        }
        func add(_ id: String, _ date: Date, _ title: String, _ body: String, _ kind: PlannedNotification.Kind, _ link: DeepLink? = nil, words: String? = nil, name: String = "", last: Date? = nil) {
            guard date > now, date < horizon, !given.contains(kind) else { return }
            result.append(PlannedNotification(id: id, date: date, title: title, body: body, kind: kind, link: link, words: words, name: name, last: last))
        }
        func deadline(_ id: String, due: Date, hasTime: Bool, kind: String, title: String, _ of: PlannedNotification.Kind, _ link: DeepLink?) {
            if hasTime {
                add("\(id)-lead", due.addingTimeInterval(-Double(prefs.leadHours) * 3600), "\(kind) due soon", "\(title) · \(time.text(due, in: calendar.timeZone))", of, link, words: "due soon", name: title, last: due)
                if let more = prefs.secondLeadHours, more != prefs.leadHours { add("\(id)-lead2", due.addingTimeInterval(-Double(more) * 3600), "\(kind) due soon", "\(title) · \(time.text(due, in: calendar.timeZone))", of, link, words: "due soon", name: title, last: due) }
            } else {
                let due = DueDate.start(due, hasTime: false, calendar: calendar)
                let before = calendar.date(byAdding: .day, value: -max(1, prefs.leadHours / 24), to: due)!
                add("\(id)-lead", morning(of: before), "\(kind) coming up", title, of, link, words: "coming up", name: title, last: due)
                add("\(id)-day", morning(of: due), "\(kind) due today", title, of, link, words: "due today", name: title)
            }
        }

        if prefs.notifyAssignments {
            for a in data.assignments where a.deletedAt == nil && a.isOpen {
                if let due = a.dueDate { deadline("assignment-\(a.id)", due: due, hasTime: a.hasTime, kind: "Assignment", title: a.title, .work, .assignment(a.id)) }
            }
        }
        if prefs.notifyTasks {
            for t in data.tasks where t.deletedAt == nil && !t.isCompleted {
                guard let due = t.dueDate else { continue }
                // Linked reminders already alert through Reminders.
                if t.reminderID != nil { continue }
                if t.hasTime { add("task-\(t.id)", due, "Task due", t.title, .tasks, .task(t.id)) }
                else { add("task-\(t.id)", morning(of: DueDate.start(due, hasTime: false, calendar: calendar)), "Task due today", t.title, .tasks, .task(t.id), words: "due today", name: t.title) }
            }
        }
        if prefs.notifyEvents {
            let lead = -Double(prefs.eventLeadMinutes) * 60
            // Apple Calendar events use the alarms already set in Calendar.
            for item in Agenda.items(data, from: now, to: horizon, calendar: calendar) {
                if case .event(let id) = item.kind, !item.allDay {
                    add("event-\(id)-\(Int(item.start.timeIntervalSince1970))", item.start.addingTimeInterval(lead),
                        item.title, time.text(item.start, in: calendar.timeZone), .events, .calendar(LocalDate(item.start, zone: calendar.timeZone)))
                }
            }
        }
        // Classes are worked out from the timetable each time, so a holiday or a changed rotation removes the
        // alerts for classes that are no longer on. Off unless chosen.
        if prefs.notifyClasses == true {
            let zone = SchoolTime.zone(prefs) ?? calendar.timeZone
            let lead = -Double(prefs.classLeadMinutes ?? 5) * 60
            let soon = calendar.date(byAdding: .day, value: 3, to: now)!
            for b in TimetableEngine.blocks(from: now, to: soon, in: data.timetables, zone: zone) where b.isClass {
                add("class-\(b.id)", b.start.addingTimeInterval(lead), "\(b.title) starts soon", [b.block.label, b.room].filter { !$0.isEmpty }.joined(separator: " · ") + " · " + time.text(b.start, in: calendar.timeZone), .classes, .today)
            }
        }
        if prefs.notifyEvents {
            for s in data.workSessions where s.deletedAt == nil && !s.isCompleted {
                add("session-\(s.id)", s.start.addingTimeInterval(-Double(prefs.eventLeadMinutes) * 60), s.title.isEmpty ? "Work session" : s.title, time.text(s.start, in: calendar.timeZone), .events, .focus(s.assignmentID.map { .assignment($0) } ?? s.taskID.map { .task($0) }, minutes: nil))
            }
        }
        if prefs.notifyMilestones {
            for p in data.projects where !p.archived {
                if let d = p.deadline { deadline("project-\(p.id)", due: d, hasTime: false, kind: "Project deadline", title: p.name, .projects, nil) }
                for m in p.milestones where m.completedAt == nil {
                    if let d = m.dueDate { deadline("milestone-\(m.id)", due: d, hasTime: false, kind: "Milestone", title: "\(m.title) · \(p.name)", .projects, nil) }
                }
            }
        }
        return Array(together(quiet(result, prefs, now: now, here: here)).sorted { ($0.date, $0.id) < ($1.date, $1.id) }.prefix(limit))
    }

    /// What was asked for again in an hour, or already shown, is of use only while its work is still to be done and reminders are on.
    public static func isWanted(_ link: DeepLink?, in d: AppData) -> Bool {
        guard d.preferences.notificationsEnabled else { return false }
        switch link {
        case .assignment(let id): return d.assignments.contains { $0.id == id && $0.deletedAt == nil && $0.isOpen }
        case .task(let id): return d.tasks.contains { $0.id == id && $0.deletedAt == nil && !$0.isCompleted }
        default: return true
        }
    }
    /// The name of an alert asked for again. Asked twice it is still one.
    public static func later(_ id: String) -> String { id.hasPrefix("later-") ? id : "later-" + id }

    /// In quiet hours a deadline's warning waits for the morning, or comes the evening before when morning is too late. What belongs to a moment, a class
    /// or an event, comes when it must, without a sound.
    static func quiet(_ all: [PlannedNotification], _ p: Preferences, now: Date, here: Calendar) -> [PlannedNotification] {
        guard let from = p.quietFrom, let until = p.quietUntil, from != until, (0..<1440).contains(from), (0..<1440).contains(until) else { return all }
        return all.compactMap { n in
            let c = here.dateComponents([.hour, .minute], from: n.date), m = c.hour! * 60 + c.minute!, isQuiet = from < until ? (from..<until).contains(m) : m >= from || m < until
            guard isQuiet else { return n }; var n = n
            guard n.kind == .work || n.kind == .projects else { n.silent = true; return n }
            let start = here.startOfDay(for: n.date), waits = here.date(bySettingHour: until / 60, minute: until % 60, second: 0, of: m < until ? start : here.date(byAdding: .day, value: 1, to: start)!)!
            if let last = n.last, waits >= last {
                let before = here.date(bySettingHour: from / 60, minute: from % 60, second: 0, of: m >= from ? start : here.date(byAdding: .day, value: -1, to: start)!)!
                guard before > now else { n.silent = true; return n }; n.date = before
            } else { n.date = waits }
            return n
        }
    }
    /// Several things that would speak at the same minute say it once.
    static func together(_ all: [PlannedNotification]) -> [PlannedNotification] {
        var out: [PlannedNotification] = [], groups: [String: [PlannedNotification]] = [:]
        for n in all { if let w = n.words { groups["\(Int(n.date.timeIntervalSince1970 / 60))|\(w)|\(n.silent)", default: []].append(n) } else { out.append(n) } }
        for g in groups.values {
            // The same work twice in one minute, when quiet hours put two warnings together.
            var seen = Set<String>(); let g = g.sorted { $0.id < $1.id }.filter { seen.insert($0.link.map(\.url.absoluteString) ?? $0.name).inserted }; var n = g[0]
            if g.count > 1 { n.id = "together-\(n.id)"; n.title = "\(g.count) \(n.words!)"; n.body = g.prefix(4).map(\.name).joined(separator: ", ") + (g.count > 4 ? " and \(g.count - 4) more" : ""); n.link = .tasks }
            out.append(n)
        }
        return out
    }
}
