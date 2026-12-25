import Foundation

/// Two more things only the student's own devices tell each other.
///
///   ws:<id>       session: a planned or finished stretch of work ({start, end, title, notes, work, project, done, minutes, by}, null once deleted)
///   al:<device>   kinds: which reminders that device gives, so that another need not give them too. Told again daily; believed for three days.
///
/// `work` names schoolwork as Schoology does and a task by its id, because each device has ids of its own for assignments.
public enum DeviceSync {
    public static func isOurs(_ key: String) -> Bool { key.hasPrefix("ws:") || key.hasPrefix("al:") }
    static func key(_ s: WorkSession) -> String { "ws:" + s.id.uuidString.lowercased() }
    static func id(of key: String) -> UUID? { UUID(uuidString: String(key.dropFirst(3))) }
    private static func string(_ v: JSONValue?, most: Int) -> Bool { if v == nil { return true }; guard case .string(let s)? = v else { return false }; return s.utf8.count <= most }
    private static func number(_ v: JSONValue?) -> Double? { guard case .number(let n)? = v, n.isFinite, abs(n) < 4e12 else { return nil }; return n }
    public static func isValid(_ v: WireValue) -> Bool {
        if v.key.hasPrefix("al:") {
            guard v.field == "kinds", SharedSync.isReplica(String(v.key.dropFirst(3))), case .array(let a) = v.value, a.count <= 10 else { return false }
            return a.allSatisfy { if case .string(let s) = $0 { return PlannedNotification.Kind(rawValue: s) != nil }; return false }
        }
        guard v.key.hasPrefix("ws:"), id(of: v.key) != nil, v.field == "session" else { return false }
        if v.value == .null { return true }
        guard case .object(let o) = v.value, o.count <= 9, let a = number(o["start"]), let b = number(o["end"]), b >= a, b - a <= 7 * 86_400_000 else { return false }
        for k in ["done", "minutes"] where o[k] != nil { guard let n = number(o[k]), n >= 0 else { return false } }
        return string(o["title"], most: 4_000) && string(o["notes"], most: 20_000) && string(o["work"], most: 260) && string(o["project"], most: 40) && string(o["by"], most: 20)
    }

    // MARK: Work sessions

