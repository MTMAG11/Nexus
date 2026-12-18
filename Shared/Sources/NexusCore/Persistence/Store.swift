import Foundation

/// A schema step. `apply` runs inside a transaction; index + 1 is the version it produces.
struct Migration {
    let apply: (SQLiteDB) throws -> Void

    static let all: [Migration] = [
        Migration { db in
            try db.execute("CREATE TABLE records (kind TEXT NOT NULL, id TEXT NOT NULL, json BLOB NOT NULL, PRIMARY KEY (kind, id))")
        },
        Migration { db in
            // Records that can't be read are left exactly as they are.
            for row in try db.query("SELECT json FROM records WHERE kind = 'assignment'") {
                guard var assignment = try? JSONDecoder().decode(Assignment.self, from: row[0]) else { continue }
                DataRepair.toSchema2(&assignment)
                try db.query("UPDATE records SET json = ? WHERE kind = 'assignment' AND id = ?",
                             [try JSONEncoder().encode(assignment), assignment.id.uuidString])
            }
        },
        Migration { _ in
            // Version 1.3 stores work sessions as a new kind of record. Nothing existing changes. Raising the
            // version makes an older app refuse the file instead of opening it and silently ignoring sessions.
        },
        Migration { _ in
            // Version 1.4 adds school timetables (a new kind of record). Work sessions, estimates, events and
            // assignments are untouched. Raising the version keeps 1.3 from opening a file and ignoring them.
        },
        Migration { _ in
            // Sharing changes with the extension adds two kinds of record. Nothing existing changes. An older app
            // would change done marks without stamping them, so it must not open the file.
        },
        Migration { _ in
            // 1.4.3 adds saved theme presets (a new kind of record) and optional course look fields. Nothing existing
            // changes. An older app would drop presets and course looks it rewrites, so it must not open the file.
        },
    ]
}

/// The single owner of persisted data. All writes go through `mutate`, which is atomic:
/// either every changed record reaches disk or nothing changes, in memory or on disk.
public final class Store {
    public private(set) var data = AppData()
    /// Records that could not be decoded. They are left untouched on disk.
    public private(set) var loadWarnings: [String] = []
    public let url: URL?
    private let db: SQLiteDB
    /// Names this installation in the stamps it makes. Kept beside the database, not in it, so a backup restored
    /// on another Mac doesn't carry the name along.
    public private(set) lazy var replica: String = Store.replicaName(beside: url)

    public static func replicaName(beside database: URL?) -> String {
        let fresh = "desk-" + UUID().uuidString.lowercased().prefix(8)
        guard let database else { return fresh }
        let file = database.deletingLastPathComponent().appendingPathComponent("sync-replica")
        if let saved = try? String(contentsOf: file, encoding: .utf8), SharedSync.isReplica(saved) { return saved }
        guard (try? Data(fresh.utf8).write(to: file, options: .atomic)) != nil else { return fresh }
        FilePermissions.restrict(file)
        return fresh
    }

    public static var currentSchemaVersion: Int { Migration.all.count }

    public convenience init(url: URL?) throws {
        try self.init(url: url, migrations: Migration.all)
    }

    init(url: URL?, migrations: [Migration], readOnly: Bool = false) throws {
        self.url = url
        if let url, !readOnly {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        }
        db = try SQLiteDB(path: url?.path ?? ":memory:", readOnly: readOnly)
        if let url, !readOnly { FilePermissions.restrict(url) }
        let version = try db.userVersion()
        if version > migrations.count {
            throw StoreError("This database was written by a newer version of Nexus Desk. Update the app to open it.")
        }
        if version < migrations.count {
            // The bridge only reads; an older database is still safe to look at.
            guard !readOnly || version > 0 else { throw StoreError("Database has not been initialised yet.") }
            if version > 0, !readOnly, let url {
                // Keep an untouched copy before changing an existing database.
                let copy = url.deletingPathExtension().appendingPathExtension("pre-migration-v\(version).sqlite")
                try? FileManager.default.removeItem(at: copy)
                try db.query("VACUUM INTO ?", [copy.path])
                FilePermissions.restrict(copy)
            }
            if !readOnly { try db.transaction {
                for index in version..<migrations.count { try migrations[index].apply(db) }
                try db.execute("PRAGMA user_version = \(migrations.count)")
            } }
        }
        try load()
    }

