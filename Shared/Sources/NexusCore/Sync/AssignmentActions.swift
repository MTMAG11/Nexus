import Foundation

public enum CourseDirectory {
    public static func findOrCreate(_ name: String, in data: inout AppData, now: Date = Date()) -> UUID {
        let key = TextNormalize.key(name)
        if let course = data.courses.first(where: { c in ([c.name] + c.aliases).contains { TextNormalize.key($0) == key } }) {
            return course.id
        }
        var course = Course(name: name, colorHex: Palette.color(for: name))
        course.createdAt = now
        course.modifiedAt = now
        data.courses.append(course)
        return course.id
    }
}

public enum AssignmentActions {
    /// Saves a hand edit and protects every changed synced field from later imports.
    /// `base` is the record as the editor opened it, so a sync that lands mid-edit is not undone.
    public static func saveEdit(_ edited: Assignment, base: Assignment? = nil, in data: inout AppData) {
        guard let i = data.assignments.firstIndex(where: { $0.id == edited.id }) else {
            data.assignments.append(edited)
            return
        }
        let current = data.assignments[i]
        let old = base ?? current
        var new = current
        func apply<V: Equatable>(_ path: WritableKeyPath<Assignment, V>, _ field: AssignmentField? = nil) {
            guard edited[keyPath: path] != old[keyPath: path] else { return }
            new[keyPath: path] = edited[keyPath: path]
            if let field, !new.sources.isEmpty {
                new.lockedFields.insert(field)
                new.conflicts.removeAll { $0.field == field }
            }
        }
        apply(\.title, .title)
        apply(\.details, .details)
        apply(\.dueDate, .dueDate)
        apply(\.hasTime, .dueDate)
        apply(\.url, .url)
        apply(\.courseName, .courseName)
        apply(\.courseID)
        apply(\.notes)
        apply(\.priority)
        apply(\.estimatedMinutes)
        apply(\.completedAt)
        apply(\.archivedAt)
        // Finishing historical work, or giving it a new date, takes it out of history.
        if new.completedAt != old.completedAt || new.dueDate != old.dueDate { new.archivedAt = nil }
        // Choosing a date, or saying it isn't done after all, makes it current work.
        if new.dueDate != old.dueDate || (old.completedAt != nil && new.completedAt == nil) { new.keptOpen = true }
        apply(\.priorityDay)
        apply(\.assessmentOverride)
        apply(\.resources, .resources)
        data.assignments[i] = new
    }

    /// One change applied to several assignments at once.
    public enum BulkChange: Equatable {
        case complete, reopen, moveToEarlier, delete
        case course(String)
        case priorityToday(Date?)
    }

    public static func apply(_ change: BulkChange, to ids: Set<UUID>, in data: inout AppData, now: Date = Date()) {
        var courseID: UUID?
        if case .course(let name) = change, name.nonEmpty != nil { courseID = CourseDirectory.findOrCreate(name, in: &data, now: now) }
        for i in data.assignments.indices where ids.contains(data.assignments[i].id) {
            var a = data.assignments[i]
            switch change {
            case .complete:
                if a.completedAt == nil { a.completedAt = now; a.completionOrigin = ids.count == 1 ? .you : .bulk }
                a.archivedAt = nil
            case .reopen:
                a.completedAt = nil
                a.archivedAt = nil
                a.keptOpen = true
            case .moveToEarlier:
                a.completedAt = nil
                a.archivedAt = now
                a.keptOpen = false
                a.priorityDay = nil
            case .delete: a.deletedAt = now
            case .course(let name):
                a.courseID = courseID
                a.courseName = courseID.flatMap { id in data.courses.first { $0.id == id }?.name } ?? name
                // A course you chose is kept when imports disagree.
                if !a.sources.isEmpty { a.lockedFields.insert(.courseName) }
                a.conflicts.removeAll { $0.field == .courseName }
            case .priorityToday(let day): a.priorityDay = day
            }
            data.assignments[i] = a
        }
    }

