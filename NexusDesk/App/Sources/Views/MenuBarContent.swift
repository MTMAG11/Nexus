import SwiftUI
import NexusCore

/// A small window from the menu bar. It reads stored data only and spends nothing while closed.
struct MenuBarContent: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let state = MenuBarState.make(model.data, now: Date(), calendar: Calendar.current)
        VStack(alignment: .leading, spacing: 10) {
            if model.focus != nil { FocusLine(); Divider() }
            if let label = state.snapshot.rotationLabel, state.snapshot.day.state == .school {
                Text(label).deskFont(.caption).foregroundStyle(.secondary)
            }
            if let c = state.snapshot.current {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Now").deskFont(.caption).foregroundStyle(.secondary)
                    Text(c.title).deskFont(.headline).lineLimit(1)
                    Text("until \(model.schoolTime(c.end)) · \(state.snapshot.minutesLeft ?? 0) min left").deskFont(.callout).foregroundStyle(.secondary)
                }
            }
            if let n = state.snapshot.next {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Next class").deskFont(.caption).foregroundStyle(.secondary)
                    Text(n.title).deskFont(.headline).lineLimit(1)
                    Text(state.snapshot.nextIsToday ? "\(model.schoolTime(n.start))" + (n.room.isEmpty ? "" : " · \(n.room)") : "\(Format.day(n.start)), \(model.schoolTime(n.start))").deskFont(.callout).foregroundStyle(.secondary)
                }
            }
            if let e = state.nextEvent {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Next event").deskFont(.caption).foregroundStyle(.secondary)
                    Text(e.title).lineLimit(1)
                    Text(Format.time(e.start)).deskFont(.caption).foregroundStyle(.secondary)
                }
            }
            if state.snapshot.current != nil || state.snapshot.next != nil || state.nextEvent != nil { Divider() }
            if let next = state.nextDeadline {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Next deadline").deskFont(.caption).foregroundStyle(.secondary)
                    Text(next.title).deskFont(.headline).lineLimit(2)
                    Text(Format.due(next.due, hasTime: next.hasTime)).deskFont(.callout).foregroundStyle(Theme.dueColor(next.due, hasTime: next.hasTime, overdue: false, now: Date()))
                }
            } else { Text("Nothing upcoming").deskFont(.headline) }
            HStack(spacing: 14) {
                if state.overdue > 0 { Label("\(state.overdue) overdue", systemImage: "exclamationmark.circle").foregroundStyle(.red) }
                Label("\(state.dueToday) due today", systemImage: "calendar")
            }.deskFont(.callout)
            if let current = state.currentSession {
                Divider()
                Text("Working now").deskFont(.caption).foregroundStyle(.secondary)
                Text(current.title.isEmpty ? "Work session" : current.title).lineLimit(1)
                Text("until \(Format.time(current.end))").deskFont(.caption).foregroundStyle(.secondary)
                Button("Mark Session Done") { model.startOrFinishCurrentSession() }
            } else if let next = state.nextSession {
                Divider()
                Text("Next session").deskFont(.caption).foregroundStyle(.secondary)
                Text(next.title.isEmpty ? "Work session" : next.title).lineLimit(1)
                Text("\(Format.day(next.start)), \(Format.time(next.start))").deskFont(.caption).foregroundStyle(.secondary)
            }
            Divider()
            Text(state.lastSync).deskFont(.caption).foregroundStyle(.secondary)
            HStack {
                Button("Open") { activate(.dashboard) }
                Button("Schedule") { activate(.schedule) }
                Button("New Task") { model.showQuickCapture() }
                Button("Focus") { openWindow(id: "focus"); NSApp.activate(ignoringOtherApps: true) }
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
        return model.data.assignments.filter { $0.deletedAt == nil && $0.isOpen && (Workload.deadline($0.dueDate, hasTime: $0.hasTime, calendar: model.schoolCalendar) ?? .distantPast) > now }.min { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
    }

    private func activate(_ section: Section?) {
        if let section { model.section = section }
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}


/// The text beside the menu bar icon. It follows the app's own minute (`now`): a TimelineView in a menu bar label sizes itself for ever and
/// freezes the app, which choosing any text here used to do.
struct MenuBarLabel: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        // Whole minutes of a focus timer: seconds counting there are no help to anyone trying to focus.
        if let m = model.focusMinutesLeft { Label("\(m) min", systemImage: "timer").labelStyle(.titleAndIcon) }
        else if let c = model.data.preferences.menuBarTitle, let text = MenuBarState.make(model.data, now: model.now, calendar: .current).title(c) { Label(text, systemImage: "checklist").labelStyle(.titleAndIcon) }
        else { Image(systemName: "checklist") }
    }
}
