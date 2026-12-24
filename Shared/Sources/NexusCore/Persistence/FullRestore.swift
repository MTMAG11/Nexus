import Foundation

/// Puts a complete backup back: the database, the recorded grades and the pictures, all of it or none of it. What is about to change is kept beside
/// it first (`Restoring/`), with a mark that the database takes over in the same step as the restored data. So a restore that fails is undone at
/// once, and one that was ended halfway (the phone off, the app closed) is finished or undone when the account is next opened.
public enum FullRestore {
    enum Step: CaseIterable { case kept, besides, finished }
    /// Tests break off here. `Died` leaves everything as it lies, as the end of the app would.
    static var breaksOff: ((Step) throws -> Void)?
    struct Died: Error {}

    private static func place(_ home: URL) -> URL { home.appendingPathComponent("Restoring", isDirectory: true) }
    private static func grades(_ home: URL) -> URL { home.appendingPathComponent("Grades", isDirectory: true) }

    /// `account` is whose data this is here, when the database does not say yet.
    @MainActor public static func run(_ file: BackupFile, into store: Store, home: URL, account: SyncAccount? = nil, safety: URL) throws {
        try recover(store, home: home)
        let mine = store.data.syncLink?.account ?? account
        try file.check(for: mine)
        let before = store.data, mark = UUID(), fm = FileManager.default, held = place(home)
        let extras = try BackupExtras.gather(before, home: home)
        // A copy counts only once it is whole: it is made under another name and moved into place.
        let making = home.appendingPathComponent("Restoring.new", isDirectory: true); try? fm.removeItem(at: making)
        try FilePermissions.createPrivateDirectory(making)
        if fm.fileExists(atPath: grades(home).path) { try fm.copyItem(at: grades(home), to: making.appendingPathComponent("Grades")) }
        try Data(mark.uuidString.utf8).write(to: making.appendingPathComponent("mark"))
        try fm.moveItem(at: making, to: held)
        do {
            try breaksOff?(.kept)
            try file.beside?.put(home: home, account: file.data.syncLink?.account ?? mine)
            try breaksOff?(.besides)
            try Backup.restore(file, into: store, safetyDirectory: safety, beside: extras, mark: mark)
            try breaksOff?(.finished)
        } catch let e as Died { throw e } catch {
            if store.data != before { try store.mutate(stamping: false, mark: UUID()) { $0 = before } }
            try putBack(home); throw error
        }
        try? fm.removeItem(at: held)
    }

    /// For an account that is being opened: settles a restore that was broken off.
    @MainActor public static func recover(_ store: Store, home: URL) throws {
        let fm = FileManager.default, held = place(home); try? fm.removeItem(at: home.appendingPathComponent("Restoring.new"))
        guard fm.fileExists(atPath: held.path) else { return }
        if let t = try? String(contentsOf: held.appendingPathComponent("mark"), encoding: .utf8), let mark = UUID(uuidString: t), try store.holds(mark) { try fm.removeItem(at: held); return }
        try putBack(home)
    }
    /// The grades as they were. Pictures that came stay: they are named by their content and change nothing by being there.
    private static func putBack(_ home: URL) throws {
        let fm = FileManager.default, kept = place(home).appendingPathComponent("Grades")
        if fm.fileExists(atPath: grades(home).path) { try fm.removeItem(at: grades(home)) }
        if fm.fileExists(atPath: kept.path) { try fm.copyItem(at: kept, to: grades(home)) }       // a copy, so that being ended here loses nothing
        try fm.removeItem(at: place(home))
    }
}
