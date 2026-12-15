import SwiftUI
import NexusCore

/// A small window from the menu bar. It reads stored data only and spends nothing while closed.
struct MenuBarContent: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let state = MenuBarState.make(model.data, now: Date(), calendar: Calendar.current)
        VStack(alignment: .leading, spacing: 10) {
            if let next = state.nextDeadline {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Next deadline").font(.caption).foregroundStyle(.secondary)
                    Text(next.title).font(.headline).lineLimit(2)
                    Text(Format.due(next.due, hasTime: true)).font(.callout).foregroundStyle(Theme.dueColor(next.due, overdue: false, now: Date()))
                }
            } else { Text("Nothing upcoming").font(.headline) }
            HStack(spacing: 14) {
                if state.overdue > 0 { Label("\(state.overdue) overdue", systemImage: "exclamationmark.circle").foregroundStyle(.red) }
                Label("\(state.dueToday) due today", systemImage: "calendar")
            }.font(.callout)
            if let current = state.currentSession {
                Divider()
                Text("Working now").font(.caption).foregroundStyle(.secondary)
                Text(current.title.isEmpty ? "Work session" : current.title).lineLimit(1)
                Text("until \(Format.time(current.end))").font(.caption).foregroundStyle(.secondary)
                Button("Mark Session Done") { model.startOrFinishCurrentSession() }
            } else if let next = state.nextSession {
                Divider()
                Text("Next session").font(.caption).foregroundStyle(.secondary)
                Text(next.title.isEmpty ? "Work session" : next.title).lineLimit(1)
                Text("\(Format.day(next.start)), \(Format.time(next.start))").font(.caption).foregroundStyle(.secondary)
            }
            Divider()
            Text(state.lastSync).font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("Open") { activate(.dashboard) }
                Button("Plan") { activate(.plan) }
                Button("New Task") { model.showQuickCapture() }
            }
            HStack {
                Button("Sync Schoology") { Task { await model.syncFeed() } }.disabled(!model.hasFeedURL)
                if let target = nextAssignment() { Button("Next Assignment") { activate(nil); model.editor = .assignment(target, isNew: false) } }
            }
        }
        .padding(14)
        .frame(width: 290, alignment: .leading)
    }

    private func nextAssignment() -> Assignment? {
        let now = Date()
        return model.data.assignments.filter { $0.deletedAt == nil && $0.isOpen && ($0.dueDate ?? .distantPast) > now }.min { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
    }

    private func activate(_ section: Section?) {
        if let section { model.section = section }
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}
