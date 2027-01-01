import Foundation

// Values both products can change, merged by the newer stamp. The extension's copy of these rules is
// NexusExtension/src/core/sync.js; Contracts/sync-vectors.json is run by both. See docs/sync.md.

/// Any JSON value, so a field added by a later version is kept and passed on as it was.
public indirect enum JSONValue: Codable, Equatable, Sendable {
    case null, bool(Bool), number(Double), string(String), array([JSONValue]), object([String: JSONValue])

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode([JSONValue].self) { self = .array(v) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let v): try c.encode(v)
        case .number(let v): try c.encode(v)
        case .string(let v): try c.encode(v)
        case .array(let v): try c.encode(v)
        case .object(let v): try c.encode(v)
        }
    }
}

/// A hybrid clock reading: wall time in milliseconds, a counter, and which installation. Written `[ms, n, by]`.
public struct Stamp: Codable, Equatable, Comparable, Sendable {
    public var ms: Int64
    public var n: Int
    public var by: String
    public init(ms: Int64, n: Int = 0, by: String) { self.ms = ms; self.n = n; self.by = by }

    public init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        ms = try c.decode(Int64.self)
        n = try c.decode(Int.self)
        by = try c.decode(String.self)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.unkeyedContainer()
        try c.encode(ms); try c.encode(n); try c.encode(by)
    }

    public static func < (a: Stamp, b: Stamp) -> Bool { (a.ms, a.n, a.by) < (b.ms, b.n, b.by) }
}

/// A value as it travels between the two.
public struct WireValue: Codable, Equatable, Sendable {
    public var key: String
    public var field: String
    public var value: JSONValue
    public var at: Stamp
    public init(key: String, field: String, value: JSONValue, at: Stamp) {
        self.key = key; self.field = field; self.value = value; self.at = at
    }
    /// What the value is about, for sorting and finding it.
    public var slot: String { key + "|" + field }
}

/// A value as Nexus Desk keeps it: the same, filed under the account it belongs to.
public struct SharedValue: Record {
    public var id = UUID()
    public var account: String
    public var key: String
    public var field: String
    public var value: JSONValue
    public var at: Stamp
    public var modifiedAt = Date()
    public init(account: String, _ wire: WireValue) {
        self.account = account
        key = wire.key; field = wire.field; value = wire.value; at = wire.at
    }
    public var wire: WireValue { WireValue(key: key, field: field, value: value, at: at) }
}

/// The one Schoology account this copy of Nexus Desk exchanges changes with.
public struct SyncLink: Record {
    public static let fixedID = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
    public var id = SyncLink.fixedID
    public var account: SyncAccount
    public var linkedAt: Date
    public var lastExchange: Date?
    public var modifiedAt = Date()
    public init(account: SyncAccount, now: Date) { self.account = account; linkedAt = now }
}

public struct SyncAccount: Codable, Equatable, Sendable {
    public var host: String
    public var userId: String
    public init(host: String, userId: String) { self.host = host.lowercased(); self.userId = userId }
    public var scope: String { host + "|" + userId }
    public var isValid: Bool {
        host.count <= 200 && host.hasSuffix(".schoology.com")
            && host.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "." || $0 == "-") }
            && (1...12).contains(userId.count) && userId.allSatisfy { $0.isASCII && $0.isNumber }
    }
}

public enum SharedSync {
    /// 1: done marks. 2: also events and schedules. 3: also courses' looks, the active theme and presets. 4: also your own tasks. 5: also notes on schoolwork, bookmarks, GPA setup and a few preferences. Earlier versions are still answered.
    public static let protocolVersion = 5
    public static let done = "done"
    /// Prioritized: yes or no, on an assignment beside its done mark.
    public static let star = "star"
    public static let maxValues = 50_000
    /// A stamp further ahead than this is refused: it would win over everything done for a long time.
    public static let maxFuture: Int64 = 86_400_000
    static let valueBytes = 20_000
    /// Tasks, projects, notes, work sessions and who gives reminders go between the student's own devices only. A browser extension is never sent them and may not send them.
    static func isBetweenDevices(_ key: String) -> Bool { TaskSync.isTask(key) || ProjectSync.isOurs(key) || DeviceSync.isOurs(key) || KeepSync.isOurs(key) }

