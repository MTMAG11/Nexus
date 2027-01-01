import Foundation

/// Projects and notes between your devices, as small stamped values like tasks: `pj:<id>` and `nt:<id>`, one value per field, the newer one kept.
/// Only between devices that run NexusCore; the extension knows neither, and `BridgeHost` never sends or takes them.
///
///   pj:  name details icon color deadline notes archived deleted, and one `m<id>` for each milestone ({title, due, done}, or null once it is gone)
///   nt:  title body project deleted
///
/// `from` goes with a long text (`body`, a project's `notes`): the last stamp by another device that the text was written on top of. It shows when two devices wrote
/// without knowing of each other. The newer text is kept like any value, and the other becomes a note of its own (`kept`), the same one on every device.
///
/// A milestone is a value of its own, so ticking one here and adding another there loses neither. A project that is deleted leaves its tasks and
/// notes, as it does on one device.
public enum ProjectSync {
    private static let projectFields: Set<String> = ["name", "details", "icon", "color", "deadline", "notes", "archived", "deleted"], noteFields: Set<String> = ["title", "body", "project", "deleted"]
    static let mostNote = 100_000
    public static func isOurs(_ key: String) -> Bool { key.hasPrefix("pj:") || key.hasPrefix("nt:") }
    static func id(of key: String) -> UUID? { UUID(uuidString: String(key.dropFirst(3))) }
    static func key(_ p: Project) -> String { "pj:" + p.id.uuidString.lowercased() }
    static func key(_ n: Note) -> String { "nt:" + n.id.uuidString.lowercased() }
    private static func milestone(_ field: String) -> UUID? { field.hasPrefix("m") ? UUID(uuidString: String(field.dropFirst())) : nil }

    public static func isValid(_ v: WireValue) -> Bool {
        guard isOurs(v.key), id(of: v.key) != nil else { return false }
        if v.key.hasPrefix("nt:") {
            switch (v.field, v.value) {
            case ("title", .string(let s)): return s.utf8.count <= 4_000
            case ("body", .string(let s)): return s.utf8.count <= mostNote
            case ("project", .string(let s)): return UUID(uuidString: s) != nil
            case ("project", .null), ("deleted", .bool): return true
            case (from, _): return stamp(v.value) != nil
            default: return false
            }
        }
        if v.field == from { return stamp(v.value) != nil }
        if milestone(v.field) != nil {
            if v.value == .null { return true }
            guard case .object(let o) = v.value, case .string(let t)? = o["title"], t.utf8.count <= 4_000, o.count <= 3 else { return false }
            if let d = o["due"] { guard case .string(let s) = d, LocalDate(s) != nil else { return false } }
            if let d = o["done"] { guard case .number(let n) = d, n.isFinite, abs(n) < 4e12 else { return false } }
            return true
        }
        switch (v.field, v.value) {
        case ("name", .string(let s)): return !s.isEmpty && s.utf8.count <= 4_000
        case ("details", .string(let s)): return s.utf8.count <= 20_000
        case ("notes", .string(let s)): return s.utf8.count <= mostNote
        case ("icon", .string(let s)): return s.range(of: "^[a-z0-9.]{1,60}$", options: .regularExpression) != nil
        case ("color", .string(let s)): return s.range(of: "^#[0-9A-Fa-f]{6}$", options: .regularExpression) != nil
        case ("deadline", .string(let s)): return LocalDate(s) != nil
        case ("deadline", .null), ("archived", .bool), ("deleted", .bool): return true
        default: return false
        }
    }

