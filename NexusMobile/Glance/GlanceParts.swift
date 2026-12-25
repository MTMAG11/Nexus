import SwiftUI
import ActivityKit
import AppIntents
import NexusCore

// Shared by the app and its widgets.

extension Color {
    init(hex: String) {
        let v = UInt64(hex.drop { $0 == "#" }.prefix(6), radix: 16) ?? 0x808080
        self.init(.sRGB, red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255)
    }
}

// MARK: Live Activities. Everything they show counts by itself; the app only speaks up when a phase really changes.

struct FocusAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var title: String, course: String, colorHex: String, isRest: Bool, start: Date, end: Date
        /// Seconds left, while paused.
        var paused: Double?
        init(_ t: FocusTimer, now: Date = Date()) { title = t.title; course = t.course; colorHex = t.colorHex; isRest = t.phase == .rest; start = t.start; end = t.end; paused = t.isPaused ? t.left(now) : nil }
    }
}
struct ClassAttributes: ActivityAttributes {
    /// The class that is on, or the wait for one, and what follows it.
    struct ContentState: Codable, Hashable {
        struct Stop: Codable, Hashable { var title: String, room: String, colorHex: String, start: Date, end: Date }
        var now: Stop?, next: Stop?
    }
}

// MARK: What a button outside the app may ask for. It runs in the app, which iOS wakes for it.

@MainActor enum Commands {
    enum Command: Sendable { case pause, resume, stop, rest, again, start(minutes: Int), done(String), classes(Bool) }
    /// Set by the app. In the widget there is nobody to do it, and it is never called there.
    static var run: ((Command) async -> Void)?
}
struct FocusPause: LiveActivityIntent {
    static var title: LocalizedStringResource = "Pause or resume the focus timer"; static var isDiscoverable = false
    @Parameter(title: "Resume") var resume: Bool
    init() {}; init(resume: Bool) { self.resume = resume }
    func perform() async throws -> some IntentResult { await Commands.run?(resume ? .resume : .pause); return .result() }
}
struct FocusStop: LiveActivityIntent {
    static var title: LocalizedStringResource = "Stop the focus timer"; static var isDiscoverable = false
    func perform() async throws -> some IntentResult { await Commands.run?(.stop); return .result() }
}
struct FocusNext: LiveActivityIntent {
    static var title: LocalizedStringResource = "Take a break or go on"; static var isDiscoverable = false
    @Parameter(title: "Break") var rest: Bool
    init() {}; init(rest: Bool) { self.rest = rest }
    func perform() async throws -> some IntentResult { await Commands.run?(rest ? .rest : .again); return .result() }
}
/// A tick on a widget. A Live Activity's kind of intent, because that kind runs in the app: only the app may change the student's data.
struct TickWork: LiveActivityIntent {
    static var title: LocalizedStringResource = "Mark done"; static var isDiscoverable = false; static var authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication
    @Parameter(title: "Work") var work: String
    init() {}; init(work: String) { self.work = work }
    func perform() async throws -> some IntentResult { await Commands.run?(.done(work)); return .result() }
}
