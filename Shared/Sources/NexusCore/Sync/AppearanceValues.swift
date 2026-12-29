import Foundation

// How a course's own look and the student's appearance travel between Nexus Desk and the extension (sync protocol 3).
// The extension's copy is NexusExtension/src/core/looksync.js; Contracts/look-sync-vectors.json is run by both.
// See docs/sync.md ("Looks and presets").
//
//   course  key crs:<school>/<course number>  color nickname icon pinned hidden order cover coverStyle coverHeight
//   look    key app:look                      theme accent density fontScale starred zone, and tweaks:<theme id>
//   preset  key pre:<theme id>                name theme deleted
//
// Unset things are null, so clearing a nickname or a cover is a value like any other. A preset is never hard-deleted.
// A newly created course is not a decision: only fields that change on a course that already existed are stamped.

public enum LookSync {
    public enum Kind { case course, look, preset }
    public static let lookKey = "app:look"
    static let courseFields = ["color", "nickname", "icon", "pinned", "hidden", "order", "cover", "coverStyle", "coverHeight", "coverArt"]

    /// What a device can keep to itself: the theme with everything done to it, or the courses' pictures. What the others chose is still kept
    /// while apart, only not shown, so taking it again later needs nothing sent.
    public enum Part: CaseIterable, Sendable { case theme, art }
    static func part(_ key: String, _ field: String) -> Part? {
        switch kind(of: key) {
        case .course?: return ["cover", "coverStyle", "coverHeight", "coverArt"].contains(field) ? .art : nil
        case .look?: return ["theme", "accent", "density", "fontScale", "backgroundArt"].contains(field) || field.hasPrefix("tweaks:") ? .theme : nil
        default: return nil
        }
    }

    public static func kind(of key: String) -> Kind? {
        key.hasPrefix("crs:") ? .course : key == lookKey ? .look : key.hasPrefix("pre:") ? .preset : nil
    }
    public static func courseKey(host: String, number: String) -> String? {
        number.range(of: "^[0-9]{4,20}$", options: .regularExpression) != nil ? "crs:\(host.lowercased())/\(number)" : nil
    }
    static func courseNumber(of key: String, host: String) -> String? {
        let prefix = "crs:\(host.lowercased())/"
        guard key.hasPrefix(prefix) else { return nil }
        let n = String(key.dropFirst(prefix.count))
        return n.range(of: "^[0-9]{4,20}$", options: .regularExpression) != nil ? n : nil
    }
    public static func presetKey(_ id: String) -> String? {
        id.range(of: "^[a-zA-Z0-9_-]{1,40}$", options: .regularExpression) != nil ? "pre:" + id : nil
    }

    private static func isHex(_ s: String) -> Bool { s.range(of: "^#[0-9a-fA-F]{6}$", options: .regularExpression) != nil }
    private static func bytes(_ v: JSONValue) -> Int { (try? JSONEncoder().encode(v).count) ?? .max }

