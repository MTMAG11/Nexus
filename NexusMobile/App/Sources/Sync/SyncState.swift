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
    fileprivate(set) var dirty = false

    private static func bookmarkKey(_ id: UUID) -> String { "syncFolder-\(id.uuidString)" }
    static func forget(_ id: UUID) { UserDefaults.standard.removeObject(forKey: bookmarkKey(id)); UserDefaults.standard.removeObject(forKey: "syncLast-\(id.uuidString)") }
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

    /// Changes go out a moment after the last one, not once per tap.
    @MainActor mutating func changed(_ m: MobileModel) {
        guard isOn, !dirty, !isRunning else { return }
        dirty = true
        Task { try? await Task.sleep(for: .seconds(3)); m.sync.dirty = false; await m.syncDevices() }
    }
}

extension MobileModel {
    var pairingKey: PairingKey? { book.currentID.flatMap { Secrets.read(.pairing, $0) }.flatMap(PairingKey.init(text:)) }

    func startSync(folder: URL, key: PairingKey) {
        guard let id = book.currentID else { return }
        do { try Secrets.write(key.text, .pairing, id); try SyncState.remember(folder, id); sync.folderName = folder.lastPathComponent; sync.problem = nil } catch { sync.problem = "The folder could not be kept. \(error.localizedDescription)" }
    }
    /// Stops here only. What this phone put in the folder stays sealed there, for the student to delete.
    func stopSync() { guard let id = book.currentID else { return }; SyncState.forget(id); try? Secrets.write(nil, .pairing, id); sync = SyncState() }

    func syncDevices() async {
        guard let id = book.currentID, let store, let home, let account = data.syncLink?.account, let folder = SyncState.folder(id), let key = pairingKey, !sync.isRunning else { return }
        sync.isRunning = true
        let open = folder.startAccessingSecurityScopedResource()
        defer { if open { folder.stopAccessingSecurityScopedResource() } }
        do {
            let r = try await DeviceExchange(account: account, key: key).run(store, via: FolderTransport(folder: folder), home: home)
            guard book.currentID == id else { return }
            sync.isRunning = false; sync.report = r; sync.last = now; sync.problem = nil; UserDefaults.standard.set(now, forKey: "syncLast-\(id.uuidString)")
            if r.changed { withAnimation { reload() } }
        } catch { guard book.currentID == id else { return }; sync.isRunning = false; sync.problem = "The folder could not be reached. Changes are kept here and sent next time." }
    }
}
