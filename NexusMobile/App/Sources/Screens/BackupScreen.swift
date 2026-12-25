import SwiftUI
import UniformTypeIdentifiers
import NexusCore

extension MobileModel {
    /// Everything of this account: its data, the grades this phone recorded and the pictures in use.
    func exportBackup(password: String?) async throws -> URL {
        await gatherExtension()
        guard let store, let home else { throw StoreError("No account is open.") }
        let u = try AccountBook.newCopy(named: "Nexus \(today).nexusbackup")
        try Backup.export(store, to: u, password: password, beside: try BackupExtras.gather(store.data, home: home))
        #if DEBUG
        if let to = Launch.value("exportto") { try? FileManager.default.removeItem(atPath: to); try? FileManager.default.copyItem(at: u, to: URL(fileURLWithPath: to)) }      // for tests that compare what is in it
        #endif
        return u
    }
    /// What Enhanced Schoology or Nexus in a browser saved, for the account that is open. It is added to what is here and replaces nothing: its recorded
    /// grades join this app's record at once, the rest is put back by the extension itself. Doing it twice changes nothing.
    func bringIn(_ text: String, readGrades: Bool) throws {
        #if NEXUS_ONE
        guard let home, let a = book.current, let who = a.school, a.kind == .school else { throw StoreError("Sign in to Schoology first. Then this file can be added.") }
        guard ExtensionKeeping.only(who, in: text) != nil else { throw StoreError("That file belongs to another Schoology account. Open or add that account first.") }
        try GradeHistory.add(ExtensionKeeping.readings(of: who, in: text), in: home.appendingPathComponent("Grades"))
        try ExtensionKeeping(home).put(text, prefer: "here", for: who)
        if readGrades, !a.readsGrades { setGrades(true) }
        reload(); nudgeExtension()
        #else
        throw StoreError("This file is from Nexus Extension. It belongs in the app that has Schoology in it.")
        #endif
    }
    /// Puts a backup in place of what is here, all of it or none (`FullRestore`). A copy of what was here is kept first, and grades recorded since are added to, not lost.
    func restoreBackup(_ url: URL, password: String?) async throws {
        guard let store, let home, let a = book.current else { throw StoreError("No account is open.") }
        let file = try Backup.read(url, password: password), whose = file.data.syncLink?.account, mine = data.syncLink?.account ?? a.school
        try file.check(for: mine)
        if let whose, mine == nil, book.accounts.contains(where: { $0.school == whose }) { throw StoreError("This backup belongs to a Schoology account that is already on this phone. Open that account first.") }
        school.reading = nil; await exchange.stop()
        guard book.currentID == a.id else { throw StoreError("Another account was opened meanwhile. Nothing was restored.") }
        defer { reload() }                                          // also when it was undone
        try FullRestore.run(file, into: store, home: home, account: mine, safety: home.appendingPathComponent("Backups"))
        if whose != nil, a.school == nil { update { $0.school = whose; $0.kind = .school } }
        syncSoon(); nudgeExtension()
    }
}

struct BackupScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @State private var file: URL?
    @State private var locks = false
    @State private var password = ""
    @State private var again = ""
    @State private var problem: String?
    @State private var picking = false
    @State private var chosen: URL?
    @State private var openWith = ""
    @State private var done = false
    @State private var working = false
    /// A file of the extension's own, which is added and not put in the place of anything.
    @State private var other: String?
    var body: some View {
        Form {
            Section {
                Toggle("Lock with a password", isOn: $locks)
                if locks { SecureField("Password", text: $password); SecureField("Repeat it", text: $again) }
                Button("Make a backup") { working = true; Task { do { file = try await model.exportBackup(password: locks ? password : nil); password = ""; again = ""; problem = nil } catch { problem = error.localizedDescription }; working = false } }.accessibilityIdentifier("export").disabled(working || locks && (password.count < Backup.minimumPasswordLength || password != again))
                if let file { ShareLink("Save “\(file.lastPathComponent)”", item: file) }
            } footer: { Text(locks ? "At least \(Backup.minimumPasswordLength) characters. A forgotten password cannot be recovered." : "Your work, marks, recorded grades and pictures. Without a password, anyone who has the file can read it.") }
            Section {
                Button("Restore from a backup") { if let p = Launch.value("restore") { choose(URL(fileURLWithPath: NSString(string: p).expandingTildeInPath)) } else { picking = true } }.accessibilityIdentifier("restore")
                if done { Text("Restored.") }
            } footer: { Text("Replaces what is in this account. A copy of it is kept on the phone first, and recorded grades are only added to. Backups from Nexus Desk work too.") }
            if let problem { Section { Text(problem).foregroundStyle(look.danger) } }
        }
        .formScreen(look).navigationTitle("Backups")
        .fileImporter(isPresented: $picking, allowedContentTypes: [UTType(filenameExtension: "nexusbackup") ?? .data, .json, .data]) { if case .success(let u) = $0 { choose(u) } }
        .alert("Add what this file holds?", isPresented: Binding { other != nil } set: { if !$0 { other = nil } }) {
            Button("Add") { add(false) }
            if let o = other, ExtensionKeeping.recordsGrades(o), model.book.current?.readsGrades == false { Button("Add, and go on reading my grades") { add(true) } }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Notes, bookmarks, looks and recorded grades join what is here. Nothing is replaced.") }
        .alert("Restore this backup?", isPresented: Binding { chosen != nil } set: { if !$0 { chosen = nil } }) {
            if let c = chosen, isLocked(c) { SecureField("Its password", text: $openWith) }
            Button("Replace what is here", role: .destructive) { if let c = chosen { let p = openWith; openWith = ""; Task { await restore(c, p) } } }
            Button("Cancel", role: .cancel) { openWith = "" }
        }
    }
    private func isLocked(_ u: URL) -> Bool { let ok = u.startAccessingSecurityScopedResource(); defer { if ok { u.stopAccessingSecurityScopedResource() } }; return Backup.isEncrypted(u) }
    private func restore(_ u: URL, _ p: String) async {
        let ok = u.startAccessingSecurityScopedResource(); defer { if ok { u.stopAccessingSecurityScopedResource() } }
        do { try await model.restoreBackup(u, password: p.isEmpty ? nil : p); done = true; problem = nil } catch { problem = error.localizedDescription }
    }
    private func choose(_ u: URL) {
        let ok = u.startAccessingSecurityScopedResource(); defer { if ok { u.stopAccessingSecurityScopedResource() } }
        if let d = try? BoundedFile.read(u, limit: ExtensionKeeping.maxBytes) { var lab = LabHost(); let t = String(decoding: lab.seen(d), as: UTF8.self); if ExtensionKeeping.owners(of: t) != nil { other = t; return } }
        chosen = u
    }
    private func add(_ grades: Bool) { guard let o = other else { return }; do { try model.bringIn(o, readGrades: grades); done = true; problem = nil } catch { problem = error.localizedDescription } }
}
