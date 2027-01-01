import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
#if canImport(CommonCrypto)
import CommonCrypto
#endif

public struct BackupFile: Codable {
    public static let formatName = "nexusdesk-backup"
    public var format = BackupFile.formatName
    public var schemaVersion: Int
    public var createdAt: Date
    public var data: AppData
    /// What a product keeps beside its database. Older versions pass over it.
    public var beside: BackupExtras?

    /// Everyone this file says it is about: the account it was linked to, whose grades it holds, whose marks.
    var owners: Set<String> {
        var out = Set(data.sharedValues.map(\.account)); if let a = data.syncLink?.account { out = [a.scope] }       // a file that says so itself may hold an earlier account's marks
        if let a = beside?.grades?.account { out.insert(a.scope) }
        for t in beside?.extensions ?? [] { out.formUnion(ExtensionKeeping.owners(of: t) ?? []) }
        return out
    }
    /// The schools its schoolwork came from.
    private var hosts: Set<String> { Set(data.assignments.compactMap { ($0.school?.host ?? $0.url.flatMap { URL(string: $0)?.host })?.lowercased() }.filter { $0.hasSuffix(".schoology.com") }) }
    /// Refuses to put one person's things into another's account, whichever part of the file says whose they are.
    public func check(for account: SyncAccount?) throws {
        let wrong = StoreError("This backup belongs to another Schoology account. Open or add that account first.")
        guard let account else { if owners.count > 1, data.syncLink != nil { throw wrong }; return }
        guard owners.isSubset(of: [account.scope]) else { throw wrong }
        if data.syncLink == nil, !hosts.subtracting([account.host, "app.schoology.com"]).isEmpty { throw wrong }
    }
}

/// Recorded grades and the student's own pictures. On the phone these exist nowhere else, so its backup is not complete without them.
public struct BackupExtras: Codable, Equatable {
    public var grades: GradeSnapshot?
    public var history: [GradeReading]?
    /// Whole histories other devices of the student gave this one, by the device that read them.
    public var records: [String: GradeRecord]?
    public var pictures: [String]?
    /// What the extension inside the app keeps, as its own backup files. Older versions pass over it.
    public var extensions: [String]?

    /// This device's own readings, the histories it was given by the others, and the pictures in use.
    public static func gather(_ data: AppData, home: URL) throws -> BackupExtras {
        let folder = home.appendingPathComponent("Grades"), assets = home.appendingPathComponent("Assets")
        let used = data.picturesInUse
        let signedIn = try data.syncLink.map { try GradeHistory.read(in: DeviceExchange.school(home, $0.account).appendingPathComponent("Grades")) } ?? []      // what Nexus Desk read by itself
        return BackupExtras(grades: GradeShare.merged(([folder] + (data.syncLink.map { [DeviceExchange.school(home, $0.account).appendingPathComponent("Grades")] } ?? [])).compactMap { GradeShare.read(in: $0) }), history: try GradeHistory.read(in: folder) + signedIn, records: { $0.isEmpty ? nil : $0 }(try DeviceExchange.records(home)), pictures: used.sorted().compactMap { AssetStore.read($0, in: assets) },
                            extensions: { $0.isEmpty ? nil : $0 }(ExtensionKeeping(home).all))
    }
    /// Puts them back beside what is there. Readings are added to, never replaced: a restore cannot shorten a history.
    public func put(home: URL, account: SyncAccount?) throws {
        let folder = home.appendingPathComponent("Grades"), assets = home.appendingPathComponent("Assets")
        for p in pictures ?? [] where AssetStore.isPicture(p) { if AssetStore.store(p, in: assets, owner: account?.scope) == .full { throw StoreError("There is no room for the pictures in this backup.") } }
        try GradeHistory.add((history ?? []).filter(\.isSound), in: folder)
        for (r, g) in records ?? [:] { try DeviceExchange.file(g, of: r, home: home) }
        if let account { for t in extensions ?? [] { try ExtensionKeeping(home).put(t, prefer: "file", for: account) } }
        guard var g = grades.flatMap({ try? JSONEncoder().encode($0) }).flatMap(GradeShare.validate), g.account == nil || g.account == account else { return }
        g.account = account
        guard let all = GradeShare.merged([GradeShare.read(in: folder), g].compactMap { $0 }), GradeShare.write(all, to: folder) else { throw StoreError("The recorded grades could not be put back.") }
    }
}