    static let from = "from"
    /// A task or note lost its project because the project was deleted, not because someone took it out. That is not said, so that it is found again when the project is put back.
    static func wentAway(_ was: JSONValue?, in data: AppData) -> Bool { guard case .string(let s)? = was, let id = UUID(uuidString: s) else { return false }; return !data.projects.contains { $0.id == id } }
    private static func long(_ key: String) -> String { key.hasPrefix("nt:") ? "body" : KeepSync.isNote(key) ? "text" : "notes" }
    static func stamp(_ v: JSONValue?) -> Stamp? {
        guard case .array(let a)? = v, a.count == 3, case .number(let ms) = a[0], case .number(let n) = a[1], case .string(let by) = a[2], ms >= 0, ms < 1e15, n >= 0, n < 1e9, SharedSync.isReplica(by) else { return nil }; return Stamp(ms: Int64(ms), n: Int(n), by: by)
    }
    /// Texts that what arrives would write over, or that arrive too late, although whoever wrote the other one had never seen them: as notes of their own. Asked before the merge.
    /// Each device that meets the two texts makes the very same note, with the stamps of the text it saves, so it is one note and deleting it once is enough.
    static func kept(_ data: AppData, from arriving: [WireValue], account: String) -> [WireValue] {
        let texts = arriving.filter { (isOurs($0.key) || TaskSync.isTask($0.key) || KeepSync.isNote($0.key)) && $0.field == long($0.key) }; guard !texts.isEmpty else { return [] }
        let held = Dictionary(data.sharedValues.filter { $0.account == account && (isOurs($0.key) || TaskSync.isTask($0.key) || KeepSync.isNote($0.key)) }.map { ($0.wire.slot, $0.wire) }, uniquingKeysWith: { a, _ in a }), came = Dictionary(arriving.map { ($0.slot, $0) }, uniquingKeysWith: { $0.at > $1.at ? $0 : $1 }); var out: [WireValue] = []
        /// The newer of what is here and what came, so that two devices give the note the same name.
        func newest(_ slot: String) -> JSONValue? { [held[slot], came[slot]].compactMap { $0 }.max { $0.at < $1.at }?.value }
        for new in texts {
            guard let old = held[new.slot], old.at.by != new.at.by, old.value != new.value else { continue }
            let (won, lost, its) = new.at > old.at ? (new, old, came["\(new.key)|\(from)"]) : (old, new, held["\(new.key)|\(from)"])
            guard let base = stamp(its?.value), lost.at > base, case .string(let text) = lost.value, case .string(let other) = won.value, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !other.contains(text.trimmingCharacters(in: .whitespacesAndNewlines)) else { continue }
            let isProject = new.key.hasPrefix("pj:"), field = isProject ? "name" : "title"; guard let source = KeepSync.isNote(new.key) ? UUID(uuidString: KeepSync.uuid(new.key)) : id(of: new.key) else { continue }
            let copy = "nt:" + TaskSync.nextID(source, "text|\(lost.at.ms)|\(lost.at.n)|\(lost.at.by)").uuidString.lowercased(); guard held["\(copy)|body"] == nil else { continue }
            var title = "Note"; if case .string(let t)? = newest("\(new.key)|\(field)"), !t.isEmpty { title = t } else if KeepSync.isNote(new.key), let t = KeepSync.title(new.key, in: data) { title = t }
            let project: JSONValue = isProject ? .string(source.uuidString.lowercased()) : newest("\(new.key)|project") ?? .null
            out += ([("title", .string(title + " (other version)")), ("body", .string(text)), ("project", project), ("deleted", .bool(false))] as [(String, JSONValue)]).map { WireValue(key: copy, field: $0.0, value: $0.1, at: lost.at) }.filter(isValid)
        }
        return out
    }

    private static func day(_ d: Date) -> JSONValue { .string(LocalDate(d, zone: SchoolTime.isDayAnchor(d) ? TimeZone(identifier: "UTC")! : Calendar.current.timeZone).description) }
    /// The same day keeps the spelling it has here, so nothing appears to have changed.
    private static func date(_ v: JSONValue?, was: Date?) -> Date? {
        guard case .string(let s)? = v, let d = LocalDate(s) else { return nil }
        if let was, day(was) == .string(d.description) { return was }; return DueDate.dateOnly(d)
    }
    static func fields(_ p: Project) -> [String: JSONValue] {
        var f: [String: JSONValue] = ["name": .string(p.name), "details": .string(p.details), "icon": .string(p.icon), "color": .string(p.colorHex), "deadline": p.deadline.map(day) ?? .null, "notes": .string(p.notes), "archived": .bool(p.archived), "deleted": .bool(false)]
        for m in p.milestones { var o: [String: JSONValue] = ["title": .string(m.title)]; if let d = m.dueDate { o["due"] = day(d) }; if let d = m.completedAt { o["done"] = CalendarSync.ms(d) }; f["m" + m.id.uuidString.lowercased()] = .object(o) }
        return f
    }
    static func fields(_ n: Note) -> [String: JSONValue] { ["title": .string(n.title), "body": .string(n.body), "project": n.projectID.map { .string($0.uuidString.lowercased()) } ?? .null, "deleted": .bool(false)] }

