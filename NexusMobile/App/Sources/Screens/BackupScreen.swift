import SwiftUI
import UniformTypeIdentifiers
import NexusCore

extension MobileModel {
    /// Everything of this account: its data, the grades this phone recorded and the pictures in use.
    func exportBackup(password: String?) throws -> URL {
        guard let store, let home else { throw StoreError("No account is open.") }
        let u = try AccountBook.newCopy(named: "Nexus \(today).nexusbackup")
        try Backup.export(store, to: u, password: password, beside: try BackupExtras.gather(store.data, home: home)); return u
    }
    /// Puts a backup in place of what is here. A copy of what was here is kept first, and grades recorded since are added to, not lost.
    func restoreBackup(_ url: URL, password: String?) async throws {
        guard let store, let home, let a = book.current else { throw StoreError("No account is open.") }
        let file = try Backup.read(url, password: password), whose = file.data.syncLink?.account
        if let whose, let mine = a.school ?? data.syncLink?.account, whose != mine { throw StoreError("This backup belongs to another Schoology account. Open or add that account first.") }
        school.reading = nil; await exchange.stop()
        guard book.currentID == a.id else { return }
        let backups = home.appendingPathComponent("Backups")
        try Backup.export(store, to: backups.appendingPathComponent("with-grades-before-restore.nexusbackup"), beside: try BackupExtras.gather(store.data, home: home))
        try Backup.restore(url, into: store, password: password, safetyDirectory: backups)
        try file.beside?.put(home: home, account: whose ?? data.syncLink?.account)
        if whose != nil, a.school == nil { update { $0.school = whose; $0.kind = .school } }
        reload(); reminders.plan(self); syncSoon()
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
    var body: some View {
        Form {
            Section {
                Toggle("Lock with a password", isOn: $locks)
                if locks { SecureField("Password", text: $password); SecureField("Repeat it", text: $again) }
                Button("Make a backup") { attempt { file = try model.exportBackup(password: locks ? password : nil); password = ""; again = "" } }.accessibilityIdentifier("export").disabled(locks && (password.count < Backup.minimumPasswordLength || password != again))
                if let file { ShareLink("Save “\(file.lastPathComponent)”", item: file) }
            } footer: { Text(locks ? "At least \(Backup.minimumPasswordLength) characters. A forgotten password cannot be recovered." : "Your work, marks, recorded grades and pictures. Without a password, anyone who has the file can read it.") }
            Section {
                Button("Restore from a backup") { if let p = Launch.value("restore") { chosen = URL(fileURLWithPath: p) } else { picking = true } }.accessibilityIdentifier("restore")
                if done { Text("Restored.") }
            } footer: { Text("Replaces what is in this account. A copy of it is kept on the phone first, and recorded grades are only added to. Backups from Nexus Desk work too.") }
            if let problem { Section { Text(problem).foregroundStyle(look.danger) } }
        }
        .formScreen(look).navigationTitle("Backups")
        .fileImporter(isPresented: $picking, allowedContentTypes: [UTType(filenameExtension: "nexusbackup") ?? .data, .json, .data]) { if case .success(let u) = $0 { chosen = u } }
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
    private func attempt(_ body: () throws -> Void) { do { try body(); problem = nil } catch { problem = error.localizedDescription } }
}
