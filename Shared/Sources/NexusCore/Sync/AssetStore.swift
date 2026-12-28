import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif

/// Pictures that belong to courses (covers, animated GIFs), shared with the extension by content (sync protocol 3).
///
/// An asset is a data URL named by the first 12 bytes of its SHA-256, written as 24 hex digits: the same picture is the same
/// asset in both products, so it is stored once and a transfer can be checked by the receiver. Pictures cross in parts under
/// Chrome's message limits. The bridge only stages what the extension sends in the inbox; Nexus Desk checks and files it.
public enum AssetStore {
    /// Same ceilings as the extension: a GIF is kept byte for byte up to 2 MB (about 2.8 M characters as base64).
    public static let maxChars = 2_800_000
    public static let partChars = 400_000
    public static let maxParts = 8
    /// What Desk keeps in total. A full store refuses new pictures and says so; it never removes one.
    public static let budgetBytes = 64 * 1024 * 1024

    public static func isID(_ id: String) -> Bool { id.range(of: "^[a-f0-9]{24}$", options: .regularExpression) != nil }

    public static func id(of dataURL: String) -> String {
        SHA256.hash(data: Data(dataURL.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
    }

    /// Whether this is a picture Desk may keep: an image data URL of a kind the extension also keeps, whose bytes match its type.
    public static func isPicture(_ s: String) -> Bool {
        guard s.utf8.count <= maxChars, let comma = s.firstIndex(of: ","),
              String(s[..<comma]).range(of: "^data:image/(png|jpeg|gif|webp);base64$", options: .regularExpression) != nil else { return false }
        let head = Data(base64Encoded: String(s[s.index(after: comma)...].prefix(32)).padding(toLength: 32, withPad: "A", startingAt: 0).replacingOccurrences(of: "=", with: "A")) ?? Data()
        let b = [UInt8](head)
        let kind: String
        if b.starts(with: [0x89, 0x50, 0x4E, 0x47]) { kind = "png" }
        else if b.starts(with: [0xFF, 0xD8, 0xFF]) { kind = "jpeg" }
        else if b.starts(with: [0x47, 0x49, 0x46, 0x38]) { kind = "gif" }
        else if b.count >= 12, b.starts(with: [0x52, 0x49, 0x46, 0x46]), Array(b[8..<12]) == [0x57, 0x45, 0x42, 0x50] { kind = "webp" }
        else { return false }
        return s.hasPrefix("data:image/\(kind);")
    }

    public static var assetsFolder: URL { AppPaths.root.appendingPathComponent("Assets", isDirectory: true) }
    static func staging(_ inbox: URL) -> URL { inbox.appendingPathComponent("Assets", isDirectory: true) }

    // MARK: Whose pictures

    // The store is shared by content, so who may be offered a picture is recorded next to it (`<id>.owners`). Three states are told
    // apart, never guessed:
    //   shared  a picture chosen in Desk, marked on purpose; offered to whoever is linked;
    //   owned   a picture an account's extension sent; offered only to the accounts on its list;
    //   unknown no record, or a record that cannot be read (an older build, an interrupted write, damage). Kept and shown in Desk,
    //           but offered to nobody until an account proves it holds the picture by sending it again, which makes it theirs.
    public enum Access: Equatable { case shared, owned([String]), unknown }

    private struct Record: Codable { var v: Int = 1; var shared: Bool?; var owners: [String]? }

    static func access(of id: String, in folder: URL) -> Access {
        let file = folder.appendingPathComponent(id + ".owners")
        guard FileManager.default.fileExists(atPath: file.path) else { return .unknown }
        guard let d = try? BoundedFile.read(file, limit: 20_000) else { return .unknown }
        if let r = try? JSONDecoder().decode(Record.self, from: d), r.v == 1 {
            if r.shared == true { return .shared }
            if let o = r.owners, !o.isEmpty, o.count <= 20 { return .owned(o) }
            return .unknown
        }
        if let list = try? JSONDecoder().decode([String].self, from: d), !list.isEmpty, list.count <= 20 { return .owned(list) }   // the first development format
        return .unknown
    }
    /// The accounts a picture is filed for (nil unless it is owned).
    static func owners(of id: String, in folder: URL) -> [String]? {
        if case .owned(let list) = access(of: id, in: folder) { return list }
        return nil
    }
    static func mayServe(_ id: String, to scope: String?, in folder: URL) -> Bool {
        switch access(of: id, in: folder) {
        case .shared: return scope != nil
        case .owned(let list): return scope.map(list.contains) ?? false
        case .unknown: return false
        }
    }
    /// Writes the record; false when it could not be written (the caller then does not keep what it could not label).
    @discardableResult
    private static func write(_ access: Access, for id: String, in folder: URL) -> Bool {
        let record: Record
        switch access {
        case .shared: record = Record(shared: true, owners: nil)
        case .owned(let list): record = Record(shared: nil, owners: Array(list.suffix(20)))
        case .unknown: return true
        }
        let file = folder.appendingPathComponent(id + ".owners")
        do {
            try FilePermissions.createPrivateDirectory(folder)
            try JSONEncoder().encode(record).write(to: file, options: .atomic)
            FilePermissions.restrict(file)
            return true
        } catch { return false }
    }
    /// An account proves it holds a picture: it becomes (or stays) theirs. A shared picture stays shared; an unreadable or missing
    /// record is replaced by this one account, which is the only claim that can be trusted.
    @discardableResult
    private static func claim(_ scope: String, _ id: String, in folder: URL) -> Bool {
        switch access(of: id, in: folder) {
        case .shared: return true
        case .owned(let list): return list.contains(scope) ? true : write(.owned(list + [scope]), for: id, in: folder)
        case .unknown: return write(.owned([scope]), for: id, in: folder)
        }
    }
    static func removeRecord(_ id: String, in folder: URL) { try? FileManager.default.removeItem(at: folder.appendingPathComponent(id + ".owners")) }

    // MARK: Kept pictures

    public static func ids(in folder: URL = assetsFolder) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).filter { $0.hasSuffix(".txt") && isID(String($0.dropLast(4))) }.map { String($0.dropLast(4)) }.sorted()
    }
    public static func read(_ id: String, in folder: URL = assetsFolder) -> String? {
        guard isID(id), let data = try? BoundedFile.read(folder.appendingPathComponent(id + ".txt"), limit: maxChars + 100) else { return nil }
        return String(data: data, encoding: .utf8)
    }
    public static func usedBytes(in folder: URL = assetsFolder) -> Int {
        ids(in: folder).reduce(0) { $0 + ((try? FileManager.default.attributesOfItem(atPath: folder.appendingPathComponent($1 + ".txt").path)[.size] as? Int) ?? 0) }
    }
    /// Only when a new picture would not fit: those that nothing shows any more go, longest unused first, until there is room. What is in use, and what came
    /// in the last day (its course may not have arrived yet), stays; so does whatever an account sent, for it may show it still. Nothing goes when it would not be enough.
    public static func makeRoom(for bytes: Int, in folder: URL = assetsFolder, keeping inUse: Set<String>, now: Date = Date()) -> Bool {
        let all = ids(in: folder).filter { !inUse.contains($0) && access(of: $0, in: folder) == .shared }.compactMap { id -> (id: String, size: Int, at: Date)? in
            let f = folder.appendingPathComponent(id + ".txt"); guard let a = try? FileManager.default.attributesOfItem(atPath: f.path), let n = a[.size] as? Int, let t = a[.modificationDate] as? Date, now.timeIntervalSince(t) > 86_400 else { return nil }; return (id, n, t) }.sorted { ($0.at, $0.id) < ($1.at, $1.id) }
        var need = usedBytes(in: folder) + bytes - budgetBytes; guard need > 0 else { return true }; guard all.reduce(0, { $0 + $1.size }) >= need else { return false }
        for p in all where need > 0 { if (try? FileManager.default.removeItem(at: folder.appendingPathComponent(p.id + ".txt"))) != nil { removeRecord(p.id, in: folder); need -= p.size } }
        return need <= 0
    }
    public enum Outcome: Equatable { case stored, already, refused, full }
    /// Keeps a picture under its own name once its content is checked. Never replaces or removes another. `owner` nil means the
    /// picture was chosen in Desk and is shared on purpose; with an owner it is filed for that account. A picture is never kept
    /// without the record that says which: when the record cannot be written the picture is not kept either.
    @discardableResult
    public static func store(_ dataURL: String, in folder: URL = assetsFolder, owner: String? = nil) -> Outcome {
        store(dataURL, in: folder, access: owner.map { .owned([$0]) } ?? .shared)
    }
    @discardableResult
    static func store(_ dataURL: String, in folder: URL, access wanted: Access) -> Outcome {
        guard isPicture(dataURL) else { return .refused }
        let id = id(of: dataURL), file = folder.appendingPathComponent(id + ".txt")
        if FileManager.default.fileExists(atPath: file.path) {
            switch wanted {
            case .owned(let list): for o in list { if !claim(o, id, in: folder) { return .refused } }
            case .shared: if case .unknown = access(of: id, in: folder) { write(.shared, for: id, in: folder) }   // chosen here too: now said so
            case .unknown: break
            }
            return .already
        }
        guard usedBytes(in: folder) + dataURL.utf8.count <= budgetBytes else { return .full }
        let hadRecord: Bool = { if case .unknown = access(of: id, in: folder) { return false } else { return true } }()
        // The record comes first: a picture without one would be unknown. An orphaned record is harmless (only .txt files are pictures).
        if !hadRecord, !write(wanted, for: id, in: folder) { return .refused }
        do {
            try FilePermissions.createPrivateDirectory(folder)
            try Data(dataURL.utf8).write(to: file, options: .atomic)
            FilePermissions.restrict(file)
            if case .owned(let list) = wanted { for o in list where !claim(o, id, in: folder) { try? FileManager.default.removeItem(at: file); return .refused } }
            return .stored
        } catch {
            if !hadRecord { removeRecord(id, in: folder) }
            return .refused
        }
    }

