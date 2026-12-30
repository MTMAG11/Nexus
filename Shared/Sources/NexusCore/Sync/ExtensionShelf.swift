import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif

/// Where Nexus on a phone and Nexus Extension in Safari hand things to each other. Safari's part runs by itself and may not open the app's database, so the
/// app leaves a copy of what the extension may ask about here, and the extension's answers are made from it by the same code as on a Mac (`BridgeHost`).
/// What the extension says is queued here and filed by the app the next time it runs. Nobody but the app ever writes the student's data.
///
/// Each account has its own shelf. A shelf is only a copy: losing one loses nothing but what Safari had said since the app last ran, and the extension
/// says that again.
public struct ExtensionShelf {
    let root: URL
    public init(root: URL) { self.root = root }
    /// The folder both parts of the app may use. Nil when this copy of the app was not given one.
    public init?(group: String?, part: String? = nil) {
        guard let group, let u = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else { return nil }
        root = u.appendingPathComponent("Extension" + (part ?? ""), isDirectory: true)
    }
    private struct Copy: Codable, Equatable {
        var v = 1; var link: SyncLink; var values: [SharedValue]; var courses: [Course]; var assignments: [Assignment]; var zone: String?; var lastRun: Date?
        init?(_ d: AppData) {
            guard let l = d.syncLink else { return nil }
            link = l; values = d.sharedValues.filter { $0.account == l.account.scope && (!SharedSync.isBetweenDevices($0.key) || TaskSync.isTask($0.key) && $0.field != "notes") }; courses = d.courses; zone = d.preferences.schoolTimeZone
            assignments = d.assignments.map { var a = $0; a.notes = ""; a.school?.grade = nil; a.school?.shared = nil; return a }           // a student's notes and grades are none of Safari's business
            lastRun = SyncHistory.lastSuccess(.browserExtension, in: d)
        }
        var data: AppData { var d = AppData(); d.syncLink = link; d.sharedValues = values; d.courses = courses; d.assignments = assignments; d.preferences.schoolTimeZone = zone; d.syncRuns = lastRun.map { [SyncRun(date: $0, source: .browserExtension, status: .success)] } ?? []; return d }
    }
    public func home(_ a: SyncAccount) -> URL { root.appendingPathComponent(SHA256.hash(data: Data(a.scope.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined(), isDirectory: true) }
    private func file(_ a: SyncAccount) -> URL { home(a).appendingPathComponent("copy.json") }
    private func inbox(_ a: SyncAccount) -> URL { home(a).appendingPathComponent("Inbox", isDirectory: true) }

    // MARK: The app

    /// Leaves what is true now. Pictures are left once each, those no longer used are taken away.
    public func put(_ d: AppData, pictures: URL) throws {
        guard let account = d.syncLink?.account, let c = Copy(d) else { return }
        let h = home(account), e = JSONEncoder(); e.outputFormatting = .sortedKeys
        try FileManager.default.createDirectory(at: h, withIntermediateDirectories: true)
        let new = try e.encode(c); if (try? Data(contentsOf: file(account))) != new { try new.write(to: file(account), options: .atomic); FilePermissions.restrict(file(account)) }
        let there = h.appendingPathComponent("Assets", isDirectory: true), used = d.picturesInUse, held = Set(AssetStore.ids(in: there))
        for id in used.subtracting(held) { if let p = AssetStore.read(id, in: pictures) { AssetStore.store(p, in: there, owner: account.scope) } }
        for id in held.subtracting(used) { try? FileManager.default.removeItem(at: there.appendingPathComponent(id + ".txt")); AssetStore.removeRecord(id, in: there) }
    }
    /// Files what the extension has said since. Something that cannot be filed keeps its place in the queue. True when anything came.
    @CoreActor @discardableResult public func take(into store: Store, home: URL, grades: Bool = true) -> Bool {
        guard let account = store.data.syncLink?.account else { return false }
        return Self.file(from: inbox(account), into: store, home: home, grades: grades)
    }
    /// The same for a queue that lies elsewhere: the extension that runs inside the app itself has the app's own.
    @CoreActor @discardableResult public static func file(from inbox: URL, into store: Store, home: URL, grades: Bool = true) -> Bool {
        guard FileManager.default.fileExists(atPath: inbox.path) else { return false }
        let before = store.data
        Inbox.process(inbox) { q in var p = q; if !grades { for i in p.assignments.indices { p.assignments[i].grade = nil } }      // the student's answer in the app holds for what the extension saw as well
            var run: SyncRun?; try store.mutate { run = ExtensionImport.apply(p, to: &$0) }; guard let run else { throw StoreError("The import was not applied.") }; return run }
        let gave = GradeShare.drain(inbox: inbox, linked: store.data.syncLink?.account, into: DeviceExchange.byExtension(home)), filed = AssetStore.drain(inbox: inbox, into: home.appendingPathComponent("Assets", isDirectory: true))
        SyncQueue.process(inbox) { b in try store.mutate(stamping: false) { _ = SharedSync.receive(b, in: &$0, replica: store.replica, now: Date()) } }
        return store.data != before || gave || filed.stored > 0
    }
    public func remove(_ a: SyncAccount) throws { if FileManager.default.fileExists(atPath: home(a).path) { try FileManager.default.removeItem(at: home(a)) } }

    // MARK: Safari's part

    /// Whether the app has left anybody's copy here.
    private var isSetUp: Bool { ((try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []).contains { FileManager.default.fileExists(atPath: $0.appendingPathComponent("copy.json").path) } }

    private struct Asked: Decodable { struct Whose: Decodable { var account: SyncAccount? }; var type: String?; var account: SyncAccount?; var payload: Whose?; var who: SyncAccount? { account ?? payload?.account } }
    /// Answers one request of the extension's, for the account it names. Without one there is nobody to answer for.
    public func answer(_ message: Data, now: Date = Date()) -> BridgeHost.Response {
        guard let q = try? JSONDecoder().decode(Asked.self, from: message) else { return .init(ok: false, error: "The request could not be understood.") }
        let known = q.who.flatMap { a in a.isValid ? (try? Data(contentsOf: file(a))).flatMap { try? JSONDecoder().decode(Copy.self, from: $0) } : nil }
        guard let account = q.who, let known, known.v == 1, known.link.account == account else {
            if q.type == "ping" {
                // Before the student has agreed the extension does not know who is signed in, and so cannot name anybody. It is told only that Nexus was set up
                // on this phone, where reading was explained and chosen; not whose account it is.
                var r = BridgeHost.handle(message, beside: root, inbox: root, now: now) { AppData() }; if q.who == nil, isSetUp { r.agreed = true }; return r
            }
            var r = BridgeHost.Response(ok: false, error: "Open Nexus and sign in to this Schoology account there first."); r.code = q.who == nil ? nil : "not-linked"; return r
        }
        AppPaths.home = home(account)                                // pictures are looked for beside the copy
        var r = BridgeHost.handle(message, beside: home(account).appendingPathComponent("none"), inbox: inbox(account), now: now) { known.data }
        if q.type == "ping" { r.hub = account.scope }
        return r
    }
}
