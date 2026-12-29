import Foundation
import NexusCore

/// Nexus on this phone answering Nexus Extension on this phone, in the words the extension already uses with Nexus Desk (docs/integration.md). This app is
/// then the one place where both meet, and what it learns goes on to the other devices with everything else (docs/sync.md): there is no second exchange.
extension MobileModel {
    private static let shelf = ExtensionShelf(group: Bundle.main.object(forInfoDictionaryKey: "NexusGroup") as? String, part: Bundle.main.object(forInfoDictionaryKey: "NexusPart") as? String)
    private var isShared: Bool { book.current.map { $0.kind != .sample } ?? false }

    /// The extension that runs inside this app: answered at once, and what it says is filed at once, for the account it was opened with.
    func answer(_ message: [String: Any], for account: UUID) -> [String: Any] {
        let none: [String: Any] = ["ok": false, "code": "other-account", "error": "Another account is open in Nexus."]
        var lab = LabHost()
        guard book.currentID == account, let home, let store, let sent = try? JSONSerialization.data(withJSONObject: message) else { return none }
        let raw = lab.seen(sent)
        #if NEXUS_ONE
        #if DEBUG
        if let l = Launch.value("hublog") {     // what was said, by kind only, for finding out why something did not arrive
            let line = "\(Date()) \(message["type"] ?? "?") \(message["error"] ?? "") waiting \(ExtensionKeeping(home).waiting != nil) wants \(wantsExtensionBackup)\n"
            if let h = FileHandle(forWritingAtPath: l) { _ = try? h.seekToEnd(); try? h.write(contentsOf: Data(line.utf8)); try? h.close() } else { try? Data(line.utf8).write(to: URL(fileURLWithPath: l)) }
        }
        #endif
        let asked = (try? JSONSerialization.jsonObject(with: raw)) as? [String: Any] ?? [:], from = asked["account"] as? [String: Any]
        let who = from.flatMap { f in (f["host"] as? String).flatMap { h in (f["userId"] as? String).map { SyncAccount(host: h, userId: $0) } } }
        if let a = answerInside(asked, who: who, home: home) { return (try? JSONSerialization.data(withJSONObject: a)).flatMap { try? JSONSerialization.jsonObject(with: lab.said($0)) as? [String: Any] } ?? none }
        #endif
        let inbox = home.appendingPathComponent("Inbox", isDirectory: true)
        var r = BridgeHost.handle(raw, holding: store.data, beside: home.appendingPathComponent("nexus.sqlite"), inbox: inbox)
        if message["type"] as? String == "ping" { r.hub = store.data.syncLink?.account.scope; r.hubGrades = book.current?.readsGrades == true; r.hidesGrades = gradesHidden }      // whoever is signed in there is the account that is open here
        if ExtensionShelf.file(from: inbox, into: store, home: home, grades: book.current?.readsGrades == true) { reload(); syncSoon() }
        guard let out = try? JSONEncoder().encode(r), var o = try? JSONSerialization.jsonObject(with: lab.said(out)) as? [String: Any] else { return none }
        #if NEXUS_ONE
        if message["type"] as? String == "ping" {
            o["reads"] = true; o["erased"] = book.current?.gradesErased ?? 0
            if ExtensionKeeping(home).waiting != nil { o["wants"] = "restore" } else if wantsExtensionBackup { o["wants"] = "backup" }
            // Signed in again on the school's page itself: the way in is open for the app too.
            if who == store.data.syncLink?.account, school.problem == .signedOut, !school.isReading { Task { await readSchoology() } }
        }
        #endif
        return o
    }

    /// Safari's extension: takes what it has said since, and leaves what is true now. Safari cannot be told; it asks with every page and every two minutes.
    func meetSafari() {
        guard isShared, let shelf = Self.shelf, let store, let home else { return }
        if shelf.take(into: store, home: home, grades: book.current?.readsGrades == true) { reload(); syncSoon() }
        guard safariIsBehind, store.data.syncLink != nil else { return }
        safariIsBehind = false; try? shelf.put(store.data, pictures: home.appendingPathComponent("Assets", isDirectory: true))
    }
    /// An account that leaves this phone leaves nothing behind for Safari.
    func leaveSafari(_ a: SyncAccount?) { if let a { try? Self.shelf?.remove(a) } }
}
