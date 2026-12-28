import Foundation

/// What was changed in an editor, and only that. The record may have changed meanwhile (another device, a reading of Schoology), and what arrived stays.
/// `base` is the record as it was when the editor opened, never the one there is now.
public struct EditSave<T> {
    public let edited: T, base: T
    public private(set) var result: T
    public init(_ edited: T, base: T, onto current: T) { self.edited = edited; self.base = base; result = current }
    public func changed<V: Equatable>(_ path: KeyPath<T, V>) -> Bool { edited[keyPath: path] != base[keyPath: path] }
    public mutating func take<V: Equatable>(_ path: WritableKeyPath<T, V>) { if changed(path) { result[keyPath: path] = edited[keyPath: path] } }
}

extension Project {
    public static func saveEdit(_ edited: Project, base: Project, in data: inout AppData) {
        guard let i = data.projects.firstIndex(where: { $0.id == edited.id }) else { data.projects.append(edited); return }
        var s = EditSave(edited, base: base, onto: data.projects[i])
        s.take(\.name); s.take(\.details); s.take(\.icon); s.take(\.colorHex); s.take(\.deadline); s.take(\.notes); s.take(\.archived)
        data.projects[i] = s.result
    }
}
extension Note {
    public static func saveEdit(_ edited: Note, base: Note, in data: inout AppData) {
        guard let i = data.notes.firstIndex(where: { $0.id == edited.id }) else { data.notes.append(edited); return }
        var s = EditSave(edited, base: base, onto: data.notes[i])
        s.take(\.title); s.take(\.body); s.take(\.projectID)
        data.notes[i] = s.result
    }
}
extension WorkSession {
    public static func saveEdit(_ edited: WorkSession, base: WorkSession, in data: inout AppData) {
        guard let i = data.workSessions.firstIndex(where: { $0.id == edited.id }) else { data.workSessions.append(edited); return }
        var s = EditSave(edited, base: base, onto: data.workSessions[i])
        // What it is for is one choice, and so is when it is: half of either would make no sense.
        if s.changed(\.assignmentID) || s.changed(\.taskID) || s.changed(\.projectID) { s.put(\.assignmentID); s.put(\.taskID); s.put(\.projectID) }
        if s.changed(\.start) || s.changed(\.end) { s.put(\.start); s.put(\.end) }
        s.take(\.title); s.take(\.notes); s.take(\.completedAt); s.take(\.actualMinutes)
        data.workSessions[i] = s.result
    }
}
extension EventItem {
    /// Everything about an event but its times, which each editor writes in its own way.
    public mutating func takeEdit(_ edited: EventItem, base: EventItem) {
        var s = EditSave(edited, base: base, onto: self)
        s.take(\.title); s.take(\.location); s.take(\.notes); s.take(\.category); s.take(\.allDay); s.take(\.recurrence)
        self = s.result
    }
}
extension EditSave { public mutating func put<V>(_ path: WritableKeyPath<T, V>) { result[keyPath: path] = edited[keyPath: path] } }