    private static func project(id: UUID, from v: [String: JSONValue], existing: Project?, now: Date) -> Project? {
        guard case .string(let name)? = v["name"] else { return nil }
        var p = existing ?? { var n = Project(name: name); n.createdAt = now; n.modifiedAt = now; return n }(); p.id = id; p.name = name
        if case .string(let s)? = v["details"] { p.details = s }
        if case .string(let s)? = v["icon"] { p.icon = s }
        if case .string(let s)? = v["color"] { p.colorHex = s }
        if case .string(let s)? = v["notes"] { p.notes = s }
        if case .bool(let b)? = v["archived"] { p.archived = b }
        if v["deadline"] != nil { p.deadline = date(v["deadline"], was: existing?.deadline) }
        for (f, value) in v.sorted(by: { $0.key < $1.key }) {
            guard let mid = milestone(f) else { continue }
            guard case .object(let o) = value, case .string(let title)? = o["title"] else { p.milestones.removeAll { $0.id == mid }; continue }
            let i = p.milestones.firstIndex { $0.id == mid }; var m = i.map { p.milestones[$0] } ?? Milestone(title: title); m.id = mid; m.title = title; m.dueDate = date(o["due"], was: m.dueDate); m.completedAt = CalendarSync.date(ms: o["done"])
            if let i { p.milestones[i] = m } else { p.milestones.append(m) }
        }
        return p
    }
    private static func registers(_ data: AppData, _ account: String) -> [SharedValue] { data.sharedValues.filter { $0.account == account && isOurs($0.key) } }

    public static func project(_ data: inout AppData, keys: Set<String>?, now: Date) {
        guard let account = data.syncLink?.account.scope else { return }
        var things: [String: [String: JSONValue]] = [:]
        for v in registers(data, account) where keys?.contains(v.key) != false { things[v.key, default: [:]][v.field] = v.value }
        for (key, v) in things.sorted(by: { $0.key < $1.key }).reversed() {                 // projects before the notes that name them
            guard let id = id(of: key) else { continue }
            let gone = v["deleted"] == .bool(true)
            if key.hasPrefix("pj:") {
                let i = data.projects.firstIndex { $0.id == id }
                if gone { if i != nil { data.projects.removeAll { $0.id == id }; for t in data.tasks.indices where data.tasks[t].projectID == id { data.tasks[t].projectID = nil }; for n in data.notes.indices where data.notes[n].projectID == id { data.notes[n].projectID = nil } }; continue }
                guard let next = project(id: id, from: v, existing: i.map { data.projects[$0] }, now: now) else { continue }
                if let i { if data.projects[i] != next { data.projects[i] = next; data.projects[i].modifiedAt = now } } else {
                    data.projects.append(next); let its = JSONValue.string(id.uuidString.lowercased())
                    for w in data.sharedValues where w.account == account && w.field == "project" && w.value == its {
                        if let n = data.tasks.firstIndex(where: { TaskSync.key($0.id) == w.key }), data.tasks[n].projectID == nil { data.tasks[n].projectID = id }
                        if let n = data.notes.firstIndex(where: { Self.key($0) == w.key }), data.notes[n].projectID == nil { data.notes[n].projectID = id }
                    }
                }
            } else {
                let i = data.notes.firstIndex { $0.id == id }
                if gone { data.notes.removeAll { $0.id == id }; continue }
                guard case .string(let title)? = v["title"] else { continue }
                var n = i.map { data.notes[$0] } ?? { var n = Note(title: title); n.createdAt = now; n.modifiedAt = now; return n }(); n.id = id; n.title = title
                if case .string(let s)? = v["body"] { n.body = s }
                if case .string(let s)? = v["project"] { let p = UUID(uuidString: s); n.projectID = data.projects.contains { $0.id == p } ? p : nil } else if v["project"] != nil { n.projectID = nil }
                if let i { if data.notes[i] != n { data.notes[i] = n; data.notes[i].modifiedAt = now } } else { data.notes.append(n) }
            }
        }
    }

