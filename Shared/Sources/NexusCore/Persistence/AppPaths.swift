import Foundation

public enum AppPaths {
    /// Where this product keeps its data and what it is called, set once at launch by a product other than Nexus Desk (the phone keeps one
    /// folder per account and changes it when the account changes). Nothing set means Nexus Desk's own folder, exactly as before.
    public static var home: URL?
    public static var productName = "Nexus Desk"
    /// The first word of this installation's name in sync stamps.
    public static var replicaPrefix = "desk"
    /// ~/Library/Application Support/NexusDesk, overridable for tests with NEXUSDESK_HOME.
    public static var root: URL {
        if let home { return home }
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
