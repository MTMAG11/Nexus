import SwiftUI
import NexusCore
import NexusArt

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Opened by macOS at login, Desk syncs without showing itself; the Dock or the menu bar brings its window up.
    static let quietKey = "opensQuietlyAtLogin"
    static var opensQuietly: Bool { UserDefaults.standard.object(forKey: quietKey) as? Bool ?? true }
    private var openedAtLogin = false
    func applicationWillFinishLaunching(_ notification: Notification) {
        let e = NSAppleEventManager.shared().currentAppleEvent
        openedAtLogin = (e?.eventID == kAEOpenApplication && e?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem) || CommandLine.arguments.contains("--as-login-item")
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        Task { await DeskUpdates.shared.begin(AppPaths.root) }
        guard openedAtLogin, Self.opensQuietly else { return }
        // Its first window has to appear once, since that starts the sync; hiding the app takes it and the focus away again.
        NSApp.hide(nil)
    }
    /// Stay alive with no windows so quick capture and syncing keep working.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

@main
struct NexusDeskApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var model: AppModel?
    @State private var failure: String?
    @AppStorage("menuBarEnabled") private var menuBarEnabled = false

    init() {
        do {
            let model = try AppModel(store: Store(url: AppPaths.database))
            _model = State(initialValue: model)
        } catch {
            _failure = State(initialValue: error.localizedDescription)
        }
    }

    var body: some Scene {
        Window("Nexus Desk", id: "main") {
            if let model {
                RootView()
                    .deskThemed().unpictured()
                    .environment(model)
                    .frame(minWidth: 940, minHeight: 620)
                    .browserRouting(model)
                    .onAppear {
                        model.start()
                        #if DEBUG
                        CalendarCheck.runIfRequested(model); SchoolCheck.runIfRequested(model)
                        // Tests send one link through the same path a click takes.
                        if let link = ProcessInfo.processInfo.environment["NEXUSDESK_OPEN_URL"].flatMap(URL.init(string:)) {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { BrowserRouter.open(link) { model.showBrowserSettings() } }
                        }
                        #endif
                    }
            } else {
                RecoveryView(failure: failure ?? "") {
                    do {
                        model = try AppModel(store: Store(url: AppPaths.database))
                    } catch { failure = error.localizedDescription }
                }
            }
        }
        .defaultSize(width: 1200, height: 780)
        .handlesExternalEvents(matching: ["*"])
        Window("Focus", id: "focus") {
            if let model { FocusView().deskThemed().unpictured().environment(model) }
        }
        .windowResizability(.contentSize).windowStyle(.hiddenTitleBar).handlesExternalEvents(matching: [])
        // Schoology's own pages, each in a window of its own, so that one can stand beside what is being written in another.
        WindowGroup("Schoology", id: "schoology", for: SchoolVisit.self) { $visit in
            if let model, let visit { SchoolPageWindow(visit: visit).deskThemed().unpictured().environment(model).browserRouting(model) }
        }
        .defaultSize(width: 1040, height: 760).handlesExternalEvents(matching: [])
        Settings {
            if let model { SettingsView().asksAboutDevices(model).deskThemed().unpictured().environment(model).browserRouting(model) }
        }
        MenuBarExtra(isInserted: $menuBarEnabled) {
            if let model { MenuBarContent().environment(model).browserRouting(model) } else { Text("Nexus Desk couldn’t open its data.") }
        } label: {
            if let model { MenuBarLabel().environment(model) } else { Image(systemName: "checklist") }
        }
        .menuBarExtraStyle(.window)
        .commands {
            if let model {
                CommandGroup(replacing: .newItem) {
                    Button("New Task") { model.newTask() }.keyboardShortcut("n")
                    Button("New Event") { model.newEvent(on: model.calendarToday) }.keyboardShortcut("n", modifiers: [.command, .shift])
                    Button("New Assignment") { model.newAssignment() }.keyboardShortcut("a", modifiers: [.command, .shift])
                    Button("Quick Capture") { model.showQuickCapture() }.keyboardShortcut("k", modifiers: [.command, .shift])
                }
                CommandGroup(after: .appInfo) { UpdatesItem() }
                CommandGroup(replacing: .help) { Button(ServicePlace.service == nil ? "Report a Problem…" : "Send Feedback…") { model.showReport = true } }
                CommandMenu("Go") {
                    Button("Search…") { model.showSearch = true }.keyboardShortcut("k")
                    Divider()
                    ForEach(Array(Section.allCases.filter { $0 != .settings }.enumerated()), id: \.element) { index, section in
                        Button(section.rawValue) { model.section = section }
                            .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")))
                    }
                    Divider()
                    FocusCommand(model: model)
                    Button("Sync Schoology Now") { Task { await model.syncFeed() } }.keyboardShortcut("r").disabled(!model.hasFeedURL)
                }
            }
        }
    }
}

