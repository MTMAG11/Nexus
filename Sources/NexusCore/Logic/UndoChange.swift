import Foundation

/// One change a person made, reversible without disturbing anything that happened since.
///
/// Each field the change touched goes back only if it still holds the value the change gave it, so a
/// sync that arrived in the meantime keeps its updates. Settings and sync history are never undone.
public struct UndoChange {
    public let before: AppData
    public let after: AppData

    public init(before: AppData, after: AppData) {
        self.before = before
        self.after = after
    }

    public var isEmpty: Bool {
        before.tasks == after.tasks && before.assignments == after.assignments && before.projects == after.projects
            && before.courses == after.courses && before.events == after.events && before.notes == after.notes
            && before.workSessions == after.workSessions && before.timetables == after.timetables
    }

    public func revert(_ data: inout AppData) {
        Self.revert(&data.tasks, before.tasks, after.tasks)
        Self.revert(&data.assignments, before.assignments, after.assignments)
        Self.revert(&data.projects, before.projects, after.projects)
        Self.revert(&data.courses, before.courses, after.courses)
        Self.revert(&data.events, before.events, after.events)
        Self.revert(&data.notes, before.notes, after.notes)
        Self.revert(&data.workSessions, before.workSessions, after.workSessions)
        Self.revert(&data.timetables, before.timetables, after.timetables)
    }

    private static func revert<T: Record>(_ current: inout [T], _ before: [T], _ after: [T]) {
        if before == after { return }
        let old = Dictionary(before.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let new = Dictionary(after.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        // Records the change created are removed, unless a sync has since found the same work: then it is
        // Schoology's record too, and removing it would undo the sync.
        current.removeAll { record in
            guard old[record.id] == nil, let created = new[record.id] else { return false }
            if let now = record as? Assignment, let then = created as? Assignment, then.sources.isEmpty, !now.sources.isEmpty { return false }
            return true
        }
        for (position, record) in before.enumerated() {
            guard let changed = new[record.id] else {
                // Records the change removed come back where they were.
                if !current.contains(where: { $0.id == record.id }) { current.insert(record, at: min(position, current.count)) }
                continue
            }
            guard changed != record, let i = current.firstIndex(where: { $0.id == record.id }),
                  let merged = merge(current[i], back: record, from: changed) else { continue }
            current[i] = merged
        }
    }

    private static func merge<T: Record>(_ current: T, back old: T, from new: T) -> T? {
        guard var now = fields(current), let was = fields(old), let became = fields(new) else { return nil }
        for key in Set(was.keys).union(became.keys) where key != "modifiedAt" {
            guard !same(was[key], became[key]), same(now[key], became[key]) else { continue }
            now[key] = was[key]
        }
        guard let bytes = try? JSONSerialization.data(withJSONObject: now) else { return nil }
        return try? JSONDecoder().decode(T.self, from: bytes)
    }

    private static func fields<T: Encodable>(_ value: T) -> [String: Any]? {
        guard let bytes = try? JSONEncoder().encode(value),
              var object = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any] else { return nil }
        // Sets are written in no particular order.
        if let list = object["lockedFields"] as? [String] { object["lockedFields"] = list.sorted() }
        return object
    }

    private static func same(_ a: Any?, _ b: Any?) -> Bool {
        switch (a, b) {
        case (nil, nil): return true
        case let (a?, b?): return (a as? NSObject)?.isEqual(b) ?? false
        default: return false
        }
    }
}