/// A password-protected backup, sealed with AES-256-GCM.
/// Version 1 (manual export): the key comes from the password by PBKDF2-HMAC-SHA256.
/// Version 2 (automatic): a one-time X25519 key agreement with the protection public key; the matching
/// private key travels in the file, locked by the password.
struct EncryptedBackup: Codable {
    static let formatName = "nexusdesk-backup-encrypted"
    static let newestVersion = 2
    var format = EncryptedBackup.formatName
    var version = 1
    var iterations: Int
    var salt: Data
    var sealed: Data
    var lockedPrivateKey: Data?
    var oneTimeKey: Data?

    /// Authenticated alongside the ciphertext, so the header can't be altered unnoticed.
    var header: Data {
        var text = "\(format)|\(version)|\(iterations)|\(salt.base64EncodedString())"
        if let lockedPrivateKey, let oneTimeKey {
            text += "|\(lockedPrivateKey.base64EncodedString())|\(oneTimeKey.base64EncodedString())"
        }
        return Data(text.utf8)
    }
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

    private static func randomSalt() -> Data { SymmetricKey(size: .bits128).withUnsafeBytes { Data($0) } }

    private static func checkLength(_ password: String) throws {
        guard password.count >= minimumPasswordLength else {
            throw StoreError("Use a password of at least \(minimumPasswordLength) characters.")
        }
    }

    /// Sets up password protection for backups made without anyone present.
    public static func makeProtection(password: String) throws -> BackupProtection {
        try checkLength(password)
        let salt = randomSalt()
        let privateKey = Curve25519.KeyAgreement.PrivateKey()
        let locked = try AES.GCM.seal(privateKey.rawRepresentation, using: key(password, salt: salt, iterations: iterations))
        return BackupProtection(publicKey: privateKey.publicKey.rawRepresentation, salt: salt, iterations: iterations,
                                lockedPrivateKey: locked.combined!)
    }

    private static func sharedKey(_ secret: SharedSecret, salt: Data) -> SymmetricKey {
        secret.hkdfDerivedSymmetricKey(using: SHA256.self, salt: salt, sharedInfo: Data("nexusdesk-backup-v2".utf8),
                                       outputByteCount: 32)
    }

