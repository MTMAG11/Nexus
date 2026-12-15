import Foundation

/// Orders what to do next, and says why. Nothing is ever hidden: this only changes the order.
public enum Prioritizer {
    public struct Ranked: Identifiable, Equatable {
        public var item: WorkItem
        public var score: Double
        public var reasons: [String]
        public var id: UUID { item.id }
    }

    public static func rank(_ data: AppData, now: Date, calendar: Calendar) -> [Ranked] {
        let items = Workload.items(data, now: now, calendar: calendar)
        let today = calendar.startOfDay(for: now)
        let sessionsToday = Set(data.workSessions.filter { $0.deletedAt == nil && !$0.isCompleted && calendar.isDate($0.start, inSameDayAs: now) }.compactMap { $0.assignmentID ?? $0.taskID })
        return items.map { item in
            var score = 0.0
            var reasons: [String] = []
            if let due = Workload.deadline(item.due, hasTime: item.hasTime, calendar: calendar) {
                let hours = due.timeIntervalSince(now) / 3600
                if hours <= 0 { score += 100; reasons.append("overdue") }
                else if hours <= 24 { score += 80; reasons.append(calendar.isDate(due.addingTimeInterval(-1), inSameDayAs: now) ? "due today" : "due within a day") }
                else if hours <= 72 { score += 55; reasons.append("due in the next three days") }
                else if hours <= 168 { score += 30; reasons.append("due this week") }
                else { score += 10 }
            } else { reasons.append("no deadline") }
            if item.priority > .none { score += Double(item.priority.rawValue) * 10; reasons.append("\(item.priority.label.lowercased()) priority") }
            if item.isAssessment { score += 15; reasons.append("assessment") }
            if let minutes = item.remainingMinutes, minutes >= 90 { score += 8; reasons.append("about \(Workload.hours(minutes)) left") }
            if sessionsToday.contains(item.id) { score += 12; reasons.append("a session is planned today") }
            if let day = item.priorityDay, calendar.isDate(day, inSameDayAs: today) { score += 1000; reasons.insert("you picked it for today", at: 0) }
            return Ranked(item: item, score: score, reasons: reasons)
        }.sorted { $0.score == $1.score ? $0.item.title < $1.item.title : $0.score > $1.score }
    }
}