    public static func milliseconds(_ date: Date) -> Int64 { Int64((date.timeIntervalSince1970 * 1000).rounded()) }

    public static func isReplica(_ name: String) -> Bool {
        name.range(of: "^[a-z0-9-]{1,40}$", options: .regularExpression) != nil
    }

    /// Whether a value from outside has the shape and size this version will store.
    public static func isValid(_ v: WireValue, host: String, now: Date) -> Bool {
        guard isReplica(v.at.by), v.at.ms >= 0, v.at.n >= 0, v.at.n < 1_000_000_000, v.at.ms <= milliseconds(now) + maxFuture else { return false }
        if CalendarSync.kind(of: v.key) != nil { return CalendarSync.isValid(v) }
        if LookSync.kind(of: v.key) != nil { return LookSync.isValid(v, host: host) }
        if TaskSync.isTask(v.key) { return TaskSync.isValid(v) }
        if ProjectSync.isOurs(v.key) { return ProjectSync.isValid(v) }
        if DeviceSync.isOurs(v.key) { return DeviceSync.isValid(v) }
        if KeepSync.isOurs(v.key) { return KeepSync.isValid(v) }
        guard v.key.hasPrefix("sgy:\(host)/"), v.key.utf8.count <= 260,
              v.field.range(of: "^[a-zA-Z]{1,40}$", options: .regularExpression) != nil else { return false }
        if v.field == done || v.field == star { if case .bool = v.value { return true }; return false }
        return (try? JSONEncoder().encode(v.value).count) ?? .max <= valueBytes
    }

    /// The next stamp for this installation: later than now and than anything it has seen.
    public static func nextStamp(after seen: Stamp?, by replica: String, now: Date) -> Stamp {
        let wall = milliseconds(now)
        guard let seen, seen.ms >= wall else { return Stamp(ms: wall, by: replica) }
        return Stamp(ms: seen.ms, n: seen.n + 1, by: replica)
    }

    /// Keeps the newer of each value. Order and repetition of the incoming list make no difference.
    public static func merge(_ values: inout [SharedValue], _ incoming: [WireValue], account: String) {
        var index: [String: Int] = [:]
        for (i, v) in values.enumerated() where v.account == account { index[v.wire.slot] = i }
        for wire in incoming {
            if let i = index[wire.slot] {
                guard wire.at > values[i].at else { continue }
                values[i].value = wire.value
                values[i].at = wire.at
            } else if values.count < maxValues {
                index[wire.slot] = values.count
                values.append(SharedValue(account: account, wire))
            }
        }
    }

    // MARK: Identity

    /// `sgy:<school>/<a|d>/<number>`. Titles, dates and order never identify anything.
    public static func key(host: String, space: String, id: String) -> String { "sgy:\(host.lowercased())/\(space)/\(id)" }

    /// The shared key of an assignment, or nil when its number or school isn't known.
    public static func key(for a: Assignment) -> String? {
        guard let id = ExtensionImport.validID(a.schoologyID ?? TextNormalize.schoologyID(in: a.url)) else { return nil }
        var host = a.school?.host
        if host == nil, let url = a.url.flatMap(URL.init(string:))?.host?.lowercased(), url.hasSuffix(".schoology.com") { host = url }
        guard let host else { return nil }
        return key(host: host, space: TextNormalize.schoologySpace(url: a.url, kind: a.school?.kind) ?? "a", id: id)
    }

    /// Index of every assignment that can be told apart. Records sharing a key are left out until they are merged.
    public static func index(_ data: AppData) -> [String: Int] {
        var found: [String: Int] = [:]
        var twice = Set<String>()
        for (i, a) in data.assignments.enumerated() where a.deletedAt == nil {
            guard let key = key(for: a) else { continue }
            if found.updateValue(i, forKey: key) != nil { twice.insert(key) }
        }
        for key in twice { found[key] = nil }
        return found
    }

    /// Assignments that will stay local, by why.
    public static func unmatched(_ data: AppData) -> Int {
        data.assignments.filter { $0.deletedAt == nil }.count - index(data).count
    }

