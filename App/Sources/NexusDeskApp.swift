import SwiftUI
import NexusCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Stay alive with no windows so quick capture and syncing keep working.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

@main
struct NexusDeskApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var model: AppModel?
    private let failure: String?

    init() {
        do {
            let model = try AppModel(store: Store(url: AppPaths.database))
            _model = State(initialValue: model)
            failure = nil
        } catch {
            failure = error.localizedDescription
        }
    }

    var body: some Scene {
        Window("Nexus Desk", id: "main") {
            if let model {
                RootView()
                    .environment(model)
                    .tint(Theme.accent)
                    .frame(minWidth: 940, minHeight: 620)
                    .onAppear { model.start() }
            } else {
                // Never replace data that can't be opened; tell the user where it is.
                ContentUnavailableView {
                    Label("Your data couldn't be opened", systemImage: "externaldrive.badge.exclamationmark")
                } description: {
                    Text("\(failure ?? "")\n\nNothing was changed. The database and backups are in \(AppPaths.root.path).")
                } actions: {
                    Button("Show in Finder") { NSWorkspace.shared.open(AppPaths.root) }
                }
                .frame(width: 560, height: 360)
            }
        }
        .defaultSize(width: 1200, height: 780)
        .commands {
            if let model {
                CommandGroup(replacing: .newItem) {
                    Button("New Task") { model.newTask() }.keyboardShortcut("n")
                    Button("New Event") { model.editor = .newEvent(Date()) }.keyboardShortcut("n", modifiers: [.command, .shift])
                    Button("New Assignment") { model.newAssignment() }.keyboardShortcut("a", modifiers: [.command, .shift])
                    Button("Quick Capture") { model.showQuickCapture() }.keyboardShortcut("k", modifiers: [.command, .shift])
                }
                CommandGroup(replacing: .appSettings) {
                    Button("Settings…") { model.section = .settings }.keyboardShortcut(",")
                }
                CommandMenu("Go") {
                    Button("Search…") { model.showSearch = true }.keyboardShortcut("k")
                    Divider()
                    ForEach(Array(Section.allCases.enumerated()), id: \.element) { index, section in
                        Button(section.rawValue) { model.section = section }
                            .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")))
                    }
                    Divider()
                    Button("Sync Schoology Now") { Task { await model.syncFeed() } }.keyboardShortcut("r").disabled(!model.hasFeedURL)
                }
            }
        }
    }
}
