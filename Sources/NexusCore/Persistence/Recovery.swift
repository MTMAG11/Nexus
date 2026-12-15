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
