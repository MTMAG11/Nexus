import Foundation

/// Getting back to work when the database can't be opened. The damaged file is kept, never deleted.
public enum Recovery {
    /// Backups in a folder, newest first.
    public static func backups(in directory: URL) -> [URL] {
        let keys: [URLResourceKey] = [.contentModificationDateKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: keys)) ?? []
        func modified(_ url: URL) -> Date { (try? url.resourceValues(forKeys: Set(keys)).contentModificationDate) ?? .distantPast }
        return files.filter { $0.pathExtension == "nexusbackup" }.sorted { modified($0) > modified($1) }
    }

    public struct BackupInfo: Identifiable, Equatable {
        public var url: URL
        public var date: Date
        public var encrypted: Bool
        /// nil when it could not be checked without a password.
        public var valid: Bool?
        public var summary: String
        public var id: URL { url }
        public init(url: URL, date: Date, encrypted: Bool, valid: Bool?, summary: String) {
            self.url = url; self.date = date; self.encrypted = encrypted; self.valid = valid; self.summary = summary
        }
    }

    /// What each backup is, without changing anything. Encrypted ones are only checked when given the password.
    public static func inspect(_ url: URL, password: String? = nil) -> BackupInfo {
        let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
        let encrypted = Backup.isEncrypted(url)
        if encrypted && (password ?? "").isEmpty {
            return BackupInfo(url: url, date: modified, encrypted: true, valid: nil, summary: "Encrypted. Enter the password to check it.")
        }
        do {
            let file = try Backup.read(url, password: password)
            let d = file.data
            let live = d.assignments.filter { $0.deletedAt == nil }.count, tasks = d.tasks.filter { $0.deletedAt == nil }.count
            return BackupInfo(url: url, date: file.createdAt, encrypted: encrypted, valid: true,
                              summary: "\(live) assignments, \(tasks) tasks, \(d.workSessions.filter { $0.deletedAt == nil }.count) work sessions. Checked and readable.")
        } catch {
            return BackupInfo(url: url, date: modified, encrypted: encrypted, valid: false, summary: (error as? StoreError)?.message ?? "It could not be read.")
        }
    }

    /// Replaces the database with a backup. The backup is read and checked before anything is touched.
    /// Returns where the old database was moved.
    @discardableResult
    public static func recover(database: URL, from backup: URL, password: String? = nil, now: Date = Date()) throws -> URL {
        let file = try Backup.read(backup, password: password)
        let manager = FileManager.default
        let folder = database.deletingLastPathComponent()
        let kept = folder.appendingPathComponent("nexus.damaged-\(Backup.stamp(now, "yyyy-MM-dd-HHmmss")).sqlite")
        // SQLite's side files belong to the database they were written for.
        let pairs = ["", "-wal", "-shm", "-journal"].map { (URL(fileURLWithPath: database.path + $0), URL(fileURLWithPath: kept.path + $0)) }
        var moved: [(URL, URL)] = []
        do {
            for (from, to) in pairs where manager.fileExists(atPath: from.path) {
                try manager.moveItem(at: from, to: to)
                moved.append((from, to))
            }
            try Store(url: database).mutate { $0 = file.data }
        } catch {
            if !moved.isEmpty {
                try? manager.removeItem(at: database)
                for (from, to) in moved { try? manager.moveItem(at: to, to: from) }
            }
            throw error
        }
        return kept
    }
}
