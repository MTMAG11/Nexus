import EventKit
import AppKit
import NexusCore

struct CalendarInfo: Identifiable, Equatable {
    var id: String
    var title: String
    var account: String
    var colorHex: String
    var writable: Bool
}

struct EventDraft: Equatable {
    var title = ""
    var start = Date()
    var end = Date().addingTimeInterval(3600)
    var allDay = false
    var location = ""
    var notes = ""
}

/// Apple Calendar and Reminders through EventKit. Nothing is copied into the database
/// except reminders the user chose to keep in step with tasks.
@MainActor
final class CalendarService {
    let store = EKEventStore()

    var calendarAccess: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }
    var reminderAccess: Bool { EKEventStore.authorizationStatus(for: .reminder) == .fullAccess }
    var calendarDenied: Bool { [.denied, .restricted, .writeOnly].contains(EKEventStore.authorizationStatus(for: .event)) }
    var reminderDenied: Bool { [.denied, .restricted].contains(EKEventStore.authorizationStatus(for: .reminder)) }

    func requestCalendarAccess() async throws { _ = try await store.requestFullAccessToEvents() }
    func requestReminderAccess() async throws { _ = try await store.requestFullAccessToReminders() }

    private func info(_ c: EKCalendar) -> CalendarInfo {
        CalendarInfo(id: c.calendarIdentifier, title: c.title, account: c.source?.title ?? "",
                     colorHex: c.color.map(\.hexString) ?? "#8B8D98", writable: c.allowsContentModifications)
    }

    func calendars() -> [CalendarInfo] {
        guard calendarAccess else { return [] }
        return store.calendars(for: .event).map(info).sorted { ($0.account, $0.title) < ($1.account, $1.title) }
    }

    func reminderLists() -> [CalendarInfo] {
        guard reminderAccess else { return [] }
        return store.calendars(for: .reminder).map(info).sorted { ($0.account, $0.title) < ($1.account, $1.title) }
    }

    func events(from: Date, to: Date, calendarIDs: [String]) -> [ExternalEvent] {
        guard calendarAccess, !calendarIDs.isEmpty else { return [] }
        let selected = store.calendars(for: .event).filter { calendarIDs.contains($0.calendarIdentifier) }
        guard !selected.isEmpty else { return [] }
        return store.events(matching: store.predicateForEvents(withStart: from, end: to, calendars: selected)).map { e in
            ExternalEvent(id: e.eventIdentifier ?? e.calendarItemIdentifier, title: e.title ?? "Untitled", start: e.startDate,
                          end: e.endDate, allDay: e.isAllDay, calendarID: e.calendar.calendarIdentifier,
                          calendarName: e.calendar.title, colorHex: e.calendar.color.map(\.hexString) ?? "#8B8D98",
                          location: e.location ?? "", notes: e.notes ?? "", editable: e.calendar.allowsContentModifications)
        }
    }

    /// The exact occurrence; recurring events share one identifier.
    private func find(_ event: ExternalEvent) -> EKEvent? {
        guard let calendar = store.calendar(withIdentifier: event.calendarID) else { return nil }
        let predicate = store.predicateForEvents(withStart: event.start.addingTimeInterval(-86400),
                                                 end: event.end.addingTimeInterval(86400), calendars: [calendar])
        return store.events(matching: predicate).first {
            ($0.eventIdentifier ?? $0.calendarItemIdentifier) == event.id && $0.startDate == event.start
        }
    }

    func save(_ draft: EventDraft, replacing existing: ExternalEvent?, calendarID: String) throws {
        let event: EKEvent
        if let existing {
            guard let found = find(existing) else { throw StoreError("That event changed in Calendar. Reopen it and try again.") }
            event = found
        } else {
            event = EKEvent(eventStore: store)
        }
        guard let calendar = store.calendar(withIdentifier: calendarID), calendar.allowsContentModifications else {
            throw StoreError("That calendar can't be edited.")
        }
        event.calendar = calendar
        event.title = draft.title
        event.isAllDay = draft.allDay
        event.startDate = draft.start
        event.endDate = draft.end
        event.location = draft.location.isEmpty ? nil : draft.location
        event.notes = draft.notes.isEmpty ? nil : draft.notes
        try store.save(event, span: .thisEvent)
    }

    func delete(_ existing: ExternalEvent) throws {
        guard let event = find(existing) else { throw StoreError("That event no longer exists.") }
        try store.remove(event, span: .thisEvent)
    }

    // MARK: Reminders

    func reminders(listIDs: Set<String>) async -> [ReminderRecord]? {
        guard reminderAccess else { return nil }
        let lists = store.calendars(for: .reminder).filter { listIDs.contains($0.calendarIdentifier) }
        guard !lists.isEmpty else { return nil }
        let predicate = store.predicateForReminders(in: lists)
        return await withCheckedContinuation { continuation in
            _ = store.fetchReminders(matching: predicate) { found in
                continuation.resume(returning: found?.map { r in
                    var components = r.dueDateComponents
                    let hasTime = components?.hour != nil
                    if components?.calendar == nil { components?.calendar = Calendar.current }
                    let due = components?.date.map { hasTime ? $0 : DueDate.dateOnly(picked: $0) }
                    return ReminderRecord(
                        id: r.calendarItemIdentifier, listID: r.calendar.calendarIdentifier,
                        fields: ReminderSnapshot(title: r.title ?? "", notes: r.notes ?? "", dueDate: due,
                                                 hasTime: hasTime, completed: r.isCompleted),
                        modified: r.lastModifiedDate ?? .distantPast)
                })
            }
        }
    }

    private func fill(_ reminder: EKReminder, _ f: ReminderSnapshot) {
        reminder.title = f.title
        reminder.notes = f.notes.isEmpty ? nil : f.notes
        reminder.dueDateComponents = f.dueDate.map {
            if f.hasTime { return Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: $0) }
            let day = DueDate.day($0, hasTime: false, calendar: .current)
            return DateComponents(calendar: Calendar(identifier: .gregorian), year: day.year, month: day.month, day: day.day)
        }
        if reminder.isCompleted != f.completed { reminder.isCompleted = f.completed }
    }

    func update(reminderID: String, _ fields: ReminderSnapshot) throws {
        guard let reminder = store.calendarItem(withIdentifier: reminderID) as? EKReminder else { return }
        fill(reminder, fields)
        try store.save(reminder, commit: true)
    }

    func createReminder(_ fields: ReminderSnapshot, listID: String) throws -> String {
        guard let list = store.calendar(withIdentifier: listID) else { throw StoreError("The reminders list is gone.") }
        let reminder = EKReminder(eventStore: store)
        reminder.calendar = list
        fill(reminder, fields)
        try store.save(reminder, commit: true)
        return reminder.calendarItemIdentifier
    }
}

extension NSColor {
    var hexString: String {
        guard let c = usingColorSpace(.sRGB) else { return "#8B8D98" }
        return String(format: "#%02X%02X%02X", Int(c.redComponent * 255), Int(c.greenComponent * 255), Int(c.blueComponent * 255))
    }
}
