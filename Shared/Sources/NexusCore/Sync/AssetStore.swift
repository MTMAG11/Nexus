import Foundation
import CryptoKit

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

    // A picture that arrives from the extension is filed with the account that sent it (`<id>.owners`, a list of account scopes).
    // The store itself is shared by content, so this is what keeps one account's pictures from being listed to or fetched by
    // another account that is linked later. A picture with no owners file was chosen in Desk and is shared with whoever is linked.
    static func owners(of id: String, in folder: URL) -> [String]? {
        guard let d = try? BoundedFile.read(folder.appendingPathComponent(id + ".owners"), limit: 20_000),
              let list = try? JSONDecoder().decode([String].self, from: d) else { return nil }
        return list
    }
    static func mayServe(_ id: String, to scope: String?, in folder: URL) -> Bool {
        guard let scope else { return true }
        guard let list = owners(of: id, in: folder) else { return true }
        return list.contains(scope)
    }
    private static func addOwner(_ scope: String, to id: String, in folder: URL) {
        var list = owners(of: id, in: folder) ?? []
        guard !list.contains(scope) else { return }
        list = (list + [scope]).suffix(20).map { $0 }
        let file = folder.appendingPathComponent(id + ".owners")
        try? JSONEncoder().encode(list).write(to: file, options: .atomic)
        FilePermissions.restrict(file)
    }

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
    public enum Outcome: Equatable { case stored, already, refused, full }
    /// Keeps a picture under its own name once its content is checked. Never replaces or removes another.
    @discardableResult
    public static func store(_ dataURL: String, in folder: URL = assetsFolder, owner: String? = nil) -> Outcome {
        guard isPicture(dataURL) else { return .refused }
        let id = id(of: dataURL), file = folder.appendingPathComponent(id + ".txt")
        if FileManager.default.fileExists(atPath: file.path) { if owner != nil, owners(of: id, in: folder) != nil { addOwner(owner!, to: id, in: folder) }; return .already }
        guard usedBytes(in: folder) + dataURL.utf8.count <= budgetBytes else { return .full }
        do {
            try FilePermissions.createPrivateDirectory(folder)
            try Data(dataURL.utf8).write(to: file, options: .atomic)
            FilePermissions.restrict(file)
            if let owner { addOwner(owner, to: id, in: folder) }
            return .stored
        } catch { return .refused }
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
        guard mayServe(id, to: scope, in: folder), mayServe(id, to: scope, in: staging(inbox)), let whole = read(id, in: folder) ?? stagedWhole(id, inbox) else { return nil }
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
            try Data(whole.utf8).write(to: file, options: .atomic)
            FilePermissions.restrict(file)
            if let owner { addOwner(owner, to: p.id, in: folder) }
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
            guard name.hasSuffix(".txt"), isID(String(name.dropLast(4))),
                  let d = try? BoundedFile.read(file, limit: maxChars + 100), let s = String(data: d, encoding: .utf8) else { try? FileManager.default.removeItem(at: file); continue }
            let id = String(name.dropLast(4)), sender = owners(of: id, in: staged)
            switch store(s, in: folder) {
            case .stored:
                stored += 1; try? FileManager.default.removeItem(at: file)
                for o in sender ?? [] { addOwner(o, to: id, in: folder) }
            case .already:
                // A picture Desk already holds with owners gains this sender; one with none (chosen in Desk) stays shared.
                if owners(of: id, in: folder) != nil { for o in sender ?? [] { addOwner(o, to: id, in: folder) } }
                try? FileManager.default.removeItem(at: file)
            case .refused: try? FileManager.default.removeItem(at: file)
            case .full: full += 1; continue
            }
            try? FileManager.default.removeItem(at: staged.appendingPathComponent(id + ".owners"))
        }
        return (stored, full)
    }
}
