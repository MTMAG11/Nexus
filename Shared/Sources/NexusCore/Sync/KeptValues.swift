import Foundation

/// The smaller things a student makes for themselves, between all of their devices and the extension (sync protocol 5), as the same stamped values as everything else:
///
///     me:note/<a|c|d>/<number>   text      their own note on an assignment, a course or a discussion, and `from` as with every long text (ProjectValues.swift)
///     me:mark/<32 hex>           mark      a bookmark, or null once it is gone; the name follows from what it points at, so the same page is one bookmark everywhere
///     me:gpa/<course number>     setup     level, credits and whether it counts, or null. Never a grade.
///     me:prefs                   …         how they work: when they have time, how a course is laid out, estimates, done when handed in
///
/// What one product does not show it still keeps and passes on. The extension's copy of this is src/core/keepsync.js; Contracts/keep-vectors.json holds both to it.
public enum KeepSync {
    public static func isOurs(_ key: String) -> Bool { key.hasPrefix("me:") }
    static let prefs = "me:prefs", from = ProjectSync.from
    /// A short name for a long address, the same in both languages. It hides nothing and need not: the files are sealed.
    public static func name(_ s: String) -> String {
        (0..<4).map { k in var h = UInt32(0x811c9dc5) ^ (UInt32(k) &* 0x9e3779b1); for b in s.utf8 { h = (h ^ UInt32(b)) &* 0x01000193; h ^= h >> 15 }; h = (h ^ (h >> 16)) &* 0x85ebca6b; h ^= h >> 13; return String(format: "%08x", h) }.joined()
    }
    static func uuid(_ s: String) -> String { let h = Array(name(s)); return "\(String(h[0..<8]))-\(String(h[8..<12]))-\(String(h[12..<16]))-\(String(h[16..<20]))-\(String(h[20..<32]))" }
    /// What a note is about, for the copy of a text that two devices wrote at once.
    static func title(_ key: String, in d: AppData) -> String? {
        let p = key.split(separator: "/"), host = d.syncLink?.account.host ?? ""; if p[1] == "c" { return d.courses.first { $0.schoologyIDs?.contains(String(p[2])) == true }?.name }; return SharedSync.index(d)["sgy:\(host)/\(p[1])/\(p[2])"].map { d.assignments[$0].title }
    }
    static func isNote(_ key: String) -> Bool { key.range(of: "^me:note/[acd]/[0-9]{1,20}$", options: .regularExpression) != nil }

    public static func isValid(_ v: WireValue) -> Bool {
        guard (try? JSONEncoder().encode(v.value).count) ?? .max <= SharedSync.valueBytes else { return false }
        if isNote(v.key) { if v.field == from { return ProjectSync.stamp(v.value) != nil }; if v.field == "text", case .string = v.value { return true }; return false }
        if v.key.range(of: "^me:mark/[0-9a-f]{32}$", options: .regularExpression) != nil {
            guard v.field == "mark" else { return false }; if v.value == .null { return true }
            guard case .object(let o) = v.value, case .string(let u)? = o["url"], u.utf8.count <= 2_000, !u.isEmpty || text(o["folder"]) != nil, case .string? = o["title"] else { return false }; return true
        }
        if v.key.range(of: "^me:gpa/[0-9]{1,20}$", options: .regularExpression) != nil { guard v.field == "setup" else { return false }; if case .object = v.value { return true }; return v.value == .null }
        return v.key == prefs && v.field.range(of: "^[a-zA-Z]{1,40}$", options: .regularExpression) != nil
    }

    // MARK: What is here, as values