    // MARK: What the bridge does for the extension

    public struct Part: Codable, Equatable {
        public var id: String
        public var part: Int
        public var parts: Int
        public var data: String
    }

    /// One part of a kept picture, for the extension to fetch.
    static func part(_ id: String, _ index: Int, in folder: URL = assetsFolder, staged inbox: URL, for scope: String? = nil) -> Part? {
        let whole: String
        if let kept = read(id, in: folder) { guard mayServe(id, to: scope, in: folder) else { return nil }; whole = kept }
        else if let waiting = stagedWhole(id, inbox) { guard mayServe(id, to: scope, in: staging(inbox)) else { return nil }; whole = waiting }
        else { return nil }
        let n = max(1, (whole.count + partChars - 1) / partChars)
        guard (0..<n).contains(index) else { return nil }
        let from = whole.index(whole.startIndex, offsetBy: index * partChars)
        let to = whole.index(from, offsetBy: min(partChars, whole.distance(from: from, to: whole.endIndex)))
        return Part(id: id, part: index, parts: n, data: String(whole[from..<to]))
    }
    private static func stagedWhole(_ id: String, _ inbox: URL) -> String? {
        guard let d = try? BoundedFile.read(staging(inbox).appendingPathComponent(id + ".txt"), limit: maxChars + 100) else { return nil }
        return String(data: d, encoding: .utf8)
    }

