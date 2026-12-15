import Foundation

/// Proposes time for work. It only proposes: nothing is created, moved or removed until you accept.
public enum Planner {
    public struct Suggestion: Identifiable, Equatable {
        public var id = UUID()
        public var itemID: UUID
        public var kind: WorkItem.Kind
        public var title: String
        public var start: Date
        public var end: Date
        public var reason: String
        public var minutes: Int { Int(end.timeIntervalSince(start) / 60) }
    }

    public struct Plan: Equatable {
        public var suggestions: [Suggestion] = []
        /// Work that could not be placed before its deadline, in minutes.
        public var unplaced: [UUID: Int] = [:]
        public var notes: [String] = []
    }

    public static let longestSession = 60
    public static let shortestSession = 15
    public static let mostPerItemPerDay = 120

    /// Fills free working time, earliest deadline first, in sessions of up to an hour. Work already
    /// scheduled counts, existing sessions are never moved, and nothing goes over a calendar event.
    public static func suggest(_ data: AppData, external: [ExternalEvent] = [], now: Date, horizonDays: Int = 14,
                               only: Set<UUID>? = nil, calendar: Calendar) -> Plan {
        var plan = Plan()
        let horizon = calendar.date(byAdding: .day, value: horizonDays, to: calendar.startOfDay(for: now)) ?? now
        var busy = Workload.busyIntervals(data, external: external, from: now, to: horizon)
        // Planned sessions occupy their time too, so two suggestions never overlap one you made.
        busy += data.workSessions.filter { $0.deletedAt == nil && !$0.isCompleted && $0.end > now }.map(\.interval)
        let granule = TimeInterval(shortestSession * 60)
        var slots = Workload.freeSlots(from: now, to: horizon, data: data, busy: busy, calendar: calendar)
        let items = Workload.items(data, now: now, calendar: calendar).filter { only?.contains($0.id) ?? true }
        if items.contains(where: { !$0.hasEstimate && $0.due != nil }) {
            plan.notes.append("Work without an estimate can't be planned. Add an estimate to include it.")
        }
        var perDay: [String: Int] = [:]
        for item in items {
            guard let minutes = item.remainingMinutes, let due = Workload.deadline(item.due, hasTime: item.hasTime, calendar: calendar) else { continue }
            var need = minutes - item.scheduledMinutes
            guard need > 0, due > now else { continue }
            var index = 0
            while need >= shortestSession, index < slots.count {
                let slot = slots[index]
                guard slot.start < due else { break }
                let day = "\(item.id)-\(calendar.startOfDay(for: slot.start).timeIntervalSince1970)"
                let room = mostPerItemPerDay - (perDay[day] ?? 0)
                let usable = min(slot.end, due).timeIntervalSince(slot.start)
                let length = min(Double(min(need, longestSession, room)) * 60, usable)
                let rounded = (length / granule).rounded(.down) * granule
                if rounded < granule { index += 1; continue }
                let start = slot.start, end = slot.start.addingTimeInterval(rounded)
                plan.suggestions.append(Suggestion(itemID: item.id, kind: item.kind, title: item.title, start: start, end: end,
                                                   reason: reason(item, due: due, calendar: calendar)))
                perDay[day, default: 0] += Int(rounded / 60)
                need -= Int(rounded / 60)
                if slot.end.timeIntervalSince(end) >= granule { slots[index] = DateInterval(start: end, end: slot.end) } else { slots.remove(at: index) }
                if room - Int(rounded / 60) <= 0 { index += 1 }
            }
            if need >= shortestSession { plan.unplaced[item.id] = need }
        }
        plan.suggestions.sort { $0.start < $1.start }
        return plan
    }

    private static func reason(_ item: WorkItem, due: Date, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar; formatter.timeZone = calendar.timeZone
        formatter.setLocalizedDateFormatFromTemplate("EEEMMMd")
        return "Due \(formatter.string(from: due.addingTimeInterval(-1))); about \(Workload.hours(item.remainingMinutes ?? 0)) left."
    }

    /// Turns accepted suggestions into sessions. The caller chooses which.
    public static func accept(_ suggestions: [Suggestion], into data: inout AppData, now: Date = Date()) {
        for s in suggestions {
            var session = WorkSession(start: s.start, end: s.end)
            session.origin = .suggested
            session.title = s.title
            if s.kind == .assignment { session.assignmentID = s.itemID } else { session.taskID = s.itemID }
            session.createdAt = now
            data.workSessions.append(session)
        }
    }
}

public enum SessionConflicts {
    public struct Issue: Identifiable, Equatable {
        public enum Kind: String { case overlapsSession, overlapsEvent, afterDeadline, notEnoughScheduled, overfullDay }
        public var kind: Kind
        public var message: String
        public var sessionID: UUID?
        public var itemID: UUID?
        public var id: String { "\(kind.rawValue)-\(sessionID?.uuidString ?? "")-\(itemID?.uuidString ?? "")" }
    }

    public static func find(_ data: AppData, external: [ExternalEvent] = [], now: Date, calendar: Calendar) -> [Issue] {
        var issues: [Issue] = []
        let sessions = data.workSessions.filter { $0.deletedAt == nil && !$0.isCompleted && $0.end > now }.sorted { $0.start < $1.start }
        let items = Dictionary(Workload.items(data, now: now, calendar: calendar).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        func name(_ s: WorkSession) -> String { s.title.isEmpty ? "A work session" : "“\(s.title)”" }
        for (i, a) in sessions.enumerated() {
            for b in sessions[(i + 1)...] where b.start < a.end && b.end > a.start {
                issues.append(Issue(kind: .overlapsSession, message: "\(name(a)) overlaps \(name(b)).", sessionID: a.id))
            }
            let events = Workload.busyIntervals(data, external: external, from: a.start, to: a.end)
            if let hit = events.first { _ = hit; issues.append(Issue(kind: .overlapsEvent, message: "\(name(a)) is during something on your calendar.", sessionID: a.id)) }
            let itemID = a.assignmentID ?? a.taskID
            if let itemID, let item = items[itemID], let due = Workload.deadline(item.due, hasTime: item.hasTime, calendar: calendar), a.end > due {
                issues.append(Issue(kind: .afterDeadline, message: "\(name(a)) is after the deadline of “\(item.title)”.", sessionID: a.id, itemID: itemID))
            }
        }
        for item in items.values {
            guard let need = item.remainingMinutes, let _ = item.due, item.scheduledMinutes > 0, item.scheduledMinutes < need else { continue }
            issues.append(Issue(kind: .notEnoughScheduled, message: "“\(item.title)” has \(Workload.hours(item.scheduledMinutes)) scheduled but needs about \(Workload.hours(need)).", itemID: item.id))
        }
        let byDay = Dictionary(grouping: sessions) { calendar.startOfDay(for: $0.start) }
        for (day, list) in byDay {
            let busy = Workload.busyIntervals(data, external: external, from: day, to: calendar.date(byAdding: .day, value: 1, to: day) ?? day)
            let capacity = Int(Workload.freeSlots(from: day, to: calendar.date(byAdding: .day, value: 1, to: day) ?? day, data: data, busy: busy, calendar: calendar).map(\.duration).reduce(0, +) / 60)
            let planned = list.map(\.plannedMinutes).reduce(0, +)
            if planned > max(capacity, 0) + 30 {
                issues.append(Issue(kind: .overfullDay, message: "\(Workload.hours(planned)) is planned for one day with \(Workload.hours(capacity)) of working time.", sessionID: list.first?.id))
            }
        }
        return issues.sorted { $0.id < $1.id }
    }
}
