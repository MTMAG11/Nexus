import Foundation

/// Repairs applied to stored data, both when the database is upgraded and when an older backup is restored.
enum DataRepair {
    /// Version 1 marked long-past feed assignments as completed, using the due date as the completion time.
    /// A person completing something records the moment of the click, so the two are never identical.
    /// Also re-anchors synced all-day deadlines so they no longer move when the Mac changes time zone.
    static func toSchema2(_ assignment: inout Assignment, calendar: Calendar = .current, now: Date = Date()) {
        if assignment.origin == .ical, let completed = assignment.completedAt,
           let feed = assignment.sources[SyncSource.ical.rawValue],
           completed == assignment.dueDate || completed == feed.due?.date {
            assignment.completedAt = nil
            assignment.archivedAt = now
        }
        guard !assignment.sources.isEmpty else { return }
        for key in assignment.sources.keys {
            if let due = assignment.sources[key]?.due, !due.hasTime, !SchoolTime.isDayAnchor(due.date) {
                assignment.sources[key]?.due?.date = SchoolTime.dayAnchor(due.date, calendar: calendar)
            }
        }
        if let due = assignment.dueDate, !assignment.hasTime, !assignment.lockedFields.contains(.dueDate),
           !SchoolTime.isDayAnchor(due) {
            assignment.dueDate = SchoolTime.dayAnchor(due, calendar: calendar)
        }
    }
}