    // MARK: Desk's data

    private static func register(_ data: AppData, _ account: String, _ field: String = done) -> [String: SharedValue] {
        Dictionary(data.sharedValues.filter { $0.account == account && $0.field == field }.map { ($0.key, $0) },
                   uniquingKeysWith: { a, _ in a })
    }

    /// Makes assignments agree with the stored values of the linked account.
    public static func project(_ data: inout AppData, keys: Set<String>? = nil) {
        guard let account = data.syncLink?.account.scope else { return }
        let values = register(data, account), stars = register(data, account, star)
        for (key, i) in index(data) where keys?.contains(key) != false {
            if let s = stars[key], case .bool(let on) = s.value, Star.stays(data.assignments[i].priorityDay) != on {
                data.assignments[i].priorityDay = on ? max(Date(timeIntervalSince1970: Double(s.at.ms) / 1000), Star.lasting.instant(minute: 12 * 60, in: Calendar.current.timeZone)) : nil
            }
            guard let entry = values[key], case .bool(let isDone) = entry.value,
                  data.assignments[i].isCompleted != isDone else { continue }
            if isDone {
                data.assignments[i].completedAt = Date(timeIntervalSince1970: Double(entry.at.ms) / 1000)
                data.assignments[i].completionOrigin = .you
            } else {
                data.assignments[i].completedAt = nil
                data.assignments[i].keptOpen = true
            }
            data.assignments[i].archivedAt = nil
        }
    }

    /// Stamps what the person just changed. Comparing before and after catches every button, menu and undo.
    /// Work the app completed by itself on hand-in is not a decision, so it is not stamped.
    public static func capture(before: AppData, after data: inout AppData, replica: String, now: Date) {
        guard let account = data.syncLink?.account.scope else { return }
        var newest = data.sharedValues.map(\.at).max()
        CalendarSync.capture(before: before, after: &data, account: account, replica: replica, now: now, newest: &newest)
        LookSync.capture(before: before, after: &data, account: account, replica: replica, now: now, newest: &newest)
        TaskSync.capture(before: before, after: &data, account: account, replica: replica, now: now, newest: &newest)
        ProjectSync.capture(before: before, after: &data, account: account, replica: replica, now: now, newest: &newest)
        DeviceSync.capture(before: before, after: &data, account: account, replica: replica, now: now, newest: &newest)
        KeepSync.capture(before: before, after: &data, account: account, replica: replica, now: now, newest: &newest)
        LookSync.project(&data, now: now)
        guard before.assignments != data.assignments else { return }
        var was: [UUID: Assignment] = [:]
        for a in before.assignments { was[a.id] = a }
        let values = register(data, account), stars = register(data, account, star)
        let had = index(before)
        newest = data.sharedValues.map(\.at).max()
        var changed: [WireValue] = []
        var arrived = Set<String>()
        for (key, i) in index(data).sorted(by: { $0.key < $1.key }) {
            let a = data.assignments[i]
            let old = was[a.id]
            // New to sharing: just imported, restored, given its number, or no longer a duplicate.
            let isNew = had[key].map { before.assignments[$0].id != a.id } ?? true
            if !isNew, old == a { continue }
            let starred = Star.stays(a.priorityDay)
            if isNew, let s = stars[key] { if case .bool = s.value { arrived.insert(key) } }
            else if starred != (isNew ? false : Star.stays(old?.priorityDay)), stars[key]?.value != .bool(starred) {
                let at = nextStamp(after: newest, by: replica, now: now); newest = at
                changed.append(WireValue(key: key, field: star, value: .bool(starred), at: at))
            }
            if isNew, let entry = values[key] {
                // A record that has only now appeared takes the decision already made about this work.
                if case .bool = entry.value { arrived.insert(key) }
                continue
            }
            guard isNew ? a.isCompleted : old?.isCompleted != a.isCompleted,
                  !(a.isCompleted && a.completionOrigin == .imported) else { continue }
            if let entry = values[key], entry.value == .bool(a.isCompleted) { continue }
            let time = isNew ? (a.completedAt ?? now) : now
            let at = nextStamp(after: isNew ? nil : newest, by: replica, now: time)
            newest = max(newest ?? at, at)
            changed.append(WireValue(key: key, field: done, value: .bool(a.isCompleted), at: at))
        }
        merge(&data.sharedValues, changed, account: account)
        if !arrived.isEmpty { project(&data, keys: arrived) }
    }

