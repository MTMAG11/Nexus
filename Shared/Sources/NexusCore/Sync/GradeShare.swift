import Foundation

/// Grades the student has chosen to show in Nexus Desk. One way: the extension sends, Desk keeps and displays; nothing here ever
/// goes back. Kept apart from the main database (and from backups and exports), replaced whole by each snapshot, and erased on
/// request or when the student turns sharing off in the extension. `Contracts/grade-share-vectors.json` is run by both products.
public struct CourseGrade: Codable, Equatable, Sendable {
    public struct Change: Codable, Equatable, Sendable {
        public var t: String
        public var n: String
        public var from: String
        public var to: String
        public var at: Double
        public var p: String
        public init(t: String, n: String, from: String, to: String, at: Double, p: String) { self.t = t; self.n = n; self.from = from; self.to = to; self.at = at; self.p = p }
    }
    public var period: String
    public var letter: String
    public var pct: Double?
    public var at: Double
    public var src: String
    /// `[milliseconds, percent]` pairs, oldest first.
    public var series: [[Double]]
    public var changes: [Change]

    public init(period: String, letter: String, pct: Double?, at: Double, src: String, series: [[Double]], changes: [Change]) {
        self.period = period; self.letter = letter; self.pct = pct; self.at = at; self.src = src; self.series = series; self.changes = changes
    }

    public var readingDate: Date? { at > 0 ? Date(timeIntervalSince1970: at / 1000) : nil }
    /// The change over the readings kept: positive when the grade has risen.
    public var trend: Double? {
        guard let first = series.first?.last, let last = series.last?.last, series.count > 1 else { return nil }
        return last - first
    }
}

public struct GradeSnapshot: Codable, Equatable, Sendable {
    public var v: Int
    public var at: Double
    public var courses: [String: CourseGrade]
    /// The Schoology account these grades belong to. Set by the bridge from the verified request, never taken from the extension's
    /// own file, and checked again when filed and when shown.
    public var account: SyncAccount?
    public init(v: Int, at: Double, courses: [String: CourseGrade], account: SyncAccount? = nil) { self.v = v; self.at = at; self.courses = courses; self.account = account }
}

public enum GradeShare {
    public static let maxBytes = 600_000
    static let maxCourses = 60, maxSeries = 120, maxChanges = 8
    static let kinds: Set<String> = ["graded", "rescored", "withdrawn", "missing", "unmissing", "exempt", "unexempt", "category", "weight"]

    public static var folder: URL { AppPaths.root.appendingPathComponent("Grades", isDirectory: true) }
    static func file(in folder: URL) -> URL { folder.appendingPathComponent("grades.json") }
    static func staging(_ inbox: URL) -> URL { inbox.appendingPathComponent("Grades", isDirectory: true) }

    private static func clean(_ s: String, _ n: Int) -> String {
        String(String(s.unicodeScalars.map { $0.value < 32 || $0.value == 127 ? " " : Character($0) }).trimmingCharacters(in: .whitespaces).prefix(n))
    }
    private static func pct(_ v: Double) -> Double? { v.isFinite && v >= 0 && v <= 1000 ? (v * 100).rounded() / 100 : nil }
    private static func ms(_ v: Double) -> Double? { v.isFinite && v >= 0 && v < 4e12 ? v.rounded() : nil }

    /// The clean snapshot, or nil when it is not one. The same rules as `NexusGradeShare.sanitize` in the extension.
    public static func validate(_ data: Data) -> GradeSnapshot? {
        guard data.count <= maxBytes, (try? JSONGuard.checkDepth(data, limit: 8)) != nil,
              let raw = try? JSONDecoder().decode(GradeSnapshot.self, from: data), raw.v == 1, let at = ms(raw.at),
              raw.courses.count <= maxCourses else { return nil }
        var courses: [String: CourseGrade] = [:]
        for (id, c) in raw.courses {
            guard id.range(of: "^[0-9]{4,20}$", options: .regularExpression) != nil else { return nil }
            let series: [[Double]] = c.series.compactMap { p in
                guard p.count == 2, let t = ms(p[0]), let g = pct(p[1]) else { return nil }
                return [t, g]
            }.suffix(maxSeries).map { $0 }
            let changes: [CourseGrade.Change] = c.changes.compactMap { ch in
                guard kinds.contains(ch.t), let t = ms(ch.at) else { return nil }
                return .init(t: ch.t, n: clean(ch.n, 80), from: clean(ch.from, 30), to: clean(ch.to, 30), at: t, p: clean(ch.p, 30))
            }.suffix(maxChanges).map { $0 }
            let entry = CourseGrade(period: clean(c.period, 30), letter: clean(c.letter, 6).uppercased(), pct: c.pct.flatMap(pct), at: ms(c.at) ?? 0,
                                    src: c.src == "schoology" ? "schoology" : "entered", series: series, changes: changes)
            guard !entry.letter.isEmpty || entry.pct != nil else { return nil }
            courses[id] = entry
        }
        return GradeSnapshot(v: 1, at: at, courses: courses, account: raw.account?.isValid == true ? raw.account : nil)
    }