    /// Whether a value from outside is safe to take (shape and size; the stamp and the account are checked by the caller).
    public static func isValid(_ w: WireValue, host: String) -> Bool {
        guard let k = kind(of: w.key), w.key.utf8.count <= 80,
              w.field.range(of: "^[a-zA-Z][a-zA-Z0-9:._ -]{0,63}$", options: .regularExpression) != nil else { return false }
        let v = w.value
        func string(_ n: Int, orNull: Bool = true) -> Bool {
            switch v { case .null: return orNull; case .string(let s): return s.count <= n; default: return false }
        }
        switch k {
        case .course:
            guard courseNumber(of: w.key, host: host) != nil else { return false }
            switch w.field {
            case "color": if case .string(let s) = v { return isHex(s) }; return v == .null
            case "nickname": return string(60)
            case "icon": return string(8)
            case "pinned", "hidden": if case .bool = v { return true }; return false
            case "order": if case .number(let n) = v { return n == n.rounded() && (0...99_999).contains(n) }; return v == .null
            case "cover":
                if case .string(let s) = v {
                    return s.count <= 2000 && (s.range(of: "^asset:[a-f0-9]{24}$", options: .regularExpression) != nil
                        || s.range(of: "^lib:[a-z0-9-]{1,60}$", options: .regularExpression) != nil || s.hasPrefix("https://"))
                }
                return v == .null
            case "coverStyle": if case .object = v { return bytes(v) <= 400 }; return v == .null
            case "coverHeight": if case .number(let n) = v { return (60...320).contains(n) }; return v == .null
            case "coverArt": if case .string(let s) = v { return s.range(of: "^asset:[a-f0-9]{24}$", options: .regularExpression) != nil }; return v == .null
            default: return false
            }
        case .look:
            switch w.field {
            case "theme": if case .string(let s) = v { return s.range(of: "^[a-zA-Z0-9_-]{1,40}$", options: .regularExpression) != nil }; return v == .null
            case "accent": if case .string(let s) = v { return isHex(s) }; return v == .null
            case "density": if case .string(let s) = v { return ["compact", "comfortable", "spacious"].contains(s) }; return v == .null
            case "fontScale": if case .number(let n) = v { return (0.8...1.5).contains(n) }; return v == .null
            case "starred":
                if case .array(let a) = v { return a.count <= 200 && a.allSatisfy { if case .string(let s) = $0 { return s.range(of: "^(theme:)?[a-zA-Z0-9_-]{1,60}$", options: .regularExpression) != nil }; return false } }
                return v == .null
            // The school's time zone, when somebody chose one. Null (work it out) is each product's own business and clears nothing elsewhere.
            case "zone": if case .string(let s) = v { return s.count <= 64 && s.range(of: "^[A-Za-z_]+(/[A-Za-z0-9_+-]+){1,2}$", options: .regularExpression) != nil }; return v == .null
            case "backgroundArt": if case .string(let s) = v { return s.range(of: "^asset:[a-f0-9]{24}$", options: .regularExpression) != nil }; return v == .null
            default:
                guard w.field.range(of: "^tweaks:[a-zA-Z0-9_-]{1,40}$", options: .regularExpression) != nil else { return false }
                if case .object = v { return bytes(v) <= 8_000 }; return v == .null
            }
        case .preset:
            guard presetKey(String(w.key.dropFirst(4))) != nil else { return false }
            switch w.field {
            case "name": if case .string(let s) = v { return !s.isEmpty && s.count <= 60 }; return false
            case "deleted": if case .bool = v { return true }; return false
            case "theme": if case .object = v { return bytes(v) <= 20_000 }; return false
            default: return false
            }
        }
    }

    // MARK: Entity <-> fields

    /// A course's own look as fields. Unset things are null. Only pictures that can be named on the wire are sent.
    public static func fields(_ c: Course) -> [String: JSONValue] {
        func text(_ s: String?) -> JSONValue { s.flatMap { $0.isEmpty ? nil : $0 }.map { .string($0) } ?? .null }
        var f: [String: JSONValue] = [:]
        f["color"] = isHex(c.colorHex) ? .string(c.colorHex.lowercased()) : .null
        f["nickname"] = text(c.nickname); f["icon"] = text(c.icon)
        f["pinned"] = .bool(c.pinned == true); f["hidden"] = .bool(c.hidden == true)
        f["order"] = c.order.map { .number(Double($0)) } ?? .null
        let cover = c.cover.flatMap { isValidCover($0) ? $0 : nil }
        f["cover"] = text(cover)
        f["coverStyle"] = cover != nil ? (c.coverStyle ?? .null) : .null
        f["coverHeight"] = c.coverHeight.map { .number($0) } ?? .null
        f["coverArt"] = text(cover != nil && c.cover?.hasPrefix("asset:") == false ? c.coverArt : nil)
        return f
    }
    static func isValidCover(_ s: String) -> Bool {
        s.range(of: "^asset:[a-f0-9]{24}$", options: .regularExpression) != nil || s.range(of: "^lib:[a-z0-9-]{1,60}$", options: .regularExpression) != nil
            || (s.hasPrefix("https://") && s.count <= 2000)
    }
    /// Writes the fields that have arrived into one course; the rest of it is left as it is.
    public static func apply(_ v: [String: JSONValue], to c: inout Course) {
        if case .string(let s)? = v["color"] { c.colorHex = s.uppercased() }
        if let x = v["nickname"] { if case .string(let s) = x { c.nickname = s } else { c.nickname = nil } }
        if let x = v["icon"] { if case .string(let s) = x { c.icon = s } else { c.icon = nil } }
        if case .bool(let b)? = v["pinned"] { c.pinned = b ? true : nil }
        if case .bool(let b)? = v["hidden"] { c.hidden = b ? true : nil }
        if let x = v["order"] { if case .number(let n) = x { c.order = Int(n) } else { c.order = nil } }
        if let x = v["cover"] { if case .string(let s) = x { c.cover = s } else { c.cover = nil } }
        if let x = v["coverStyle"] { if case .object = x { c.coverStyle = x } else if x == .null { c.coverStyle = nil } }
        if let x = v["coverHeight"] { if case .number(let n) = x { c.coverHeight = n } else { c.coverHeight = nil } }
        if let x = v["coverArt"] { if case .string(let s) = x { c.coverArt = s } else { c.coverArt = nil } }
    }