    /// Settles a conflict. `choice` is a source, or nil to keep the current value.
    /// Choosing a source value does not lock the field, so later real changes still arrive.
    public static func resolve(_ field: AssignmentField, choosing choice: SyncSource?, for id: UUID, in data: inout AppData) {
        guard let i = data.assignments.firstIndex(where: { $0.id == id }),
              let conflict = data.assignments[i].conflicts.first(where: { $0.field == field }) else { return }
        var a = data.assignments[i]
        if let choice, let state = a.source(choice) {
            switch field {
            case .dueDate:
                if let due = state.due { a.dueDate = due.date; a.hasTime = due.hasTime }
            case .title: a.title = state.title ?? a.title
            case .details: a.details = state.details ?? a.details
            case .courseName: a.courseName = state.courseName ?? a.courseName
            case .url: a.url = state.url ?? a.url
            case .resources: a.resources = state.resources
            }
            a.lockedFields.remove(field)
        }
        a.dismissedConflicts[field.rawValue] = conflict.values
        a.conflicts.removeAll { $0.field == field }
        data.assignments[i] = a
    }

    /// Hands a locked field back to automatic updates, adopting the latest synced value.
    public static func unlock(_ field: AssignmentField, for id: UUID, in data: inout AppData) {
        guard let i = data.assignments.firstIndex(where: { $0.id == id }) else { return }
        var a = data.assignments[i]
        a.lockedFields.remove(field)
        a.conflicts.removeAll { $0.field == field }
        a.dismissedConflicts[field.rawValue] = nil
        let state = [SyncSource.browserExtension, .ical].compactMap { a.source($0) }
        switch field {
        case .dueDate:
            let dues = state.compactMap(\.due)
            if let due = dues.first(where: \.hasTime) ?? dues.first { a.dueDate = due.date; a.hasTime = due.hasTime }
        case .title: a.title = state.compactMap(\.title).first ?? a.title
        case .details: a.details = state.compactMap(\.details).first ?? a.details
        case .courseName: a.courseName = state.compactMap(\.courseName).first ?? a.courseName
        case .url: a.url = state.compactMap(\.url).first ?? a.url
        case .resources: a.resources = state.map(\.resources).first { !$0.isEmpty } ?? a.resources
        }
        data.assignments[i] = a
    }

    /// Manual recovery for duplicates the matcher would not join on its own.
    public static func merge(_ otherID: UUID, into keepID: UUID, in data: inout AppData, now: Date = Date()) {
        guard otherID != keepID,
              let k = data.assignments.firstIndex(where: { $0.id == keepID }),
              let o = data.assignments.firstIndex(where: { $0.id == otherID }) else { return }
        var keep = data.assignments[k]
        var other = data.assignments[o]
        // Identifiers that cannot move stay on a tombstone so re-imports don't recreate the duplicate.
        let clash = (keep.schoologyID != nil && other.schoologyID != nil && keep.schoologyID != other.schoologyID)
            || (keep.icalUID != nil && other.icalUID != nil && keep.icalUID != other.icalUID)
        keep.schoologyID = keep.schoologyID ?? other.schoologyID
        keep.icalUID = keep.icalUID ?? other.icalUID
        keep.sources.merge(other.sources) { mine, _ in mine }
        if keep.courseName.isEmpty { keep.courseName = other.courseName; keep.courseID = other.courseID }
        if keep.details.isEmpty { keep.details = other.details }
        if keep.dueDate == nil { keep.dueDate = other.dueDate; keep.hasTime = other.hasTime }
        keep.url = keep.url ?? other.url
        if keep.resources.isEmpty { keep.resources = other.resources }
        if !other.notes.isEmpty { keep.notes = [keep.notes, other.notes].filter { !$0.isEmpty }.joined(separator: "\n\n") }
        keep.priority = max(keep.priority, other.priority)
        keep.completedAt = keep.completedAt ?? other.completedAt
        keep.priorityDay = keep.priorityDay ?? other.priorityDay
        if other.archivedAt == nil { keep.archivedAt = nil }
        data.assignments[k] = keep
        if clash {
            other.deletedAt = now
            data.assignments[o] = other
        } else {
            data.assignments.remove(at: o)
        }
    }
}