    // MARK: The inbox (the bridge only stages; the app files)

    /// Stages a checked snapshot. The bridge never writes the store.
    @discardableResult
    public static func stage(_ snapshot: Data, account: SyncAccount, inbox: URL) -> Bool {
        guard var snap = validate(snapshot) else { return false }
        snap.account = account
        guard let snapshot = try? JSONEncoder().encode(snap) else { return false }
        let dir = staging(inbox)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: dir.appendingPathComponent("clear"))
        return (try? snapshot.write(to: dir.appendingPathComponent("snapshot.json"), options: .atomic)) != nil
    }

    public static func stageClear(account: SyncAccount, inbox: URL) {
        let dir = staging(inbox)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: dir.appendingPathComponent("snapshot.json"))
        FileManager.default.createFile(atPath: dir.appendingPathComponent("clear").path, contents: try? JSONEncoder().encode(account))
    }

    /// Files what was staged, for the account the app is linked to now. A transfer for any other account (the link changed after
    /// it was staged, or a stale one) is dropped and what is held stays untouched. A clear only erases grades of its own account.
    /// Returns true when what Desk holds changed.
    @discardableResult
    public static func drain(inbox: URL, linked: SyncAccount?, into folder: URL = folder) -> Bool {
        let dir = staging(inbox), fm = FileManager.default
        let held = read(in: folder)
        let clearFile = dir.appendingPathComponent("clear"), staged = dir.appendingPathComponent("snapshot.json")
        if fm.fileExists(atPath: clearFile.path) {
            let asked = (try? BoundedFile.read(clearFile, limit: 400)).flatMap { try? JSONDecoder().decode(SyncAccount.self, from: $0) }
            func modified(_ u: URL) -> Date { ((try? fm.attributesOfItem(atPath: u.path)[.modificationDate]) as? Date) ?? .distantPast }
            // A snapshot staged after the withdrawal (sharing turned on again) stays; one staged before it goes with it.
            if fm.fileExists(atPath: staged.path), modified(staged) <= modified(clearFile) { try? fm.removeItem(at: staged) }
            guard let held, let asked, held.account == nil || held.account == asked else { try? fm.removeItem(at: clearFile); return false }
            // The request is kept until the grades are really gone, so a failed erase is tried again.
            guard erase(in: folder) else { return false }
            try? fm.removeItem(at: clearFile)
            return true
        }
        guard fm.fileExists(atPath: staged.path) else { return false }
        defer { try? fm.removeItem(at: staged) }
        guard let data = try? BoundedFile.read(staged, limit: maxBytes), let snap = validate(data), let owner = snap.account, owner == linked else { return false }
        if let held, held.account == owner, held.at > snap.at { return false }
        return write(snap, to: folder)
    }

    /// Replaces what is held with this snapshot, whole.
    @discardableResult
    static func write(_ snap: GradeSnapshot, to folder: URL) -> Bool {
        let fm = FileManager.default
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        guard let out = try? JSONEncoder().encode(snap) else { return false }
        let file = Self.file(in: folder)
        guard (try? out.write(to: file, options: .atomic)) != nil else { return false }
        try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        return true
    }

    public static func read(in folder: URL = folder) -> GradeSnapshot? {
        guard let d = try? BoundedFile.read(file(in: folder), limit: maxBytes) else { return nil }
        return validate(d)
    }

    @discardableResult
    public static func erase(in folder: URL = folder) -> Bool {
        let file = Self.file(in: folder)
        guard FileManager.default.fileExists(atPath: file.path) else { return true }
        do { try FileManager.default.removeItem(at: file); return true } catch { return false }
    }

    /// For each course the newest reading, with every reading any of them has.
    public static func merged(_ all: [GradeSnapshot]) -> GradeSnapshot? {
        guard var out = all.max(by: { $0.at < $1.at }) else { return nil }
        for s in all { for (id, c) in s.courses {
            guard let had = out.courses[id] else { out.courses[id] = c; continue }
            var new = c.at > had.at ? c : had
            var seen = Set<[Double]>(); new.series = (had.series + c.series).filter { seen.insert($0).inserted }.sorted { ($0.first ?? 0) < ($1.first ?? 0) }
            new.changes = had.changes + c.changes.filter { !had.changes.contains($0) }
            out.courses[id] = new
        } }
        return out
    }
}