    public static func capture(before: AppData, after data: inout AppData, account: String, replica: String, now: Date, newest: inout Stamp?) {
        guard before.projects != data.projects || before.notes != data.notes else { return }
        func all(_ d: AppData) -> [String: [String: JSONValue]] { Dictionary(d.projects.map { (key($0), fields($0)) } + d.notes.map { (key($0), fields($0)) }, uniquingKeysWith: { a, _ in a }) }
        let held = Dictionary(registers(data, account).map { ($0.wire.slot, $0.value) }, uniquingKeysWith: { a, _ in a }), was = all(before), new = all(data)
        let stamps = Dictionary(registers(data, account).map { ($0.wire.slot, $0.at) }, uniquingKeysWith: { a, _ in a })
        var changed: [WireValue] = []
        for k in Set(was.keys).union(new.keys).sorted() where was[k] != new[k] {
            var b = new[k] ?? ["deleted": .bool(true)]
            if new[k] != nil { for f in (was[k] ?? [:]).keys where b[f] == nil { b[f] = .null } }                         // a milestone that was taken away
            for (f, value) in b.sorted(by: { $0.key < $1.key }) {
                if let a = was[k], a[f] == value { continue }
                if was[k] == nil, value == .null { continue }
                if held["\(k)|\(f)"] == value { continue }
                if f == "project", value == .null, wentAway(was[k]?[f], in: data) { continue }
                let v = WireValue(key: k, field: f, value: value, at: SharedSync.nextStamp(after: newest, by: replica, now: now)); guard isValid(v) else { continue }       // too long to travel stays here
                newest = max(newest ?? v.at, v.at); changed.append(v)
                if f == long(k) {
                    let over = stamps["\(k)|\(f)"], base = over.flatMap { $0.by == replica ? nil : $0 } ?? stamp(held["\(k)|\(from)"]) ?? Stamp(ms: 0, by: replica)
                    let w = WireValue(key: k, field: from, value: .array([.number(Double(base.ms)), .number(Double(base.n)), .string(base.by)]), at: SharedSync.nextStamp(after: newest, by: replica, now: now)); newest = max(newest!, w.at); changed.append(w)
                }
            }
        }
        SharedSync.merge(&data.sharedValues, changed, account: account)
    }

    /// What was made before projects travelled, or before the devices met. What is known already keeps its stamps.
    static func offer(_ data: inout AppData, account: String, replica: String) {
        guard !data.projects.isEmpty || !data.notes.isEmpty else { return }
        let held = data.sharedValues.filter { $0.account == account }, known = Set(held.map(\.key)), slots = Set(held.map(\.wire.slot))
        let links = TaskSync.enrolment(data, replica: replica).filter { $0.field == "project" && known.contains($0.key) && !slots.contains($0.slot) }
        SharedSync.merge(&data.sharedValues, enrolment(data, replica: replica).filter { !known.contains($0.key) } + links, account: account)
    }

    public static func enrolment(_ data: AppData, replica: String) -> [WireValue] {
        func out(_ k: String, _ f: [String: JSONValue], _ at: Date) -> [WireValue] { f.sorted { $0.key < $1.key }.filter { $0.value != .null }.map { WireValue(key: k, field: $0.key, value: $0.value, at: Stamp(ms: SharedSync.milliseconds(at), by: replica)) }.filter(isValid) }
        return data.projects.flatMap { out(key($0), fields($0), $0.modifiedAt) } + data.notes.flatMap { out(key($0), fields($0), $0.modifiedAt) }
    }
}
