import Foundation

/// An Apple Reminder, reduced to the fields that are kept in step.
public struct ReminderRecord: Equatable, Sendable {
    public var id: String
    public var listID: String
    public var fields: ReminderSnapshot
    public var modified: Date
    public init(id: String, listID: String, fields: ReminderSnapshot, modified: Date) {
        self.id = id; self.listID = listID; self.fields = fields; self.modified = modified
    }
}

public struct ReminderPlan: Equatable {
    /// Tasks whose linked reminder must be rewritten.
    public var push: [UUID] = []
    /// Tasks that need a new reminder in the export list.
    public var create: [UUID] = []
    public init() {}
}

/// Three-way merge between tasks and reminders, using the last synced snapshot as the base.
/// Items are linked by identifier, so an item can never re-import or re-export itself.
public enum ReminderSync {
    public static func snapshot(of task: TaskItem) -> ReminderSnapshot {
        ReminderSnapshot(title: task.title, notes: task.notes, dueDate: task.dueDate, hasTime: task.hasTime, completed: task.isCompleted)
    }

    /// A reminder's due components as Desk stores them. A date with no time is the date written in them, whatever time zone
    /// they carry: turning it into a moment first would move it for a Mac in another zone. A time is that moment.
    public static func due(_ components: DateComponents?) -> (date: Date?, hasTime: Bool) {
        guard var c = components else { return (nil, false) }
        var calendar = c.calendar ?? Calendar(identifier: .gregorian)
        if let zone = c.timeZone ?? c.calendar?.timeZone { calendar.timeZone = zone }
        if c.hour != nil {
            c.calendar = calendar
            return (c.date, true)
        }
        guard let year = c.year, let month = c.month, let day = c.day,
              let noon = calendar.date(from: DateComponents(era: c.era, year: year, month: month, day: day, hour: 12)) else { return (nil, false) }
        return (DueDate.dateOnly(picked: noon, device: calendar), false)     // through the calendar, so a non-Gregorian year is read right
    }

    /// The components to write to Reminders: a date alone for a date-only deadline, so no zone can move it.
    public static func components(_ due: Date, hasTime: Bool, calendar: Calendar = .current) -> DateComponents {
        if hasTime { return calendar.dateComponents([.year, .month, .day, .hour, .minute], from: due) }
        let day = DueDate.day(due, hasTime: false, calendar: calendar, device: calendar)
        return DateComponents(calendar: Calendar(identifier: .gregorian), year: day.year, month: day.month, day: day.day)
    }

    static func same(_ a: ReminderSnapshot, _ b: ReminderSnapshot, calendar: Calendar = .current) -> Bool {
        let dates: Bool
        switch (a.dueDate, b.dueDate) {
        case (nil, nil): dates = true
        case let (x?, y?):
            // A date is the same date however it was stored.
            dates = a.hasTime == b.hasTime && (a.hasTime ? abs(x.timeIntervalSince(y)) < 60
                : DueDate.day(x, hasTime: false, calendar: calendar, device: calendar) == DueDate.day(y, hasTime: false, calendar: calendar, device: calendar))
        default: dates = false
        }
        return dates && a.title == b.title && a.notes == b.notes && a.completed == b.completed
    }

    /// Applies remote changes to `data` and returns what must be written to Reminders.
    /// `reminders` must be the complete contents of `listIDs`.
    public static func merge(_ reminders: [ReminderRecord], listIDs: Set<String>, into data: inout AppData,
                             now: Date = Date(), calendar: Calendar = .current) -> ReminderPlan {
        var plan = ReminderPlan()
        var byID = Dictionary(reminders.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for index in data.tasks.indices {
            let task = data.tasks[index]
            guard let rid = task.reminderID else { continue }
            guard let remote = byID.removeValue(forKey: rid) else { continue }
            if task.deletedAt != nil { continue }
            let base = task.reminderSnapshot ?? snapshot(of: task)
            let localChanged = !same(snapshot(of: task), base, calendar: calendar)
            let remoteChanged = !same(remote.fields, base, calendar: calendar)
            if remoteChanged && (!localChanged || remote.modified > task.modifiedAt) {
                data.tasks[index].title = remote.fields.title
                data.tasks[index].notes = remote.fields.notes
                data.tasks[index].dueDate = remote.fields.dueDate
                data.tasks[index].hasTime = remote.fields.hasTime
                data.tasks[index].completedAt = remote.fields.completed ? (task.completedAt ?? now) : nil
                data.tasks[index].reminderSnapshot = remote.fields
            } else if localChanged {
                plan.push.append(task.id)
            }
        }
        // Unlinked reminders become tasks. Old completed ones are not worth importing.
        for remote in reminders where byID[remote.id] != nil && !remote.fields.completed && listIDs.contains(remote.listID) {
            var task = TaskItem(title: remote.fields.title, dueDate: remote.fields.dueDate, hasTime: remote.fields.hasTime)
            task.notes = remote.fields.notes
            task.source = .reminders
            task.reminderID = remote.id
            task.reminderSnapshot = remote.fields
            task.createdAt = now
            task.modifiedAt = now
            data.tasks.append(task)
        }
        if data.preferences.remindersExportListID != nil {
            plan.create = data.tasks.filter {
                $0.reminderID == nil && $0.deletedAt == nil && !$0.isCompleted
                    && ($0.source == .manual || $0.source == .quickCapture)
            }.map(\.id)
        }
        return plan
    }
}
