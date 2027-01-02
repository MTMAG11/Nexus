import Foundation
import WebKit
import NexusCore

/// One person's data on this phone. Each has its own folder, database, web session and secrets, so nothing of one is reachable from another.
struct PhoneAccount: Codable, Identifiable, Equatable {
    enum Kind: String, Codable { case local, school, sample }
    var id = UUID()
    var kind: Kind
    var name: String
    /// Which Schoology account this is, once a page has said so.
    var school: SyncAccount?
    /// The web session. It stays when a sign-in runs out, so that signing in again finds what the school or Google remembers; removed on sign-out.
    var webSession: UUID?
    var readsGrades = false
    var usesFeed = false
    /// When the student last had the recorded grades erased. The extension inside this app keeps some too, and erases them when it next runs.
    var gradesErased: Double?
}

/// The accounts on this phone, and where each keeps its things.
struct AccountBook: Codable {
    var accounts: [PhoneAccount] = []
    var currentID: UUID?
    var current: PhoneAccount? { accounts.first { $0.id == currentID } }

    static var root: URL { URL.applicationSupportDirectory.appendingPathComponent("Nexus", isDirectory: true) }
    private static var file: URL { root.appendingPathComponent("accounts.json") }
    static func home(_ id: UUID) -> URL { root.appendingPathComponent("Accounts/\(id.uuidString)", isDirectory: true) }

    mutating func letGo(of session: UUID, except id: UUID?) { for i in accounts.indices where accounts[i].webSession == session && accounts[i].id != id { accounts[i].webSession = nil } }

    /// Nil when nothing was saved; throws when something is there and cannot be read, so it is never mistaken for a new phone.
    static func load() throws -> AccountBook {
        guard FileManager.default.fileExists(atPath: file.path) else { return AccountBook() }
        return try JSONDecoder().decode(AccountBook.self, from: Data(contentsOf: file))
    }
    func save() throws {
        try Self.prepare(Self.root)
        try JSONEncoder().encode(self).write(to: Self.file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
    /// Opened attachments and exported backups are copies made for looking at or saving. None outlives the next start, or the account they came from.
    static var copies: URL { URL.cachesDirectory.appendingPathComponent("Copies", isDirectory: true) }
    static func clearCopies() { try? FileManager.default.removeItem(at: copies) }
    static func newCopy(named name: String) throws -> URL { let f = copies.appendingPathComponent(UUID().uuidString, isDirectory: true); try prepare(f); return f.appendingPathComponent(name) }
    static func prepare(_ folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
    }
    /// The database is in the phone's own backup; pictures, which can be large and can be fetched again, are not.
    static func openHome(_ id: UUID) throws -> URL {
        let home = home(id); try prepare(home)
        var pictures = home.appendingPathComponent("Assets", isDirectory: true); try prepare(pictures)
        var v = URLResourceValues(); v.isExcludedFromBackup = true; try? pictures.setResourceValues(v)
        return home
    }
}

/// What must not be in a file: the calendar address and the key other devices read with. This phone only; never in a backup of another.
enum Secrets {
    enum Name: String, CaseIterable { case feed, pairing, join, server, account, drive, ring, days, export, creator }
    private static func store(_ n: Name, _ id: UUID) -> SecretStore { SecretStore(service: "com.nexusdesk.mobile", account: "\(n.rawValue)-\(id.uuidString)", label: "Nexus") }
    static func read(_ n: Name, _ id: UUID) -> String? { (try? store(n, id).read()) ?? nil }
    static func write(_ v: String?, _ n: Name, _ id: UUID) throws { try store(n, id).write(v) }
}