    private static func seal(_ bytes: Data, for protection: BackupProtection) throws -> Data {
        let oneTime = Curve25519.KeyAgreement.PrivateKey()
        let recipient = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: protection.publicKey)
        var envelope = EncryptedBackup(version: 2, iterations: protection.iterations, salt: protection.salt, sealed: Data(),
                                       lockedPrivateKey: protection.lockedPrivateKey,
                                       oneTimeKey: oneTime.publicKey.rawRepresentation)
        let secret = try oneTime.sharedSecretFromKeyAgreement(with: recipient)
        envelope.sealed = try AES.GCM.seal(bytes, using: sharedKey(secret, salt: protection.salt),
                                           authenticating: envelope.header).combined!
        return try JSONEncoder().encode(envelope)
    }

    private static func open(_ envelope: EncryptedBackup, password: String) throws -> Data {
        let damaged = StoreError("The encrypted backup is damaged and was not restored.")
        let refused = StoreError("Wrong password, or the backup has been changed. Nothing was restored.")
        guard (100_000...10_000_000).contains(envelope.iterations), (8...64).contains(envelope.salt.count),
              let box = try? AES.GCM.SealedBox(combined: envelope.sealed) else { throw damaged }
        var content = try key(password, salt: envelope.salt, iterations: envelope.iterations)
        if envelope.version == 2 {
            guard let locked = envelope.lockedPrivateKey, let lockedBox = try? AES.GCM.SealedBox(combined: locked),
                  let oneTime = envelope.oneTimeKey.flatMap({ try? Curve25519.KeyAgreement.PublicKey(rawRepresentation: $0) })
            else { throw damaged }
            guard let raw = try? AES.GCM.open(lockedBox, using: content),
                  let privateKey = try? Curve25519.KeyAgreement.PrivateKey(rawRepresentation: raw),
                  let secret = try? privateKey.sharedSecretFromKeyAgreement(with: oneTime) else { throw refused }
            content = sharedKey(secret, salt: envelope.salt)
        }
        guard let opened = try? AES.GCM.open(box, using: content, authenticating: envelope.header) else { throw refused }
        return opened
    }

    private static func write(_ bytes: Data, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Atomic: the system writes a temporary file beside the target and renames or removes it.
        try bytes.write(to: url, options: .atomic)
        FilePermissions.restrict(url)
    }

    /// With a password or protection the file is encrypted; with neither it is readable JSON.
    public static func export(_ store: Store, to url: URL, password: String? = nil, protection: BackupProtection? = nil,
                              beside: BackupExtras? = nil, now: Date = Date()) throws {
        var data = store.data      // another device's scores are not this one's to keep: they come again from the exchange, unless taken back
        for i in data.assignments.indices where data.assignments[i].school?.shared != nil { data.assignments[i].school?.shared = nil }
        let file = BackupFile(schemaVersion: Store.currentSchemaVersion, createdAt: now, data: data, beside: beside)
        var bytes = try JSONEncoder().encode(file)
        if let password {
            try checkLength(password)
            var envelope = EncryptedBackup(iterations: iterations, salt: randomSalt(), sealed: Data())
            envelope.sealed = try AES.GCM.seal(bytes, using: key(password, salt: envelope.salt, iterations: iterations),
                                               authenticating: envelope.header).combined!
            bytes = try JSONEncoder().encode(envelope)
        } else if let protection {
            bytes = try seal(bytes, for: protection)
        }
        try write(bytes, to: url)
    }

    /// Encrypts the unencrypted copies the app made earlier. Each is replaced only after the encrypted
    /// version has been opened again with the password and found identical. Returns how many changed.
    @discardableResult
    public static func protectExisting(in directory: URL, with protection: BackupProtection, password: String) throws -> Int {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        var changed = 0
        for url in files where url.pathExtension == "nexusbackup"
            && (["auto-", "before-restore-", "before-sync-"].contains { url.lastPathComponent.hasPrefix($0) })
            && !isEncrypted(url) {
            let original = try BoundedFile.read(url, limit: maxBytes)
            let sealed = try seal(original, for: protection)
            let envelope = try JSONDecoder().decode(EncryptedBackup.self, from: sealed)
            guard try open(envelope, password: password) == original else {
                throw StoreError("\(url.lastPathComponent) could not be encrypted and was left as it was.")
            }
            try write(sealed, to: url)
            changed += 1
        }
        return changed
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
            throw StoreError("That file is not a Nexus backup, or it is damaged.")
        }
        if header.format == EncryptedBackup.formatName {
            guard let version = header.version, (1...EncryptedBackup.newestVersion).contains(version) else {
                throw StoreError("This encrypted backup uses a newer format. Update \(AppPaths.productName).")
            }
            guard let password, !password.isEmpty else { throw StoreError("This backup is encrypted. Enter its password.") }
            guard let envelope = try? JSONDecoder().decode(EncryptedBackup.self, from: bytes) else {
                throw StoreError("The encrypted backup is damaged and was not restored.")
            }
            bytes = try open(envelope, password: password)
            try JSONGuard.checkDepth(bytes)
            guard let inner = try? JSONDecoder().decode(Header.self, from: bytes) else {
                throw StoreError("The backup is damaged and was not restored.")
            }
            header = inner
        }
        guard header.format == BackupFile.formatName, let schema = header.schemaVersion, schema >= 1 else {
            throw StoreError("That file is not a Nexus backup.")
        }
        guard schema <= Store.currentSchemaVersion else {
            throw StoreError("This backup was made by a newer version of \(AppPaths.productName).")
        }
        var file: BackupFile
        do { file = try JSONDecoder().decode(BackupFile.self, from: bytes) }
        catch { throw StoreError("The backup is damaged and was not restored.") }
        try validate(&file.data)
        if schema < 2 {
            for i in file.data.assignments.indices { DataRepair.toSchema2(&file.data.assignments[i]) }
        }
        if schema < 7 { DataRepair.toSchema7(&file.data) }
        return file
    }

    /// Refuses data that could not have come from the app, and drops links that are unsafe to open.
    static func validate(_ data: inout AppData) throws {
        let bad = StoreError("The backup contains invalid data and was not restored.")
        let kinds: [[any Record]] = [data.tasks, data.assignments, data.projects, data.courses, data.events, data.notes, data.syncRuns, data.workSessions, data.timetables, data.presets]
        for records in kinds {
            guard records.count <= maxRecords, Set(records.map { $0.id }).count == records.count else { throw bad }
        }
        let range = Date(timeIntervalSince1970: -2_208_988_800)...Date(timeIntervalSince1970: 7_258_118_400)   // 1900...2200
        func check(_ strings: [String], _ dates: [Date?]) throws {
            guard strings.allSatisfy({ $0.utf8.count <= 500_000 }), dates.compactMap({ $0 }).allSatisfy(range.contains) else { throw bad }
        }
        guard data.sharedValues.count <= SharedSync.maxValues, Set(data.sharedValues.map(\.id)).count == data.sharedValues.count,
              data.syncLink?.account.isValid != false else { throw bad }
        for v in data.sharedValues {
            try check([v.account, v.key, v.field], [])
            guard let host = v.account.split(separator: "|").first,
                  SharedSync.isValid(v.wire, host: String(host), now: Date()) else { throw bad }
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
        for p in data.presets { try check([p.presetID, p.name], [p.deletedAt]); guard p.presetID.range(of: "^[a-zA-Z0-9_-]{1,40}$", options: .regularExpression) != nil, data.presets.count <= 2000 else { throw bad } }
        if let marks = data.preferences.bookmarks {
            for b in marks { try check([b.id, b.title, b.url, b.kind, b.school] + b.path, [b.addedAt]) }
            var seen = Set<String>()      // a folder has no address of its own; everything else has to be a web page
            data.preferences.bookmarks = Array(marks.filter { ($0.kind == "folder" || TextNormalize.webURL($0.url) != nil) && seen.insert($0.id).inserted }.prefix(Bookmark.limit))
        }
        for c in data.courses { try check([c.nickname ?? "", c.icon ?? "", c.cover ?? ""], []) }
        for t in data.timetables {
            try check([t.name] + t.classes.flatMap { [$0.name, $0.room, $0.teacher, $0.notes] } + t.exceptions.map(\.name)
                      + t.periods.flatMap { [$0.label, $0.name ?? ""] } + t.activities.flatMap { [$0.name, $0.location ?? "", $0.notes ?? ""] }, [])
            guard t.periods.count <= 200, t.activities.count <= 200 else { throw bad }
            guard t.templates.count <= 200, t.classes.count <= 200, t.exceptions.count <= 5000, t.rotationDays.count <= 60,
                  t.templates.allSatisfy({ $0.blocks.count <= 100 && $0.blocks.allSatisfy { (0...1440).contains($0.startMinute) && (0...1440).contains($0.endMinute) } }),
                  t.start.isValid, t.end?.isValid ?? true, (1...52).contains(t.cycleWeeks) else { throw bad }
        }
        for s in data.workSessions {
            try check([s.title, s.notes], [s.start, s.end, s.completedAt])
            // A session that ends before it starts, or lasts days, could not have come from the app.
            guard s.end >= s.start, s.end.timeIntervalSince(s.start) <= 86400 else { throw bad }
            if let minutes = s.actualMinutes, !(0...1440).contains(minutes) { throw bad }
        }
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
        try restore(try read(url, password: password), into: store, safetyDirectory: safetyDirectory, now: now)
    }
    @discardableResult
    static func restore(_ file: BackupFile, into store: Store, safetyDirectory: URL, beside: BackupExtras? = nil, mark: UUID? = nil, now: Date = Date()) throws -> URL {
        if let a = file.data.syncLink?.account, let mine = store.data.syncLink?.account, a != mine { throw StoreError("This backup belongs to another Schoology account. Nothing was restored.") }
        try FilePermissions.createPrivateDirectory(safetyDirectory)
        var safety = safetyDirectory.appendingPathComponent("before-restore-\(stamp(now)).nexusbackup"), n = 2
        while FileManager.default.fileExists(atPath: safety.path) { safety = safetyDirectory.appendingPathComponent("before-restore-\(stamp(now))-\(n).nexusbackup"); n += 1 }      // never over an earlier copy
        let protection = store.data.preferences.backupProtection
        try export(store, to: safety, protection: protection, beside: beside, now: now)
        var restored = file.data
        // Sharing carries on as it is: values are merged, newest first, and a restore is never sent out as new changes.
        restored.syncLink = store.data.syncLink ?? restored.syncLink
        var values = store.data.sharedValues
        for account in Set(restored.sharedValues.map(\.account)) {
            SharedSync.merge(&values, restored.sharedValues.filter { $0.account == account }.map(\.wire), account: account)
        }
        restored.sharedValues = values
        SharedSync.project(&restored)
        if let link = restored.syncLink { SharedSync.enrolMissing(&restored, account: link.account, replica: store.replica) }
        EventClock.derive(&restored, zone: EventClock.zone(restored))        // it may have been made in another zone
        // Restoring older data must not quietly turn backup protection off.
        if let protection { restored.preferences.backupProtection = protection }
        try store.mutate(stamping: false, mark: mark) { $0 = restored }
        return safety
    }

    /// A copy taken just before something that changes many records at once. Encrypted when protection is set up.
    @discardableResult
    public static func safetyCopy(_ store: Store, directory: URL, label: String, now: Date = Date()) throws -> URL {
        let target = directory.appendingPathComponent("\(label)-\(stamp(now)).nexusbackup")
        try FilePermissions.createPrivateDirectory(directory)
        try export(store, to: target, protection: store.data.preferences.backupProtection, now: now)
        return target
    }

    /// One automatic backup per day, keeping the newest `keep`. Encrypted when protection is set up.
    public static func autoBackup(_ store: Store, directory: URL, keep: Int = 14, now: Date = Date()) throws {
        let target = directory.appendingPathComponent("auto-\(stamp(now, seconds: false)).nexusbackup")
        try FilePermissions.createPrivateDirectory(directory)
        guard !FileManager.default.fileExists(atPath: target.path) else { return }
        try export(store, to: target, protection: store.data.preferences.backupProtection, now: now)
        let old = (try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil))
            .filter { $0.lastPathComponent.hasPrefix("auto-") }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
            .dropFirst(keep)
        for url in old { try? FileManager.default.removeItem(at: url) }
    }

    /// The moment as it stands in a file's name, on the program's own clock. Written out digit by digit: a formatter that is given a zone can end the program on Windows.
    static func stamp(_ date: Date, seconds: Bool = true) -> String {
        var c = Calendar(identifier: .gregorian); c.timeZone = Calendar.current.timeZone
        let p = c.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let day = String(format: "%04d-%02d-%02d", p.year!, p.month!, p.day!)
        return seconds ? day + String(format: "-%02d%02d%02d", p.hour!, p.minute!, p.second!) : day
    }
}

public extension AppData {
    /// The content ids of the student's own pictures that a course or the look shows now.
    var picturesInUse: Set<String> {
        var names: [String?] = [preferences.look?.backgroundArt]
        for c in courses { names.append(c.cover); names.append(c.coverArt) }
        names.append(preferences.deskIcon?.ref)
        for p in preferences.pictures ?? [] { names.append("asset:" + p.id) }
        var ids = Set<String>()
        for case let n? in names where n.hasPrefix("asset:") { let id = String(n.dropFirst(6)); if AssetStore.isID(id) { ids.insert(id) } }
        return ids
    }
}
