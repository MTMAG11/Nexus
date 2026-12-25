import Foundation

/// A stretch of work being timed, and the break after it. Only moments are kept, never a count that has to be running, so it is right again
/// whenever the app is opened: after a pause, a restart, or a night.
public struct FocusTimer: Codable, Equatable, Sendable {
    public enum Phase: String, Codable, Sendable { case work, rest }
    public enum Target: Codable, Hashable, Sendable { case assignment(UUID), task(UUID) }
    public var id = UUID()
    public var phase = Phase.work
    public var target: Target?
    public var title: String
    public var course: String
    public var colorHex: String
    /// When this phase began, had it never been paused.
    public var start: Date
    public var minutes: Int
    public var restMinutes: Int
    public var pausedAt: Date?

    public static let lengths = [15, 25, 45, 60, 90], range = 5...180
    public init(title: String = "", course: String = "", colorHex: String = "", target: Target? = nil, minutes: Int = 25, restMinutes: Int = 5, now: Date) {
        self.title = title; self.course = course; self.colorHex = colorHex; self.target = target; start = now
        self.minutes = min(max(minutes, Self.range.lowerBound), Self.range.upperBound); self.restMinutes = min(max(restMinutes, 1), 60)
    }
    public var length: TimeInterval { Double(phase == .work ? minutes : restMinutes) * 60 }
    /// When it ends if it is not paused.
    public var end: Date { start.addingTimeInterval(length) }
    public var isPaused: Bool { pausedAt != nil }
    public func elapsed(_ now: Date) -> TimeInterval { min(length, max(0, (pausedAt ?? now).timeIntervalSince(start))) }
    public func left(_ now: Date) -> TimeInterval { length - elapsed(now) }
    /// 24:59, or 1:05:00.
    public static func clock(_ seconds: TimeInterval) -> String { let s = max(0, Int(seconds.rounded(.up))); return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60) }
    public func isOver(_ now: Date) -> Bool { !isPaused && now >= end }

    public mutating func pause(_ now: Date) { if pausedAt == nil, now < end { pausedAt = max(now, start) } }
    public mutating func resume(_ now: Date) { guard let p = pausedAt else { return }; start = start.addingTimeInterval(max(0, now.timeIntervalSince(p))); pausedAt = nil }
    public mutating func add(minutes more: Int) { if phase == .work { minutes = min(minutes + more, Self.range.upperBound) } else { restMinutes = min(restMinutes + more, 60) } }
    public func rest(_ now: Date) -> FocusTimer { var t = self; t.id = UUID(); t.phase = .rest; t.start = now; t.pausedAt = nil; return t }
    public func again(_ now: Date) -> FocusTimer { var t = self; t.id = UUID(); t.phase = .work; t.start = now; t.pausedAt = nil; return t }

    /// What was worked, as a finished session. A break, or less than a minute, is not work. Same id, so writing it twice makes one.
    public func session(_ now: Date) -> WorkSession? {
        let worked = Int(elapsed(now) / 60); guard phase == .work, worked >= 1 else { return nil }
        let until = isPaused ? pausedAt! : min(now, end)
        var s = WorkSession(start: until.addingTimeInterval(-Double(worked) * 60), end: until); s.id = id; s.completedAt = until; s.actualMinutes = worked; s.title = target == nil ? title : ""
        switch target { case .assignment(let a): s.assignmentID = a; case .task(let t): s.taskID = t; case nil: break }
        return s
    }
    /// Files it. Returns the minutes, nil when there was nothing to file.
    @discardableResult public func record(in d: inout AppData, now: Date) -> Int? {
        guard let s = session(now) else { return nil }
        if let i = d.workSessions.firstIndex(where: { $0.id == s.id }) { d.workSessions[i] = s } else { d.workSessions.append(s) }
        return s.actualMinutes
    }
    /// A timer for a piece of work, as it is called now.
    public static func on(_ target: Target?, in d: AppData, minutes: Int, restMinutes: Int = 5, now: Date) -> FocusTimer {
        var title = "", course: UUID?
        switch target {
        case .assignment(let id): if let a = d.assignments.first(where: { $0.id == id }) { title = a.title; course = a.courseID }
        case .task(let id): if let t = d.tasks.first(where: { $0.id == id }) { title = t.title; course = t.courseID }
        case nil: break
        }
        let c = course.flatMap { id in d.courses.first { $0.id == id } }
        return FocusTimer(title: title, course: c.map { $0.nickname ?? $0.name } ?? "", colorHex: c?.colorHex ?? "", target: target, minutes: minutes, restMinutes: restMinutes, now: now)
    }
    /// Minutes worked on a day, for the one line that says so.
    public static func worked(on day: Date, in d: AppData, calendar: Calendar) -> Int {
        d.workSessions.filter { $0.deletedAt == nil && $0.completedAt.map { calendar.isDate($0, inSameDayAs: day) } == true }.map(\.workedMinutes).reduce(0, +)
    }

    // One per account, beside its database. It is this device's own: a timer runs where it was started.
    static func file(_ home: URL) -> URL { home.appendingPathComponent("focus.json") }
    public static func load(_ home: URL) -> FocusTimer? { (try? Data(contentsOf: file(home))).flatMap { try? JSONDecoder().decode(FocusTimer.self, from: $0) } }
    public static func save(_ t: FocusTimer?, _ home: URL) {
        guard let t, let b = try? JSONEncoder().encode(t) else { try? FileManager.default.removeItem(at: file(home)); return }
        try? b.write(to: file(home), options: .atomic); FilePermissions.restrict(file(home))
    }
}
