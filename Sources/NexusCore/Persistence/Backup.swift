import Foundation

public struct BackupFile: Codable {
    public static let formatName = "nexusdesk-backup"
    public var format = BackupFile.formatName
    public var schemaVersion: Int
    public var createdAt: Date
    public var data: AppData
}

public enum Backup {
    public static func export(_ store: Store, to url: URL, now: Date = Date()) throws {
        let file = BackupFile(schemaVersion: Store.currentSchemaVersion, createdAt: now, data: store.data)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(file).write(to: url, options: .atomic)
    }

    public static func read(_ url: URL) throws -> BackupFile {
        struct Header: Decodable { var format: String; var schemaVersion: Int }
        let bytes = try Data(contentsOf: url)
        guard let header = try? JSONDecoder().decode(Header.self, from: bytes), header.format == BackupFile.formatName else {
            throw StoreError("That file is not a Nexus Desk backup.")
        }
        guard header.schemaVersion <= Store.currentSchemaVersion else {
            throw StoreError("This backup was made by a newer version of Nexus Desk.")
        }
        do { return try JSONDecoder().decode(BackupFile.self, from: bytes) }
        catch { throw StoreError("The backup is damaged and was not restored.") }
    }

    /// Replaces all data with the backup. The current data is saved to `safetyDirectory` first.
    @discardableResult
    public static func restore(_ url: URL, into store: Store, safetyDirectory: URL, now: Date = Date()) throws -> URL {
        let file = try read(url)
        let safety = safetyDirectory.appendingPathComponent("before-restore-\(stamp(now, "yyyy-MM-dd-HHmmss")).nexusbackup")
        try export(store, to: safety, now: now)
        try store.mutate { $0 = file.data }
        return safety
    }

    /// One automatic backup per day, keeping the newest `keep`.
    public static func autoBackup(_ store: Store, directory: URL, keep: Int = 14, now: Date = Date()) throws {
        let target = directory.appendingPathComponent("auto-\(stamp(now, "yyyy-MM-dd")).nexusbackup")
        guard !FileManager.default.fileExists(atPath: target.path) else { return }
        try export(store, to: target, now: now)
        let old = (try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil))
            .filter { $0.lastPathComponent.hasPrefix("auto-") }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
            .dropFirst(keep)
        for url in old { try? FileManager.default.removeItem(at: url) }
    }

    static func stamp(_ date: Date, _ format: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = format
        return formatter.string(from: date)
    }
}
