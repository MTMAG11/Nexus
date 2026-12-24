import Foundation
import NexusCore

/// A change that could be for one repeat of an event or for more of them.
struct RepeatChange {
    var title: String
    var destructive = false
    var apply: (RepeatScope) -> Void
}

/// Showing and changing things on the calendar. Only events and to-dos you made can be changed: deadlines are Schoology's, and
/// feed and Apple Calendar events belong to their source.
@MainActor
extension AppModel {
    /// The clock Calendar is showing: the school's, or this Mac's when asked for.
    var calendarZone: TimeZone { calendarLocal && zoneNote != nil ? .current : schoolZone }
    var calendarToday: LocalDate { LocalDate(now, zone: calendarZone) }
    var calendarDay: LocalDate {
        get { localDate(calendarDate) }
        set { calendarDate = date(newValue) }
    }

    func calendarTime(_ date: Date) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .shortened)
        style.timeZone = calendarZone
        return date.formatted(style)
    }

    func visibleAgenda(from: LocalDate, through: LocalDate) -> [AgendaItem] {
        let zone = calendarZone
        return visibleAgenda(from: from.instant(minute: 0, in: zone), to: through.adding(days: 1).instant(minute: 0, in: zone), zone: zone)
    }

    /// The first and last day an item is on, on the clock being shown.
    func days(of item: AgendaItem) -> ClosedRange<LocalDate> {
        let zone = calendarZone, first = LocalDate(item.start, zone: zone)
        return first...max(first, LocalDate(item.end > item.start ? item.end.addingTimeInterval(-1) : item.end, zone: zone))
    }

    /// An item's times as the calendar shows them. For an all-day item both are dates and the end is its last day.
    func walls(_ item: AgendaItem) -> (start: WallTime, end: WallTime) {
        if item.allDay { let d = days(of: item); return (WallTime(d.lowerBound), WallTime(d.upperBound)) }
        let zone = calendarZone
        if zone == schoolZone, let at = item.occurrence, case .event(let id) = item.kind, let w = data.events.first(where: { $0.id == id })?.wall {
            return (at, at.adding(minutes: w.end.total - w.start.total))
        }
        return (WallTime(item.start, zone: zone), WallTime(item.end, zone: zone))
    }

    func isMovable(_ item: AgendaItem) -> Bool {
        switch item.kind {
        case .event(let id): return data.events.first { $0.id == id }.map(EventSeries.isMovable) ?? false
        case .task: return true
        default: return false
        }
    }
    /// Only what takes time has an end to drag.
    func isResizable(_ item: AgendaItem) -> Bool { isMovable(item) && !item.allDay && !item.isDeadline }

    /// Puts an item at new times on the clock being shown (undoable). A repeating event first asks which repeats.
    func place(_ item: AgendaItem, start: WallTime, end: WallTime) {
        let was = walls(item)
        guard isMovable(item), start != was.start || end != was.end else { return }
        let said = "\(start == was.start ? "Changed" : "Moved") “\(item.title)”"
        switch item.kind {
        case .event(let id):
            let shown = calendarZone, school = schoolZone
            func written(_ t: WallTime) -> WallTime { item.allDay || shown == school ? t : WallTime(t.instant(in: shown), zone: school) }
            change(id, at: item.occurrence, title: item.title, name: "Move Event", announce: said) { e in
                e.wall?.start = written(start); e.wall?.end = written(end)
            }
        case .task(let id):
            let moved = start.total - was.start.total, longer = (end.total - start.total) - (was.end.total - was.start.total)
            let days = was.start.day.days(until: start.day)
            perform("Move To-do", announce: said) { d in
                TaskActions.move(id, days: days, minutes: moved - days * 1440, in: &d)
                if longer != 0, let i = d.tasks.firstIndex(where: { $0.id == id }), let end = d.tasks[i].blockEnd { d.tasks[i].blockEnd = end.addingTimeInterval(Double(longer * 60)) }
            }
        default: break
        }
    }

    func shift(_ item: AgendaItem, days: Int = 0, minutes: Int = 0) {
        let w = walls(item), by = days * 1440 + (item.allDay ? 0 : minutes)
        place(item, start: w.start.adding(minutes: by), end: w.end.adding(minutes: by))
    }

    /// Changes one of your events. When it repeats, asks which repeats first; `scope` answers that already.
    func change(_ id: UUID, at occurrence: WallTime?, title: String, scope: RepeatScope? = nil, name: String, announce: String? = nil, edit: @escaping (inout EventItem) -> Void) {
        let run: (RepeatScope) -> Void = { [weak self] scope in
            self?.perform(name, announce: announce) { EventSeries.change(id, occurrence: occurrence, scope: scope, in: &$0, edit: edit) }
        }
        if let scope { return run(scope) }
        if data.events.first(where: { $0.id == id })?.recurrence == nil { return run(.all) }
        repeatChange = RepeatChange(title: "Change “\(title)”", apply: run)
    }

    func deleteEvent(_ id: UUID, at occurrence: WallTime?, title: String, scope: RepeatScope? = nil) {
        let run: (RepeatScope) -> Void = { [weak self] scope in
            self?.perform("Delete Event", announce: "Deleted “\(title)”") { EventSeries.delete(id, occurrence: occurrence, scope: scope, in: &$0) }
        }
        if let scope { return run(scope) }
        if occurrence == nil || data.events.first(where: { $0.id == id })?.recurrence == nil { return run(.all) }
        repeatChange = RepeatChange(title: "Delete “\(title)”", destructive: true, apply: run)
    }

    func setHidden(course: UUID, _ hidden: Bool) {
        edit { d in
            var set = d.preferences.hiddenCalendarCourses ?? []
            set.removeAll { $0 == course }
            if hidden { set.append(course) }
            d.preferences.hiddenCalendarCourses = set.isEmpty ? nil : set
        }
    }
    func isHidden(course: UUID?) -> Bool { course.map { data.preferences.hiddenCalendarCourses?.contains($0) == true } ?? false }

    /// Where a new event starts when only a day is known: the next whole hour today, nine o'clock on any other day.
    func newEvent(on day: LocalDate) {
        let zone = calendarZone, wall = WallTime(now, zone: zone)
        let minute = day == wall.day ? min(23 * 60, (wall.minute / 60 + 1) * 60) : 9 * 60
        editor = .newEvent(day.instant(minute: minute, in: zone))
    }
}
