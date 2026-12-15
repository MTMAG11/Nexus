import Foundation
import NexusCore

/// Work sessions and planning. Everything here is a request from the person; suggestions only become
/// sessions when they accept them, and moving a session never touches a deadline.
@MainActor
extension AppModel {
    var availability: WeeklyAvailability { data.preferences.availability ?? .standard }

    func planningEvents(days: Int = 14) -> [ExternalEvent] {
        let start = Calendar.current.startOfDay(for: now)
        return externalEvents(from: start, to: Calendar.current.date(byAdding: .day, value: days, to: start) ?? start)
    }

    func newSession(for itemID: UUID? = nil, kind: WorkItem.Kind? = nil, at start: Date? = nil) {
        let cal = Calendar.current
        let begin = start ?? cal.date(bySetting: .minute, value: 0, of: now.addingTimeInterval(3600)) ?? now.addingTimeInterval(3600)
        var session = WorkSession(start: begin, end: begin.addingTimeInterval(3600))
        if let itemID, let kind { if kind == .assignment { session.assignmentID = itemID } else { session.taskID = itemID } }
        editor = .session(session, isNew: true)
    }

    func saveSession(_ session: WorkSession, isNew: Bool) {
        perform(isNew ? "Add Work Session" : "Edit Work Session") { d in
            if let i = d.workSessions.firstIndex(where: { $0.id == session.id }) { d.workSessions[i] = session } else { d.workSessions.append(session) }
        }
    }

    func deleteSession(_ id: UUID) {
        perform("Delete Work Session", announce: "Deleted the work session") { d in
            if let i = d.workSessions.firstIndex(where: { $0.id == id }) { d.workSessions[i].deletedAt = Date() }
        }
    }

    /// Marks it done, or not done. The time worked is the planned time unless the person says otherwise.
    func toggleSession(_ id: UUID) {
        perform("Complete Work Session") { d in
            guard let i = d.workSessions.firstIndex(where: { $0.id == id }) else { return }
            d.workSessions[i].completedAt = d.workSessions[i].isCompleted ? nil : Date()
            if !d.workSessions[i].isCompleted { d.workSessions[i].actualMinutes = nil }
        }
    }

    func moveSession(_ id: UUID, to start: Date) {
        perform("Move Work Session") { d in
            guard let i = d.workSessions.firstIndex(where: { $0.id == id }) else { return }
            let length = d.workSessions[i].end.timeIntervalSince(d.workSessions[i].start)
            d.workSessions[i].start = start
            d.workSessions[i].end = start.addingTimeInterval(length)
        }
    }

    func suggestPlan() {
        plan = Planner.suggest(data, external: planningEvents(), now: now, calendar: Calendar.current)
        if plan?.suggestions.isEmpty == true { show(plan?.notes.first ?? "There is nothing left to plan.") }
    }

    func accept(_ suggestions: [Planner.Suggestion]) {
        perform("Accept Suggested Time", announce: "Added \(suggestions.count) work session\(suggestions.count == 1 ? "" : "s")") {
            Planner.accept(suggestions, into: &$0, now: Date())
        }
        let taken = Set(suggestions.map(\.id))
        plan?.suggestions.removeAll { taken.contains($0.id) }
        if plan?.suggestions.isEmpty == true { plan = nil }
    }

    func dismiss(_ suggestion: Planner.Suggestion) {
        plan?.suggestions.removeAll { $0.id == suggestion.id }
    }

    func setAvailability(_ value: WeeklyAvailability) {
        var next = value
        next.isDefault = false
        edit { $0.preferences.availability = next }
        plan = nil
    }

    func startOrFinishCurrentSession() {
        let state = MenuBarState.make(data, now: Date(), calendar: Calendar.current)
        if let current = state.currentSession { toggleSession(current.id) }
    }
}

@MainActor
extension AppModel {
    func setEstimate(_ item: WorkItem, _ minutes: Int?) {
        perform("Set Estimate") { d in
            switch item.kind {
            case .assignment: if let i = d.assignments.firstIndex(where: { $0.id == item.id }) { d.assignments[i].estimatedMinutes = minutes }
            case .task: if let i = d.tasks.firstIndex(where: { $0.id == item.id }) { d.tasks[i].estimatedMinutes = minutes }
            }
        }
        plan = nil
    }
}
