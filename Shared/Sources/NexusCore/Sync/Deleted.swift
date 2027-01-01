import Foundation

/// What was deleted lately, here or on another device, and can be taken back. Nothing extra is kept for it: a deletion is a value like any other
/// (`deleted`), and the rest of the thing stays beside it. So this works for what a device deleted that has been lost since.
public enum Deleted {
    public enum Kind: String, Codable, Sendable { case task, event, note, project, theme }
    public struct Item: Equatable, Identifiable, Sendable { public var id: String, kind: Kind, title: String, at: Date }
    /// For how long it is offered.
    public static let days = 60.0
    private static func kind(_ key: String) -> Kind? { ["tk:": .task, "ev:": .event, "nt:": .note, "pj:": .project, "pre:": .theme].first { key.hasPrefix($0.key) }?.value }

    public static func list(_ data: AppData, now: Date = Date()) -> [Item] {
        var out: [String: Item] = [:]; let since = now.addingTimeInterval(-days * 86_400)
        func add(_ id: String, _ k: Kind, _ title: String, _ at: Date) { if at > since, out[id] == nil { out[id] = Item(id: id, kind: k, title: title.isEmpty ? "No title" : title, at: min(at, now)) } }
        for t in data.tasks { if let d = t.deletedAt { add(TaskSync.key(t.id), .task, t.title, d) } }
        for e in data.events { if let d = e.deletedAt { add("ev:" + e.id.uuidString.lowercased(), .event, e.title, d) } }
        if let account = data.syncLink?.account.scope {
            var titles: [String: String] = [:], gone: [String: Date] = [:]
            for v in data.sharedValues where v.account == account && kind(v.key) != nil {
                if v.field == "deleted", v.value == .bool(true) { gone[v.key] = Date(timeIntervalSince1970: Double(v.at.ms) / 1000) }
                if v.field == "title" || v.field == "name", case .string(let s) = v.value { titles[v.key] = s }
            }
            for (k, at) in gone { if let t = titles[k] { add(k, kind(k)!, t, at) } }            // without a name nothing is left of it
        }
        return out.values.sorted { ($0.at, $0.id) > ($1.at, $1.id) }.prefix(200).map { $0 }
    }
    /// Brings one back as it was. Inside a change of the store, which stamps it: the other devices have it again with the next exchange.
    @discardableResult public static func restore(_ id: String, in data: inout AppData, now: Date = Date()) -> Bool {
        if let i = data.tasks.firstIndex(where: { TaskSync.key($0.id) == id && $0.deletedAt != nil }) { data.tasks[i].deletedAt = nil; return true }
        if let i = data.events.firstIndex(where: { "ev:" + $0.id.uuidString.lowercased() == id && $0.deletedAt != nil }) { data.events[i].deletedAt = nil; return true }
        guard let k = kind(id), let account = data.syncLink?.account.scope, let at = data.sharedValues.firstIndex(where: { $0.account == account && $0.key == id && $0.field == "deleted" && $0.value == .bool(true) }) else { return false }
        // Built from what is kept of it, as if it had never been deleted; the values themselves stay, so that the change is seen and stamped.
        var d = data; d.sharedValues[at].value = .bool(false)
        switch k {
        case .note, .project: ProjectSync.project(&d, keys: [id], now: now); guard d.notes != data.notes || d.projects != data.projects else { return false }; data.notes = d.notes; data.projects = d.projects; data.tasks = d.tasks
        case .task: TaskSync.project(&d, keys: [id], now: now); guard d.tasks != data.tasks else { return false }; data.tasks = d.tasks
        case .event: CalendarSync.project(&d, keys: [id], now: now); guard d.events != data.events else { return false }; data.events = d.events
        case .theme: LookSync.project(&d, now: now); guard d.presets != data.presets else { return false }; data.presets = d.presets
        }
        return true
    }
}