    private static func json(_ v: some Encodable) -> JSONValue? { (try? JSONEncoder().encode(v)).flatMap { try? JSONDecoder().decode(JSONValue.self, from: $0) } }
    private static func read<T: Decodable>(_ v: JSONValue?) -> T? { v.flatMap { try? JSONEncoder().encode($0) }.flatMap { try? JSONDecoder().decode(T.self, from: $0) } }
    private static func text(_ v: JSONValue?) -> String? { if case .string(let s)? = v { return s }; return nil }
    private static func wire(_ b: Bookmark) -> JSONValue {
        var o: [String: JSONValue] = ["title": .string(b.title), "url": .string(b.url), "kind": .string(b.kind), "course": .string(b.school), "path": .array(b.path.map { .string($0) }), "at": .number(Double(SharedSync.milliseconds(b.addedAt)))]
        o["folder"] = b.folder.map { .string($0) }; o["color"] = b.color.map { .string($0) }; return .object(o)
    }
    private static func setup(_ g: GPACourse?) -> JSONValue {
        guard let g else { return .null }; var o: [String: JSONValue] = [:]; o["level"] = g.level.map { .string($0) }; o["credits"] = g.credits.map { .number($0) }; if g.leftOut == true { o["out"] = .bool(true) }; return o.isEmpty ? .null : .object(o)
    }
    /// Every thing of this kind the data has room for, set or not. What has no record here is missing from it, which is not the same as empty.
    static func facts(_ d: AppData) -> [String: JSONValue] {
        var f: [String: JSONValue] = [:]
        for (key, i) in SharedSync.index(d) { if let n = noteKey(key) { f["\(n)|text"] = .string(d.assignments[i].notes) } }
        for b in d.preferences.bookmarks ?? [] { f["me:mark/\(name(b.id))|mark"] = wire(b) }
        for c in d.courses { if let n = c.sections.first { f["me:gpa/\(n)|setup"] = setup(d.preferences.gpa?[c.id.uuidString]) } }
        let p = d.preferences
        f["\(prefs)|availability"] = p.availability.flatMap { json($0) } ?? .null; f["\(prefs)|sections"] = p.courseSections.flatMap { json($0) } ?? .null
        f["\(prefs)|estimates"] = p.showEstimates.map { .bool($0) } ?? .null; f["\(prefs)|handedIn"] = p.completeWhenSubmitted.map { .bool($0) } ?? .null
        return f
    }
    /// `sgy:school/a/123` is `me:note/a/123`.
    private static func noteKey(_ key: String) -> String? { let p = key.split(separator: "/"); guard p.count == 3, p[1] == "a" || p[1] == "d" else { return nil }; return "me:note/\(p[1])/\(p[2])" }
    private static func split(_ slot: String) -> (key: String, field: String) { let i = slot.lastIndex(of: "|")!; return (String(slot[..<i]), String(slot[slot.index(after: i)...])) }

    // MARK: Out and in