    public static func fields(_ l: LookState?) -> [String: JSONValue] {
        guard let l else { return [:] }
        var f: [String: JSONValue] = [:]
        f["theme"] = l.theme.map { .string($0) } ?? .null
        f["accent"] = l.accent.map { .string($0.lowercased()) } ?? .null
        f["density"] = l.density.map { .string($0) } ?? .null
        f["fontScale"] = l.fontScale.map { .number($0) } ?? .null
        f["starred"] = l.starred.flatMap { $0.isEmpty ? nil : .array($0.prefix(200).map { .string($0) }) } ?? .null
        for (id, t) in l.tweaks { f["tweaks:" + id] = t }
        return f
    }
    static func apply(_ v: [String: JSONValue], to l: inout LookState) {
        if let x = v["theme"] { if case .string(let s) = x { l.theme = s } else { l.theme = nil } }
        if let x = v["accent"] { if case .string(let s) = x { l.accent = s } else { l.accent = nil } }
        if let x = v["density"] { if case .string(let s) = x { l.density = s } else { l.density = nil } }
        if let x = v["fontScale"] { if case .number(let n) = x { l.fontScale = n } else { l.fontScale = nil } }
        if let x = v["backgroundArt"] { if case .string(let s) = x { l.backgroundArt = s } else { l.backgroundArt = nil } }
        if let x = v["starred"] { if case .array(let a) = x { l.starred = a.compactMap { if case .string(let s) = $0 { return s }; return nil } } else { l.starred = nil } }
        for (f, x) in v where f.hasPrefix("tweaks:") {
            let id = String(f.dropFirst(7))
            if case .object = x { l.tweaks[id] = x } else { l.tweaks[id] = nil }
        }
    }
    public static func fields(_ p: ThemePreset) -> [String: JSONValue] {
        ["name": .string(p.name), "theme": p.theme, "deleted": .bool(p.deletedAt != nil)]
    }

    // MARK: Values in Desk's data

    static func registers(_ data: AppData, _ account: String) -> [String: SharedValue] {
        Dictionary(data.sharedValues.filter { $0.account == account && kind(of: $0.key) != nil }.map { ($0.wire.slot, $0) }, uniquingKeysWith: { a, _ in a })
    }
    private static func number(of c: Course) -> String? {
        c.schoologyIDs?.first { $0.range(of: "^[0-9]{4,20}$", options: .regularExpression) != nil }
    }

    /// Makes courses, the active look and presets agree with the stored values of the linked account.
    public static func project(_ data: inout AppData, now: Date = Date()) {
        guard let link = data.syncLink else { return }
        var things: [String: [String: JSONValue]] = [:]
        for v in registers(data, link.account.scope).values where !data.preferences.isApart(part(v.key, v.field)) { things[v.key, default: [:]][v.field] = v.value }
        for (key, v) in things.sorted(by: { $0.key < $1.key }) {
            switch kind(of: key) {
            case .course?:
                guard let n = courseNumber(of: key, host: link.account.host),
                      let i = data.courses.firstIndex(where: { $0.schoologyIDs?.contains(n) == true }) else { continue }
                var c = data.courses[i]; apply(v, to: &c)
                if c != data.courses[i] { c.modifiedAt = now; data.courses[i] = c }
            case .look?:
                var l = data.preferences.look ?? LookState(); apply(v, to: &l)
                if l != data.preferences.look { data.preferences.look = l }
                if case .string(let z)? = v["zone"], let at = registers(data, link.account.scope)["\(lookKey)|zone"]?.at { SchoolTime.adopt(.init(id: z, at: Double(at.ms)), in: &data, now: now) }
            case .preset?:
                let id = String(key.dropFirst(4))
                let gone: Bool = { if case .bool(true)? = v["deleted"] { return true }; return false }()
                let i = data.presets.firstIndex { $0.presetID == id }
                guard case .string(let name)? = v["name"], case .object? = v["theme"], let theme = v["theme"] else {
                    if gone, let i, data.presets[i].deletedAt == nil { data.presets[i].deletedAt = now; data.presets[i].modifiedAt = now }
                    continue
                }
                if let i {
                    var p = data.presets[i]; p.name = name; p.theme = theme; p.deletedAt = gone ? (p.deletedAt ?? now) : nil
                    if p != data.presets[i] { p.modifiedAt = now; data.presets[i] = p }
                } else if !gone, data.presets.filter({ $0.deletedAt == nil }).count < ThemeTokens.presetLimit {
                    // A preset deleted before it ever arrived needs no record here: the deletion is kept as a value and wins over
                    // anything older. Live presets are limited to `ThemeTokens.presetLimit`, the same as the extension's; one that
                    // does not fit waits as a value (see `presetsWaiting`) and appears when there is room.
                    data.presets.append(ThemePreset(presetID: id, name: name, theme: theme))
                    data.presets[data.presets.count - 1].modifiedAt = now
                }
            case nil: break
            }
        }
    }