    /// Everything the app holds or has been sent and not yet filed.
    static func held(inbox: URL, in folder: URL = assetsFolder, for scope: String? = nil) -> [String] {
        let waiting = ((try? FileManager.default.contentsOfDirectory(atPath: staging(inbox).path)) ?? []).filter { $0.hasSuffix(".txt") }.map { String($0.dropLast(4)) }.filter(isID)
        return Array(Set(ids(in: folder).filter { mayServe($0, to: scope, in: folder) } + waiting.filter { mayServe($0, to: scope, in: staging(inbox)) })).sorted()
    }

    /// Takes one part of a picture the extension sends. Parts wait in the inbox; the last one assembles the whole, which must
    /// be a real picture of that name, and is staged for the app to file. Returns false for anything that does not check out.
    static func receive(_ p: Part, inbox: URL, owner: String? = nil) -> Bool {
        guard isID(p.id), (1...maxParts).contains(p.parts), (0..<p.parts).contains(p.part), p.data.count <= partChars,
              p.data.range(of: "^[A-Za-z0-9+/=:;,\\-]*$", options: .regularExpression) != nil else { return false }
        let folder = staging(inbox)
        do {
            try FilePermissions.createPrivateDirectory(inbox)
            try FilePermissions.createPrivateDirectory(folder)
            let piece = folder.appendingPathComponent("\(p.id).\(p.part)of\(p.parts).part")
            try Data(p.data.utf8).write(to: piece, options: .atomic)
            FilePermissions.restrict(piece)
            var whole = ""
            for i in 0..<p.parts {
                guard let d = try? BoundedFile.read(folder.appendingPathComponent("\(p.id).\(i)of\(p.parts).part"), limit: partChars + 100),
                      let s = String(data: d, encoding: .utf8) else { return true }     // not all here yet
                whole += s
            }
            for i in 0..<p.parts { try? FileManager.default.removeItem(at: folder.appendingPathComponent("\(p.id).\(i)of\(p.parts).part")) }
            guard id(of: whole) == p.id, isPicture(whole) else { return false }
            let file = folder.appendingPathComponent(p.id + ".txt")
            // Staged pictures are labelled too (the sender, or nothing when no account is linked: then it stays unknown and is refused above).
            let had: Bool = { if case .unknown = access(of: p.id, in: folder) { return false } else { return true } }()
            guard let owner, claim(owner, p.id, in: folder) else { return false }
            do {
                try Data(whole.utf8).write(to: file, options: .atomic)
                FilePermissions.restrict(file)
            } catch { if !had { removeRecord(p.id, in: folder) }; return false }
            return true
        } catch { return false }
    }