/// One grade as it was read from Schoology at one moment.
public struct GradeReading: Codable, Equatable, Hashable, Sendable {
    public var course: String, period: String, letter: String, pct: Double?, at: Double
    public init(course: String, period: String, letter: String, pct: Double?, at: Double) { self.course = course; self.period = period; self.letter = letter; self.pct = pct; self.at = at }
    /// What a file claims is not trusted for shape or size.
    var isSound: Bool { course.range(of: "^[0-9]{4,20}$", options: .regularExpression) != nil && period.count <= 60 && letter.count <= 12 && at.isFinite && at >= 0 && at < 4e12 && (pct.map { $0.isFinite && (0...1000).contains($0) } ?? true) }
}
/// Every change this device ever read, one line each, only ever added to. `GradeShare` holds a short series for drawing; this is the record.
public enum GradeHistory {
    static func file(_ folder: URL) -> URL { folder.appendingPathComponent("history.jsonl") }
    /// Throws when the file is there and cannot be read, so it is never taken for an empty one. A line that is damaged is passed over, not removed.
    public static func read(in folder: URL) throws -> [GradeReading] {
        let f = file(folder); guard FileManager.default.fileExists(atPath: f.path) else { return [] }
        return try Data(contentsOf: f).split(separator: 10).compactMap { try? JSONDecoder().decode(GradeReading.self, from: Data($0)) }
    }
    public static func add(_ new: [GradeReading], in folder: URL) throws {
        let held = Set(try read(in: folder)); var seen = held
        let fresh = new.filter { seen.insert($0).inserted }.sorted { $0.at < $1.at }; guard !fresh.isEmpty else { return }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let f = file(folder); if !FileManager.default.fileExists(atPath: f.path) { try Data().write(to: f); FilePermissions.restrict(f) }
        let h = try FileHandle(forUpdating: f); defer { try? h.close() }
        var out = Data()
        let end = try h.seekToEnd(); if end > 0 { try h.seek(toOffset: end - 1); if try h.read(upToCount: 1) != Data([10]) { out.append(10) } }     // a line cut short earlier stays on its own
        for r in fresh { out.append(try JSONEncoder().encode(r)); out.append(10) }
        try h.seekToEnd(); try h.write(contentsOf: out); try h.synchronize()
    }
    /// Forgets what is recorded here. Only for what another device gave, when the student takes it back.
    static func erase(in folder: URL) -> Bool {
        let f = file(folder); guard FileManager.default.fileExists(atPath: f.path) else { return true }
        do { try FileManager.default.removeItem(at: f); return true } catch { return false }
    }
    /// What a screen shows of a record when nothing else is known: for each course its newest reading, and the line.
    static func snapshot(_ list: [GradeReading], account: SyncAccount?) -> GradeSnapshot? {
        guard !list.isEmpty else { return nil }
        let by = Dictionary(grouping: list, by: \.course).compactMapValues { all -> CourseGrade? in
            // A total and a single period read at the same moment are two lines: then the total is the course's.
            let totals = all.filter { $0.period.isEmpty }, times = Set(totals.map(\.at)), both = all.contains { !$0.period.isEmpty && times.contains($0.at) }
            let all = (both ? totals : all).sorted { $0.at < $1.at }; guard let last = all.last, last.pct != nil || !last.letter.isEmpty else { return nil }
            return CourseGrade(period: last.period, letter: last.letter, pct: last.pct, at: last.at, src: "schoology", series: all.compactMap { r in r.pct.map { [r.at, $0] } }, changes: [])
        }
        return GradeSnapshot(v: 1, at: list.map(\.at).max() ?? 0, courses: by, account: account)
    }
}
/// The whole record of one device, as the others keep it and pass it on, so that it outlives that device. `since` is when the student began to share it there:
/// taking it back ends everything shared until then, wherever it has got to, and a newer `since` takes the place of an older one.
public struct GradeRecord: Codable, Equatable, Sendable { public var since: Double, list: [GradeReading] }