    /// Read-only snapshot for the browser bridge.
    public static func snapshot(of url: URL) throws -> AppData {
        try Store(url: url, migrations: Migration.all, readOnly: true).data
    }

    private func load() throws {
        data = AppData()
        loadWarnings = []
        data.tasks = try loadRecords("task")
        data.assignments = try loadRecords("assignment")
        data.projects = try loadRecords("project")
        data.courses = try loadRecords("course")
        data.events = try loadRecords("event")
        data.notes = try loadRecords("note")
        data.syncRuns = try loadRecords("syncRun")
        data.syncRuns.sort { $0.date < $1.date }
        data.workSessions = try loadRecords("workSession")
        data.timetables = try loadRecords("timetable")
        let prefs: [Preferences] = try loadRecords("preferences")
        data.preferences = prefs.first ?? Preferences()
        data.sharedValues = try loadRecords("sharedValue")
        data.presets = try loadRecords("themePreset")
        let links: [SyncLink] = try loadRecords("syncLink")
        data.syncLink = links.first
    }

    private func loadRecords<T: Record>(_ kind: String) throws -> [T] {
        let decoder = JSONDecoder()
        return try db.query("SELECT json FROM records WHERE kind = ? ORDER BY rowid", [kind]).compactMap { row in
            do { return try decoder.decode(T.self, from: row[0]) }
            catch {
                loadWarnings.append("A \(kind) record could not be read: \(error.localizedDescription)")
                return nil
            }
        }
    }

    /// `stamping` is off only for changes that are not the person's doing now, such as restoring a backup.
    @discardableResult
    public func mutate<T>(stamping: Bool = true, _ body: (inout AppData) throws -> T) throws -> T {
        var next = data
        let result = try body(&next)
        if stamping, next != data { SharedSync.capture(before: data, after: &next, replica: replica, now: Date()) }
        LookSync.pruneDeletionRecords(&next)
        guard next != data else { return result }
        try db.transaction {
            try write("task", old: data.tasks, new: &next.tasks)
            try write("assignment", old: data.assignments, new: &next.assignments)
            try write("project", old: data.projects, new: &next.projects)
            try write("course", old: data.courses, new: &next.courses)
            try write("event", old: data.events, new: &next.events)
            try write("note", old: data.notes, new: &next.notes)
            try write("syncRun", old: data.syncRuns, new: &next.syncRuns)
            try write("workSession", old: data.workSessions, new: &next.workSessions)
            try write("timetable", old: data.timetables, new: &next.timetables)
            try write("sharedValue", old: data.sharedValues, new: &next.sharedValues)
            try write("themePreset", old: data.presets, new: &next.presets)
            var link = next.syncLink.map { [$0] } ?? []
            try write("syncLink", old: data.syncLink.map { [$0] } ?? [], new: &link)
            next.syncLink = link.first
            if next.preferences != data.preferences {
                next.preferences.modifiedAt = Date()
                try upsert("preferences", next.preferences)
            }
        }
        data = next
        return result
    }

    private func write<T: Record>(_ kind: String, old: [T], new: inout [T]) throws {
        if old == new { return }
        let previous = Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var seen = Set<UUID>()
        for index in new.indices {
            seen.insert(new[index].id)
            let before = previous[new[index].id]
            if before == new[index] { continue }
            if before != nil { new[index].modifiedAt = Date() }
            try upsert(kind, new[index])
        }
        for id in previous.keys where !seen.contains(id) {
            try db.query("DELETE FROM records WHERE kind = ? AND id = ?", [kind, id.uuidString])
        }
    }

    private func upsert<T: Record>(_ kind: String, _ record: T) throws {
        let json = try JSONEncoder().encode(record)
        try db.query("INSERT INTO records (kind, id, json) VALUES (?, ?, ?) ON CONFLICT(kind, id) DO UPDATE SET json = excluded.json",
                     [kind, record.id.uuidString, json])
    }
}
