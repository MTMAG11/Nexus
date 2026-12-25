import Foundation
import NexusCore

/// Nexus on this phone answering Nexus Extension on this phone, in the words the extension already uses with Nexus Desk (docs/integration.md). This app is
/// then the one place where both meet, and what it learns goes on to the other devices with everything else (docs/sync.md): there is no second exchange.
extension MobileModel {
    private static let shelf = ExtensionShelf(group: Bundle.main.object(forInfoDictionaryKey: "NexusGroup") as? String)
    private var isShared: Bool { book.current.map { $0.kind != .sample } ?? false }

    /// The extension that runs inside this app: answered at once, and what it says is filed at once, for the account it was opened with.
    func answer(_ message: [String: Any], for account: UUID) -> [String: Any] {
        let none: [String: Any] = ["ok": false, "code": "other-account", "error": "Another account is open in Nexus."]
        var lab = LabHost()
        guard book.currentID == account, let home, let store, let raw = try? JSONSerialization.data(withJSONObject: message) else { return none }
        let inbox = home.appendingPathComponent("Inbox", isDirectory: true)
        var r = BridgeHost.handle(lab.seen(raw), database: home.appendingPathComponent("nexus.sqlite"), inbox: inbox)
        if message["type"] as? String == "ping" { r.hub = store.data.syncLink?.account.scope; r.hubGrades = book.current?.readsGrades == true }      // whoever is signed in there is the account that is open here
        if ExtensionShelf.file(from: inbox, into: store, home: home) {
            reload(); syncSoon()
            // What the extension has just read need not be asked of the school again.
            if message["type"] as? String == "import", (message["payload"] as? [String: Any])?["complete"] as? Bool == true { school.lastRead = now }
        }
        guard let out = try? JSONEncoder().encode(r), let o = try? JSONSerialization.jsonObject(with: lab.said(out)) as? [String: Any] else { return none }
        return o
    }

    /// Safari's extension: takes what it has said since, and leaves what is true now. Safari cannot be told; it asks with every page and every two minutes.
    func meetSafari() {
        guard isShared, let shelf = Self.shelf, let store, let home else { return }
        if shelf.take(into: store, home: home) { reload(); syncSoon() }
        guard safariIsBehind, store.data.syncLink != nil else { return }
        safariIsBehind = false; try? shelf.put(store.data, pictures: home.appendingPathComponent("Assets", isDirectory: true))
    }
    /// An account that leaves this phone leaves nothing behind for Safari.
    func leaveSafari(_ a: SyncAccount?) { if let a { try? Self.shelf?.remove(a) } }
}
