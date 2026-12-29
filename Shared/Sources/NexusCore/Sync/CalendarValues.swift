import Foundation

// How events and school schedules travel between Nexus Desk and the extension: which small stamped values make up
// each thing, and how they become Desk's records again. The extension's copy is NexusExtension/src/core/calsync.js;
// Contracts/calendar-sync-vectors.json is run by both. See docs/sync.md.
//
//   event     key ev:<id>   title start end allDay notes location category rule deleted, and skip:<occurrence>
//   schedule  key tt:<id>   scalars, whole lists, and one field per element (class: activity: template: period: exception:)
//
// Events travel as they were written: 09:00 stays 09:00 wherever the Mac is. Only events made by hand are shared;
// events mirrored from a feed or read from Apple Calendar are somebody else's information and never leave.

public enum CalendarSync {
    static let eventScalars = ["title", "start", "end", "allDay", "notes", "location", "category"]
    static let scheduleScalars = ["name", "start", "end", "pattern", "cycleWeeks", "defaultClosure", "parentID", "periodKind", "inherits", "ownDays", "restartRotation", "archivedAt"]
    static let scheduleLists: [(String, String)] = [("schoolWeekdays", "weekdays"), ("rotationDays", "rotation"), ("weeklyTemplates", "weekly"), ("anchors", "anchors"), ("removedIDs", "removedIDs"), ("removedPeriods", "removedPeriods")]
    static let scheduleUsual: [String: JSONValue] = ["defaultClosure": .string("pause"), "pattern": .string("rotation"), "cycleWeeks": .number(1), "schoolWeekdays": .array([]), "rotationDays": .array([]), "weeklyTemplates": .object([:]), "anchors": .array([])]
    static let scheduleElements = ["classes": "class", "activities": "activity", "templates": "template", "periods": "period", "exceptions": "exception"]

    public enum Kind { case event, schedule }
    public static func kind(of key: String) -> Kind? { key.hasPrefix("ev:") ? .event : key.hasPrefix("tt:") ? .schedule : nil }
    public static func eventKey(_ id: UUID) -> String { "ev:" + id.uuidString.lowercased() }
    public static func scheduleKey(_ id: UUID) -> String { "tt:" + id.uuidString.lowercased() }
    static func id(of key: String) -> UUID? { UUID(uuidString: String(key.dropFirst(key.hasPrefix("ev:") ? 3 : 3))) }

    /// Whether a value from outside is safe to take (shape and size; the account is checked by the caller).
    public static func isValid(_ v: WireValue) -> Bool {
        guard v.field.range(of: "^[a-zA-Z][a-zA-Z0-9:._ -]{0,63}$", options: .regularExpression) != nil else { return false }
        guard let k = kind(of: v.key), id(of: v.key) != nil, v.key.utf8.count <= 64 else { return false }
        let bytes = (try? JSONEncoder().encode(v.value).count) ?? .max
        switch k {
        case .event:
            if v.field == "deleted" || v.field == "allDay" || v.field.hasPrefix("skip:") { if case .bool = v.value { return true }; return false }
            if v.field == "rule" { switch v.value { case .null, .object: return bytes <= 2_000; default: return false } }
            guard eventScalars.contains(v.field), case .string(let s) = v.value else { return false }
            return s.utf8.count <= 4_000
        case .schedule: return bytes <= 20_000
        }
    }

    // MARK: JSON plumbing

