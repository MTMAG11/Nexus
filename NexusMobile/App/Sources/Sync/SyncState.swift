import SwiftUI
import NexusCore

/// Sharing with the student's other devices: which folder, whether it is on, and how the last time went.
struct SyncState {
    var folderName: String?
    var isRunning = false
    var last: Date?
    var report: DeviceExchange.Report?
    var problem: String?
    var isOn: Bool { folderName != nil }

    private static func bookmarkKey(_ id: UUID) -> String { "syncFolder-\(id.uuidString)" }
    static func forget(_ id: UUID) { UserDefaults.standard.removeObject(forKey: bookmarkKey(id)); UserDefaults.standard.removeObject(forKey: "syncLast-\(id.uuidString)"); UserDefaults.standard.removeObject(forKey: hintKey(id)) }
    /// What the Mac called the folder, for whoever picks it here.
    private static func hintKey(_ id: UUID) -> String { "syncHint-\(id.uuidString)" }
    static func hint(_ id: UUID) -> String? { UserDefaults.standard.string(forKey: hintKey(id)) }
    static func setHint(_ n: String?, _ id: UUID) { UserDefaults.standard.set(n, forKey: hintKey(id)) }
    mutating func load(_ a: PhoneAccount) {
        last = UserDefaults.standard.object(forKey: "syncLast-\(a.id.uuidString)") as? Date
        folderName = Self.folder(a.id)?.lastPathComponent
    }
    static func folder(_ id: UUID) -> URL? {
        guard let b = UserDefaults.standard.data(forKey: bookmarkKey(id)) else { return nil }
        if let p = Launch.value("folder") { return URL(fileURLWithPath: p, isDirectory: true) }
        var stale = false
        guard let u = try? URL(resolvingBookmarkData: b, bookmarkDataIsStale: &stale) else { return nil }
        if stale, let fresh = try? u.bookmarkData() { UserDefaults.standard.set(fresh, forKey: bookmarkKey(id)) }
        return u
    }
    static func remember(_ u: URL, _ id: UUID) throws { UserDefaults.standard.set(try u.bookmarkData(), forKey: bookmarkKey(id)) }
}

extension MobileModel {
    var pairingKey: PairingKey? { book.currentID.flatMap { Secrets.read(.pairing, $0) }.flatMap(PairingKey.init(text:)) }

    /// Changes go out a moment after the last one, not once per tap. One made during an exchange starts another.
    func syncSoon() { guard sync.isOn else { return }; exchange.soon { await self.syncDevices() } }

    /// `code` is what the student typed: nothing on the first device, which makes a new one. A mistyped code is refused, never replaced by a new one.
    @discardableResult func startSync(folder: URL, code: String) -> Bool {
        guard let id = book.currentID else { return false }
        do {
            let key = try PairingKey.entered(code) ?? pairingKey ?? PairingKey()
            try SyncState.remember(folder, id)
            do { try Secrets.write(key.text, .pairing, id) } catch { SyncState.forget(id); throw error }
            sync.folderName = folder.lastPathComponent; sync.problem = nil; return true
        } catch is PairingKey.Mistyped { return false } catch { sync.problem = "The folder could not be kept. \(error.localizedDescription)"; return false }
    }
    /// Stops here only, at once, and returns when an exchange that was running has really ended. What this phone put in the folder stays sealed
    /// there, for the student to delete.
    func stopSync() async {
        guard let id = book.currentID else { return }
        SyncState.forget(id); sync.folderName = nil
        await exchange.stop()
        do { try Secrets.write(nil, .pairing, id) } catch { notice = Notice(text: "The pairing code could not be removed. \(error.localizedDescription)") }
        if book.currentID == id, !sync.isOn { sync = SyncState() }
    }

    // MARK: Set up from the Mac

    /// Reads what the Mac shows. Codes this phone has taken before are refused.
    func readSetup(_ text: String) throws -> SetupCode { try SetupCode(text: text, used: Set((UserDefaults.standard.stringArray(forKey: "setupsUsed") ?? []).compactMap(UUID.init(uuidString:)))) }
    /// The student is signed in here as the account the Mac named, and only now does the code count: its key is kept, and the code is used up.
    /// What is left is the folder. Answers false when this is not that account.
    func takeSetup(_ c: SetupCode) async -> Bool {
        guard c.until > Date().addingTimeInterval(-900), let id = book.currentID, data.syncLink?.account == c.account else { return false }       // signing in may have taken a while
        if let k = c.key, k != pairingKey {
            await stopSync(); guard book.currentID == id else { return false }
            do { try Secrets.write(k.text, .pairing, id) } catch { notice = Notice(text: "The pairing code could not be kept. \(error.localizedDescription)"); return false }
            SyncState.setHint(c.folder, id)
        }
        UserDefaults.standard.set(Array(((UserDefaults.standard.stringArray(forKey: "setupsUsed") ?? []) + [c.id.uuidString]).suffix(50)), forKey: "setupsUsed")
        return true
    }
    /// There is a key, and only the folder is missing.
    var folderToChoose: String? { guard !sync.isOn, pairingKey != nil, let id = book.currentID else { return nil }; return SyncState.hint(id) ?? "" }

    func syncDevices() async {
        guard let id = book.currentID, let store, let home, SyncState.folder(id) != nil, data.syncLink != nil else { return }
        guard pairingKey != nil else { sync.problem = "This phone no longer has the pairing code. Stop here, then join again with the code from another device."; return }
        sync.isRunning = true
        await exchange.run({
            guard let account = self.data.syncLink?.account, let key = self.pairingKey, let folder = SyncState.folder(id) else { throw CancellationError() }
            let open = folder.startAccessingSecurityScopedResource()
            defer { if open { folder.stopAccessingSecurityScopedResource() } }
            return try await DeviceExchange(account: account, key: key).run(store, via: self.transport ?? FolderTransport(folder: folder), home: home)
        }, done: { result in
            guard self.book.currentID == id else { return }
            switch result {
            case .success(let r):
                self.sync.report = r; self.sync.last = self.now; self.sync.problem = nil; UserDefaults.standard.set(self.now, forKey: "syncLast-\(id.uuidString)")
                if r.changed { withAnimation { self.reload() } }
            case .failure(let e): self.sync.problem = (e as? StoreError)?.localizedDescription ?? "The folder could not be reached. Changes are kept here and sent next time."
            }
        })
        if !exchange.isBusy { sync.isRunning = false }
    }
    func shareGrades(_ on: Bool) {
        guard let home else { return }
        do { try DeviceExchange.shareGrades(on, home: home) } catch { notice = Notice(text: "Your answer about grades could not be saved. \(error.localizedDescription)"); return }
        Task { await syncDevices() }
    }
    func acceptGrades(_ on: Bool) {
        guard let home else { return }
        do { try DeviceExchange.acceptGrades(on, home: home) } catch { notice = Notice(text: "\(error.localizedDescription)") }
        reload(); Task { await syncDevices() }
    }
}
