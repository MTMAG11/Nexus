import Foundation

public struct PlannedNotification: Equatable {
    public var id: String
    public var date: Date
    public var title: String
    public var body: String
}

public enum NotificationPlanner {
    /// The soonest upcoming alerts. macOS keeps at most 64 pending requests per app.
    public static func plan(_ data: AppData, external: [ExternalEvent] = [], now: Date = Date(),
                            calendar: Calendar = .current, limit: Int = 60) -> [PlannedNotification] {
        let prefs = data.preferences
        guard prefs.notificationsEnabled else { return [] }
        var result: [PlannedNotification] = []
        let horizon = calendar.date(byAdding: .day, value: 45, to: now)!
        let time = DateFormatter()
        time.calendar = calendar
        time.timeZone = calendar.timeZone
        time.dateStyle = .medium
        time.timeStyle = .short

        func morning(of day: Date) -> Date {
            calendar.date(bySettingHour: prefs.morningHour, minute: 0, second: 0, of: day)!
        }
        func add(_ id: String, _ date: Date, _ title: String, _ body: String) {
            guard date > now, date < horizon else { return }
            result.append(PlannedNotification(id: id, date: date, title: title, body: body))
        }
        func deadline(_ id: String, due: Date, hasTime: Bool, kind: String, title: String) {
            if hasTime {
                add("\(id)-lead", due.addingTimeInterval(-Double(prefs.leadHours) * 3600), "\(kind) due soon", "\(title) · \(time.string(from: due))")
            } else {
                let due = DueDate.start(due, hasTime: false, calendar: calendar)
                let before = calendar.date(byAdding: .day, value: -max(1, prefs.leadHours / 24), to: due)!
                add("\(id)-lead", morning(of: before), "\(kind) coming up", title)
                add("\(id)-day", morning(of: due), "\(kind) due today", title)
            }
        }

        if prefs.notifyAssignments {
            for a in data.assignments where a.deletedAt == nil && a.isOpen {
                if let due = a.dueDate { deadline("assignment-\(a.id)", due: due, hasTime: a.hasTime, kind: "Assignment", title: a.title) }
            }
        }
        if prefs.notifyTasks {
            for t in data.tasks where t.deletedAt == nil && !t.isCompleted {
                guard let due = t.dueDate else { continue }
                // Linked reminders already alert through Reminders.
                if t.reminderID != nil { continue }
                if t.hasTime { add("task-\(t.id)", due, "Task due", t.title) }
                else { add("task-\(t.id)", morning(of: DueDate.start(due, hasTime: false, calendar: calendar)), "Task due today", t.title) }
            }
        }
        if prefs.notifyEvents {
            let lead = -Double(prefs.eventLeadMinutes) * 60
            // Apple Calendar events use the alarms already set in Calendar.
            for item in Agenda.items(data, from: now, to: horizon, calendar: calendar) {
                if case .event(let id) = item.kind, !item.allDay {
                    add("event-\(id)-\(Int(item.start.timeIntervalSince1970))", item.start.addingTimeInterval(lead),
                        item.title, time.string(from: item.start))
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
                add("class-\(b.id)", b.start.addingTimeInterval(lead), "\(b.title) starts soon", [b.block.label, b.room].filter { !$0.isEmpty }.joined(separator: " · ") + " · " + time.string(from: b.start))
            }
        }
        if prefs.notifyEvents {
            for s in data.workSessions where s.deletedAt == nil && !s.isCompleted {
                add("session-\(s.id)", s.start.addingTimeInterval(-Double(prefs.eventLeadMinutes) * 60), s.title.isEmpty ? "Work session" : s.title, time.string(from: s.start))
            }
        }
        if prefs.notifyMilestones {
            for p in data.projects where !p.archived {
                if let d = p.deadline { deadline("project-\(p.id)", due: d, hasTime: false, kind: "Project deadline", title: p.name) }
                for m in p.milestones where m.completedAt == nil {
                    if let d = m.dueDate { deadline("milestone-\(m.id)", due: d, hasTime: false, kind: "Milestone", title: "\(m.title) · \(p.name)") }
                }
            }
        }
        return Array(result.sorted { ($0.date, $0.id) < ($1.date, $1.id) }.prefix(limit))
    }
}
