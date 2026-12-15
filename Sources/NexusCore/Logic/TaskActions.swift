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
            var due = rule.next(after: task.dueDate ?? calendar.startOfDay(for: now), calendar: calendar)
            while due < calendar.startOfDay(for: now) { due = rule.next(after: due, calendar: calendar) }
            next.dueDate = due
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
            data.tasks[i].dueDate = calendar.startOfDay(for: day)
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
