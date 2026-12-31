import SwiftUI
import NexusCore

/// "Set Up an iPhone": where the two meet, then a square code to scan. The code is `SetupCode`: the school, the account and a secret that works
/// once, for ten minutes. No key, password or sign-in is in it; the student signs in on the phone, and `Joining` hands the key to the phone that scanned it.
struct IPhoneSetup: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var code: SetupCode?
    @State private var problem: String?
    @State private var copied = false
    @State private var asking = false
    private var sync: DeviceSync { model.devices }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(arrived != nil ? "Your \(arrived?.name.isEmpty == false ? arrived!.name : "iPhone") is connected" : "Set up an iPhone").font(.title2.weight(.semibold))
            if arrived != nil { Label("It reads and shares what this Mac does.", systemImage: "checkmark.circle").foregroundStyle(.secondary) }
            else if !sync.isOn { place } else { show }
            if let p = problem ?? (sync.isOn ? sync.problem : nil) { Label(p, systemImage: "exclamationmark.triangle").foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            HStack { if sync.isOn, arrived == nil { Button(copied ? "Copied" : "Copy the Code") { copy() }.disabled(code == nil) }; Spacer(); if sync.isOn { Button("Done") { dismiss() }.keyboardShortcut(.defaultAction) } else { Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction) } }
        }
        .padding(24).frame(width: 400).frame(minHeight: sync.isOn && arrived == nil ? 500 : nil).fixedSize(horizontal: false, vertical: true)
        .onAppear { if sync.isOn { renew() } }
    }
    /// The very device that used this code, and only once something it wrote has been read.
    private var arrived: Device? { code.flatMap(sync.arrived) }
    private var isJoining: Bool { code.flatMap(sync.introductions.joined) != nil }

    @ViewBuilder private var place: some View {
        Text("Your Mac and iPhone meet in a folder that only your devices see. What they put there is sealed.").foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        if let cloud = DeviceSync.cloud { Button { use(cloud.appendingPathComponent(DeviceSync.cloudFolder, isDirectory: true), makes: true) } label: { Label("Use a “\(DeviceSync.cloudFolder)” Folder in iCloud Drive", systemImage: "icloud").frame(maxWidth: .infinity, minHeight: 28) }.buttonStyle(.borderedProminent) }
        else { Text("iCloud Drive is not on for this Mac. Choose a folder your iPhone can open too.").foregroundStyle(.secondary) }
        Button { let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = false; p.canCreateDirectories = true; p.prompt = "Use This Folder"; if p.runModal() == .OK, let u = p.url { use(u, makes: false) } } label: { Text("Choose Another Folder…").frame(maxWidth: .infinity, minHeight: 28) }
        Button { asking = true } label: { Text("Use My Server…").frame(maxWidth: .infinity, minHeight: 28) }
            .sheet(isPresented: $asking) { ServerCard { s in try await sync.start(s, model: model); problem = nil; renew(); Task { await sync.exchange(model) } } }
    }
    @ViewBuilder private var show: some View {
        Text("On your iPhone, open Nexus, choose “Set up from your Mac” and scan this.").foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        TimelineView(.periodic(from: .now, by: 1)) { t in
            let left = max(0, code.map { $0.until.timeIntervalSince(t.date) } ?? 0)
            VStack(spacing: 10) {
                if isJoining { ProgressView().controlSize(.large).frame(height: 200); Text("Your iPhone used the code. Waiting for what it sends…").foregroundStyle(.secondary) }
                else if let code, left > 0, let i = code.square {
                    Image(decorative: i, scale: 1).interpolation(.none).resizable().scaledToFit().frame(width: 260, height: 260).padding(12).background(.white, in: RoundedRectangle(cornerRadius: 12)).accessibilityElement().accessibilityLabel("Setup code. Copy the Code gives it as text.")
                    Text("Good for \(Int(left) / 60):\(String(format: "%02d", Int(left) % 60)). Don’t share it.").font(.callout).monospacedDigit().foregroundStyle(.secondary)
                } else { Text("This code has expired.").frame(height: 200); Button("Show a New One") { renew() } }
            }.frame(maxWidth: .infinity, minHeight: 320)
        }
    }
    private func use(_ u: URL, makes: Bool) {
        do { if makes { try FileManager.default.createDirectory(at: u, withIntermediateDirectories: true) }; try sync.start(u, model: model); problem = nil; renew(); Task { await sync.exchange(model) } } catch { problem = error.localizedDescription }
    }
    private func renew() {
        copied = false
        do { code = try sync.newCode(model); problem = nil } catch { code = nil; problem = error.localizedDescription }
    }
    /// For an iPhone without a working camera; the shared clipboard carries it. Clipboard managers are told not to keep it, and it goes when it expires.
    private func copy() {
        guard let code else { return }
        let p = NSPasteboard.general; p.clearContents(); p.setString(code.text, forType: .string); p.setString("", forType: .init("org.nspasteboard.ConcealedType")); copied = true
        let mine = p.changeCount; DispatchQueue.main.asyncAfter(deadline: .now() + max(1, code.until.timeIntervalSinceNow)) { if NSPasteboard.general.changeCount == mine { NSPasteboard.general.clearContents() } }
    }
}

/// A folder on a server of the student's own (WebDAV: Nextcloud, a NAS, a computer at home). Nothing but sealed files goes there.
struct ServerCard: View {
    var use: (SyncServer) async throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var address = "https://"
    @State private var user = ""
    @State private var password = ""
    @State private var problem: String?
    @State private var busy = false
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Use my server").font(.title2.weight(.semibold))
            Text("The address of a WebDAV folder: Nextcloud, a NAS or a computer at home. It only ever holds sealed files.").foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Form { TextField("Address", text: $address); TextField("Name", text: $user); SecureField("Password", text: $password) }.formStyle(.columns)
            if address.lowercased().hasPrefix("http://") { Label("Over http:// anyone on the same Wi-Fi could see this password. Use one made only for this, or https://.", systemImage: "lock.open").foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            if let problem { Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            HStack {
                Spacer(); if busy { ProgressView().controlSize(.small) }
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Use It") {
                    busy = true; problem = nil
                    Task { do { try await use(SyncServer(address: address, user: user, password: password)); dismiss() } catch { problem = (error as? SetupCode.Problem)?.text ?? error.localizedDescription }; busy = false }
                }.keyboardShortcut(.defaultAction).disabled(busy || address.count < 10)
            }
        }.padding(24).frame(width: 420)
    }
}