    static func json<T: Encodable>(_ value: T) -> JSONValue? {
        guard let data = try? JSONEncoder().encode(value) else { return nil }
        return try? JSONDecoder().decode(JSONValue.self, from: data)
    }
    static func decode<T: Decodable>(_ type: T.Type, _ value: JSONValue) -> T? {
        guard let data = try? JSONEncoder().encode(value) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
    /// Identifiers are written in lower case everywhere, so the same thing is the same value on both sides.
    static func lowercaseIDs(_ v: JSONValue) -> JSONValue {
        switch v {
        case .string(let s): return UUID(uuidString: s) != nil ? .string(s.lowercased()) : v
        case .array(let a): return .array(a.map(lowercaseIDs))
        case .object(let o): return .object(o.mapValues(lowercaseIDs))
        default: return v
        }
    }
    static func ms(_ d: Date) -> JSONValue { .number((d.timeIntervalSince1970 * 1000).rounded()) }
    static func date(ms: JSONValue?) -> Date? { if case .number(let n)? = ms { return Date(timeIntervalSince1970: n / 1000) }; return nil }

    // MARK: Events (as written: see EventClock.swift)

    /// Events made by hand are shared; everything else is not.
    public static func isShared(_ e: EventItem) -> Bool { e.source == .manual && e.externalKey == nil }

    static func text(_ t: WallTime, allDay: Bool) -> String { allDay ? t.day.description : t.description }

    /// The values that describe an event. `zone` is used only for one that has not been written down yet.
    public static func fields(_ e: EventItem, zone: TimeZone = Calendar.current.timeZone) -> [String: JSONValue] {
        let w = e.wall ?? EventClock.wall(of: e, zone: zone)
        var f: [String: JSONValue] = [:]
        f["title"] = .string(e.title); f["allDay"] = .bool(e.allDay)
        f["start"] = .string(text(w.start, allDay: e.allDay)); f["end"] = .string(text(w.end, allDay: e.allDay))
        f["notes"] = .string(e.notes); f["location"] = .string(e.location); f["category"] = .string(e.category.rawValue)
        if let r = e.recurrence {
            var rule: [String: JSONValue] = ["frequency": .string(r.frequency.rawValue), "interval": .number(Double(max(1, r.interval)))]
            if let days = r.weekdays, !days.isEmpty, r.frequency == .weekly { rule["weekdays"] = .array(Array(Set(days)).sorted().map { .number(Double($0)) }) }
            rule["weekStart"] = .number((r.weekStart ?? Calendar.current.firstWeekday) == 2 ? 2 : 1)
            if let until = w.until { rule["until"] = .string(until.description) }
            f["rule"] = .object(rule)
        } else { f["rule"] = .null }
        for s in w.skipped ?? [] { f["skip:" + text(s, allDay: e.allDay)] = .bool(true) }
        f["deleted"] = .bool(e.deletedAt != nil)
        return f
    }

    private static func whole(_ v: JSONValue?, _ range: ClosedRange<Int>) -> Int? {
        guard case .number(let n)? = v, n.isFinite else { return nil }
        return Int(min(max(n.rounded(.down), Double(range.lowerBound)), Double(range.upperBound)))
    }

    /// An event from its values, keeping what is only Desk's (link, creation time) from `existing`. Nil until the
    /// values that make an event have all arrived. Its moments are worked out on `zone`.
    public static func event(id: UUID, from v: [String: JSONValue], existing: EventItem?, now: Date, zone: TimeZone = Calendar.current.timeZone) -> EventItem? {
        guard case .string(let title)? = v["title"], case .string(let s)? = v["start"], case .string(let f)? = v["end"], case .bool(let allDay)? = v["allDay"],
              var start = WallTime(s), var end = WallTime(f) else { return nil }
        if allDay { start.minute = 0; end.minute = 0 }
        var out = existing ?? EventItem(title: title, start: now, end: now, allDay: allDay)
        out.id = id; out.title = title; out.allDay = allDay
        if case .string(let n)? = v["notes"] { out.notes = n }
        if case .string(let l)? = v["location"] { out.location = l }
        if case .string(let c)? = v["category"] { out.category = EventCategory(rawValue: c) ?? .other }
        out.source = .manual
        var until: LocalDate?
        if case .object(let r)? = v["rule"], case .string(let name)? = r["frequency"], let frequency = RecurrenceRule.Frequency(rawValue: name) {
            var rule = RecurrenceRule(frequency: frequency, interval: whole(r["interval"], 1...99) ?? 1)
            if case .array(let days)? = r["weekdays"], frequency == .weekly {
                let chosen = Set(days.compactMap { whole($0, 0...8) }.filter { (1...7).contains($0) }).sorted()
                rule.weekdays = chosen.isEmpty ? nil : chosen
            }
            rule.weekStart = whole(r["weekStart"], 1...2)
            if case .string(let u)? = r["until"] { until = LocalDate(u) }
            out.recurrence = rule
        } else { out.recurrence = nil }
        let skipped: [WallTime] = v.compactMap { key, value in
            guard key.hasPrefix("skip:"), case .bool(true) = value else { return nil }
            return WallTime(String(key.dropFirst(5)))
        }.sorted()
        out.wall = EventWall(start: start, end: end, skipped: skipped.isEmpty ? nil : skipped, until: until)
        EventClock.derive(&out, zone: zone)
        if case .bool(true)? = v["deleted"] { out.deletedAt = out.deletedAt ?? now } else { out.deletedAt = nil }
        return out
    }

    // MARK: Schedules

    public static func fields(_ t: Timetable) -> [String: JSONValue] {
        guard case .object(var o)? = json(t) else { return [:] }
        var f: [String: JSONValue] = [:]
        for k in scheduleScalars { f[k] = o[k] ?? .null }
        f["archivedAt"] = t.archivedAt.map(ms) ?? .null
        for (key, name) in scheduleLists { f[name] = o[key] ?? .null }
        // Exceptions are ordered by when they were made, in milliseconds since 1970 on both sides.
        if case .array(var ex)? = o["exceptions"] {
            for i in ex.indices { if case .object(var x) = ex[i] { x["createdAt"] = ms(t.exceptions[i].createdAt); ex[i] = .object(x) } }
            o["exceptions"] = .array(ex)
        }
        for (key, prefix) in scheduleElements {
            guard case .array(let items)? = o[key] else { continue }
            for item in items {
                guard case .object(let x) = item else { continue }
                let name: String
                if key == "periods" { guard case .string(let label)? = x["label"] else { continue }; name = label.lowercased() }
                else { guard case .string(let id)? = x["id"] else { continue }; name = id.lowercased() }
                f["\(prefix):\(name)"] = item
            }
        }
        f["deleted"] = .bool(false)
        return f.mapValues(lowercaseIDs)
    }

    public static func timetable(id: UUID, from v: [String: JSONValue], existing: Timetable?, now: Date) -> Timetable? {
        guard case .string? = v["name"], case .string? = v["start"] else { return nil }
        var o: [String: JSONValue] = ["id": .string(id.uuidString)]
        for k in scheduleScalars { if let x = v[k], x != .null { o[k] = x } }
        o.removeValue(forKey: "archivedAt")
        for (key, name) in scheduleLists { if let x = v[name], x != .null { o[key] = x } }
        let sorted = v.keys.sorted()
        for (key, prefix) in scheduleElements {
            var items: [JSONValue] = []
            for field in sorted where field.hasPrefix(prefix + ":") { if let x = v[field], x != .null { items.append(x) } }
            if key == "exceptions" {
                items = items.map { item in
                    guard case .object(var x) = item else { return item }
                    let created = date(ms: x["createdAt"]) ?? now
                    x["createdAt"] = .number(created.timeIntervalSinceReferenceDate)
                    return .object(x)
                }.sorted {
                    func key(_ j: JSONValue) -> (Double, String) { if case .object(let x) = j, case .number(let n)? = x["createdAt"], case .string(let s)? = x["id"] { return (n, s) }; return (0, "") }
                    return key($0) < key($1)
                }
            }
            o[key] = .array(items)
        }
        // The extension leaves out what a semester takes from its year. Without a value for it the schedule could not be read, and was dropped without a word.
        for (k, usual) in scheduleUsual where o[k] == nil { o[k] = usual }
        let created = existing?.createdAt ?? now
        o["createdAt"] = .number(created.timeIntervalSinceReferenceDate); o["modifiedAt"] = .number(now.timeIntervalSinceReferenceDate)
        guard var t = decode(Timetable.self, .object(o)) else { return nil }
        if case .number(let n)? = v["archivedAt"] { t.archivedAt = Date(timeIntervalSince1970: n / 1000) }
        return t
    }

    // MARK: Values in Desk's data

    /// The stamped values of the linked account, by `key|field`.
    static func registers(_ data: AppData, _ account: String) -> [String: SharedValue] {
        Dictionary(data.sharedValues.filter { $0.account == account && CalendarSync.kind(of: $0.key) != nil }.map { ($0.wire.slot, $0) }, uniquingKeysWith: { a, _ in a })
    }

    /// Makes events and schedules agree with the stored values, for the keys given (nil: all).
    public static func project(_ data: inout AppData, keys: Set<String>?, now: Date) {
        guard let account = data.syncLink?.account.scope else { return }
        let zone = EventClock.zone(data)
        var things: [String: [String: JSONValue]] = [:]
        for v in registers(data, account).values where keys?.contains(v.key) != false { things[v.key, default: [:]][v.field] = v.value }
        for (key, v) in things.sorted(by: { $0.key < $1.key }) {
            guard let id = id(of: key) else { continue }
            let gone: Bool = { if case .bool(true)? = v["deleted"] { return true }; return false }()
            switch kind(of: key) {
            case .event?:
                let i = data.events.firstIndex { $0.id == id }
                if let i, !isShared(data.events[i]) { continue }
                if gone, i == nil { continue }
                guard let next = event(id: id, from: v, existing: i.map { data.events[$0] }, now: now, zone: zone) else { continue }
                if let i { if data.events[i] != next { var n = next; n.modifiedAt = now; data.events[i] = n } } else { data.events.append(next) }
            case .schedule?:
                let i = data.timetables.firstIndex { $0.id == id }
                if gone { if let i { data.timetables.remove(at: i) }; continue }
                guard let next = timetable(id: id, from: v, existing: i.map { data.timetables[$0] }, now: now) else { continue }
                if let i { if fields(data.timetables[i]) != fields(next) || data.timetables[i].archivedAt != next.archivedAt { data.timetables[i] = next } } else { data.timetables.append(next) }
            case nil: break
            }
        }
    }

    /// Stamps what changed in events and schedules between two states. A record that vanished counts as deleted.
    public static func capture(before: AppData, after data: inout AppData, account: String, replica: String, now: Date, newest: inout Stamp?) {
        guard before.events != data.events || before.timetables != data.timetables else { return }
        let values = registers(data, account), zone = EventClock.zone(data)
        var changed: [WireValue] = []
        func stamp(_ key: String, _ was: [String: JSONValue]?, _ now_: [String: JSONValue]?, from: [String: String] = [:]) {
            let a = was ?? [:]
            var b = now_ ?? [:]
            if now_ == nil, was != nil { b = a; b["deleted"] = .bool(true) }
            for f in Set(a.keys).union(b.keys).sorted() {
                // A repeat that is put back is a value too; "not skipped" is one the other side accepts.
                let old = a[f], new = b[f] ?? (f.hasPrefix("skip:") ? .bool(false) : .null)
                if was != nil, old == new || (old == nil && new == .null) { continue }
                if was == nil, new == .null { continue }
                if let mine = values["\(key)|\(f)"], mine.value == new { continue }
                if let old = from[f].flatMap({ values[$0] }) { changed.append(WireValue(key: key, field: f, value: new, at: old.at)); continue }      // taken over, not chosen now
                let at = SharedSync.nextStamp(after: newest, by: replica, now: now)
                newest = max(newest ?? at, at)
                changed.append(WireValue(key: key, field: f, value: new, at: at))
            }
        }
        let oldEvents = Dictionary(before.events.filter(isShared).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let newEvents = Dictionary(data.events.filter(isShared).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for id in Set(oldEvents.keys).union(newEvents.keys).sorted(by: { $0.uuidString < $1.uuidString }) {
            if let o = oldEvents[id], let n = newEvents[id], o == n { continue }
            stamp(eventKey(id), oldEvents[id].map { fields($0, zone: zone) }, newEvents[id].map { fields($0, zone: zone) },
                  from: oldEvents[id] == nil ? newEvents[id].map { EventSeries.inherited($0, before: oldEvents, after: newEvents, zone: zone) } ?? [:] : [:])
        }
        let oldT = Dictionary(before.timetables.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let newT = Dictionary(data.timetables.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for id in Set(oldT.keys).union(newT.keys).sorted(by: { $0.uuidString < $1.uuidString }) {
            if let o = oldT[id], let n = newT[id], o == n { continue }
            stamp(scheduleKey(id), oldT[id].map(fields), newT[id].map(fields))
        }
        SharedSync.merge(&data.sharedValues, changed, account: account)
    }

    /// Everything already here, stamped with when it was last changed, for the first connection.
    public static func enrolment(_ data: AppData, replica: String) -> [WireValue] {
        let zone = EventClock.zone(data)
        var out: [WireValue] = []
        func put(_ key: String, _ f: [String: JSONValue], _ at: Date) {
            for (field, value) in f.sorted(by: { $0.key < $1.key }) where value != .null || field == "deleted" {
                out.append(WireValue(key: key, field: field, value: value, at: Stamp(ms: SharedSync.milliseconds(at), by: replica)))
            }
        }
        for e in data.events where isShared(e) { put(eventKey(e.id), fields(e, zone: zone), e.modifiedAt) }
        for t in data.timetables { put(scheduleKey(t.id), fields(t), t.modifiedAt) }
        return out
    }
}