    /// How many saved themes have arrived from the extension and cannot be shown because Desk already holds the most it keeps.
    public static func presetsWaiting(_ data: AppData) -> Int {
        guard let link = data.syncLink else { return 0 }
        var live: [String: Bool] = [:]
        for v in registers(data, link.account.scope).values where kind(of: v.key) == .preset {
            let id = String(v.key.dropFirst(4)); if live[id] == nil { live[id] = true }
            if v.field == "deleted", case .bool(true) = v.value { live[id] = false }
        }
        let held = Set(data.presets.map(\.presetID))
        return live.filter { $0.value && !held.contains($0.key) }.count
    }

    /// A deleted saved theme is a value (`pre:<id>` field `deleted` = true) and needs no record of its own: with the deletion stamped
    /// the record is removed, so creating and deleting themes never piles records up. A later live value for the same id still wins
    /// by its stamp and creates a new record then; an older one never does. Without a link nothing is shared, so nothing is kept.
    public static func pruneDeletionRecords(_ data: inout AppData) {
        guard data.presets.contains(where: { $0.deletedAt != nil }) else { return }
        guard let link = data.syncLink else { data.presets.removeAll { $0.deletedAt != nil }; return }
        let gone = Set(registers(data, link.account.scope).values.compactMap { v -> String? in
            guard kind(of: v.key) == .preset, v.field == "deleted", case .bool(true) = v.value else { return nil }
            return String(v.key.dropFirst(4))
        })
        data.presets.removeAll { $0.deletedAt != nil && gone.contains($0.presetID) }
    }

    /// A school time zone somebody chose is told to the other side, with the time it was chosen. A guess, or what Schoology's times showed, is not a choice.
    /// Undoing a choice is one too, or the undone one would come straight back.
    static func shareZone(before: Preferences, _ data: inout AppData, account: String, replica: String, now: Date, newest: inout Stamp?) {
        let p = data.preferences, had = data.sharedValues.first { $0.account == account && $0.key == lookKey && $0.field == "zone" }
        func put(_ v: JSONValue, _ at: Stamp) { newest = max(newest ?? at, at); SharedSync.merge(&data.sharedValues, [WireValue(key: lookKey, field: "zone", value: v, at: at)], account: account) }
        if before.schoolTimeZone != p.schoolTimeZone, p.schoolTimeZoneAt != nil || before.schoolTimeZoneAt != nil {
            let at = SharedSync.nextStamp(after: newest, by: replica, now: now)
            if p.schoolTimeZone != nil { data.preferences.schoolTimeZoneAt = Date(timeIntervalSince1970: Double(at.ms) / 1000) }
            put(p.schoolTimeZone.map { .string($0) } ?? .null, at)
        } else if let id = p.schoolTimeZone, p.schoolTimeZoneGuessed != true, let chosen = p.schoolTimeZoneAt, had?.value != .string(id), had.map({ $0.at.ms < SharedSync.milliseconds(chosen) }) ?? true {
            put(.string(id), Stamp(ms: SharedSync.milliseconds(chosen), by: replica))
        }
    }

