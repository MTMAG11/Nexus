import Foundation
import CryptoKit

/// Carries sealed files between your own devices. It sees names and sealed bytes only, so a folder, iCloud or anything else can do it.
public protocol SyncTransport {
    func names() async throws -> [String]
    func read(_ name: String) async throws -> Data
    /// Replaces the file whole, or leaves the old one.
    func write(_ name: String, _ data: Data) async throws
}

/// What two devices of the same person share so they can read each other's files. Shown as text (or a code to scan) on one, entered on the other.
public struct PairingKey: Equatable, Sendable {
    public var bytes: Data
    public init() { bytes = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) } }
    public init?(bytes: Data) { guard bytes.count == 32 else { return nil }; self.bytes = bytes }
    private static let letters = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")      // no I, O, 0 or 1
    private static func check(_ b: Data) -> UInt8 { SHA256.hash(data: b).withUnsafeBytes { $0[0] } }
    public var text: String {
        var out = "", value = 0, bits = 0
        for b in bytes + [Self.check(bytes)] {
            value = value << 8 | Int(b); bits += 8
            while bits >= 5 { bits -= 5; out.append(Self.letters[value >> bits & 31]); value &= (1 << bits) - 1 }
        }
        if bits > 0 { out.append(Self.letters[value << (5 - bits) & 31]) }
        return stride(from: 0, to: out.count, by: 4).map { i in String(Array(out)[i..<min(i + 4, out.count)]) }.joined(separator: "-")
    }
    /// Nil when it was mistyped: the last byte checks the rest.
    public init?(text: String) {
        var value = 0, bits = 0, out = Data()
        for c in text.uppercased() where !c.isWhitespace && c != "-" {
            guard let i = Self.letters.firstIndex(of: c) else { return nil }
            value = value << 5 | i; bits += 5
            if bits >= 8 { bits -= 8; out.append(UInt8(value >> bits)); value &= (1 << bits) - 1 }
        }
        guard out.count == 33, Self.check(out.prefix(32)) == out[32] else { return nil }
        bytes = Data(out.prefix(32))
    }
}

/// Exchanges everything two devices of one person share, through any `SyncTransport`. Each device writes one file, always whole, and reads the
/// others'; nothing is ever merged inside the shared place, so an interrupted or repeated transfer cannot damage anything. The account is bound
/// into the encryption: another account's file cannot be opened even with the key.
///
/// What travels: stamped values (done marks, events, schedules, looks, themes, tasks), pictures of courses, schoolwork as last read from
/// Schoology, and grades only while the student shares them. A withdrawal travels too and erases what that device had given.
public struct DeviceExchange {
    public static let suffix = ".nexus-sync"
    static let magic = Data("NXD1".utf8)
    public static let maxBytes = 40_000_000
    public var account: SyncAccount
    public var key: PairingKey
    public init(account: SyncAccount, key: PairingKey) { self.account = account; self.key = key }

    public struct Report: Equatable, Sendable {
        /// Devices whose changes were read.
        public var devices = 0
        /// Files for another account or another key: left alone.
        public var foreign = 0
        /// Files that are ours but incomplete or damaged: left alone and read again next time.
        public var damaged = 0
        /// Files written by a newer version.
        public var newer = 0
        public var pictures = 0
        public var changed = false
        public init() {}
    }
    struct Grades: Codable, Equatable { var shared: Bool; var at: Double; var snapshot: GradeSnapshot? }
    struct Work: Codable { var readAt: Double; var payload: ImportPayload }
    struct Envelope: Codable { var v = 1; var replica: String; var account: SyncAccount; var values: [WireValue]; var grades: Grades?; var work: Work? }
    /// What was already taken from each device, so an old file that comes back changes nothing. `gradesFrom` is whose grades are shown.
    struct Memory: Codable { var grades: [String: Double] = [:]; var work: [String: Double] = [:]; var gradesFrom: String?; var mine: Grades? }

    enum Opened { case ok(Data), foreign, damaged }
    private func mark(_ purpose: String) -> Data { Data(SHA256.hash(data: key.bytes + Data("|\(account.scope)|\(purpose)".utf8)).prefix(8)) }
    func seal(_ plain: Data, _ purpose: String) throws -> Data {
        guard let box = try AES.GCM.seal(plain, using: SymmetricKey(data: key.bytes), authenticating: Data("\(account.scope)|\(purpose)".utf8)).combined else { throw StoreError("The changes could not be sealed.") }
        return Self.magic + mark(purpose) + box
    }
    func open(_ file: Data, _ purpose: String) -> Opened {
        let head = Self.magic.count + 8
        guard file.count > head else { return .damaged }
        guard file.prefix(4) == Self.magic, file.dropFirst(4).prefix(8) == mark(purpose) else { return .foreign }
        guard let box = try? AES.GCM.SealedBox(combined: Data(file.dropFirst(head))),
              let plain = try? AES.GCM.open(box, using: SymmetricKey(data: key.bytes), authenticating: Data("\(account.scope)|\(purpose)".utf8)) else { return .damaged }
        return .ok(plain)
    }

