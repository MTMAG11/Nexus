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

    /// The name of what becomes of one repeat (`this`) or of a series from one day on (`from`). It follows from the series and the day, so two
    /// devices that change the same repeat before they have heard of each other mean one event, not two. The extension makes the same
    /// (`events.js`; `Contracts/event-edit-vectors.json`, `names`).
    public static func name(_ kind: String, of id: UUID, on day: LocalDate) -> UUID {
        func fnv(_ text: String, _ start: UInt64) -> UInt64 { text.utf8.reduce(start) { ($0 ^ UInt64($1)) &* 0x100000001b3 } }
        let seed = "\(kind)|\(id.uuidString.lowercased())|\(day)", one = fnv(seed, 0xcbf29ce484222325), two = fnv(seed + "|2", 0x84222325cbf29ce4)
        var b = (0..<8).map { UInt8(truncatingIfNeeded: one >> (56 - 8 * $0)) } + (0..<8).map { UInt8(truncatingIfNeeded: two >> (56 - 8 * $0)) }
        b[6] = (b[6] & 0x0f) | 0x80; b[8] = (b[8] & 0x3f) | 0x80
        return UUID(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]))
    }
    /// The values a new event took over unchanged from the series it came out of, with the slot whose stamp they keep. Without that, the
    /// untouched title of one device's change would win over the title that was really changed on the other.
    static func inherited(_ e: EventItem, before: [UUID: EventItem], after: [UUID: EventItem], zone: TimeZone) -> [String: String] {
        for s in before.values where s.recurrence != nil {
            guard let now = after[s.id], let w = now.wall, let was = s.wall else { continue }
            let day: LocalDate, one: Bool
            if let d = (w.skipped ?? []).first(where: { name("this", of: s.id, on: $0.day) == e.id })?.day { (day, one) = (d, true) }
            else if let d = w.until?.adding(days: 1), name("from", of: s.id, on: d) == e.id { (day, one) = (d, false) } else { continue }
            var as_it_was = s; let start = WallTime(day, minute: was.start.minute)
            as_it_was.wall = EventWall(start: start, end: start.adding(minutes: was.end.total - was.start.total), until: was.until)
            let a = CalendarSync.fields(as_it_was, zone: zone), b = CalendarSync.fields(e, zone: zone)
            return Dictionary(uniqueKeysWithValues: ["title", "start", "end", "allDay", "notes", "location", "category"].filter { a[$0] == b[$0] }.map { ($0, CalendarSync.eventKey(s.id) + "|" + $0) }
                + (!one && a["rule"] == b["rule"] ? [("rule", CalendarSync.eventKey(s.id) + "|rule")] : []))
        }
        return [:]
    }

    /// Changes the repeats in `scope`. `edit` receives the chosen repeat as an event of its own, with the series' rule, and changes it as
    /// it should read; its written times (`wall`) say when. Returns the event now holding that repeat.
    ///
    /// Something may have arrived since the editor was opened. A repeat somebody changed already is changed further, and does not become a
    /// second one; a series that was cut in two is followed into its later part; the time of day is the one the series has now. What was
    /// deleted meanwhile comes back when something was really changed: saving is the later word.
    @discardableResult
    public static func change(_ id: UUID, occurrence: WallTime?, scope: RepeatScope, in data: inout AppData, now: Date = Date(),
                              edit: (inout EventItem) -> Void) -> UUID? {
        guard let i = data.events.firstIndex(where: { $0.id == id }), data.events[i].source == .manual, data.events[i].externalKey == nil else { return nil }
        let zone = EventClock.zone(data), e = data.events[i], wall = e.wall ?? EventClock.wall(of: e, zone: zone)
        var at = wall.start
        if e.recurrence != nil, let occurrence {
            if let until = wall.until, occurrence.day > until, let later = data.events.first(where: { $0.id == name("from", of: id, on: until.adding(days: 1)) }), later.id != id {
                return change(later.id, occurrence: later.recurrence == nil ? nil : occurrence, scope: scope, in: &data, now: now, edit: edit)
            }
            at = WallTime(occurrence.day, minute: wall.start.minute)
        }
        // Splitting at the first repeat is the whole series; it must not leave an empty one behind.
        let scope = scope == .following && at.day <= wall.start.day ? .all : scope
        if e.recurrence != nil, scope == .this, wall.skips(at.day), let j = data.events.firstIndex(where: { $0.id == name("this", of: id, on: at.day) }) {
            var one = data.events[j]; if one.wall == nil { one.wall = EventClock.wall(of: one, zone: zone) }
            let opened = one; edit(&one); EventClock.settle(&one, was: opened, zone: zone)
            guard one != opened else { return one.id }
            one.recurrence = nil; one.wall?.until = nil; one.deletedAt = nil; one.modifiedAt = now
            EventClock.derive(&one, zone: zone); data.events[j] = one
            return one.id
        }
        var target = e
        target.wall = EventWall(start: at, end: at.adding(minutes: wall.end.total - wall.start.total), until: wall.until)
        EventClock.derive(&target, zone: zone)
        let opened = target
        edit(&target)
        // An edit may have used moments (a date picker) instead of the written times.
        EventClock.settle(&target, was: opened, zone: zone)
        guard target != opened || e.deletedAt == nil else { return id }
        guard var new = target.wall else { return nil }
        new.assumed = nil; new.assumedUntil = nil
        target.deletedAt = nil

        if e.recurrence == nil {
            target.wall = new; target.modifiedAt = now
            EventClock.derive(&target, zone: zone)
            data.events[i] = target
            return id
        }
        /// The shared name, unless another repeat that once stood on this day has it.
        func fresh(_ kind: String) -> UUID { let n = name(kind, of: id, on: at.day); if data.events.contains(where: { $0.id == n && $0.deletedAt == nil }) { return UUID() }; data.events.removeAll { $0.id == n }; return n }
        if scope == .this {
            if e.deletedAt == nil { skip(at, of: id, in: &data) }
            target.id = fresh("this")
            target.recurrence = nil; target.createdAt = now; target.modifiedAt = now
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
        if e.deletedAt == nil { var w = wall; w.until = at.day.adding(days: -1); write(w, to: i, in: &data) }
        target.id = fresh("from"); target.createdAt = now
        data.events.append(target)
        return target.id
    }

    /// Moves an event, or the repeats in `scope`, by whole days and minutes on its own clock. Returns false when nothing was moved.
    @discardableResult
    public static func move(_ id: UUID, occurrence: WallTime?, days: Int, minutes: Int, scope: RepeatScope = .this, in data: inout AppData) -> Bool {
        guard days != 0 || minutes != 0, data.events.contains(where: { $0.id == id && isMovable($0) }) else { return false }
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
