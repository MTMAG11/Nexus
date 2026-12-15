import SwiftUI
import NexusCore

struct OnboardingView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Image(systemName: "point.3.connected.trianglepath.dotted").font(.system(size: 44)).foregroundStyle(Theme.accent)
            Text("Welcome to Nexus Desk").font(.system(size: 28, weight: .bold, design: .rounded))
            Text("School, projects and everyday life in one place. Everything stays on this Mac.").foregroundStyle(.secondary)
            row("tray.and.arrow.down", "Capture from anywhere", "Press ⌃⌥Space and type “Finish essay Thursday”.")
            row("graduationcap", "Connect Schoology", "Add your calendar feed, the browser extension, or both.")
            row("calendar", "Bring in Apple Calendar", "You choose which calendars appear. Nothing is read until you allow it.")
            row("bell", "Quiet by default", "Notifications stay off until you turn them on.")
            Spacer()
            HStack {
                Button("Set Up Integrations") { finish(.settings) }
                Spacer()
                Button("Start Using Nexus Desk") { finish(.dashboard) }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }
        }
        .padding(32)
        .frame(width: 520, height: 500)
        .interactiveDismissDisabled()
    }

    private func row(_ icon: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.title3).foregroundStyle(Theme.accent).frame(width: 28)
            VStack(alignment: .leading) {
                Text(title).font(.headline)
                Text(text).font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    private func finish(_ section: Section) {
        model.section = section
        model.edit { $0.preferences.onboardingDone = true }
    }
}