    private static func memoryFile(_ home: URL) -> URL { home.appendingPathComponent("exchange.json") }
    static func memory(_ home: URL) -> Memory { (try? Data(contentsOf: memoryFile(home))).flatMap { try? JSONDecoder().decode(Memory.self, from: $0) } ?? Memory() }
    private static func remember(_ m: Memory, _ home: URL) throws {
        let f = memoryFile(home); try JSONEncoder().encode(m).write(to: f, options: .atomic); FilePermissions.restrict(f)
    }

    /// Says whether this device's grades may travel. Withdrawing is sent too, so other devices erase what this one gave them.
    public static func shareGrades(_ on: Bool, home: URL, now: Date = Date()) throws {
        var m = memory(home)
        if !on, m.mine == nil { return }
        m.mine = Grades(shared: on, at: now.timeIntervalSince1970 * 1000, snapshot: nil)
        try remember(m, home)
    }
    public static func sharesGrades(home: URL) -> Bool { memory(home).mine?.shared == true }

    /// Reads every other device's file, then writes this one's. `home` is the folder of this account's data.
    @MainActor
    public func run(_ store: Store, via transport: SyncTransport, home: URL, now: Date = Date()) async throws -> Report {
        guard store.data.syncLink?.account == account else { throw StoreError("This account is not the one these changes belong to.") }
        var report = Report(), memory = Self.memory(home)
        let before = store.data
        let mine = store.replica + Self.suffix
        let names = try await transport.names().filter { $0.hasSuffix(Self.suffix) }
        for name in names.sorted() where !name.hasPrefix("p-") && name != mine {
            guard let raw = try? await transport.read(name), raw.count <= Self.maxBytes else { report.damaged += 1; continue }
            switch open(raw, "device") {
            case .foreign: report.foreign += 1
            case .damaged: report.damaged += 1
            case .ok(let plain):
                struct Version: Decodable { var v: Int }
                guard let version = try? JSONDecoder().decode(Version.self, from: plain) else { report.damaged += 1; continue }
                guard version.v == 1 else { report.newer += 1; continue }
                guard let e = try? JSONDecoder().decode(Envelope.self, from: plain), e.account == account, SharedSync.isReplica(e.replica) else { report.damaged += 1; continue }
                if e.replica == store.replica { continue }
                try take(e, into: store, memory: &memory, home: home, now: now)
                report.devices += 1
            }
        }
        try store.mutate(stamping: false) { TaskSync.project(&$0, keys: nil, now: now) }        // a course that has only now arrived
        report.pictures = await pictures(store, names: Set(names), via: transport)
        var after = store.data; after.syncLink?.lastExchange = before.syncLink?.lastExchange; after.syncLink?.modifiedAt = before.syncLink?.modifiedAt ?? now
        report.changed = after != before || report.pictures > 0
        try Self.remember(memory, home)
        try await transport.write(mine, try seal(try JSONEncoder().encode(envelope(store.data, replica: store.replica, home: home, memory: memory)), "device"))
        return report
    }

    @MainActor private func take(_ e: Envelope, into store: Store, memory: inout Memory, home: URL, now: Date) throws {
        // Schoolwork first: marks and looks need the work and the courses to be there.
        if let w = e.work, w.readAt > (memory.work[e.replica] ?? 0) {
            // Whichever device read Schoology last is right. An older reading never undoes a newer one.
            let own = Self.lastRead(store.data).map { $0.timeIntervalSince1970 * 1000 } ?? 0
            if w.readAt > own {
                try store.mutate { d in ExtensionImport.apply(w.payload, to: &d, now: Date(timeIntervalSince1970: w.readAt / 1000)) }
            }
            memory.work[e.replica] = w.readAt
        }
        try store.mutate { d in SharedSync.receive(SyncBatch(account: account, replica: e.replica, link: false, values: e.values), in: &d, replica: store.replica, now: now) }
        if let g = e.grades, g.at > (memory.grades[e.replica] ?? 0) {
            let folder = home.appendingPathComponent("Grades", isDirectory: true)
            if g.shared, var snap = g.snapshot.flatMap({ try? JSONEncoder().encode($0) }).flatMap(GradeShare.validate) {
                snap.account = account
                if (GradeShare.read(in: folder)?.at ?? 0) <= snap.at, GradeShare.write(snap, to: folder) { memory.gradesFrom = e.replica }
            } else if !g.shared, memory.gradesFrom == e.replica {
                guard GradeShare.erase(in: folder) else { return }       // asked again next time
                memory.gradesFrom = nil
            }
            memory.grades[e.replica] = g.at
        }
    }

