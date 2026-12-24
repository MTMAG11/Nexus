import SwiftUI
import AVFoundation
import NexusCore

/// "Set up from your Mac": scan what the Mac shows, sign in as the same account, choose the same folder. Each step is only there while it is needed.
struct SetupScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    private enum Step { case code, signIn(SetupCode), folder(String), done }
    @State private var step = Step.code
    @State private var pasted = ""
    @State private var problem: String?
    @State private var pasting = false
    @State private var picking = false
    @State private var camera = AVCaptureDevice.authorizationStatus(for: .video)
    private static let hasCamera = AVCaptureDevice.default(for: .video) != nil
    var body: some View {
        NavigationStack {
            Group {
                switch step {
                case .code: codeStep
                case .signIn(let c): SignInScreen(setup: c, next: { Task { await joined(c) } })
                case .folder(let name): folderStep(name)
                case .done: doneStep
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).screen(look).navigationTitle("Set up from your Mac").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { if case .done = step {} else { Button(isLater ? "Later" : "Cancel") { dismiss() } } } }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.folder]) { if case .success(let u) = $0 { let ok = u.startAccessingSecurityScopedResource(); join(u); if ok { u.stopAccessingSecurityScopedResource() } } }
    }
    private var isLater: Bool { if case .folder = step { return true }; return false }

    @ViewBuilder private var codeStep: some View {
        let scans = Self.hasCamera && camera == .authorized && !pasting
        VStack(alignment: .leading, spacing: 16) {
            Text("On your Mac, open Nexus Desk, then Settings, Other Devices, Set Up an iPhone.").foregroundStyle(look.quiet)
            if scans { Scanner { take($0) }.clipShape(RoundedRectangle(cornerRadius: max(12, look.corner))).accessibilityLabel("Camera. Point it at the code on your Mac.") }
            if let problem { Text(problem).foregroundStyle(look.danger).accessibilityIdentifier("setup-problem") }
            if scans { Button("Paste the code instead") { pasting = true; problem = nil }.frame(maxWidth: .infinity, minHeight: 44).accessibilityIdentifier("paste-instead") }
            else {
                if Self.hasCamera, camera != .denied, camera != .restricted {
                    Button { if camera == .authorized { pasting = false; problem = nil } else { Task { _ = await AVCaptureDevice.requestAccess(for: .video); camera = AVCaptureDevice.authorizationStatus(for: .video); pasting = camera != .authorized } } } label: { Text("Scan the code").frame(maxWidth: .infinity, minHeight: 38).foregroundStyle(look.onAccent) }.buttonStyle(.borderedProminent)
                }
                TextField("Or paste it here", text: $pasted, axis: .vertical).lineLimit(1...4).font(.system(.footnote, design: .monospaced)).textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.go).onSubmit { take(pasted) }
                    .padding(12).background(look.panel, in: RoundedRectangle(cornerRadius: max(8, look.corner / 2))).overlay { RoundedRectangle(cornerRadius: max(8, look.corner / 2)).strokeBorder(look.line) }.accessibilityIdentifier("setup-code")
                HStack { PasteButton(payloadType: String.self) { t in Task { @MainActor in pasted = t.first ?? ""; take(pasted) } }; Spacer(); Button("Continue") { take(pasted) }.buttonStyle(.bordered).disabled(pasted.isEmpty).accessibilityIdentifier("setup-go") }
                Spacer()
            }
        }.padding(20)
    }
    private func folderStep(_ name: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Spacer()
            Image(systemName: "folder.badge.person.crop").font(.system(size: 44)).foregroundStyle(look.accent).accessibilityHidden(true)
            Text(name.isEmpty ? "Choose the folder your Mac uses" : "Choose the folder “\(name)”").font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
            Text("Your Mac and this phone meet there. It is in iCloud Drive unless you chose another place on the Mac.").foregroundStyle(look.quiet)
            if let problem { Text(problem).foregroundStyle(look.danger) }
            Spacer()
            Button { if let u = Launch.value("folder") { join(URL(fileURLWithPath: u, isDirectory: true)) } else { picking = true } } label: { Text("Choose the folder").frame(maxWidth: .infinity, minHeight: 38).foregroundStyle(look.onAccent) }.buttonStyle(.borderedProminent).accessibilityIdentifier("setup-folder")
        }.padding(24)
    }
    private var doneStep: some View {
        let found = (model.sync.report?.devices ?? 0) > 0
        return VStack(alignment: .leading, spacing: 14) {
            Spacer()
            if model.sync.isRunning { ProgressView().controlSize(.large) } else { Image(systemName: found ? "checkmark.circle" : "macbook.and.iphone").font(.system(size: 44)).foregroundStyle(found ? look.positive : look.accent).accessibilityHidden(true) }
            Text(model.sync.isRunning ? "Looking for your Mac…" : found ? "Your Mac and this phone are connected" : model.sync.isOn ? "Nothing from your Mac yet" : "This phone is ready").font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader).accessibilityIdentifier("setup-result")
            if let p = model.sync.problem { Text(p).foregroundStyle(look.warning) }
            else if !model.sync.isRunning, model.sync.isOn, !found { Text("iCloud can take a few minutes. If it stays like this, check in Settings, Other devices, that the folder is the one your Mac uses.").foregroundStyle(look.quiet) }
            Spacer()
            Button { dismiss() } label: { Text("Done").frame(maxWidth: .infinity, minHeight: 38).foregroundStyle(look.onAccent) }.buttonStyle(.borderedProminent).accessibilityIdentifier("setup-done")
        }.padding(24)
    }

    private func take(_ text: String) {
        do {
            let c = try model.readSetup(text); problem = nil
            // Signed in here as that account already: nothing to sign in to.
            if let a = model.book.accounts.first(where: { $0.school == c.account && $0.kind != .sample }), a.webSession != nil {
                Task { if a.id != model.book.currentID { await model.exchange.stop(); model.use(a.id) }; await joined(c) }
            } else { step = .signIn(c) }
        } catch { let p = (error as? SetupCode.Problem)?.text ?? "That code could not be read."; if p != problem { problem = p; AccessibilityNotification.Announcement(p).post() } }
    }
    private func joined(_ c: SetupCode) async {
        guard await model.takeSetup(c) else { step = .code; problem = "This phone could not be set up as the account on your Mac. Show a new code and try again."; return }
        if model.sync.isOn || c.key == nil { step = .done; await model.syncDevices() } else { step = .folder(c.folder ?? "") }
    }
    private func join(_ u: URL) {
        guard model.startSync(folder: u, code: "") else { problem = model.sync.problem ?? "That folder could not be used."; return }
        problem = nil; step = .done; Task { await model.syncDevices() }
    }
}

