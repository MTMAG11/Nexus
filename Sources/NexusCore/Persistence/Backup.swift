import Foundation
import CryptoKit
import CommonCrypto

public struct BackupFile: Codable {
    public static let formatName = "nexusdesk-backup"
    public var format = BackupFile.formatName
    public var schemaVersion: Int
    public var createdAt: Date
    public var data: AppData
}

/// A password-protected backup: PBKDF2-HMAC-SHA256 derives the key, AES-256-GCM encrypts and authenticates.
struct EncryptedBackup: Codable {
    static let formatName = "nexusdesk-backup-encrypted"
    static let version = 1
    var format = EncryptedBackup.formatName
    var version = EncryptedBackup.version
    var iterations: Int
    var salt: Data
    var sealed: Data

    /// Authenticated alongside the ciphertext, so the header can't be altered unnoticed.
    var header: Data { Data("\(format)|\(version)|\(iterations)|\(salt.base64EncodedString())".utf8) }
}

public enum Backup {
    public static let maxBytes = 100_000_000
    static let maxRecords = 100_000
    static let iterations = 600_000
    public static let minimumPasswordLength = 8

    static func key(_ password: String, salt: Data, iterations: Int) throws -> SymmetricKey {
        var derived = [UInt8](repeating: 0, count: 32)
        let secret = password.precomposedStringWithCanonicalMapping
        let status = salt.withUnsafeBytes { saltBytes in
            CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), secret, secret.utf8.count,
                                 saltBytes.bindMemory(to: UInt8.self).baseAddress, salt.count,
                                 CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), UInt32(iterations), &derived, derived.count)
        }
        guard status == kCCSuccess else { throw StoreError("The password could not be processed.") }
        return SymmetricKey(data: derived)
    }

    /// Without a password the file is readable JSON.
    public static func export(_ store: Store, to url: URL, password: String? = nil, now: Date = Date()) throws {
        let file = BackupFile(schemaVersion: Store.currentSchemaVersion, createdAt: now, data: store.data)
        var bytes = try JSONEncoder().encode(file)
        if let password {
            guard password.count >= minimumPasswordLength else {
                throw StoreError("Use a password of at least \(minimumPasswordLength) characters.")
            }
            var envelope = EncryptedBackup(iterations: iterations, salt: SymmetricKey(size: .bits128).withUnsafeBytes { Data($0) },
                                           sealed: Data())
            let box = try AES.GCM.seal(bytes, using: key(password, salt: envelope.salt, iterations: iterations),
                                       authenticating: envelope.header)
            envelope.sealed = box.combined!
            bytes = try JSONEncoder().encode(envelope)
        }
        let folder = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Atomic: the system writes a temporary file beside the target and renames or removes it.
        try bytes.write(to: url, options: .atomic)
        FilePermissions.restrict(url)
    }

    private struct Header: Decodable { var format: String; var schemaVersion: Int?; var version: Int? }

    public static func isEncrypted(_ url: URL) -> Bool {
        guard let bytes = try? BoundedFile.read(url, limit: maxBytes),
              let header = try? JSONDecoder().decode(Header.self, from: bytes) else { return false }
        return header.format == EncryptedBackup.formatName
    }

    public static func read(_ url: URL, password: String? = nil) throws -> BackupFile {
        var bytes = try BoundedFile.read(url, limit: maxBytes)
        try JSONGuard.checkDepth(bytes)
        guard var header = try? JSONDecoder().decode(Header.self, from: bytes) else {
            throw StoreError("That file is not a Nexus Desk backup, or it is damaged.")
        }
        if header.format == EncryptedBackup.formatName {
            guard header.version == EncryptedBackup.version else {
                throw StoreError("This encrypted backup uses a newer format. Update Nexus Desk.")
            }
            guard let password, !password.isEmpty else { throw StoreError("This backup is encrypted. Enter its password.") }
            guard let envelope = try? JSONDecoder().decode(EncryptedBackup.self, from: bytes),
                  (100_000...10_000_000).contains(envelope.iterations), (8...64).contains(envelope.salt.count),
                  let box = try? AES.GCM.SealedBox(combined: envelope.sealed) else {
                throw StoreError("The encrypted backup is damaged and was not restored.")
            }
            let key = try key(password, salt: envelope.salt, iterations: envelope.iterations)
            guard let opened = try? AES.GCM.open(box, using: key, authenticating: envelope.header) else {
                throw StoreError("Wrong password, or the backup has been changed. Nothing was restored.")
            }
            bytes = opened
            try JSONGuard.checkDepth(bytes)
            guard let inner = try? JSONDecoder().decode(Header.self, from: bytes) else {
                throw StoreError("The backup is damaged and was not restored.")
            }
            header = inner
        }
        guard header.format == BackupFile.formatName, let schema = header.schemaVersion, schema >= 1 else {
            throw StoreError("That file is not a Nexus Desk backup.")
        }
        guard schema <= Store.currentSchemaVersion else {
            throw StoreError("This backup was made by a newer version of Nexus Desk.")
        }
        var file: BackupFile
        do { file = try JSONDecoder().decode(BackupFile.self, from: bytes) }
        catch { throw StoreError("The backup is damaged and was not restored.") }
        try validate(&file.data)
        if schema < 2 {
            for i in file.data.assignments.indices { DataRepair.toSchema2(&file.data.assignments[i]) }
        }
        return file
    }

    /// Refuses data that could not have come from the app, and drops links that are unsafe to open.
    static func validate(_ data: inout AppData) throws {
        let bad = StoreError("The backup contains invalid data and was not restored.")
        let kinds: [[any Record]] = [data.tasks, data.assignments, data.projects, data.courses, data.events, data.notes, data.syncRuns]
        for records in kinds {
            guard records.count <= maxRecords, Set(records.map { $0.id }).count == records.count else { throw bad }
        }
        let range = Date(timeIntervalSince1970: -2_208_988_800)...Date(timeIntervalSince1970: 7_258_118_400)   // 1900...2200
        func check(_ strings: [String], _ dates: [Date?]) throws {
            guard strings.allSatisfy({ $0.utf8.count <= 500_000 }), dates.compactMap({ $0 }).allSatisfy(range.contains) else { throw bad }
        }
        for t in data.tasks { try check([t.title, t.notes, t.category], [t.dueDate, t.completedAt]) }
        for i in data.assignments.indices {
            let a = data.assignments[i]
            try check([a.title, a.courseName, a.details, a.notes], [a.dueDate, a.completedAt, a.archivedAt])
            data.assignments[i].url = TextNormalize.webURL(a.url)
            data.assignments[i].resources = a.resources.filter { TextNormalize.webURL($0.url) != nil }
            for (key, state) in a.sources {
                data.assignments[i].sources[key]?.url = TextNormalize.webURL(state.url)
                data.assignments[i].sources[key]?.resources = state.resources.filter { TextNormalize.webURL($0.url) != nil }
            }
        }
        for i in data.events.indices {
            let e = data.events[i]
            try check([e.title, e.notes, e.location], [e.start, e.end])
            data.events[i].url = TextNormalize.webURL(e.url)
        }
        for p in data.projects { try check([p.name, p.details, p.notes] + p.milestones.map(\.title), [p.deadline]) }
        for n in data.notes { try check([n.title, n.body], []) }
        // Out-of-range numbers would overflow or produce impossible dates later.
        func clamp(_ value: inout Int, _ range: ClosedRange<Int>) { value = min(max(value, range.lowerBound), range.upperBound) }
        clamp(&data.preferences.icalRefreshMinutes, 15...1440)
        clamp(&data.preferences.leadHours, 1...720)
        clamp(&data.preferences.eventLeadMinutes, 0...1440)
        clamp(&data.preferences.morningHour, 0...23)
        for i in data.tasks.indices where data.tasks[i].recurrence != nil { clamp(&data.tasks[i].recurrence!.interval, 1...1000) }
        for i in data.events.indices where data.events[i].recurrence != nil { clamp(&data.events[i].recurrence!.interval, 1...1000) }
    }

    /// Replaces all data with the backup. The current data is saved to `safetyDirectory` first.
    @discardableResult
    public static func restore(_ url: URL, into store: Store, password: String? = nil, safetyDirectory: URL,
                               now: Date = Date()) throws -> URL {
        let file = try read(url, password: password)
        let safety = safetyDirectory.appendingPathComponent("before-restore-\(stamp(now, "yyyy-MM-dd-HHmmss")).nexusbackup")
        try FilePermissions.createPrivateDirectory(safetyDirectory)
        try export(store, to: safety, now: now)
        try store.mutate { $0 = file.data }
        return safety
    }

    /// One automatic backup per day, keeping the newest `keep`. These are not encrypted.
    public static func autoBackup(_ store: Store, directory: URL, keep: Int = 14, now: Date = Date()) throws {
        let target = directory.appendingPathComponent("auto-\(stamp(now, "yyyy-MM-dd")).nexusbackup")
        try FilePermissions.createPrivateDirectory(directory)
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
