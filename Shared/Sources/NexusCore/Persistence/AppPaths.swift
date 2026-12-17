import Foundation

public enum AppPaths {
    /// ~/Library/Application Support/NexusDesk, overridable for tests with NEXUSDESK_HOME.
    public static var root: URL {
        if let override = ProcessInfo.processInfo.environment["NEXUSDESK_HOME"], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("NexusDesk", isDirectory: true)
    }
    public static var database: URL { root.appendingPathComponent("nexus.sqlite") }
    public static var inbox: URL { root.appendingPathComponent("Inbox", isDirectory: true) }
    public static var backups: URL { root.appendingPathComponent("Backups", isDirectory: true) }
}
