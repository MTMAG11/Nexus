import SwiftUI
import CoreImage.CIFilterBuiltins
import NexusCore

/// "Set Up an iPhone": where the two meet, then a square code to scan. The code is `SetupCode`: the school, the account and the pairing key, for ten
/// minutes. No password and no sign-in is in it; the student signs in on the phone.
struct IPhoneSetup: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var code: SetupCode?
    @State private var problem: String?
    @State private var copied = false
    @State private var before = 0
    private var sync: DeviceSync { model.devices }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(arrived ? "Your iPhone is connected" : "Set up an iPhone").font(.title2.weight(.semibold))
            if arrived { Label("It reads and shares what this Mac does.", systemImage: "checkmark.circle").foregroundStyle(.secondary) }
            else if !sync.isOn { place } else { show }
            if let p = problem ?? (sync.isOn ? sync.problem : nil) { Label(p, systemImage: "exclamationmark.triangle").foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            HStack { if sync.isOn, !arrived { Button(copied ? "Copied" : "Copy the Code") { copy() }.disabled(code == nil) }; Spacer(); if sync.isOn { Button("Done") { dismiss() }.keyboardShortcut(.defaultAction) } else { Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction) } }
        }
        .padding(24).frame(width: 400).frame(minHeight: sync.isOn && !arrived ? 500 : nil).fixedSize(horizontal: false, vertical: true)
        .onAppear { before = sync.report?.devices ?? 0; if sync.isOn { renew() } }
    }
    private var arrived: Bool { (sync.report?.devices ?? 0) > before }

    @ViewBuilder private var place: some View {
        Text("Your Mac and iPhone meet in a folder that only your devices see. What they put there is sealed.").foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        if let cloud = DeviceSync.cloud { Button { use(cloud.appendingPathComponent("Nexus", isDirectory: true), makes: true) } label: { Label("Use a “Nexus” Folder in iCloud Drive", systemImage: "icloud").frame(maxWidth: .infinity, minHeight: 28) }.buttonStyle(.borderedProminent) }
        else { Text("iCloud Drive is not on for this Mac. Choose a folder your iPhone can open too.").foregroundStyle(.secondary) }
        Button { let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = false; p.canCreateDirectories = true; p.prompt = "Use This Folder"; if p.runModal() == .OK, let u = p.url { use(u, makes: false) } } label: { Text("Choose Another Folder…").frame(maxWidth: .infinity, minHeight: 28) }
    }
    @ViewBuilder private var show: some View {
        Text("On your iPhone, open Nexus, choose “Set up from your Mac” and scan this.").foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        TimelineView(.periodic(from: .now, by: 1)) { t in
            let left = max(0, code.map { $0.until.timeIntervalSince(t.date) } ?? 0)
            VStack(spacing: 10) {
                if let code, left > 0, let i = Self.square(code.text) {
                    Image(decorative: i, scale: 1).interpolation(.none).resizable().scaledToFit().frame(width: 260, height: 260).padding(12).background(.white, in: RoundedRectangle(cornerRadius: 12)).accessibilityElement().accessibilityLabel("Setup code. Copy the Code gives it as text.")
                    Text("Good for \(Int(left) / 60):\(String(format: "%02d", Int(left) % 60)). Don’t share it.").font(.callout).monospacedDigit().foregroundStyle(.secondary)
                } else { Text("This code has expired.").frame(height: 200); Button("Show a New One") { renew() } }
            }.frame(maxWidth: .infinity, minHeight: 320)
        }
    }
    private func use(_ u: URL, makes: Bool) {
        do { if makes { try FileManager.default.createDirectory(at: u, withIntermediateDirectories: true) }; try sync.start(u, typed: "", model: model); problem = nil; renew(); Task { await sync.exchange(model); before = sync.report?.devices ?? 0 } } catch { problem = error.localizedDescription }
    }
    private func renew() {
        copied = false
        guard let a = model.data.syncLink?.account, let t = sync.code, let k = PairingKey(text: t) else { code = nil; problem = "The pairing code is no longer in the keychain. Stop sharing on this Mac, then start again."; return }
        code = SetupCode(account: a, school: a.host.replacingOccurrences(of: ".schoology.com", with: ""), key: k, folder: sync.folderName); problem = nil
    }
    /// For an iPhone without a working camera; the shared clipboard carries it. Clipboard managers are told not to keep it, and it goes when it expires.
    private func copy() {
        guard let code else { return }
        let p = NSPasteboard.general; p.clearContents(); p.setString(code.text, forType: .string); p.setString("", forType: .init("org.nspasteboard.ConcealedType")); copied = true
        let mine = p.changeCount; DispatchQueue.main.asyncAfter(deadline: .now() + max(1, code.until.timeIntervalSinceNow)) { if NSPasteboard.general.changeCount == mine { NSPasteboard.general.clearContents() } }
    }
    static func square(_ t: String) -> CGImage? {
        let f = CIFilter.qrCodeGenerator(); f.message = Data(t.utf8); f.correctionLevel = "M"
        return f.outputImage.flatMap { CIContext().createCGImage($0, from: $0.extent) }
    }
}