    /// The marks Desk already has, stamped with when they were made. Only what is set: a missing mark says nothing.
    /// Work marked under a different account is left out, so one person's marks never reach another.
    public static func enrolment(_ data: AppData, account: String, replica: String) -> [WireValue] {
        let others = Set(data.sharedValues.filter { $0.account != account }.map(\.key))
        return index(data).sorted { $0.key < $1.key }.flatMap { key, i -> [WireValue] in
            let a = data.assignments[i]; guard !others.contains(key) else { return [] }
            var out: [WireValue] = []
            if let completed = a.completedAt, a.completionOrigin != .imported { out.append(WireValue(key: key, field: done, value: .bool(true), at: Stamp(ms: milliseconds(completed), by: replica))) }
            if let day = a.priorityDay, Star.stays(day) { out.append(WireValue(key: key, field: star, value: .bool(true), at: Stamp(ms: max(0, milliseconds(day)), by: replica))) }
            return out
        }
    }

    public static func link(_ account: SyncAccount, in data: inout AppData, replica: String, now: Date) {
        data.syncLink = SyncLink(account: account, now: now)
        merge(&data.sharedValues, enrolment(data, account: account.scope, replica: replica) + CalendarSync.enrolment(data, replica: replica) + LookSync.enrolment(data, replica: replica) + TaskSync.enrolment(data, replica: replica) + ProjectSync.enrolment(data, replica: replica) + DeviceSync.enrolment(data, replica: replica) + KeepSync.enrolment(data, replica: replica), account: account.scope)
    }

    /// The account named by a setup code from another of the student's devices, for a device that has none yet. Work read from another school means this
    /// is somebody else's, or another year's, and nothing is joined.
    public static func adopt(_ account: SyncAccount, in data: inout AppData, replica: String, now: Date) throws {
        if let l = data.syncLink { guard l.account == account else { throw StoreError("That code is for another Schoology account.") }; return }
        guard account.isValid, data.assignments.allSatisfy({ $0.deletedAt != nil || $0.school?.host == nil || $0.school?.host?.lowercased() == account.host }) else { throw StoreError("The schoolwork here is from another school than that code.") }
        link(account, in: &data, replica: replica, now: now)
    }

    /// Things the exchange has never heard of, such as those from a backup made before any account was connected, become known to it. What it
    /// does know keeps its stamps, so nothing old is sent out as new.
    static func enrolMissing(_ data: inout AppData, account: SyncAccount, replica: String) {
        let known = Set(data.sharedValues.filter { $0.account == account.scope }.map(\.key))
        let all = enrolment(data, account: account.scope, replica: replica) + CalendarSync.enrolment(data, replica: replica) + LookSync.enrolment(data, replica: replica) + TaskSync.enrolment(data, replica: replica) + ProjectSync.enrolment(data, replica: replica) + DeviceSync.enrolment(data, replica: replica) + KeepSync.enrolment(data, replica: replica)
        // An assignment's marks are known one by one: a star is not known because its done mark is.
        let slots = Set(data.sharedValues.filter { $0.account == account.scope }.map { $0.key + "|" + $0.field })
        merge(&data.sharedValues, all.filter { $0.key.hasPrefix("sgy:") || $0.key == KeepSync.prefs ? !slots.contains($0.slot) : !known.contains($0.key) }, account: account.scope)
    }