    private static func value(_ s: WorkSession, _ name: (WorkSession) -> String?) -> JSONValue {
        guard s.deletedAt == nil else { return .null }
        var o: [String: JSONValue] = ["start": CalendarSync.ms(s.start), "end": CalendarSync.ms(s.end)]
        if !s.title.isEmpty { o["title"] = .string(s.title) }; if !s.notes.isEmpty { o["notes"] = .string(s.notes) }
        if let w = name(s) { o["work"] = .string(w) }; if let p = s.projectID { o["project"] = .string(p.uuidString.lowercased()) }
        if let d = s.completedAt { o["done"] = CalendarSync.ms(d) }; if let m = s.actualMinutes { o["minutes"] = .number(Double(m)) }; if s.origin == .suggested { o["by"] = .string("suggested") }
        return .object(o)
    }
    private static func names(_ d: AppData) -> (WorkSession) -> String? {
        let keys = Dictionary(SharedSync.index(d).map { (d.assignments[$0.value].id, $0.key) }, uniquingKeysWith: { a, _ in a })
        return { s in s.assignmentID.flatMap { keys[$0] } ?? s.taskID.map(TaskSync.key) }
    }
    static func capture(before: AppData, after data: inout AppData, account: String, replica: String, now: Date, newest: inout Stamp?) {
        guard before.workSessions != data.workSessions else { return }
        let name = names(data), was = Dictionary(before.workSessions.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }), here = Set(data.workSessions.map(\.id)); var changed: [WireValue] = []
        for s in data.workSessions where was[s.id] != s {
            let v = value(s, name); if was[s.id] == nil, v == .null { continue }; if let w = was[s.id], value(w, name) == v { continue }
            changed.append(WireValue(key: key(s), field: "session", value: v, at: SharedSync.nextStamp(after: newest, by: replica, now: now))); newest = changed.last!.at }
        for s in before.workSessions where !here.contains(s.id) { changed.append(WireValue(key: key(s), field: "session", value: .null, at: SharedSync.nextStamp(after: newest, by: replica, now: now))); newest = changed.last!.at }
        SharedSync.merge(&data.sharedValues, changed.filter(isValid), account: account)
    }
    static func project(_ data: inout AppData, now: Date) {
        guard let account = data.syncLink?.account.scope else { return }
        let held = data.sharedValues.filter { $0.account == account && $0.key.hasPrefix("ws:") }; guard !held.isEmpty else { return }
        let index = SharedSync.index(data)
        for v in held.sorted(by: { $0.key < $1.key }) {
            guard let id = id(of: v.key) else { continue }; let i = data.workSessions.firstIndex { $0.id == id }
            guard case .object(let o) = v.value, let a = CalendarSync.date(ms: o["start"]), let b = CalendarSync.date(ms: o["end"]) else { if let i, data.workSessions[i].deletedAt == nil { data.workSessions[i].deletedAt = now }; continue }
            var s = i.map { data.workSessions[$0] } ?? { var n = WorkSession(start: a, end: b); n.createdAt = now; n.modifiedAt = now; return n }()
            func same(_ x: Date?, _ y: Date?) -> Date? { if let x, let y, abs(x.timeIntervalSince(y)) < 0.002 { return x }; return y }           // this device's own spelling of a moment stays
            func text(_ k: String) -> String { if case .string(let t)? = o[k] { return t }; return "" }
            s.id = id; s.deletedAt = nil; s.start = same(s.start, a)!; s.end = same(s.end, b)!; s.title = text("title"); s.notes = text("notes"); s.completedAt = same(s.completedAt, CalendarSync.date(ms: o["done"])); s.actualMinutes = number(o["minutes"]).map { Int($0) }
            s.origin = text("by") == "suggested" ? .suggested : .manual; s.projectID = UUID(uuidString: text("project"))
            let w = text("work"); s.taskID = TaskSync.isTask(w) ? TaskSync.id(of: w) : nil
            // Schoolwork this device has not read yet: found on a later exchange, and never forgotten when it was known here.
            if w.hasPrefix("sgy:") { if let n = index[w] { s.assignmentID = data.assignments[n].id } } else { s.assignmentID = w.isEmpty && s.assignmentID != nil && i != nil ? s.assignmentID : nil }
            if let i { if data.workSessions[i] != s { s.modifiedAt = now; data.workSessions[i] = s } } else { data.workSessions.append(s) }
        }
    }
    static func enrolment(_ d: AppData, replica: String) -> [WireValue] {
        let name = names(d); return d.workSessions.filter { $0.deletedAt == nil }.map { WireValue(key: key($0), field: "session", value: value($0, name), at: Stamp(ms: SharedSync.milliseconds($0.modifiedAt), by: replica)) }.filter(isValid)
    }
    static func offer(_ data: inout AppData, account: String, replica: String) {
        guard !data.workSessions.isEmpty else { return }; let known = Set(data.sharedValues.filter { $0.account == account }.map(\.key))
        SharedSync.merge(&data.sharedValues, enrolment(data, replica: replica).filter { !known.contains($0.key) }, account: account)
    }

    // MARK: Who reminds

    /// This device says which reminders it gives. Said again when it changes, or once a day so the others know it still does.
    public static func announce(_ kinds: Set<PlannedNotification.Kind>, in data: inout AppData, replica: String, now: Date) {
        guard let account = data.syncLink?.account.scope else { return }
        let key = "al:" + replica, new = JSONValue.array(kinds.map(\.rawValue).sorted().map { .string($0) }), old = data.sharedValues.first { $0.account == account && $0.key == key }
        if let old, old.value == new, kinds.isEmpty || SharedSync.milliseconds(now) - old.at.ms < 20 * 3_600_000 { return }
        if old == nil, kinds.isEmpty { return }
        SharedSync.merge(&data.sharedValues, [WireValue(key: key, field: "kinds", value: new, at: SharedSync.nextStamp(after: data.sharedValues.map(\.at).max(), by: replica, now: now))], account: account)
    }
    /// What an iPhone or iPad of the student's gives already.
    public static func given(byPhoneIn d: AppData, now: Date) -> Set<PlannedNotification.Kind> {
        guard let account = d.syncLink?.account.scope else { return [] }
        return Set(d.sharedValues.filter { $0.account == account && $0.key.hasPrefix("al:phone-") && SharedSync.milliseconds(now) - $0.at.ms < 3 * 86_400_000 }.flatMap { v -> [PlannedNotification.Kind] in
            guard case .array(let a) = v.value else { return [] }; return a.compactMap { if case .string(let s) = $0 { return PlannedNotification.Kind(rawValue: s) }; return nil } })
    }
}