/// Shown when the database can't be opened. Nothing is changed unless the person asks, and the
/// damaged file is kept.
private struct RecoveryView: View {
    var failure: String
    var reopen: () -> Void
    @State private var password = ""
    @State private var problem: String?
    @State private var confirming = false
    @State private var chosen: URL?

    var body: some View {
        let backups = Recovery.backups(in: AppPaths.backups)
        // The newest is offered first, but a damaged one must not be a dead end.
        let latest = chosen ?? backups.first
        let locked = latest.map(Backup.isEncrypted) ?? false
        VStack(spacing: 14) {
            Image(systemName: "externaldrive.badge.exclamationmark").font(.system(size: 40)).foregroundStyle(Theme.warm)
            Text("Your data couldn’t be opened").font(.title2.weight(.semibold))
            Text("\(failure)\n\nNothing has been changed. The database and backups are in \(AppPaths.root.path).")
                .multilineTextAlignment(.center).foregroundStyle(.secondary).textSelection(.enabled)
            if !backups.isEmpty {
                Picker("Backup", selection: Binding(get: { latest }, set: { chosen = $0; problem = nil })) {
                    ForEach(backups, id: \.self) { url in
                        let made = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
                        Text("\(Format.stamp(made)) · \(url.deletingPathExtension().lastPathComponent)").tag(URL?.some(url))
                    }
                }
                .frame(width: 440)
                if locked { SecureField("Backup password", text: $password).frame(width: 260).textFieldStyle(.roundedBorder) }
            }
            if let problem { Text(problem).foregroundStyle(.red).multilineTextAlignment(.center) }
            HStack {
                Button("Show in Finder") { NSWorkspace.shared.open(AppPaths.root) }
                Button("Try Again", action: reopen)
                if latest != nil {
                    Button("Restore Backup…") { confirming = true }
                        .buttonStyle(.borderedProminent).disabled(locked && password.isEmpty)
                }
            }
        }
        .padding(30)
        .frame(width: 560)
        .frame(minHeight: 380)
        .confirmationDialog("Restore this backup?", isPresented: $confirming) {
            Button("Restore") {
                guard let latest else { return }
                do {
                    try Recovery.recover(database: AppPaths.database, from: latest, password: locked ? password : nil)
                    reopen()
                } catch { problem = error.localizedDescription }
            }
        } message: {
            Text("The database that can’t be opened is renamed and kept beside the new one.")
        }
    }
}

/// macOS keeps a picture of every window on the disk, to show while an app opens again after a restart. Here that is a picture of a student's grades, and
/// some 20 MB of memory after each change. The window still comes back where it was; only the picture is not made.
private struct Unpictured: NSViewRepresentable {
    final class Spot: NSView { override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); window?.disableSnapshotRestoration() } }
    func makeNSView(context: Context) -> NSView { Spot() }
    func updateNSView(_ v: NSView, context: Context) {}
}
extension View { func unpictured() -> some View { background(Unpictured().frame(width: 0, height: 0).accessibilityHidden(true)) } }

/// "Check for Updates…" under the app's own menu, once there is somewhere to ask. The question once a day starts here too.
private struct UpdatesItem: View {
    @Environment(\.openSettings) private var openSettings
    @AppStorage("settingsTab") private var tab = SettingsView.Tab.general
    var body: some View {
        if DeskUpdates.shared.isOpen { Button(DeskUpdates.shared.release.map { "Update to \($0.version)…" } ?? "Check for Updates…") { tab = .general; openSettings(); Task { await DeskUpdates.shared.look() } } }
    }
}
