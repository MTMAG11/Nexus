import Foundation

/// A place in Nexus as an address: nexus://today, nexus://assignment/<id>, nexus://focus?minutes=25. Used by widgets, Live Activities, notifications and
/// Shortcuts. An address only opens something or fills in a form; nothing is changed, finished or deleted by one, because anybody can make one.
public enum DeepLink: Equatable, Sendable {
    case today, tasks, calendar(LocalDate?), courses, course(UUID), assignment(UUID), task(UUID), focus(FocusTimer.Target?, minutes: Int?), add(String?), search(String?), appearance, reminders
    public static let scheme = "nexus"
    public init?(_ url: URL) {
        guard url.scheme?.lowercased() == Self.scheme, let c = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        let path = c.path.split(separator: "/").map(String.init), id = path.first.flatMap(UUID.init(uuidString:))
        func q(_ n: String) -> String? { c.queryItems?.first { $0.name == n }?.value.map { String($0.prefix(300)) }.flatMap { $0.isEmpty ? nil : $0 } }
        switch (c.host ?? "").lowercased() {
        case "today", "": self = .today
        case "tasks": self = .tasks
        case "calendar": self = .calendar(path.first.flatMap { LocalDate($0) })
        case "courses": self = .courses
        case "course": guard let id else { return nil }; self = .course(id)
        case "assignment": guard let id else { return nil }; self = .assignment(id)
        case "task": guard let id else { return nil }; self = .task(id)
        case "focus":
            let t = path.count == 2 ? UUID(uuidString: path[1]) : nil
            self = .focus(path.first == "assignment" ? t.map { .assignment($0) } : path.first == "task" ? t.map { .task($0) } : nil, minutes: q("minutes").flatMap(Int.init).flatMap { FocusTimer.range.contains($0) ? $0 : nil })
        case "add": self = .add(q("text"))
        case "search": self = .search(q("text"))
        case "appearance": self = .appearance
        case "reminders": self = .reminders
        default: return nil
        }
    }
    public var url: URL {
        var c = URLComponents(); c.scheme = Self.scheme
        func put(_ host: String, _ path: String = "", _ q: [(String, String?)] = []) { c.host = host; c.path = path; let i = q.compactMap { n, v in v.map { URLQueryItem(name: n, value: $0) } }; if !i.isEmpty { c.queryItems = i } }
        switch self {
        case .today: put("today")
        case .tasks: put("tasks")
        case .calendar(let d): put("calendar", d.map { "/\($0)" } ?? "")
        case .courses: put("courses")
        case .course(let i): put("course", "/\(i)")
        case .assignment(let i): put("assignment", "/\(i)")
        case .task(let i): put("task", "/\(i)")
        case .focus(let t, let m):
            let p: String; switch t { case .assignment(let i): p = "/assignment/\(i)"; case .task(let i): p = "/task/\(i)"; case nil: p = "" }
            put("focus", p, [("minutes", m.map(String.init))])
        case .add(let t): put("add", "", [("text", t)])
        case .search(let t): put("search", "", [("text", t)])
        case .appearance: put("appearance")
        case .reminders: put("reminders")
        }
        return c.url!
    }
}
