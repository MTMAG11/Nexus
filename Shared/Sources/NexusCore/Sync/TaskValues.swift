import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif

/// How your own tasks travel between your devices, as small stamped values like events do: key `tk:<id>`, one value per field, the newer one
/// kept. The extension knows title, due, course, done and deleted and carries the rest unread (src/core/tasksync.js); over the bridge from protocol 4.
///
///   title notes due end priority category rule minutes star course project done deleted
///
/// A day is written as a day ("2026-12-17") and a time as a moment, so a date never shifts with the zone. Tasks mirrored from Apple Reminders
/// are left out: Reminders already carries them. A link to an assignment stays on the device that made it.
public enum TaskSync {
    static let fieldNames: Set<String> = ["title", "notes", "due", "end", "priority", "category", "rule", "minutes", "star", "course", "project", "done", "deleted", ProjectSync.from]
    public static func isTask(_ key: String) -> Bool { key.hasPrefix("tk:") }
    public static func key(_ id: UUID) -> String { "tk:" + id.uuidString.lowercased() }
    static func id(of key: String) -> UUID? { UUID(uuidString: String(key.dropFirst(3))) }
    public static func isShared(_ t: TaskItem) -> Bool { t.source != .reminders }

    /// The next one of a repeating task has the same name on every device, so finishing it on two of them makes one next task, not two.
    public static func nextID(_ id: UUID) -> UUID { nextID(id, "next") }
    /// An id that follows from another one, the same on every device.
    static func nextID(_ id: UUID, _ what: String) -> UUID {
        let b = Array(SHA256.hash(data: Data("\(what)|\(id.uuidString.lowercased())".utf8)).prefix(16))
        return UUID(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], (b[6] & 0x0f) | 0x50, b[7], (b[8] & 0x3f) | 0x80, b[9], b[10], b[11], b[12], b[13], b[14], b[15]))
    }

    public static func isValid(_ v: WireValue) -> Bool {
        guard isTask(v.key), id(of: v.key) != nil, v.key.utf8.count <= 64, fieldNames.contains(v.field) else { return false }
        switch (v.field, v.value) {
        case ("title", .string(let s)): return !s.isEmpty && s.utf8.count <= 4_000
        case ("notes", .string(let s)): return s.utf8.count <= 20_000
        case ("category", .string(let s)): return s.utf8.count <= 400
        case (ProjectSync.from, _): return ProjectSync.stamp(v.value) != nil
        case ("course", .string(let s)): return s.count <= 20 && s.allSatisfy { $0.isASCII && $0.isNumber }
        case ("project", .string(let s)): return UUID(uuidString: s) != nil
        case ("due", .string(let s)), ("star", .string(let s)): return LocalDate(s) != nil
        case ("due", .number(let n)), ("end", .number(let n)), ("done", .number(let n)): return n.isFinite && abs(n) < 4e12
        case ("priority", .number(let n)): return Priority(rawValue: Int(max(-1, min(9, n)))) != nil
        case ("minutes", .number(let n)): return n >= 0 && n <= 10_000
        case ("rule", .object): return ((try? JSONEncoder().encode(v.value).count) ?? .max) <= 2_000
        case ("deleted", .bool): return true
        case ("due", .null), ("end", .null), ("minutes", .null), ("star", .null), ("course", .null), ("project", .null), ("done", .null), ("rule", .null): return true
        default: return false
        }
    }

    public static func fields(_ t: TaskItem, in data: AppData) -> [String: JSONValue] {
        let utc = TimeZone(identifier: "UTC")!
        func day(_ d: Date) -> JSONValue { .string(LocalDate(d, zone: SchoolTime.isDayAnchor(d) ? utc : Calendar.current.timeZone).description) }
        return ["title": .string(t.title), "notes": .string(t.notes), "category": .string(t.category), "priority": .number(Double(t.priority.rawValue)),
                "due": t.dueDate.map { t.hasTime ? CalendarSync.ms($0) : day($0) } ?? .null, "end": t.blockEnd.map(CalendarSync.ms) ?? .null,
                "minutes": t.estimatedMinutes.map { .number(Double($0)) } ?? .null, "star": t.priorityDay.map(day) ?? .null,
                "course": t.courseID.flatMap { id in data.courses.first { $0.id == id }?.schoologyIDs?.first }.map { .string($0) } ?? .null,
                "project": t.projectID.map { .string($0.uuidString.lowercased()) } ?? .null, "rule": t.recurrence.flatMap(CalendarSync.json) ?? .null, "done": t.completedAt.map(CalendarSync.ms) ?? .null, "deleted": .bool(t.deletedAt != nil)]
    }

    /// A task from its values, keeping what is only this device's from `existing`.
    static func task(id: UUID, from v: [String: JSONValue], existing: TaskItem?, in data: AppData, now: Date) -> TaskItem? {
        guard case .string(let title)? = v["title"] else { return nil }
        var t = existing ?? { var n = TaskItem(title: title); n.createdAt = now; n.modifiedAt = now; return n }()
        t.id = id; t.title = title
        if case .string(let s)? = v["notes"] { t.notes = s }
        if case .string(let s)? = v["category"] { t.category = s }
        if case .number(let n)? = v["priority"] { t.priority = Priority(rawValue: Int(n)) ?? .none }
        switch v["due"] {
        case .number?: t.dueDate = CalendarSync.date(ms: v["due"]); t.hasTime = true
        case .string(let s)?:
            // An older record of the same day keeps its own spelling, so nothing appears to have changed.
            if let d = LocalDate(s), !(existing?.hasTime == false && existing?.dueDate.map { DueDate.day($0, hasTime: false, calendar: .current) } == d) { t.dueDate = DueDate.dateOnly(d) }
            t.hasTime = false
        default: t.dueDate = nil; t.hasTime = false
        }
        t.blockEnd = CalendarSync.date(ms: v["end"])
        if case .number(let n)? = v["minutes"] { t.estimatedMinutes = Int(n) } else { t.estimatedMinutes = nil }
        if case .string(let s)? = v["star"], let d = LocalDate(s) {
            if existing?.priorityDay.map({ LocalDate($0, zone: Calendar.current.timeZone) }) != d { t.priorityDay = d.instant(minute: 12 * 60, in: Calendar.current.timeZone) }
        } else { t.priorityDay = nil }
        if case .string(let number)? = v["course"] { t.courseID = data.courses.first { $0.schoologyIDs?.contains(number) == true }?.id ?? t.courseID } else if v["course"] != nil { t.courseID = nil }
        // The project may arrive later, or have been deleted on the other side since: then the task has none.
        if case .string(let s)? = v["project"], let p = UUID(uuidString: s) { t.projectID = data.projects.contains { $0.id == p } ? p : existing?.projectID } else if v["project"] != nil { t.projectID = nil }
        t.recurrence = v["rule"].flatMap { $0 == .null ? nil : CalendarSync.decode(RecurrenceRule.self, $0) }
        t.completedAt = CalendarSync.date(ms: v["done"])
        if t.recurrence != nil { t.spawnedID = t.isCompleted ? nextID(id) : nil }
        if case .bool(true)? = v["deleted"] { t.deletedAt = t.deletedAt ?? now } else { t.deletedAt = nil }
        return t
    }

    /// A repeating task ticked in the extension, which does not know how it repeats: the next one is made here. Only then: what NexusCore ticks makes its own.
    /// True when one was made, which is a change of this device's and has to be stamped.
    static func continueRepeats(_ data: inout AppData, now: Date) -> Bool {
        guard let account = data.syncLink?.account.scope else { return false }
        let values = registers(data, account); var made = false
        for v in values.values where v.field == "done" && v.at.by.hasPrefix("ext-") && v.value != .null {
            guard let id = id(of: v.key), let i = data.tasks.firstIndex(where: { $0.id == id }), data.tasks[i].recurrence != nil, let at = data.tasks[i].completedAt, data.tasks[i].deletedAt == nil else { continue }
            let next = nextID(id); guard !data.tasks.contains(where: { $0.id == next }), values["\(key(next))|title"] == nil else { continue }
            data.tasks[i].completedAt = nil; data.tasks[i].spawnedID = nil; TaskActions.setCompleted(true, task: id, in: &data, now: now); data.tasks[i].completedAt = at; made = true
        }
        return made
    }

    private static func registers(_ data: AppData, _ account: String) -> [String: SharedValue] {
        Dictionary(data.sharedValues.filter { $0.account == account && isTask($0.key) }.map { ($0.wire.slot, $0) }, uniquingKeysWith: { a, _ in a })
    }

    public static func project(_ data: inout AppData, keys: Set<String>?, now: Date) {
        guard let account = data.syncLink?.account.scope else { return }
        var things: [String: [String: JSONValue]] = [:]
        for v in registers(data, account).values where keys?.contains(v.key) != false { things[v.key, default: [:]][v.field] = v.value }
        for (key, v) in things.sorted(by: { $0.key < $1.key }) {
            guard let id = id(of: key) else { continue }
            let i = data.tasks.firstIndex { $0.id == id }
            if let i, !isShared(data.tasks[i]) { continue }
            if i == nil, v["deleted"] == .bool(true) { continue }
            guard let next = task(id: id, from: v, existing: i.map { data.tasks[$0] }, in: data, now: now) else { continue }
            if let i { if data.tasks[i] != next { data.tasks[i] = next; data.tasks[i].modifiedAt = now } } else { data.tasks.append(next) }
        }
    }

    public static func capture(before: AppData, after data: inout AppData, account: String, replica: String, now: Date, newest: inout Stamp?) {
        guard before.tasks != data.tasks else { return }
        let values = registers(data, account)
        let was = Dictionary(before.tasks.filter(isShared).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let new = Dictionary(data.tasks.filter(isShared).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var changed: [WireValue] = []
        for id in Set(was.keys).union(new.keys).sorted(by: { $0.uuidString < $1.uuidString }) where was[id] != new[id] {
            let a = was[id].map { fields($0, in: before) }
            var b = new[id].map { fields($0, in: data) } ?? a ?? [:]
            if new[id] == nil { b["deleted"] = .bool(true) }
            for f in b.keys.sorted() {
                let value = b[f]!
                if let a, a[f] == value { continue }
                if a == nil, value == .null { continue }
                if values["\(key(id))|\(f)"]?.value == value { continue }
                if f == "project", value == .null, ProjectSync.wentAway(a?[f], in: data) { continue }
                let at = SharedSync.nextStamp(after: newest, by: replica, now: now)
                newest = max(newest ?? at, at)
                changed.append(WireValue(key: key(id), field: f, value: value, at: at))
                // Which text this one was written over, so that one written on another device meanwhile is not lost (ProjectSync.kept).
                if f == "notes", a != nil || value != .string("") {
                    let base = values["\(key(id))|notes"].flatMap { $0.at.by == replica ? nil : $0.at } ?? ProjectSync.stamp(values["\(key(id))|\(ProjectSync.from)"]?.value) ?? Stamp(ms: 0, by: replica)
                    let over = WireValue(key: key(id), field: ProjectSync.from, value: .array([.number(Double(base.ms)), .number(Double(base.n)), .string(base.by)]), at: SharedSync.nextStamp(after: newest, by: replica, now: now))
                    newest = max(newest!, over.at); changed.append(over)
                }
            }
        }
        SharedSync.merge(&data.sharedValues, changed, account: account)
    }

    public static func enrolment(_ data: AppData, replica: String) -> [WireValue] {
        data.tasks.filter(isShared).flatMap { t in
            fields(t, in: data).sorted { $0.key < $1.key }.filter { $0.value != .null }.map {
                WireValue(key: key(t.id), field: $0.key, value: $0.value, at: Stamp(ms: SharedSync.milliseconds(t.modifiedAt), by: replica))
            }
        }
    }
}
