import Foundation

public enum TaskActions {
    /// Completing a recurring task creates the next occurrence; undoing removes it if untouched.
    public static func setCompleted(_ completed: Bool, task id: UUID, in data: inout AppData,
                                    now: Date = Date(), calendar: Calendar = .current) {
        guard let i = data.tasks.firstIndex(where: { $0.id == id }), data.tasks[i].isCompleted != completed else { return }
        data.tasks[i].completedAt = completed ? now : nil
        let task = data.tasks[i]
        if completed, let rule = task.recurrence, task.spawnedID == nil {
            var next = task
            next.id = TaskSync.nextID(id)
            next.completedAt = nil
            next.priorityDay = nil
            next.reminderID = nil
            next.reminderSnapshot = nil
            next.createdAt = now
            next.modifiedAt = now
            // Skip occurrences that are already in the past.
            // A date without a time repeats by its written day.
            let from = task.dueDate.map { DueDate.start($0, hasTime: task.hasTime, calendar: calendar, device: calendar) }
            var due = rule.next(after: from ?? calendar.startOfDay(for: now), calendar: calendar)
            while due < calendar.startOfDay(for: now) { due = rule.next(after: due, calendar: calendar) }
            next.dueDate = task.hasTime ? due : DueDate.dateOnly(picked: due, device: calendar)
            data.tasks[i].spawnedID = next.id
            // It may be here already: made on another device, or removed after an earlier undo.
            if let j = data.tasks.firstIndex(where: { $0.id == next.id }) { if data.tasks[j].deletedAt != nil { data.tasks[j] = next } } else { data.tasks.append(next) }
        } else if !completed, let spawned = task.spawnedID {
            if let j = data.tasks.firstIndex(where: { $0.id == spawned }),
               !data.tasks[j].isCompleted, data.tasks[j].modifiedAt == data.tasks[j].createdAt, data.tasks[j].reminderID == nil {
                data.tasks.remove(at: j)
                if let i = data.tasks.firstIndex(where: { $0.id == id }) { data.tasks[i].spawnedID = nil }
            }
        }
    }

    /// Saves the fields the editor changed, leaving anything a sync changed meanwhile.
    public static func saveEdit(_ edited: TaskItem, base: TaskItem, in data: inout AppData) {
        guard let i = data.tasks.firstIndex(where: { $0.id == edited.id }) else {
            data.tasks.append(edited)
            return
        }
        var s = EditSave(edited, base: base, onto: data.tasks[i])
        s.take(\.title); s.take(\.notes); s.take(\.dueDate); s.take(\.hasTime); s.take(\.priority); s.take(\.category)
        s.take(\.projectID); s.take(\.courseID); s.take(\.assignmentID); s.take(\.recurrence); s.take(\.estimatedMinutes); s.take(\.priorityDay)
        var new = s.result
        if s.changed(\.blockEnd) { new.blockEnd = edited.blockEnd }
        else if s.changed(\.dueDate), let end = new.blockEnd, let was = data.tasks[i].dueDate, let due = new.dueDate { new.blockEnd = end.addingTimeInterval(due.timeIntervalSince(was)) }      // the block goes along with its start
        if new.dueDate == nil || !new.hasTime { new.blockEnd = nil }
        if edited != base { new.deletedAt = nil }      // deleted on another device meanwhile: saving is the later word (EditSave)
        data.tasks[i] = new
        if edited.completedAt != base.completedAt {
            setCompleted(edited.completedAt != nil, task: edited.id, in: &data)
        }
    }

    /// Moves a to-do by days and minutes on the school's clock, with the block of time it was given. A date without a time moves by days only.
    public static func move(_ id: UUID, days: Int, minutes: Int, in data: inout AppData, now: Date = Date()) {
        guard let i = data.tasks.firstIndex(where: { $0.id == id }), let due = data.tasks[i].dueDate, days != 0 || minutes != 0 else { return }
        let zone = EventClock.zone(data)
        func moved(_ d: Date) -> Date { WallTime(d, zone: zone).adding(minutes: days * 1440 + minutes).instant(in: zone) }
        if data.tasks[i].hasTime {
            data.tasks[i].dueDate = moved(due)
            data.tasks[i].blockEnd = data.tasks[i].blockEnd.map(moved)
        } else {
            var calendar = Calendar.current; calendar.timeZone = zone
            data.tasks[i].dueDate = DueDate.dateOnly(DueDate.day(due, hasTime: false, calendar: calendar).adding(days: days))
        }
        data.tasks[i].modifiedAt = now
    }

    public static func reschedule(_ id: UUID, to day: Date?, in data: inout AppData, calendar: Calendar = .current) {
        guard let i = data.tasks.firstIndex(where: { $0.id == id }) else { return }
        guard let day else { data.tasks[i].dueDate = nil; data.tasks[i].hasTime = false; return }
        if data.tasks[i].hasTime, let old = data.tasks[i].dueDate {
            let t = calendar.dateComponents([.hour, .minute], from: old)
            data.tasks[i].dueDate = calendar.date(bySettingHour: t.hour!, minute: t.minute!, second: 0, of: day)
        } else {
            data.tasks[i].dueDate = DueDate.dateOnly(picked: day, device: calendar)
        }
    }
}

public enum ProjectProgress {
    /// Completed share of the project's tasks and milestones; nil when it has neither.
    public static func fraction(of project: Project, tasks: [TaskItem]) -> Double? {
        let own = tasks.filter { $0.projectID == project.id && $0.deletedAt == nil }
        let total = own.count + project.milestones.count
        guard total > 0 else { return nil }
        let done = own.filter(\.isCompleted).count + project.milestones.filter { $0.completedAt != nil }.count
        return Double(done) / Double(total)
    }
}

/// Counts of things that really happened, for statements like "finished today".
public enum Activity {
    /// Work you ticked off yourself today. Bulk clean-ups and imports record when work was marked done,
    /// but are not something you did today, so they are not counted. Older records with no origin are not counted either.
    public static func finishedToday(_ data: AppData, now: Date, calendar: Calendar) -> Int {
        let assignments = data.assignments.filter { $0.deletedAt == nil && $0.completionOrigin == .you && $0.completedAt.map { calendar.isDate($0, inSameDayAs: now) } == true }.count
        let tasks = data.tasks.filter { $0.deletedAt == nil && $0.source == .manual && $0.completedAt.map { calendar.isDate($0, inSameDayAs: now) } == true }.count
        return assignments + tasks
    }
}