    public static func capture(before: AppData, after data: inout AppData, account: String, replica: String, now: Date, newest: inout Stamp?) {
        let looked = before.assignments != data.assignments || before.courses != data.courses || before.preferences != data.preferences; guard looked else { return }
        let was = facts(before), new = facts(data); guard was != new else { return }
        let held = Dictionary(data.sharedValues.filter { $0.account == account && isOurs($0.key) }.map { ($0.wire.slot, $0) }, uniquingKeysWith: { a, _ in a }); var changed: [WireValue] = [], late = Set<String>()
        for slot in Set(was.keys).union(new.keys).sorted() where was[slot] != new[slot] {
            let (key, field) = split(slot), isMark = key.hasPrefix("me:mark/")
            // An assignment or course that went or came says nothing about its note or setup; what is known of it is put back on it.
            if was[slot] == nil, held[slot] != nil, !isMark { late.insert(key); continue }
            if new[slot] == nil, !isMark { continue }
            let value = new[slot] ?? .null; if held[slot]?.value == value || held[slot] == nil && (value == .null || value == .string("")) { continue }
            let v = WireValue(key: key, field: field, value: value, at: SharedSync.nextStamp(after: newest, by: replica, now: now)); guard isValid(v) else { continue }          // too long to travel stays here
            newest = max(newest ?? v.at, v.at); changed.append(v)
            if field == "text" {
                let over = held[slot]?.at, base = over.flatMap { $0.by == replica ? nil : $0 } ?? ProjectSync.stamp(held["\(key)|\(from)"]?.value) ?? Stamp(ms: 0, by: replica)
                let w = WireValue(key: key, field: from, value: .array([.number(Double(base.ms)), .number(Double(base.n)), .string(base.by)]), at: SharedSync.nextStamp(after: newest, by: replica, now: now)); newest = max(newest!, w.at); changed.append(w)
            }
        }
        SharedSync.merge(&data.sharedValues, changed, account: account); if !late.isEmpty { project(&data, keys: late, now: now) }
    }
    /// What was here before these travelled. Dated as old as can be told, so that a choice made anywhere since counts more.
    public static func enrolment(_ data: AppData, replica: String) -> [WireValue] {
        var at: [String: Date] = [:]; for b in data.preferences.bookmarks ?? [] { at["me:mark/\(name(b.id))|mark"] = b.addedAt }; for (k, i) in SharedSync.index(data) { if let n = noteKey(k) { at["\(n)|text"] = data.assignments[i].createdAt } }
        return facts(data).sorted { $0.key < $1.key }.filter { $0.value != .null && $0.value != .string("") }.map { s, v in let (k, f) = split(s); return WireValue(key: k, field: f, value: v, at: Stamp(ms: at[s].map { max(0, SharedSync.milliseconds($0)) } ?? 1, by: replica)) }.filter(isValid)
    }
    public static func project(_ data: inout AppData, keys: Set<String>?, now: Date) {
        guard let account = data.syncLink?.account else { return }; let values = data.sharedValues.filter { $0.account == account.scope && isOurs($0.key) && keys?.contains($0.key) != false }; guard !values.isEmpty else { return }
        let index = SharedSync.index(data), here = facts(data)
        for v in values where v.field != from && here[v.wire.slot] != v.value {
            if isNote(v.key) {
                if let s = text(v.value), let i = index["sgy:\(account.host)/\(v.key.dropFirst(8))"] { data.assignments[i].notes = s }
            } else if v.key.hasPrefix("me:mark/") {
                let id = String(v.key.dropFirst(8)); var all = data.preferences.bookmarks ?? [], i = all.firstIndex { name($0.id) == id }
                if case .object(let o) = v.value, let url = text(o["url"]), let title = text(o["title"]) {
                    let school = text(o["course"]) ?? "", folder = text(o["folder"]); guard folder != nil || TextNormalize.webURL(url) != nil, name(Bookmark.id(url, folder: folder, school: school)) == id else { continue }
                    var path: [String] = []; if case .array(let p)? = o["path"] { path = p.compactMap(text) }; let added = CalendarSync.date(ms: o["at"]) ?? now
                    let b = Bookmark(id: Bookmark.id(url, folder: folder, school: school), title: title, url: url, kind: text(o["kind"]) ?? "link", courseID: data.courses.first { $0.schoologyIDs?.contains(school) == true }?.id, school: school, folder: folder, color: text(o["color"]), path: path, addedAt: added)
                    if let n = i { all[n] = b } else if all.count < Bookmark.limit { i = all.firstIndex { $0.addedAt < added } ?? all.count; all.insert(b, at: i!) }
                } else if let i { all.remove(at: i) }
                data.preferences.bookmarks = all.isEmpty ? nil : all
            } else if v.key.hasPrefix("me:gpa/") {
                let n = String(v.key.dropFirst(7)); guard let c = data.courses.first(where: { $0.sections.first == n }) else { continue }; var all = data.preferences.gpa ?? [:], g = GPACourse()
                if case .object(let o) = v.value { g.level = text(o["level"]); if case .number(let x)? = o["credits"], x >= 0, x <= 20 { g.credits = x }; if o["out"] == .bool(true) { g.leftOut = true } }
                all[c.id.uuidString] = g == GPACourse() ? nil : g; data.preferences.gpa = all.isEmpty ? nil : all
            } else if v.key == prefs {
                switch v.field {
                case "availability": if v.value == .null { data.preferences.availability = nil } else if let a: WeeklyAvailability = read(v.value) { data.preferences.availability = a }
                case "sections": if v.value == .null { data.preferences.courseSections = nil } else if let s: CourseSections = read(v.value) { data.preferences.courseSections = s }
                case "estimates": if case .bool(let b) = v.value { data.preferences.showEstimates = b } else { data.preferences.showEstimates = nil }
                case "handedIn": if case .bool(let b) = v.value { data.preferences.completeWhenSubmitted = b } else { data.preferences.completeWhenSubmitted = nil }
                default: break
                }
            }
        }
    }
}
