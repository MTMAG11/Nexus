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
            next.id = UUID()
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
            data.tasks.append(next)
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
        var new = data.tasks[i]
        func apply<V: Equatable>(_ path: WritableKeyPath<TaskItem, V>) {
            if edited[keyPath: path] != base[keyPath: path] { new[keyPath: path] = edited[keyPath: path] }
        }
        apply(\.title); apply(\.notes); apply(\.dueDate); apply(\.hasTime); apply(\.priority); apply(\.category)
        apply(\.projectID); apply(\.courseID); apply(\.recurrence); apply(\.estimatedMinutes); apply(\.priorityDay)
        data.tasks[i] = new
        if edited.completedAt != base.completedAt {
            setCompleted(edited.completedAt != nil, task: edited.id, in: &data)
        }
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

/// Changing part of a repeating event without touching the rest.
public enum EventSeries {
    /// Removes one occurrence.
    public static func skip(_ occurrence: Date, of id: UUID, in data: inout AppData) {
        guard let i = data.events.firstIndex(where: { $0.id == id }) else { return }
        data.events[i].skipped = (data.events[i].skipped ?? []) + [occurrence]
    }

    /// Edits one occurrence: it is removed from the series and becomes an ordinary event.
    @discardableResult
    public static func detach(_ occurrence: Date, of id: UUID, in data: inout AppData, edit: (inout EventItem) -> Void) -> UUID? {
        guard let original = data.events.first(where: { $0.id == id }) else { return nil }
        skip(occurrence, of: id, in: &data)
        var copy = original
        copy.id = UUID(); copy.recurrence = nil; copy.skipped = nil; copy.externalKey = nil; copy.createdAt = Date()
        let length = original.end.timeIntervalSince(original.start)
        copy.start = occurrence; copy.end = occurrence.addingTimeInterval(length)
        edit(&copy)
        data.events.append(copy)
        return copy.id
    }

    /// Edits this occurrence and all later ones: the old series ends the day before and a new one starts here.
    @discardableResult
    public static func splitFuture(from occurrence: Date, of id: UUID, in data: inout AppData, calendar: Calendar = .current,
                                   edit: (inout EventItem) -> Void) -> UUID? {
        guard let i = data.events.firstIndex(where: { $0.id == id }), data.events[i].recurrence != nil else { return nil }
        var future = data.events[i]
        let length = future.end.timeIntervalSince(future.start)
        data.events[i].recurrence?.until = calendar.date(byAdding: .second, value: -1, to: occurrence)
        future.id = UUID(); future.externalKey = nil; future.createdAt = Date()
        future.start = occurrence; future.end = occurrence.addingTimeInterval(length)
        future.skipped = future.skipped?.filter { $0 >= occurrence }
        edit(&future)
        data.events.append(future)
        return future.id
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
