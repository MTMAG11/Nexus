import Foundation

extension EventSeries {
    /// Whether an event can be moved by hand: one you made yourself. Events read from a calendar feed or Apple Calendar
    /// belong to their source, and assignment deadlines are Schoology's, so they are never moved from here.
    public static func isMovable(_ event: EventItem) -> Bool {
        event.deletedAt == nil && event.source == .manual && event.externalKey == nil
    }

    /// Moves one event, or one repeat of a repeating event (which becomes an event of its own), by whole days and then
    /// minutes. Whole days keep the wall-clock time across a change of clocks. Returns false when nothing was moved.
    @discardableResult
    public static func move(_ id: UUID, occurrence: Date, days: Int, minutes: Int, in data: inout AppData, calendar: Calendar = .current) -> Bool {
        guard days != 0 || minutes != 0,
              let i = data.events.firstIndex(where: { $0.id == id }), isMovable(data.events[i]) else { return false }
        func shifted(_ date: Date) -> Date {
            let d = days == 0 ? date : (calendar.date(byAdding: .day, value: days, to: date) ?? date.addingTimeInterval(Double(days) * 86_400))
            return d.addingTimeInterval(Double(minutes) * 60)
        }
        if data.events[i].recurrence == nil {
            data.events[i].start = shifted(data.events[i].start)
            data.events[i].end = shifted(data.events[i].end)
            data.events[i].modifiedAt = Date()
            return true
        }
        let length = data.events[i].end.timeIntervalSince(data.events[i].start)
        return detach(occurrence, of: id, in: &data) { copy in
            copy.start = shifted(occurrence)
            copy.end = copy.allDay ? shifted(occurrence).addingTimeInterval(length) : copy.start.addingTimeInterval(length)
            copy.modifiedAt = Date()
        } != nil
    }
}