    static func lastRead(_ data: AppData) -> Date? { data.syncRuns.filter { $0.source == .browserExtension && $0.status != .failed }.map(\.date).max() }

    func envelope(_ data: AppData, replica: String, home: URL, memory: Memory) -> Envelope {
        var grades = memory.mine
        // Only grades this device read itself are passed on; what another device gave is that device's to share.
        if grades?.shared == true, memory.gradesFrom == nil, let held = GradeShare.read(in: home.appendingPathComponent("Grades", isDirectory: true)), held.account == nil || held.account == account {
            let at = max(grades?.at ?? 0, held.at)
            grades?.snapshot = held; grades?.at = at
        }
        let work = Self.lastRead(data).map { Work(readAt: $0.timeIntervalSince1970 * 1000, payload: SchoolExport.payload(data, account: account, scores: memory.mine?.shared == true, at: $0)) }
        return Envelope(replica: replica, account: account, values: data.sharedValues.filter { $0.account == account.scope }.map(\.wire), grades: grades, work: work)
    }

    /// Pictures are named by their content, so each is carried once and checked by whoever takes it.
    @MainActor private func pictures(_ store: Store, names: Set<String>, via transport: SyncTransport) async -> Int {
        let wanted = Set((store.data.courses.flatMap { [$0.cover, $0.coverArt] } + [store.data.preferences.look?.backgroundArt]).compactMap { $0 }.filter { $0.hasPrefix("asset:") }.map { String($0.dropFirst(6)) }.filter(AssetStore.isID))
        var taken = 0
        for id in wanted.sorted() {
            let name = "p-\(id)" + Self.suffix
            if let held = AssetStore.read(id) {
                if !names.contains(name), let sealed = try? seal(Data(held.utf8), name) { try? await transport.write(name, sealed) }
            } else if names.contains(name), let raw = try? await transport.read(name), raw.count <= Self.maxBytes, case .ok(let plain) = open(raw, name),
                      let text = String(data: plain, encoding: .utf8), AssetStore.id(of: text) == id, AssetStore.store(text, owner: account.scope) == .stored { taken += 1 }
        }
        return taken
    }
}

/// Schoolwork as this device last read it, written the way the extension writes it, so another device files it by the same rules and nothing is doubled.
public enum SchoolExport {
    public static func payload(_ data: AppData, account: SyncAccount, scores: Bool, at: Date) -> ImportPayload {
        let iso = ISO8601DateFormatter()
        let numbers = Dictionary(data.courses.compactMap { c in c.schoologyIDs?.first.map { (c.id, ($0, c.name)) } }, uniquingKeysWith: { a, _ in a })
        let items: [ImportPayload.Item] = data.assignments.filter { $0.deletedAt == nil && $0.schoologyID != nil && $0.sources[SyncSource.browserExtension.rawValue] != nil }.prefix(ExtensionImport.maxItems).map { a in
            // What Schoology said, not what was edited here: an edit on one device is not the school's word.
            let s = a.sources[SyncSource.browserExtension.rawValue]!, course = a.courseID.flatMap { numbers[$0] }
            var i = ImportPayload.Item(title: s.title ?? a.title)
            i.schoologyId = a.schoologyID; i.courseName = course?.1 ?? s.courseName ?? a.courseName; i.courseId = a.school?.courseID ?? course?.0
            i.due = s.due.map { $0.hasTime ? iso.string(from: $0.date) : DueDate.day($0.date, hasTime: false, calendar: .current).description }
            i.dueText = s.dueText; i.description = s.details; i.url = s.url ?? a.url; i.resources = s.resources; i.overdue = s.outstanding
            i.kind = a.school?.kind; i.host = a.school?.host; i.folder = a.school?.folder; i.category = a.school?.category; i.period = a.school?.period
            i.grade = scores ? a.school?.grade : nil; i.submission = a.school?.submission?.rawValue
            i.descriptionComplete = s.detailsComplete; i.checkedAt = a.school?.checkedAt.map(iso.string)
            return i
        }
        let courses = data.courses.filter { !$0.archived }.flatMap { c in (c.schoologyIDs ?? []).map { ImportPayload.CourseInfo(id: $0, name: c.name, section: nil, complete: c.scanComplete, scannedAt: c.lastScannedAt.map(iso.string), warnings: nil) } }
        return ImportPayload(format: ImportPayload.formatName, formatVersion: ImportPayload.formatVersion, parserVersion: nil, complete: true, warnings: nil, courses: courses, assignments: items, account: account, schoolTimeZone: data.preferences.schoolTimeZone)
    }
}
