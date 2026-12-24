import SwiftUI
import NexusCore

/// Sharing with the student's other devices (Nexus Mobile, another Mac) through a folder they choose. The rules are NexusCore's `DeviceExchange`;
/// this keeps the folder and the code, and says when. The extension is not part of it: it keeps talking to Desk, and Desk passes on what it said.
@MainActor @Observable final class DeviceSync {
    private(set) var folderName: String?
    private(set) var isRunning = false
    private(set) var last = UserDefaults.standard.object(forKey: "devicesLast") as? Date
    private(set) var report: DeviceExchange.Report?
    private(set) var problem: String?
    @ObservationIgnored private let runner = ExchangeRunner()
    @ObservationIgnored private var lastTry = Date.distantPast
    var isOn: Bool { folderName != nil }
    private static var every: Double { testHome != nil && ProcessInfo.processInfo.environment["NEXUSDESK_SYNC"] != nil ? 10 : 120 }

    // Test data keeps its own things beside itself, away from the real ones and from the keychain.
    private static var testHome: URL? { ProcessInfo.processInfo.environment["NEXUSDESK_HOME"] == nil ? nil : AppPaths.root }
    private static let secret = CachedSecret(SecretStore(service: "com.nexusdesk.app", account: "device-pairing", label: "Nexus Desk pairing code"))
    private static func readCode() throws -> String? { if let h = testHome { return try? String(contentsOf: h.appendingPathComponent("test-pairing"), encoding: .utf8) }; return try secret.read() }
    private static func writeCode(_ v: String?) throws {
        guard let h = testHome else { return try secret.write(v) }
        let f = h.appendingPathComponent("test-pairing"); if let v { try Data(v.utf8).write(to: f, options: .atomic); FilePermissions.restrict(f) } else if FileManager.default.fileExists(atPath: f.path) { try FileManager.default.removeItem(at: f) }
    }
    /// Which folder, and for which account: another person's account never inherits them.
    private struct Place: Codable { var bookmark: Data; var account: String }
    private static var placeFile: URL { AppPaths.root.appendingPathComponent("devices.json") }
    private static func place() -> Place? { (try? Data(contentsOf: placeFile)).flatMap { try? JSONDecoder().decode(Place.self, from: $0) } }
    private func folder() -> URL? {
        guard let p = Self.place() else { return nil }
        var stale = false
        guard let u = try? URL(resolvingBookmarkData: p.bookmark, bookmarkDataIsStale: &stale) else { return nil }
        if stale, let fresh = try? u.bookmarkData() { try? Self.keep(Place(bookmark: fresh, account: p.account)) }
        return u
    }
    private static func keep(_ p: Place) throws { try JSONEncoder().encode(p).write(to: placeFile, options: .atomic); FilePermissions.restrict(placeFile) }

