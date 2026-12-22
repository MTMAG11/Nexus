import SwiftUI
import NexusCore

struct BrowserSettings: View {
    @Environment(AppModel.self) private var model
    @AppStorage(BrowserRouter.directoryKey) private var directory = ""
    @State private var profiles: [ChromeProfile] = []
    @State private var problem: String?

    var body: some View {
        SwiftUI.Section("Web links") {
            Picker("Open links in", selection: Binding(get: { directory }, set: { new in
                BrowserRouter.select(profiles.first { $0.directory == new })
                directory = new
                refresh()
            })) {
                Text("Default browser").tag("")
                ForEach(profiles) { Text("Chrome: \($0.title)").tag($0.directory) }
                // A chosen profile that has gone stays listed, so the choice is never changed silently.
                if !directory.isEmpty, !profiles.contains(where: { $0.directory == directory }) {
                    Text("Chrome: \(BrowserRouter.selection?.name ?? directory) (unavailable)").tag(directory)
                }
            }
            if let problem {
                Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.warm)
                if let now = profiles.first(where: { $0.directory == directory }) {
                    Button("Use “\(now.name)”") { BrowserRouter.select(now); refresh() }
                }
            }
            if BrowserRouter.chromeURL == nil {
                Hint("Google Chrome isn’t installed.")
            } else if !directory.isEmpty, problem == nil {
                Hint("If this profile can’t be found, Nexus asks before opening a link anywhere else.")
            }
            Button("Test Connection") { BrowserRouter.test { model.showBrowserSettings() } }
        }
        .onAppear(perform: refresh)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refresh() }
    }

    private func refresh() {
        profiles = BrowserRouter.profiles()
        problem = BrowserRouter.problem()
    }
}