    /// Files what the bridge staged. Anything that does not check out is dropped; a picture there is no room for stays
    /// staged (the extension keeps its own copy) and is reported so the app can say so.
    @discardableResult
    public static func drain(inbox: URL, into folder: URL = assetsFolder) -> (stored: Int, full: Int) {
        var stored = 0, full = 0
        let staged = staging(inbox)
        for name in (try? FileManager.default.contentsOfDirectory(atPath: staged.path)) ?? [] {
            let file = staged.appendingPathComponent(name)
            if name.hasSuffix(".part") {
                // an unfinished transfer is dropped when it has been left a day
                if let m = (try? FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate]) as? Date, Date().timeIntervalSince(m) > 86_400 { try? FileManager.default.removeItem(at: file) }
                continue
            }
            if name.hasSuffix(".owners") {      // a label belongs to its picture; one left without a picture is dropped
                let id = String(name.dropLast(7))
                if !FileManager.default.fileExists(atPath: staged.appendingPathComponent(id + ".txt").path) { try? FileManager.default.removeItem(at: file) }
                continue
            }
            guard name.hasSuffix(".txt"), isID(String(name.dropLast(4))),
                  let d = try? BoundedFile.read(file, limit: maxChars + 100), let s = String(data: d, encoding: .utf8) else { try? FileManager.default.removeItem(at: file); continue }
            let id = String(name.dropLast(4)), sender = owners(of: id, in: staged)
            // A staged picture nobody can vouch for (no sender recorded) is dropped: the extension still has its own copy and sends it again.
            guard let sender, !sender.isEmpty else { try? FileManager.default.removeItem(at: file); try? FileManager.default.removeItem(at: staged.appendingPathComponent(id + ".owners")); continue }
            switch store(s, in: folder, access: .owned(sender)) {
            case .stored: stored += 1
            case .already: break
            case .refused:
                // Not a picture: gone. A picture whose label could not be written stays staged and is tried again.
                if isPicture(s) { continue }
            case .full: full += 1; continue
            }
            try? FileManager.default.removeItem(at: file)
            try? FileManager.default.removeItem(at: staged.appendingPathComponent(id + ".owners"))
        }
        return (stored, full)
    }
}