    /// iCloud Drive, when it is on. Test data has a folder of its own in its place.
    static var cloud: URL? {
        if let h = testHome { return h.appendingPathComponent("Cloud", isDirectory: true) }
        let u = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true); return FileManager.default.fileExists(atPath: u.path) ? u : nil
    }

    init() { if Self.place() != nil { folderName = folder()?.lastPathComponent ?? "Folder not found" } }

    var code: String? { try? Self.readCode() }

    /// `typed` is empty on the first device, which makes a code. A mistyped one is refused. Returns false when nothing was started.
    func start(_ url: URL, typed: String, model: AppModel) throws {
        guard let account = model.data.syncLink?.account else { throw StoreError("Connect Nexus Extension first. Devices recognise each other by the Schoology account.") }
        let key = try PairingKey.entered(typed) ?? PairingKey(), place = Place(bookmark: try url.bookmarkData(), account: account.scope)
        try Backup.safetyCopy(model.store, directory: AppPaths.backups, label: "before-devices")
        try Self.writeCode(key.text)
        do { try Self.keep(place) } catch { try? Self.writeCode(nil); throw error }
        folderName = url.lastPathComponent; problem = nil; report = nil
    }
    /// Stops on this Mac only, and returns when an exchange that was running has really ended.
    func stop() async throws {
        folderName = nil
        if FileManager.default.fileExists(atPath: Self.placeFile.path) { try FileManager.default.removeItem(at: Self.placeFile) }
        await runner.stop()
        try Self.writeCode(nil)
        report = nil; problem = nil; last = nil; UserDefaults.standard.removeObject(forKey: "devicesLast")
    }

    /// Soon after a change, and every two minutes, which is also how often the extension looks in.
    func soon(_ model: AppModel) { if isOn { runner.soon { await self.exchange(model) } } }
    func tick(_ model: AppModel) { if isOn, !runner.isBusy, Date().timeIntervalSince(lastTry) >= Self.every { Task { await exchange(model) } } }

    func exchange(_ model: AppModel) async {
        guard let place = Self.place() else { return }
        guard let account = model.data.syncLink?.account else { problem = "Waiting for Nexus Extension to be connected again."; return }
        guard place.account == account.scope else {                 // Desk was linked to someone else since
            do { try await stop(); try DeviceExchange.forget(home: AppPaths.root); model.refreshGrades() } catch { problem = error.localizedDescription }
            return
        }
        lastTry = Date(); isRunning = true
        let home = AppPaths.root, store = model.store
        await runner.run({
            guard let text = try Self.readCode(), let key = PairingKey(text: text) else { throw StoreError("The pairing code is no longer in the keychain. Stop here, then join again with the code from another device.") }
            guard let folder = self.folder() else { throw StoreError("The folder was not found. Is iCloud Drive on? Changes are kept here and sent when it is back.") }
            return try await DeviceExchange(account: account, key: key).run(store, via: FolderTransport(folder: folder), home: home)
        }, done: { result in
            switch result {
            case .success(let r):
                self.report = r; self.problem = nil; self.last = Date(); UserDefaults.standard.set(Date(), forKey: "devicesLast")
                model.deviceNews(r)
            case .failure(let e): self.problem = (e as? StoreError)?.localizedDescription ?? "The folder could not be reached. Changes are kept here and sent next time."
            }
        })
        if !runner.isBusy { isRunning = false }
    }
}

extension SettingsView {
    struct Devices: View {
        @Environment(AppModel.self) private var model
        @State private var typed = ""
        @State private var problem: String?
        @State private var showsCode = false
        @State private var stopping = false
        @State private var shares = DeviceExchange.sharesGrades(home: AppPaths.root)
        @State private var takes = DeviceExchange.takesGrades(home: AppPaths.root)
        private var sync: DeviceSync { model.devices }

