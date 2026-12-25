import Foundation
import NexusCore

/// Nexus on this phone answering Nexus Extension on this phone, in the words the extension already uses with Nexus Desk (docs/integration.md). This app is
/// then the one place where both meet, and what it learns goes on to the other devices with everything else (docs/sync.md): there is no second exchange.
extension MobileModel {
    /// Answers one request for the account it was made under. What arrives is queued and filed at once, as on a Mac.
    func answer(_ message: [String: Any], for account: UUID) -> [String: Any] {
        let none: [String: Any] = ["ok": false, "code": "other-account", "error": "Another account is open in Nexus."]
        guard book.currentID == account, let home, let store, let raw = try? JSONSerialization.data(withJSONObject: message) else { return none }
        var r = BridgeHost.handle(Lab.seen(raw), database: home.appendingPathComponent("nexus.sqlite"), inbox: home.appendingPathComponent("Inbox", isDirectory: true))
        // On one phone there is nothing to ask: whoever is signed in there is the account that is open here.
        if message["type"] as? String == "ping" { r.hub = store.data.syncLink?.account.scope }
        fileExtensionNews()
        guard let out = try? JSONEncoder().encode(r), let o = try? JSONSerialization.jsonObject(with: Lab.said(out)) as? [String: Any] else { return none }
        return o
    }
    /// Files what the extension has queued. True when something changed.
    @discardableResult func fileExtensionNews() -> Bool {
        guard let store, let home else { return false }
        let inbox = home.appendingPathComponent("Inbox", isDirectory: true), before = store.data
        Inbox.process(inbox) { p in var run: SyncRun?; try store.mutate { run = ExtensionImport.apply(p, to: &$0) }; guard let run else { throw StoreError("The import was not applied.") }; return run }
        let gave = GradeShare.drain(inbox: inbox, linked: store.data.syncLink?.account, into: home.appendingPathComponent("Grades", isDirectory: true)), filed = AssetStore.drain(inbox: inbox)
        SyncQueue.process(inbox) { b in try store.mutate(stamping: false) { _ = SharedSync.receive(b, in: &$0, replica: store.replica, now: Date()) } }
        guard store.data != before || gave || filed.stored > 0 else { return false }
        reload(); syncSoon(); return true
    }
}

/// The invented school answers at an address on this Mac and is called lab.schoology.com everywhere else. Only in debug builds.
private enum Lab {
    #if DEBUG
    private static let address = SchoolSite.lab.host! + ":" + String(SchoolSite.lab.port!)
    private static func swap(_ d: Data, _ a: String, _ b: String) -> Data { Data(String(decoding: d, as: UTF8.self).replacingOccurrences(of: a, with: b).utf8) }
    static func seen(_ d: Data) -> Data { swap(d, address, SchoolSite.labHost) }
    static func said(_ d: Data) -> Data { swap(d, SchoolSite.labHost, address) }
    #else
    static func seen(_ d: Data) -> Data { d }
    static func said(_ d: Data) -> Data { d }
    #endif
}
