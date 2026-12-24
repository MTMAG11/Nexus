import Foundation

/// Which repeats of an event a change is for.
public enum RepeatScope: String, CaseIterable, Sendable {
    case this, following, all
    public var label: String {
        switch self {
        case .this: return "This event"
        case .following: return "This and following events"
        case .all: return "All events"
        }
    }
}

/// Changing events you made, one repeat or many. Everything is done on the written times, so the same change gives the same result in
/// any zone, on any day of the year, and in the extension (`events.js`; `Contracts/event-edit-vectors.json` is run by both).
public enum EventSeries {
    /// Whether an event can be changed by hand: one you made yourself. Events read from a calendar feed or Apple Calendar
    /// belong to their source, and assignment deadlines are Schoology's, so they are never moved from here.
    public static func isMovable(_ event: EventItem) -> Bool {
        event.deletedAt == nil && event.source == .manual && event.externalKey == nil
    }

    private static func ready(_ id: UUID, _ data: AppData) -> (Int, EventItem, EventWall)? {
        guard let i = data.events.firstIndex(where: { $0.id == id }), isMovable(data.events[i]) else { return nil }
        let e = data.events[i]
        return (i, e, e.wall ?? EventClock.wall(of: e, zone: EventClock.zone(data)))
    }

    /// Removes one repeat.
    public static func skip(_ occurrence: WallTime, of id: UUID, in data: inout AppData) {
        guard let (i, _, wall) = ready(id, data), !wall.skips(occurrence.day) else { return }
        var w = wall
        w.skipped = (w.skipped ?? []) + [occurrence]
        write(w, to: i, in: &data)
    }

    /// Deletes the repeats in `scope`; an event that does not repeat is simply deleted.
    public static func delete(_ id: UUID, occurrence: WallTime?, scope: RepeatScope, in data: inout AppData, now: Date = Date()) {
        guard let (i, e, wall) = ready(id, data) else { return }
        guard e.recurrence != nil, let occurrence, scope != .all, !(scope == .following && occurrence.day <= wall.start.day) else {
            data.events[i].deletedAt = now; return
        }
        if scope == .this { return skip(occurrence, of: id, in: &data) }
        var w = wall
        w.until = occurrence.day.adding(days: -1)
        write(w, to: i, in: &data)
    }

    /// Changes the repeats in `scope`. `edit` receives the chosen repeat as an event of its own, with the series' rule, and changes it as
    /// it should read; its written times (`wall`) say when. Returns the event now holding that repeat.
    @discardableResult
    public static func change(_ id: UUID, occurrence: WallTime?, scope: RepeatScope, in data: inout AppData, now: Date = Date(),
                              edit: (inout EventItem) -> Void) -> UUID? {
        guard let (i, e, wall) = ready(id, data) else { return nil }
        let zone = EventClock.zone(data)
        let at = e.recurrence == nil ? wall.start : (occurrence ?? wall.start)
        var target = e
        target.wall = EventWall(start: at, end: at.adding(minutes: wall.end.total - wall.start.total), until: wall.until)
        EventClock.derive(&target, zone: zone)
        let opened = target
        edit(&target)
        // An edit may have used moments (a date picker) instead of the written times.
        EventClock.settle(&target, was: opened, zone: zone)
        guard var new = target.wall else { return nil }
        new.assumed = nil; new.assumedUntil = nil

        if e.recurrence == nil {
            target.wall = new; target.modifiedAt = now
            EventClock.derive(&target, zone: zone)
            data.events[i] = target
            return id
        }
        // Splitting at the first repeat is the whole series; it must not leave an empty one behind.
        let scope = scope == .following && at.day <= wall.start.day ? .all : scope
        if scope == .this {
            skip(at, of: id, in: &data)
            target.id = UUID(); target.recurrence = nil; target.createdAt = now; target.modifiedAt = now
            new.until = nil; target.wall = new
            EventClock.derive(&target, zone: zone)
            data.events.append(target)
            return target.id
        }

        // The series moves by as many days as the chosen repeat did, and takes its new time of day and length.
        var days = at.day.days(until: new.start.day)
        if scope == .all, e.recurrence?.frequency == .weekdays { days = 0 }        // Monday to Friday stays Monday to Friday
        if days != 0, target.recurrence?.frequency == .weekly, let old = e.recurrence?.weekdays, target.recurrence?.weekdays == old {
            target.recurrence?.weekdays = RecurrenceRule.shifted(old, by: days)
        }
        if days != 0, let until = wall.until, new.until == until { new.until = until.adding(days: days) }
        let length = new.end.total - new.start.total
        func moved(_ t: WallTime) -> WallTime { WallTime(t.day.adding(days: days), minute: new.start.minute) }
        let kept = (wall.skipped ?? []).filter { scope == .all || $0.day >= at.day }.map(moved)
        let start = moved(scope == .all ? wall.start : at)
        target.wall = EventWall(start: start, end: start.adding(minutes: length), skipped: target.recurrence == nil || kept.isEmpty ? nil : kept,
                                until: target.recurrence == nil ? nil : new.until)
        target.modifiedAt = now
        EventClock.derive(&target, zone: zone)
        if scope == .all { data.events[i] = target; return id }
        var w = wall
        w.until = at.day.adding(days: -1)
        write(w, to: i, in: &data)
        target.id = UUID(); target.createdAt = now
        data.events.append(target)
        return target.id
    }

    /// Moves an event, or the repeats in `scope`, by whole days and minutes on its own clock. Returns false when nothing was moved.
    @discardableResult
    public static func move(_ id: UUID, occurrence: WallTime?, days: Int, minutes: Int, scope: RepeatScope = .this, in data: inout AppData) -> Bool {
        guard days != 0 || minutes != 0 else { return false }
        return change(id, occurrence: occurrence, scope: scope, in: &data) { e in
            guard var w = e.wall else { return }
            let by = days * 1440 + (e.allDay ? 0 : minutes)
            w.start = w.start.adding(minutes: by); w.end = w.end.adding(minutes: by)
            e.wall = w
        } != nil
    }

    private static func write(_ w: EventWall, to i: Int, in data: inout AppData) {
        data.events[i].wall = w
        data.events[i].modifiedAt = Date()
        EventClock.derive(&data.events[i], zone: EventClock.zone(data))
    }
}
