import Foundation

/// What an extension that runs inside this app keeps for itself: notes, bookmarks, its settings, grades typed in by hand. It is held as the extension's own
/// backup file (docs/backup.md), in the account's folder. `kept` is the last one the extension gave; `waiting` are ones to be put back, each until the
/// extension says it has done so, so a phone that is switched off in between loses nothing and putting one back twice changes nothing.
public struct ExtensionKeeping {
    public struct Waiting: Codable, Equatable { public var id: String, prefer: String, text: String }
    public static let maxBytes = 30_000_000
    let folder: URL
    public init(_ home: URL) { folder = home.appendingPathComponent("Extension", isDirectory: true) }
    private var kept: URL { folder.appendingPathComponent("kept.json") }
    private func isFor(_ id: String) -> URL { folder.appendingPathComponent("waiting-\(id).json") }
    private static func open(_ text: String) -> [String: Any]? {
        guard text.utf8.count <= maxBytes, let o = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any], o["format"] as? String == "nexus-extension-backup", o["accounts"] is [[String: Any]] else { return nil }; return o
    }
    /// Whose things a file holds. Nil when it is no backup of the extension's.
    public static func owners(of text: String) -> [String]? { (open(text)?["accounts"] as? [[String: Any]])?.compactMap { $0["scope"] as? String } }
    /// The same file with one person's things only: each account in this app has an extension of its own. Nil when they are not in it.
    public static func only(_ who: SyncAccount, in text: String) -> String? {
        guard var o = open(text), let mine = (o["accounts"] as? [[String: Any]])?.filter({ $0["scope"] as? String == who.scope }), !mine.isEmpty else { return nil }
        o["accounts"] = mine; return (try? JSONSerialization.data(withJSONObject: o, options: .sortedKeys)).map { String(decoding: $0, as: UTF8.self) }
    }
    public static func recordsGrades(_ text: String) -> Bool { ((open(text)?["settings"] as? [String: Any])?["features"] as? [String: Any])?["gradeHistory"] as? Bool == true }
    /// Every grade the extension read from Schoology and when. Ones typed in by hand are not readings and stay the extension's.
    public static func readings(of who: SyncAccount, in text: String) -> [GradeReading] {
        let a = (open(text)?["accounts"] as? [[String: Any]])?.first { $0["scope"] as? String == who.scope }
        return ((a?["data"] as? [String: Any])?["gradeHistory"] as? [[String: Any]] ?? []).compactMap { e in
            guard e["src"] as? String == "schoology", e["gap"] as? Bool != true, let c = e["c"] as? String, let at = e["at"] as? Double else { return nil }
            let r = GradeReading(course: c, period: e["p"] as? String ?? "", letter: e["l"] as? String ?? "", pct: e["pct"] as? Double, at: at); return r.isSound ? r : nil
        }
    }

    private func write(_ d: Data, _ u: URL) throws { try FilePermissions.createPrivateDirectory(folder); try d.write(to: u, options: .atomic); FilePermissions.restrict(u) }
    /// What the extension gave, for the next backup.
    public func save(_ text: String, for who: SyncAccount) throws { guard Self.owners(of: text) == [who.scope] else { throw StoreError("That is not this account's.") }; try write(Data(text.utf8), kept) }
    /// `prefer`: whose word counts where the two differ, "file" or "here" (the newer of the two).
    public func put(_ text: String, prefer: String, for who: SyncAccount) throws {
        guard let mine = Self.only(who, in: text) else { throw StoreError("That file belongs to another Schoology account. Open or add that account first.") }
        guard !queue.contains(where: { $0.text == mine }) else { return }
        let last = queue.compactMap { Int($0.id) }.max() ?? 0, id = String(max(last + 1, Int(Date().timeIntervalSince1970 * 1000)))
        try write(try JSONEncoder().encode(Waiting(id: id, prefer: prefer, text: mine)), isFor(id))
    }
    private var queue: [Waiting] { ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).filter { $0.lastPathComponent.hasPrefix("waiting-") }.compactMap { try? JSONDecoder().decode(Waiting.self, from: Data(contentsOf: $0)) }.sorted { $0.id < $1.id } }
    public var waiting: Waiting? { queue.first }
    private static func isName(_ id: String) -> Bool { !id.isEmpty && id.allSatisfy(\.isNumber) }
    public func done(_ id: String) { if Self.isName(id) { try? FileManager.default.removeItem(at: isFor(id)) } }
    /// Not taken: set aside, so it is neither tried for ever nor lost.
    public func refused(_ id: String) { if Self.isName(id) { try? FileManager.default.moveItem(at: isFor(id), to: folder.appendingPathComponent("refused-\(id).json")) } }
    /// Everything a backup has to hold: what was given last, and what has not been put back yet.
    public var all: [String] { ((try? String(contentsOf: kept, encoding: .utf8)).map { [$0] } ?? []) + queue.map(\.text) }
}
