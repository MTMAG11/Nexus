import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif

/// Carries sealed files between your own devices. It sees names and sealed bytes only, so a folder, iCloud or anything else can do it.
public protocol SyncTransport {
    func names() async throws -> [String]
    func read(_ name: String) async throws -> Data
    /// Replaces the file whole, or leaves the old one.
    func write(_ name: String, _ data: Data) async throws
    /// Nothing happens when it is not there.
    func remove(_ name: String) async throws
    /// Something that differs when another device's file has changed, found without reading one. Nil when this place cannot say: then only an exchange can.
    func glance(except mine: String) async -> String?
    /// Seconds to leave between two glances. A place many students share is looked at less often than a folder on this machine.
    var pace: Double { get }
}
extension SyncTransport { public func glance(except mine: String) async -> String? { nil }; public var pace: Double { 0 } }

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
    public struct Mistyped: Error, Equatable {}
    /// What was typed as a code: nil when nothing was, which means "this is the first device". A code with a mistake in it is never that.
    public static func entered(_ text: String) throws -> PairingKey? {
        guard text.contains(where: { $0.isLetter || $0.isNumber }) else { return nil }
        guard let k = PairingKey(text: text) else { throw Mistyped() }
        return k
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
    /// What this device is called on the others.
    public var name: String?
    public init(account: SyncAccount, key: PairingKey, name: String? = nil) { self.account = account; self.key = key; self.name = name }

    public struct Report: Equatable, Sendable {
        /// Devices whose changes were read, and which they were.
        public var devices = 0
        public var seen: [Device] = []
        /// Files for another account or another key: left alone.
        public var foreign = 0
        /// Files that are ours but incomplete or damaged: left alone and read again next time.
        public var damaged = 0
        /// Files written by a newer version.
        public var newer = 0
        public var pictures = 0
        public var changed = false
        /// How it went, in the words both products use.
        public var text: String {
            var out = [devices == 0 ? "No other device has written here yet." : "Read \(devices) other \(devices == 1 ? "device" : "devices")."]
            if devices == 0, foreign > 0 { out = ["The devices in this folder use another code. If this one was removed, or they were set up apart, set it up again with a new code."] }
            else if foreign > 0 { out.append("\(foreign) \(foreign == 1 ? "file belongs" : "files belong") to another account or code and \(foreign == 1 ? "was" : "were") left alone.") }
            if damaged > 0 { out.append("\(damaged) not complete yet; read again next time.") }
            if newer > 0 { out.append("Another device has a newer Nexus. Update this one.") }
            return out.joined(separator: " ")
        }
        public init() {}
    }
    struct Grades: Codable, Equatable { var shared: Bool; var at: Double; var snapshot: GradeSnapshot? }
    struct Work: Codable { var readAt: Double; var payload: ImportPayload }
    struct Score: Codable, Equatable { var grade: String; var at: Double }
    struct Envelope: Codable {
        var v = 1; var replica: String; var name: String?; var account: SyncAccount; var values: [WireValue]; var grades: Grades?; var work: Work?
        /// Scores on single assignments that this device read itself, by Schoology's id, and only while it shares grades. Never inside `work`,
        /// which any device may pass on.
        var scores: [String: Score]?
        /// Whole grade histories by the device that read them, its own and those it was given, and which devices have taken theirs back and when.
        var records: [String: GradeRecord]?
        var takenBack: [String: Double]?
        /// Pictures this device found cut short, for whoever holds them to send again.
        var resend: [String]?
        /// The school's time zone, and whether it is known or only guessed.
        var zone: SchoolTime.Known?
    }
    /// What was already taken from each device, so an old file that comes back changes nothing, and what the student agreed to here. It is read
    /// and written in one step each time (`update`), never carried across a wait: an answer given meanwhile must not be written over.
    struct Memory: Codable {
        var grades: [String: Double] = [:]; var work: [String: Double] = [:]; var mine: Grades?
        /// Set while other devices may hold grades this one sent, so they are told when those are gone from here.
        var gave: Bool?
        /// The time on the last grades sent, so a withdrawal is always newer than what it withdraws.
        var sent: Double?
        /// Scores other devices share now, by device and Schoology's id. What the assignments show is worked out from this each time (`showScores`).
        var given: [String: [String: Score]]?
        /// First alpha only: scores from other devices that had been written over this one's own.
        var scores: [String: [String: String]]?
        /// Since when each other device shares its whole history, for those that are kept here, and when one took it back.
        var since: [String: Double]?
        var takenBack: [String: Double]?
        /// When this device last took its own back, so that what is shared after that counts again.
        var took: Double?
        /// Grades from other devices are not wanted here.
        var refuses: Bool?
        /// First alpha only: whose grades had been put in place of this device's own.
        var gradesFrom: String?
        /// What this device wrote last, and the file it became. The same again is not written again: in iCloud each writing is an upload.
        var said: String?, file: String?
    }
    private static func digest(_ d: Data) -> String { SHA256.hash(data: d).map { String(format: "%02x", $0) }.joined() }
    /// This device's own file in the shared folder.
    public static func name(_ replica: String) -> String { replica + suffix }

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
    /// Throws when something is there and cannot be read: that is not the same as never having agreed to anything.
    static func memory(_ home: URL) throws -> Memory {
        let f = memoryFile(home)
        guard FileManager.default.fileExists(atPath: f.path) else { return Memory() }
        guard let d = try? Data(contentsOf: f), let m = try? JSONDecoder().decode(Memory.self, from: d) else { throw StoreError("What was agreed with your other devices could not be read. Nothing was sent. Turn sharing grades on or off to settle it.") }
        return m
    }
    @discardableResult private static func update(_ home: URL, _ body: (inout Memory) throws -> Void) throws -> Memory {
        var m = try memory(home); try body(&m); try remember(m, home); return m
    }
    private static func remember(_ m: Memory, _ home: URL) throws {
        let f = memoryFile(home); try JSONEncoder().encode(m).write(to: f, options: .atomic); FilePermissions.restrict(f)
    }

    /// Says whether this device's grades may travel. Withdrawing is sent too, so other devices erase what this one gave them.
    public static func shareGrades(_ on: Bool, home: URL, now: Date = Date()) throws {
        let held = try? memory(home)
        if !on, let held, held.mine == nil { return }
        var m = held ?? Memory()                                    // unreadable: the answer given now settles it
        m.mine = Grades(shared: on, at: max(now.timeIntervalSince1970 * 1000, (m.sent ?? 0) + 1), snapshot: nil)
        try remember(m, home)
    }
    public static func sharesGrades(home: URL) -> Bool { (try? memory(home))?.mine?.shared == true }

    /// Everything agreed with and given by other devices, forgotten: another person's account is to be shared from here.
    public static func forget(home: URL) throws {
        for u in [memoryFile(home), home.appendingPathComponent("GradesFrom")] where FileManager.default.fileExists(atPath: u.path) { try FileManager.default.removeItem(at: u) }
    }
    /// Shuts out every other device: from here on a new key is used, which each device that is still wanted gets by a new code. What this device had
    /// written with the old key goes from the folder, and so do the others' files, which nobody could read any more. What the others had shared stays
    /// here, except their grades: a device that cannot be heard any more could not take those back.
    @CoreActor public static func shutOut(from store: Store, via transport: SyncTransport, home: URL) async throws {
        try update(home) { m in
            m.given = nil
            m.since = nil
            for r in givers(home) { m.grades[r] = nil; guard eraseGiven(home, r) else { throw StoreError("Grades from another device could not be erased.") } }
        }
        for n in try await transport.names() where n.hasSuffix(suffix) || n.hasSuffix(Joining.suffix) { try await transport.remove(n) }
    }
    public static func takesGrades(home: URL) -> Bool { (try? memory(home))?.refuses != true }
    /// Whether other devices' grades are kept here. Refusing erases what they gave; accepting again takes them at the next exchange.
    public static func acceptGrades(_ on: Bool, home: URL) throws {
        try update(home) { m in
            m.refuses = on ? nil : true
            guard !on else { return }
            m.given = nil
            m.since = nil
            for r in givers(home) { m.grades[r] = nil; guard eraseGiven(home, r) else { throw StoreError("Grades from another device could not be erased.") } }
        }
    }

    /// Grades another device gave are kept apart from this device's own, which is the student's recorded history and is never replaced or erased by them.
    static func given(_ home: URL, by replica: String) -> URL { home.appendingPathComponent("GradesFrom/\(replica)", isDirectory: true) }
    private static func eraseGiven(_ home: URL, _ r: String) -> Bool { let f = given(home, by: r); let a = GradeShare.erase(in: f), b = GradeHistory.erase(in: f); return a && b }
    /// The whole histories other devices gave, for passing on and for a backup.
    static func records(_ home: URL) throws -> [String: GradeRecord] {
        let since = try memory(home).since ?? [:]
        return try since.reduce(into: [:]) { out, s in let l = try GradeHistory.read(in: given(home, by: s.key)); if !l.isEmpty { out[s.key] = GradeRecord(since: s.value, list: l) } }
    }
    /// Files the whole history of one device, whoever brought it. Readings are only added, until that device takes them back or begins anew.
    static func file(_ r: GradeRecord, of origin: String, home: URL) throws {
        let m = try memory(home), held = m.since?[origin] ?? -1, list = r.list.filter(\.isSound), folder = given(home, by: origin)
        guard SharedSync.isReplica(origin), r.since.isFinite, m.refuses != true, r.since > (m.takenBack?[origin] ?? -1), r.since >= held else { return }
        if r.since > held, held >= 0 { guard GradeHistory.erase(in: folder) else { return } }
        try GradeHistory.add(list, in: folder)
        if held != r.since { try update(home) { $0.since = $0.since ?? [:]; $0.since?[origin] = r.since } }
    }
    /// A device took its grades back at this time. What it had shared until then goes here too, also when it came by way of another device.
    private static func takeBack(_ origin: String, _ at: Double, home: URL) throws {
        let m = try memory(home); guard SharedSync.isReplica(origin), at.isFinite, at > (m.takenBack?[origin] ?? -1) else { return }
        if (m.since?[origin] ?? -1) <= at { guard GradeHistory.erase(in: given(home, by: origin)) else { return } }
        if let g = m.grades[origin], g <= at { guard GradeShare.erase(in: given(home, by: origin)) else { return } }
        try update(home) { $0.takenBack = $0.takenBack ?? [:]; $0.takenBack?[origin] = at; if ($0.since?[origin] ?? .infinity) <= at { $0.since?[origin] = nil } }
    }
    private static func own(_ home: URL) -> URL { home.appendingPathComponent("Grades", isDirectory: true) }
    private static func givers(_ home: URL) -> [String] { ((try? FileManager.default.contentsOfDirectory(atPath: home.appendingPathComponent("GradesFrom").path)) ?? []).filter(SharedSync.isReplica).sorted() }

    /// Grades the extension on this phone gives. Apart from what Nexus read itself: the extension takes its own back when the student says so there, and
    /// that must not reach what is recorded here.
    static func byExtension(_ home: URL) -> URL { home.appendingPathComponent("GradesFrom/extension", isDirectory: true) }
    /// What Nexus Desk read itself, signed in to Schoology on the Mac. There the extension's grades are in "Grades" and each of its snapshots replaces
    /// the one before, so Desk's own readings have a folder of their own, one for each account.
    public static func school(_ home: URL, _ account: SyncAccount) -> URL { home.appendingPathComponent("Schoology/" + (account.userId + "-" + account.host).filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "." }, isDirectory: true) }
    private static func bySignIn(_ home: URL, _ account: SyncAccount?) -> [URL] { account.map { [school(home, $0).appendingPathComponent("Grades", isDirectory: true)] } ?? [] }
    /// What this device can speak for: its own readings and those of the extension beside it.
    private static func here(_ home: URL, _ account: SyncAccount?) -> GradeSnapshot? { GradeShare.merged(([own(home), byExtension(home)] + bySignIn(home, account)).compactMap { GradeShare.read(in: $0) }.filter { $0.account == nil || $0.account == account }) }
    @discardableResult public static func eraseExtensionGrades(home: URL) -> Bool { GradeShare.erase(in: byExtension(home)) }

    /// The grades to show: for each course the newest reading, with every reading any of the devices recorded. `mine` false leaves this device's own out.
    public static func grades(home: URL, account: SyncAccount?, mine: Bool = true) -> GradeSnapshot? {
        let others = givers(home).map { given(home, by: $0) }
        let all = ((mine ? [own(home), byExtension(home)] + bySignIn(home, account) : []) + others).compactMap { GradeShare.read(in: $0) }.filter { $0.account == nil || $0.account == account }
        return GradeShare.merged(all + others.compactMap { f in (try? GradeHistory.read(in: f)).flatMap { GradeHistory.snapshot($0, account: account) } })
    }

    /// Sorts out what the first alpha mixed up: grades and scores from other devices that stood in the place of this device's own. Done when an
    /// account is opened, before anything new is read, and again before an exchange. Each step is marked done only after it is, so one that was
    /// broken off or could not be written is taken up again, and nothing is sent or read as this device's own meanwhile.
    @CoreActor public static func settle(_ store: Store, home: URL) throws {
        guard let m = try? memory(home) else { return }             // unreadable: `run` says so
        if let from = m.gradesFrom {
            if let s = GradeShare.read(in: own(home)) {
                if SharedSync.isReplica(from) {
                    guard GradeShare.write(s, to: given(home, by: from)), GradeShare.read(in: given(home, by: from)) != nil, GradeShare.erase(in: own(home)) else { throw StoreError("Grades from another device could not be moved to their own place. Nothing was sent.") }
                } else {                                            // nobody can say whose: kept, but neither shown nor sent
                    try FileManager.default.moveItem(at: GradeShare.file(in: own(home)), to: own(home).appendingPathComponent("unknown-device-\(Int(Date().timeIntervalSince1970 * 1000)).json"))
                }
            }
            try update(home) { $0.gradesFrom = nil }
        }
        if let old = m.scores {                                     // it could not tell them from this device's own; they come again
            try store.mutate { d in for m in old.values { for i in d.assignments.indices { if let id = d.assignments[i].schoologyID, let g = m[id], d.assignments[i].school?.grade == g { d.assignments[i].school?.grade = nil; d.assignments[i].school?.gradeAt = nil } } } }
            try update(home) { $0.scores = nil }
        }
    }

    /// Reads every other device's file, then writes this one's. `home` is the folder of this account's data.
    @CoreActor
    public func run(_ store: Store, via transport: SyncTransport, home: URL, now: Date = Date()) async throws -> Report {
        func still() throws { try Task.checkCancellation(); guard store.data.syncLink?.account == account else { throw StoreError("This account is not the one these changes belong to.") } }
        try still()
        try Self.settle(store, home: home)
        try showScores(in: store, home: home)
        var report = Report(), asked = Set<String>()
        let before = store.data
        let mine = store.replica + Self.suffix
        let names = try await transport.names().filter { $0.hasSuffix(Self.suffix) }
        try still()
        for name in names.sorted() where !name.hasPrefix("p-") && name != mine {
            let raw = try? await transport.read(name)
            try still()
            guard let raw, raw.count <= Self.maxBytes else { report.damaged += 1; continue }
            switch open(raw, "device") {
            case .foreign: report.foreign += 1
            case .damaged: report.damaged += 1
            case .ok(let plain):
                struct Version: Decodable { var v: Int }
                guard let version = try? JSONDecoder().decode(Version.self, from: plain) else { report.damaged += 1; continue }
                guard version.v == 1 else { report.newer += 1; continue }
                guard let e = try? JSONDecoder().decode(Envelope.self, from: plain), e.account == account, SharedSync.isReplica(e.replica) else { report.damaged += 1; continue }
                if e.replica == store.replica { continue }
                try take(e, into: store, home: home, now: now)
                asked.formUnion(e.resend ?? [])
                report.devices += 1; report.seen.append(Device(replica: e.replica, name: e.name ?? ""))
            }
        }
        try store.mutate(stamping: false) { ProjectSync.project(&$0, keys: nil, now: now); TaskSync.project(&$0, keys: nil, now: now); ProjectSync.offer(&$0, account: account.scope, replica: store.replica); DeviceSync.project(&$0, now: now); DeviceSync.offer(&$0, account: account.scope, replica: store.replica); LookSync.offer(&$0, account: account.scope, replica: store.replica); LookSync.project(&$0, now: now) }        // a course that has only now arrived
        var trial = store.data; if TaskSync.continueRepeats(&trial, now: now) { try store.mutate { _ = TaskSync.continueRepeats(&$0, now: now) } }
        try showScores(in: store, home: home)
        let (taken, broken) = try await pictures(store, home: home, names: Set(names), asked: asked, via: transport)
        report.pictures = taken
        try still()
        var after = store.data; after.syncLink?.lastExchange = before.syncLink?.lastExchange; after.syncLink?.modifiedAt = before.syncLink?.modifiedAt ?? now
        report.changed = after != before || report.pictures > 0
        // Written from what is true at that moment, and again if the student changed their answer about grades while it was on its way.
        for _ in 0..<5 {
            var e = try envelope(store.data, replica: store.replica, home: home); e.resend = broken.isEmpty ? nil : broken
            if let g = e.grades { try Self.update(home) { $0.sent = max($0.sent ?? 0, g.at); if !g.shared { $0.took = max($0.took ?? 0, g.at) }; if g.snapshot != nil { $0.gave = true } else if $0.gave == true, !g.shared { $0.gave = false } } }
            let answer = try Self.memory(home).mine
            let coder = JSONEncoder(); coder.outputFormatting = .sortedKeys
            let plain = try coder.encode(e), said = Self.digest(key.bytes + plain), last = try Self.memory(home)
            // The file is looked at as well: one that arrived cut short, or was put back from an older copy, is written again.
            var isThere = last.said == said && last.file != nil && names.contains(mine)
            if isThere { let lies = try? await transport.read(mine); isThere = lies.map(Self.digest) == last.file }
            if !isThere {
                let sealed = try seal(plain, "device"); try await transport.write(mine, sealed)
                try Self.update(home) { $0.said = said; $0.file = Self.digest(sealed) }
            }
            if try Self.memory(home).mine == answer { break }
            try still()
        }
        return report
    }

    /// Puts the scores other devices share now onto the assignments, and takes off those they no longer do. This device's own are not touched,
    /// also not one from an earlier version that did not say when it was read, however equal it is to a shared one: every released Nexus Desk has those.
    @CoreActor private func showScores(in store: Store, home: URL) throws {
        let m = try Self.memory(home), given = m.refuses == true ? [:] : m.given ?? [:]
        func shared(_ a: Assignment) -> SharedScore? {
            guard let id = a.schoologyID, let best = given.compactMap({ r, s in s[id].map { (r, $0) } }).max(by: { ($0.1.at, $0.0) < ($1.1.at, $1.0) }) else { return nil }
            return SharedScore(grade: best.1.grade, at: Date(timeIntervalSince1970: best.1.at / 1000), from: best.0)
        }
        let wrong = store.data.assignments.indices.filter { store.data.assignments[$0].school?.shared != shared(store.data.assignments[$0]) }
        guard !wrong.isEmpty else { return }
        try store.mutate(stamping: false) { d in for i in wrong { let s = shared(d.assignments[i]); if s != nil, d.assignments[i].school == nil { d.assignments[i].school = SchoologyInfo() }; d.assignments[i].school?.shared = s } }
    }
    /// What this device read itself, for the others. A score that does not say when it was read is from an earlier version, which could not tell
    /// whose it was: it waits until Schoology is read here again.
    private func scores(_ data: AppData) -> [String: Score] {
        var out: [String: Score] = [:]
        for a in data.assignments where a.deletedAt == nil { if let id = a.schoologyID, let s = a.school, let g = s.grade, let at = s.gradeAt { out[id] = Score(grade: g, at: at.timeIntervalSince1970 * 1000) } }
        return out
    }
    /// Another device's word is not trusted for size or shape.
    private static func checked(_ s: [String: Score]) -> [String: Score] {
        Dictionary(uniqueKeysWithValues: s.filter { ExtensionImport.validID($0.key) != nil && !$0.value.grade.isEmpty && $0.value.at.isFinite }.prefix(ExtensionImport.maxItems).map { ($0.key, Score(grade: String($0.value.grade.prefix(60)), at: $0.value.at)) })
    }

    /// Files one device's news in one step: nothing here waits.
    @CoreActor private func take(_ e: Envelope, into store: Store, home: URL, now: Date) throws {
        // The zone before anything written in it.
        if let z = e.zone { try store.mutate(stamping: false) { SchoolTime.adopt(z, in: &$0, now: now) } }
        // Schoolwork first: marks and looks need the work and the courses to be there.
        // A clock that was ahead and has been put right is listened to again at once, not when its old time comes round.
        let taken = try Self.memory(home).work[e.replica] ?? 0
        if var w = e.work, w.readAt > taken || taken > now.timeIntervalSince1970 * 1000 && w.readAt != taken {
            // Whichever device read Schoology last is right. An older reading never undoes a newer one; it only fills in what a newer but
            // incomplete one did not reach.
            // Scores come by themselves, from the device that read them. One in here (the first alpha did that) has no known reader.
            for i in w.payload.assignments.indices { w.payload.assignments[i].grade = nil }
            let own = Self.lastRead(store.data), at = min(now, Date(timeIntervalSince1970: w.readAt / 1000))       // a clock that is ahead is not the last word
            if min(w.readAt, now.timeIntervalSince1970 * 1000) > (own.map { $0.date.timeIntervalSince1970 * 1000 } ?? 0) {
                try store.mutate { d in ExtensionImport.apply(w.payload, to: &d, now: at) }
            } else if own?.complete == false {
                var rest = w.payload; let held = Set(store.data.assignments.compactMap(\.schoologyID))
                rest.assignments.removeAll { $0.schoologyId.map(held.contains) ?? true }; rest.complete = false
                if !rest.assignments.isEmpty { try store.mutate { d in ExtensionImport.apply(rest, to: &d, now: at) } }
            }
            try Self.update(home) { $0.work[e.replica] = w.readAt }
        }
        try store.mutate { d in SharedSync.receive(SyncBatch(account: account, replica: e.replica, link: false, values: e.values), in: &d, replica: store.replica, now: now) }
        for (r, at) in e.takenBack ?? [:] where r != store.replica { try Self.takeBack(r, at, home: home) }
        if let g = e.grades, !g.shared { try Self.takeBack(e.replica, g.at, home: home) }
        for (r, g) in e.records ?? [:] where r != store.replica { try Self.file(g, of: r, home: home) }
        let m = try Self.memory(home)
        // Before the grade report, which may be missing. A file older than what this device last said about grades is not listened to.
        if let g = e.grades, g.at >= (m.grades[e.replica] ?? 0) {
            let now = g.shared && m.refuses != true ? Self.checked(e.scores ?? [:]) : nil
            if m.given?[e.replica] != now { try Self.update(home) { $0.given = $0.given ?? [:]; $0.given?[e.replica] = now } }
        }
        if let g = e.grades, g.at > (m.grades[e.replica] ?? 0) {
            let folder = Self.given(home, by: e.replica)
            if g.shared {
                // Not wanted here, not sent with it, or not kept: not remembered as taken, so it can still be had later.
                guard m.refuses != true, var snap = g.snapshot.flatMap({ try? JSONEncoder().encode($0) }).flatMap(GradeShare.validate) else { return }
                snap.account = account
                guard GradeShare.write(snap, to: folder) else { return }
            } else { guard GradeShare.erase(in: folder) else { return }}       // asked again next time
            try Self.update(home) { $0.grades[e.replica] = g.at }
        }
    }

    static func lastRead(_ data: AppData) -> (date: Date, complete: Bool)? {
        data.syncRuns.filter { $0.source == .browserExtension && $0.status != .failed }.max { $0.date < $1.date }.map { ($0.date, $0.status == .success) }
    }

    func envelope(_ data: AppData, replica: String, home: URL) throws -> Envelope {
        let memory = try Self.memory(home); var grades = memory.mine
        // Only grades this device read itself are passed on; what another device gave is that device's to share.
        if grades?.shared == true, let held = Self.here(home, account) {
            let at = max(grades?.at ?? 0, held.at)
            grades?.snapshot = held; grades?.at = max(at, (memory.sent ?? 0) + (memory.gave == true ? 0 : 1))
        } else if grades?.shared == true, memory.gave != nil, !([Self.own(home), Self.byExtension(home)] + Self.bySignIn(home, account)).contains(where: { FileManager.default.fileExists(atPath: GradeShare.file(in: $0).path) }) {
            // Erased or withdrawn here (the extension can do that): the others erase theirs, and get them again if they come back.
            grades = Grades(shared: false, at: max(grades?.at ?? 0, (memory.sent ?? 0) + (memory.gave == true ? 1 : 0)), snapshot: nil)
        }
        let work = Self.lastRead(data).map { last in
            var p = SchoolExport.payload(data, account: account, at: last.date); p.complete = last.complete
            return Work(readAt: last.date.timeIntervalSince1970 * 1000, payload: p)
        }
        var records = memory.refuses == true ? [:] : try Self.records(home)
        if grades?.shared == true {
            var list = try GradeHistory.read(in: Self.own(home))
            if list.isEmpty, let s = GradeShare.read(in: Self.own(home)), s.account == nil || s.account == account { list = s.courses.sorted { $0.key < $1.key }.flatMap { id, c in c.series.compactMap { $0.count == 2 ? GradeReading(course: id, period: "", letter: "", pct: $0[1], at: $0[0]) : nil } } }
            // Two readers on one Mac: a moment both know is one reading.
            let both = try Self.bySignIn(home, account).flatMap { try GradeHistory.read(in: $0) }, known = Set(list.map { "\($0.course) \($0.at)" })
            if !both.isEmpty { list = (list + both.filter { !known.contains("\($0.course) \($0.at)") }).sorted { $0.at < $1.at } }
            if !list.isEmpty { records[replica] = GradeRecord(since: max(memory.mine?.at ?? 0, (memory.took ?? -1) + 1), list: list) }
        }
        return Envelope(replica: replica, name: name.map(Device.tidy), account: account, values: data.sharedValues.filter { $0.account == account.scope }.map(\.wire), grades: grades, work: work, scores: grades?.shared == true ? scores(data) : nil, records: records.isEmpty ? nil : records, takenBack: memory.takenBack.flatMap { $0.isEmpty ? nil : $0 }, zone: SchoolTime.known(data.preferences))
    }

    /// A picture's file is named so that only this account's own devices know which picture it is, and two accounts in one folder never share a file.
    func pictureName(_ id: String) -> String {
        let code = HMAC<SHA256>.authenticationCode(for: Data("\(account.scope)|picture|\(id)".utf8), using: SymmetricKey(data: key.bytes))
        return "p-" + Data(code).prefix(16).map { String(format: "%02x", $0) }.joined() + Self.suffix
    }
    /// Each picture is carried once and checked against its content by whoever takes it. Returns how many came and which were found broken.
    @CoreActor private func pictures(_ store: Store, home: URL, names: Set<String>, asked: Set<String>, via transport: SyncTransport) async throws -> (Int, [String]) {
        let folder = home.appendingPathComponent("Assets", isDirectory: true)
        let wanted = store.data.picturesInUse
        var taken = 0, broken: [String] = []
        for id in wanted.sorted() {
            let name = pictureName(id)
            if let held = AssetStore.read(id, in: folder) {
                if !names.contains(name) || asked.contains(id), let sealed = try? seal(Data(held.utf8), name) { try? await transport.write(name, sealed) }
            } else if names.contains(name) {
                let raw = try? await transport.read(name)
                try Task.checkCancellation()
                guard let raw, raw.count <= Self.maxBytes else { continue }
                if case .ok(let plain) = open(raw, name), let text = String(data: plain, encoding: .utf8), AssetStore.id(of: text) == id {
                    var kept = AssetStore.store(text, in: folder, owner: account.scope); if kept == .full, AssetStore.makeRoom(for: text.utf8.count, in: folder, keeping: wanted) { kept = AssetStore.store(text, in: folder, owner: account.scope) }
                    if kept == .stored { taken += 1 }
                } else { broken.append(id) }
            }
            try Task.checkCancellation()
        }
        return (taken, broken)
    }
}