    /// Applies what the extension sent. Returns false when it isn't for this copy of Desk.
    @discardableResult
    public static func receive(_ batch: SyncBatch, in data: inout AppData, replica: String, now: Date) -> Bool {
        guard batch.account.isValid, batch.values.count <= maxValues else { return false }
        if data.syncLink == nil {
            guard batch.link else { return false }
            link(batch.account, in: &data, replica: replica, now: now)
        }
        guard data.syncLink?.account == batch.account else { return false }
        let good = batch.values.filter { isValid($0, host: batch.account.host, now: now) }
        LookSync.keepChoices(&data, from: good, account: batch.account, replica: replica)
        let saved = ProjectSync.kept(data, from: good, account: batch.account.scope)
        merge(&data.sharedValues, good + saved, account: batch.account.scope)
        project(&data)
        let calendarKeys = Set(good.filter { CalendarSync.kind(of: $0.key) != nil }.map(\.key))
        if !calendarKeys.isEmpty { CalendarSync.project(&data, keys: calendarKeys, now: now) }
        LookSync.project(&data, now: now)
        let projectKeys = Set((good + saved).map(\.key).filter(ProjectSync.isOurs))
        if !projectKeys.isEmpty { ProjectSync.project(&data, keys: projectKeys, now: now) }
        let taskKeys = Set(good.map(\.key).filter(TaskSync.isTask))
        if !taskKeys.isEmpty {
            TaskSync.project(&data, keys: taskKeys, now: now)
            let was = data; if TaskSync.continueRepeats(&data, now: now) { capture(before: was, after: &data, replica: replica, now: now) }
        }
        let keepKeys = Set(good.map(\.key).filter(KeepSync.isOurs)); if !keepKeys.isEmpty { KeepSync.project(&data, keys: keepKeys, now: now) }
        if good.contains(where: { $0.key.hasPrefix("ws:") }) { DeviceSync.project(&data, now: now) }
        data.syncLink?.lastExchange = now
        return true
    }
}

/// What the bridge queues for the app: one file per installation of the extension, always its latest.
public struct SyncBatch: Codable, Equatable, Sendable {
    public var account: SyncAccount
    public var replica: String
    public var link: Bool
    public var values: [WireValue]
    public init(account: SyncAccount, replica: String, link: Bool, values: [WireValue]) {
        self.account = account; self.replica = replica; self.link = link; self.values = values
    }
}

public enum SyncQueue {
    static func folder(_ inbox: URL) -> URL { inbox.appendingPathComponent("Sync", isDirectory: true) }
    static let maxFiles = 20

    static func read(_ file: URL) -> SyncBatch? {
        guard let bytes = try? BoundedFile.read(file, limit: ExtensionImport.maxBytes * 2) else { return nil }
        return try? JSONDecoder().decode(SyncBatch.self, from: bytes)
    }

    private static func files(_ inbox: URL) -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: folder(inbox), includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// Adds a batch to what is already waiting from the same installation, so nothing unapplied is lost.
    static func queue(_ batch: SyncBatch, in inbox: URL) throws {
        guard SharedSync.isReplica(batch.replica) else { throw StoreError("The request could not be understood.") }
        try FilePermissions.createPrivateDirectory(inbox)
        try FilePermissions.createPrivateDirectory(folder(inbox))
        let file = folder(inbox).appendingPathComponent("\(batch.replica).json")
        var next = batch
        if let waiting = read(file), waiting.account == batch.account {
            var merged: [SharedValue] = []
            SharedSync.merge(&merged, waiting.values + batch.values, account: batch.account.scope)
            next.values = merged.map(\.wire)
            next.link = waiting.link || batch.link
        } else if !FileManager.default.fileExists(atPath: file.path), files(inbox).count >= maxFiles {
            throw StoreError("Too many changes are waiting. Open Nexus Desk.")
        }
        try JSONEncoder().encode(next).write(to: file, options: .atomic)
        FilePermissions.restrict(file)
    }

    public static var isEmpty: (URL) -> Bool { { files($0).isEmpty } }

    /// Hands every waiting batch to `apply`, which must throw unless the change was saved. A file is removed only
    /// after that. The extension sends everything again each time, so a file that can't be read is just dropped.
    public static func process(_ inbox: URL, apply: (SyncBatch) throws -> Void) {
        for file in files(inbox) {
            if let batch = read(file) {
                do { try apply(batch) } catch { continue }
            }
            try? FileManager.default.removeItem(at: file)
        }
    }

    public static func clear(_ inbox: URL) {
        try? FileManager.default.removeItem(at: folder(inbox))
    }
}