/// The camera, looking for one kind of square code. What it sees stays here.
private struct Scanner: UIViewControllerRepresentable {
    var found: (String) -> Void
    func makeUIViewController(context: Context) -> Eye { let e = Eye(); e.found = found; return e }
    func updateUIViewController(_ e: Eye, context: Context) { e.found = found }
    static func dismantleUIViewController(_ e: Eye, coordinator: ()) { e.stop() }
    final class Eye: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
        var found: (String) -> Void = { _ in }
        private let session = AVCaptureSession(), queue = DispatchQueue(label: "nexus.camera")
        private var picture: AVCaptureVideoPreviewLayer?
        private var last: (String, Date)?
        override func viewDidLoad() {
            super.viewDidLoad(); view.backgroundColor = .black
            guard let d = AVCaptureDevice.default(for: .video), let i = try? AVCaptureDeviceInput(device: d), session.canAddInput(i) else { return }
            session.addInput(i); let o = AVCaptureMetadataOutput(); guard session.canAddOutput(o) else { return }
            session.addOutput(o); o.setMetadataObjectsDelegate(self, queue: .main); o.metadataObjectTypes = [.qr]
            let p = AVCaptureVideoPreviewLayer(session: session); p.videoGravity = .resizeAspectFill; view.layer.addSublayer(p); picture = p
            let s = session; queue.async { s.startRunning() }
        }
        func stop() { let s = session; queue.async { s.stopRunning() } }
        override func viewDidLayoutSubviews() { super.viewDidLayoutSubviews(); picture?.frame = view.bounds }
        func metadataOutput(_ o: AVCaptureMetadataOutput, didOutput m: [AVMetadataObject], from c: AVCaptureConnection) {
            guard let t = m.lazy.compactMap({ ($0 as? AVMetadataMachineReadableCodeObject)?.stringValue }).first else { return }
            if let last, last.0 == t, Date().timeIntervalSince(last.1) < 2 { return }; last = (t, Date()); found(t)
        }
    }
}
