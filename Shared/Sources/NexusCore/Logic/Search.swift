import Foundation

public struct SearchResult: Identifiable, Equatable {
    public enum Kind: String, CaseIterable {
        case task = "Tasks", assignment = "Assignments", project = "Projects", event = "Events", note = "Notes"
    }
    public var kind: Kind
    public var id: String
    public var recordID: UUID?
    public var title: String
    public var snippet: String
    public var date: Date?
}

public enum Search {
    /// Every word of the query must appear somewhere in the item. Title hits rank first.
    public static func run(_ query: String, in data: AppData, external: [ExternalEvent] = [], limit: Int = 60, calendar: Calendar = .current) -> [SearchResult] {
        let words = TextNormalize.key(query).split(separator: " ").map(String.init)
        guard !words.isEmpty else { return [] }
        var found: [(Int, SearchResult)] = []
        func consider(_ kind: SearchResult.Kind, _ key: String, _ recordID: UUID?, _ title: String, _ body: [String], _ date: Date?) {
            let t = TextNormalize.key(title)
            let all = t + " " + TextNormalize.key(body.joined(separator: " "))
            guard words.allSatisfy({ all.contains($0) }) else { return }
            let score = words.allSatisfy { t.contains($0) } ? (t.hasPrefix(words[0]) ? 0 : 1) : 2
            let snippet = body.first { !$0.isEmpty }?.replacingOccurrences(of: "\n", with: " ") ?? ""
            found.append((score, SearchResult(kind: kind, id: key, recordID: recordID, title: title,
                                              snippet: String(snippet.prefix(120)), date: date)))
        }
        let projects = Dictionary(data.projects.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        for t in data.tasks where t.deletedAt == nil {
            consider(.task, t.id.uuidString, t.id, t.title, [t.notes, t.category, t.projectID.flatMap { projects[$0] } ?? ""], t.dueDate.map { DueDate.start($0, hasTime: t.hasTime, calendar: calendar) })
        }
        for a in data.assignments where a.deletedAt == nil {
            consider(.assignment, a.id.uuidString, a.id, a.title, [a.courseName, a.details, a.notes], a.dueDate.map { DueDate.start($0, hasTime: a.hasTime, calendar: calendar) })
        }
        for p in data.projects {
            consider(.project, p.id.uuidString, p.id, p.name, [p.details, p.notes] + p.milestones.map(\.title), p.deadline.map { DueDate.start($0, hasTime: false, calendar: calendar) })
        }
        for e in data.events where e.deletedAt == nil && !e.missingFromFeed {
            consider(.event, e.id.uuidString, e.id, e.title, [e.location, e.notes], e.start)
        }
        for e in external { consider(.event, "apple:\(e.id)@\(e.start.timeIntervalSince1970)", nil, e.title, [e.location, e.notes], e.start) }
        for n in data.notes { consider(.note, n.id.uuidString, n.id, n.title, [n.body], n.modifiedAt) }
        return found.sorted { ($0.0, $0.1.title) < ($1.0, $1.1.title) }.prefix(limit).map(\.1)
    }
}