        var body: some View {
            if model.data.syncLink == nil {
                SwiftUI.Section("Other devices") { Hint("Connect Nexus Extension first, under Schoology. Your devices recognise each other by your Schoology account.") }
            } else {
                SwiftUI.Section("iPhone") {
                    LabeledContent("Nexus on your iPhone") { Button("Set Up an iPhone…") { settingUp = true } }
                    if !sync.isOn { Hint("Schoolwork, done marks, tasks, events, how your courses look and themes are shared. Grades only if you say so.") }
                }
                .sheet(isPresented: $settingUp) { IPhoneSetup() }
                if sync.isOn { running } else { setup }
            }
        }
        #if DEBUG
        @State private var settingUp = ProcessInfo.processInfo.environment["NEXUSDESK_SETUPSHEET"] == "1"
        #else
        @State private var settingUp = false
        #endif
        @ViewBuilder private var setup: some View {
            SwiftUI.Section("Join devices that share already") {
                TextField("Code from the other device", text: $typed, prompt: Text("Paste or type it")).font(.system(.body, design: .monospaced))
                LabeledContent("Joining one that has started") { Button("Choose the Same Folder…") { choose(typed) }.disabled(typed.trimmingCharacters(in: .whitespaces).isEmpty) }
                if let p = problem ?? sync.problem { Label(p, systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
            }
        }
        @ViewBuilder private var running: some View {
            SwiftUI.Section("Other devices") {
                LabeledContent("Folder", value: sync.folderName ?? "")
                if let r = sync.report { LabeledContent("Last exchange", value: Format.stamp(sync.last)); Text(r.text).foregroundStyle(.secondary) } else if sync.last != nil { LabeledContent("Last exchange", value: Format.stamp(sync.last)) }
                if let p = problem ?? sync.problem { Label(p, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.warm) }
                Button(sync.isRunning ? "Exchanging…" : "Exchange Now") { Task { await sync.exchange(model) } }.disabled(sync.isRunning)
            }
            SwiftUI.Section("Add another Mac") {
                if showsCode { LabeledContent("Pairing code") { Text(sync.code ?? "Not found").font(.system(.body, design: .monospaced)).textSelection(.enabled) } }
                else { Button("Show the Pairing Code") { showsCode = true } }
                Hint("On the other Mac: Settings, Other Devices. Enter this code and choose the same folder. Anyone with both can read what is shared.")
            }
            SwiftUI.Section("Grades") {
                Toggle("Share this Mac’s grades with my devices", isOn: $shares)
                    .onChange(of: shares) { _, on in answer { if DeviceExchange.sharesGrades(home: AppPaths.root) != on { try DeviceExchange.shareGrades(on, home: AppPaths.root) } } }
                Toggle("Show grades from my devices", isOn: $takes)
                    .onChange(of: takes) { _, on in answer { if DeviceExchange.takesGrades(home: AppPaths.root) != on { try DeviceExchange.acceptGrades(on, home: AppPaths.root) } } }
                Hint("Turning sharing off asks your other devices to erase the grades this Mac gave them.")
            }
            SwiftUI.Section {
                Button("Stop on This Mac…", role: .destructive) { stopping = true }
                    .confirmationDialog("Stop sharing with your other devices?", isPresented: $stopping) {
                        Button("Stop", role: .destructive) { Task { do { try await sync.stop(); showsCode = false; problem = nil } catch { problem = error.localizedDescription } } }
                    } message: { Text("Everything here stays. What this Mac put in the folder stays there, sealed, until you delete it.") }
            }
        }
        private func answer(_ change: () throws -> Void) {
            do { try change(); problem = nil } catch { problem = error.localizedDescription }
            shares = DeviceExchange.sharesGrades(home: AppPaths.root); takes = DeviceExchange.takesGrades(home: AppPaths.root)
            model.refreshGrades(); Task { await sync.exchange(model) }
        }
        private func choose(_ code: String) {
            problem = nil
            do { _ = try PairingKey.entered(code) } catch { problem = "That code has a mistake in it."; return }
            let panel = NSOpenPanel(); panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.canCreateDirectories = true; panel.prompt = "Use This Folder"
            guard panel.runModal() == .OK, let url = panel.url else { return }
            do { try sync.start(url, typed: code, model: model); typed = ""; Task { await sync.exchange(model) } } catch { problem = error.localizedDescription }
        }
    }
}

#if DEBUG
/// Test data only: `NEXUSDESK_SYNC=<folder>` starts sharing through that folder, with the code in the file `<folder>-code`, or a new one written there.
@MainActor enum DeviceSyncTest {
    static func startIfRequested(_ model: AppModel) {
        guard model.isTestData, let f = ProcessInfo.processInfo.environment["NEXUSDESK_SYNC"], !model.devices.isOn else { return }
        let file = f + "-code", typed = (try? String(contentsOfFile: file, encoding: .utf8)) ?? ""
        do {
            try model.devices.start(URL(fileURLWithPath: f, isDirectory: true), typed: typed, model: model)
            if typed.isEmpty { try model.devices.code?.write(toFile: file, atomically: true, encoding: .utf8) }
            if ProcessInfo.processInfo.environment["NEXUSDESK_SYNCGRADES"] == "1" { try DeviceExchange.shareGrades(true, home: AppPaths.root) }
        } catch { NSLog("device sync test: %@", "\(error)") }
    }
}
#endif