/// Schoolwork as this device last read it, written the way the extension writes it, so another device files it by the same rules and nothing is doubled.
/// Scores are left out: this work may be passed on by devices that did not read them.
public enum SchoolExport {
    public static func payload(_ data: AppData, account: SyncAccount, at: Date) -> ImportPayload {
        let iso = ISO8601DateFormatter()
        let numbers = Dictionary(data.courses.compactMap { c in c.schoologyIDs?.first.map { (c.id, ($0, c.name)) } }, uniquingKeysWith: { a, _ in a })
        let items: [ImportPayload.Item] = data.assignments.filter { $0.deletedAt == nil && $0.schoologyID != nil && $0.sources[SyncSource.browserExtension.rawValue] != nil }.prefix(ExtensionImport.maxItems).map { a in
            // What Schoology said, not what was edited here: an edit on one device is not the school's word.
            let s = a.sources[SyncSource.browserExtension.rawValue]!, course = a.courseID.flatMap { numbers[$0] }
            var i = ImportPayload.Item(title: s.title ?? a.title)
            i.schoologyId = a.schoologyID; i.courseName = course?.1 ?? s.courseName ?? a.courseName; i.courseId = a.school?.courseID ?? course?.0
            // As it was written, wherever the school is: a moment worked out here would carry this device's idea of the zone to the others.
            i.due = s.exact != true && s.wall != nil ? s.wall : s.due.map { $0.hasTime ? iso.string(from: $0.date) : DueDate.day($0.date, hasTime: false, calendar: .current).description }
            i.dueLocal = s.exact == true ? s.wall : nil
            i.dueText = s.dueText; i.description = s.details; i.url = s.url ?? a.url; i.resources = s.resources; i.overdue = s.outstanding
            i.kind = a.school?.kind; i.host = a.school?.host; i.folder = a.school?.folder; i.category = a.school?.category; i.period = a.school?.period
            i.submission = a.school?.submission?.rawValue; i.missing = a.school?.reportedMissing; i.settled = a.school?.reportedSettled
            i.descriptionComplete = s.detailsComplete; i.checkedAt = a.school?.checkedAt.map(iso.string)
            return i
        }
        let courses = data.courses.filter { !$0.archived }.flatMap { c in (c.schoologyIDs ?? []).map { ImportPayload.CourseInfo(id: $0, name: c.name, section: nil, complete: c.scanComplete, scannedAt: c.lastScannedAt.map(iso.string), warnings: nil) } }
        return ImportPayload(format: ImportPayload.formatName, formatVersion: ImportPayload.formatVersion, parserVersion: nil, complete: true, warnings: nil, courses: courses, assignments: items, account: account, schoolTimeZone: data.preferences.schoolTimeZoneGuessed == true ? nil : data.preferences.schoolTimeZone)
    }
}