    /// Stamps what changed in courses' looks, the active look and presets between two states.
    public static func capture(before: AppData, after data: inout AppData, account: String, replica: String, now: Date, newest: inout Stamp?) {
        guard let host = data.syncLink?.account.host else { return }
        shareZone(before: before.preferences, &data, account: account, replica: replica, now: now, newest: &newest)
        let changedCourses = before.courses != data.courses, changedLook = before.preferences.look != data.preferences.look, changedPresets = before.presets != data.presets
        let values = registers(data, account)
        // The usual picture, chosen on purpose: the course looks as before, and only what is known about it has changed (see `choseCovers`).
        let chosen = Set(before.sharedValues.filter { $0.account == account && $0.field == "cover" && $0.at.ms == 0 && values["\($0.key)|cover"] == nil }.map(\.key))
        // Together again: whatever still differs from what the others hold is a choice made now (see `AppData.lookTogether`).
        let joined = Set(Part.allCases.filter { before.preferences.isApart($0) && !data.preferences.isApart($0) })
        guard changedCourses || changedLook || changedPresets || !chosen.isEmpty || !joined.isEmpty else { return }
        var changed: [WireValue] = []
        func stamp(_ key: String, _ was: [String: JSONValue], _ now_: [String: JSONValue], isNew: Bool) {
            for f in Set(was.keys).union(now_.keys).sorted() where !data.preferences.isApart(part(key, f)) {
                let old = was[f], new = now_[f] ?? .null
                if !isNew, old == new || (old == nil && new == .null) { continue }
                if isNew, new == .null { continue }
                if let mine = values["\(key)|\(f)"], mine.value == new { continue }
                let at = SharedSync.nextStamp(after: newest, by: replica, now: now)
                newest = max(newest ?? at, at)
                changed.append(WireValue(key: key, field: f, value: new, at: at))
            }
        }
        if changedCourses {
            let had = Dictionary(before.courses.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            for c in data.courses {
                // A course that has only now appeared (imported, restored) is not a decision of the person's.
                guard let old = had[c.id], old != c, let n = number(of: c), let key = courseKey(host: host, number: n) else { continue }
                stamp(key, fields(old), fields(c), isNew: false)
            }
        }
        for c in chosen.isEmpty ? [] : data.courses {
            for n in c.schoologyIDs ?? [] { if let key = courseKey(host: host, number: n), chosen.contains(key), !changed.contains(where: { $0.key == key && $0.field == "cover" }) { stamp(key, [:], ["cover": fields(c)["cover"] ?? .null], isNew: true) } }
        }
        if changedLook, let now_ = data.preferences.look {
            let was = fields(before.preferences.look)
            var b = fields(now_)
            for f in was.keys where b[f] == nil { b[f] = .null }          // a tweak that was cleared
            stamp(lookKey, was, b, isNew: before.preferences.look == nil)
        }
        if !joined.isEmpty {
            func give(_ key: String, _ mine: [String: JSONValue]) {
                let only = mine.filter { f, _ in part(key, f).map(joined.contains) == true && !changed.contains { $0.key == key && $0.field == f } }
                var held: [String: JSONValue] = [:]; for v in values.values where v.key == key && part(key, v.field).map(joined.contains) == true && !changed.contains(where: { $0.key == key && $0.field == v.field }) { held[v.field] = v.value }
                stamp(key, held, only, isNew: false)
            }
            if joined.contains(.theme) { give(lookKey, fields(data.preferences.look)) }
            if joined.contains(.art) { for c in data.courses { if let n = number(of: c), let key = courseKey(host: host, number: n) { give(key, fields(c)) } } }
        }
        if changedPresets {
            let had = Dictionary(before.presets.map { ($0.presetID, $0) }, uniquingKeysWith: { a, _ in a })
            for p in data.presets.sorted(by: { $0.presetID < $1.presetID }) {
                guard let key = presetKey(p.presetID) else { continue }
                if let old = had[p.presetID] { if old != p { stamp(key, fields(old), fields(p), isNew: false) } }
                else { stamp(key, [:], fields(p), isNew: true) }
            }
        }
        SharedSync.merge(&data.sharedValues, changed, account: account)
    }

    private static func madeUpColor(_ c: Course) -> Bool { ([c.name] + c.aliases).contains { Palette.color(for: $0) == c.colorHex } }

    /// A course dressed before anything was connected holds no record of it. What another device shows when nothing was chosen (stamped 0) would take
    /// its place, so the choice is written down first: over any default, under any real choice.
    static func keepChoices(_ data: inout AppData, from values: [WireValue], account: SyncAccount, replica: String) {
        let usual = values.filter { $0.at.ms == 0 && kind(of: $0.key) == .course }; guard !usual.isEmpty else { return }
        let held = registers(data, account.scope); var out: [WireValue] = []
        for key in Set(usual.map(\.key)) {
            guard let n = courseNumber(of: key, host: account.host), let c = data.courses.first(where: { $0.schoologyIDs?.contains(n) == true }) else { continue }
            let mine = fields(c), named = Set(usual.filter { $0.key == key }.map(\.field))
            if named.contains("color"), held["\(key)|color"] == nil, !madeUpColor(c), let v = mine["color"], v != .null { out.append(WireValue(key: key, field: "color", value: v, at: Stamp(ms: 1, by: replica))) }
            // A picture goes with the way it is cropped.
            if named.contains("cover"), !data.preferences.isApart(.art), held["\(key)|cover"] == nil, let v = mine["cover"], v != .null {
                for f in ["cover", "coverStyle", "coverArt"] where held["\(key)|\(f)"] == nil { if let v = mine[f], v != .null { out.append(WireValue(key: key, field: f, value: v, at: Stamp(ms: 1, by: replica))) } }
            }
        }
        SharedSync.merge(&data.sharedValues, out.filter { isValid($0, host: account.host) }, account: account.scope)
    }

    /// How courses and the app look here, for devices that have nothing of their own to say about it. Any real choice, made anywhere, is newer and
    /// wins; so do the extension's defaults over a colour that Nexus only made up. Said once for each thing.
    static func offer(_ data: inout AppData, account: String, replica: String) {
        guard let host = data.syncLink?.account.host else { return }
        let held = registers(data, account), chosen = Stamp(ms: 1, by: replica), madeUp = Stamp(ms: 0, by: "0000" + replica.dropFirst(4))
        var out: [WireValue] = []
        for c in data.courses {
            guard let n = number(of: c), let key = courseKey(host: host, number: n) else { continue }
            for (f, v) in fields(c).sorted(by: { $0.key < $1.key }) where v != .null && v != .bool(false) && !data.preferences.isApart(part(key, f)) && held["\(key)|\(f)"] == nil {
                out.append(WireValue(key: key, field: f, value: v, at: f == "color" && madeUpColor(c) ? madeUp : chosen))
            }
        }
        for (f, v) in fields(data.preferences.look).sorted(by: { $0.key < $1.key }) where v != .null && !data.preferences.isApart(part(lookKey, f)) && held["\(lookKey)|\(f)"] == nil { out.append(WireValue(key: lookKey, field: f, value: v, at: chosen)) }
        SharedSync.merge(&data.sharedValues, out.filter { isValid($0, host: host) }, account: account)
    }

    /// What is already here and may be offered at the first connection: saved presets, at their own times. Course looks and
    /// the active theme are not: the extension holds the student's real choices, and a default must not beat them.
    public static func enrolment(_ data: AppData, replica: String) -> [WireValue] {
        var out: [WireValue] = []
        for p in data.presets where p.deletedAt == nil {
            guard let key = presetKey(p.presetID) else { continue }
            for (f, v) in fields(p).sorted(by: { $0.key < $1.key }) where v != .null && v != .bool(false) {
                out.append(WireValue(key: key, field: f, value: v, at: Stamp(ms: SharedSync.milliseconds(p.modifiedAt), by: replica)))
            }
        }
        return out
    }
}

public extension Preferences {
    func isApart(_ p: LookSync.Part?) -> Bool { switch p { case .theme?: return themeApart == true; case .art?: return artApart == true; case nil: return false } }
}
public extension AppData {
    /// From now on this device keeps its own; nothing changes here.
    mutating func lookApart(_ p: LookSync.Part) { if p == .theme { preferences.themeApart = true } else { preferences.artApart = true } }
    /// The same everywhere again: `taking` what the other devices have, or else giving them what is here. The change is stamped by `LookSync.capture`.
    mutating func lookTogether(_ p: LookSync.Part, taking: Bool, now: Date = Date()) {
        if p == .theme { preferences.themeApart = nil } else { preferences.artApart = nil }
        if taking { LookSync.project(&self, now: now) }
    }
    /// Whether coming together would change something that can be seen, so that it has to be asked whose to use.
    func looksDiffer(_ p: LookSync.Part) -> Bool {
        var there = self; there.lookTogether(p, taking: true)
        return p == .theme ? there.preferences.look?.theme != preferences.look?.theme || there.preferences.look?.accent != preferences.look?.accent || there.preferences.look?.tweaks != preferences.look?.tweaks : there.courses.map(\.cover) != courses.map(\.cover)
    }
}
