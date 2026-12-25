import AppIntents
import NexusCore

// What Siri, Shortcuts, Spotlight and the Action button can do with Nexus. Each reads or changes the account that is open, by the rules of the app.
// What shows schoolwork asks for an unlocked phone.

private struct NotReady: Error, CustomLocalizedStringResourceConvertible { var localizedStringResource: LocalizedStringResource = "Open Nexus and set it up first." }
private struct NotSaved: Error, CustomLocalizedStringResourceConvertible { var localizedStringResource: LocalizedStringResource = "That could not be saved. This phone may be full." }
@MainActor private func open() throws -> MobileModel { guard let m = Commands.model, m.book.current != nil else { throw NotReady() }; m.tick(); return m }

struct AddTaskIntent: AppIntent {
    static var title: LocalizedStringResource = "Add a Task"; static var description = IntentDescription("Adds a task to Nexus. A day, a time and !high are understood.")
    @Parameter(title: "Task", requestValueDialog: "What do you need to do?") var text: String
    static var parameterSummary: some ParameterSummary { Summary("Add \(\.$text) to Nexus") }
    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let m = try open(), read = QuickCaptureParser.parse(text, now: Date(), calendar: m.calendar); guard !read.title.isEmpty else { throw $text.needsValueError("What do you need to do?") }
        guard m.change(nil, { _ = QuickCaptureParser.add(text, to: &$0, now: Date(), calendar: m.calendar) }) else { throw NotSaved() }
        await m.reminders.planNow(m); m.leaveGlance()
        let when = read.due.map { ", " + m.clock.text(DueDate.day($0, hasTime: read.hasTime, calendar: m.calendar), .dateTime.weekday(.wide).month().day()) + (read.hasTime ? " at " + m.clock.time($0) : "") } ?? ""
        return .result(dialog: "Added: \(read.title)\(when)")
    }
}
struct WhatsDueIntent: AppIntent {
    static var title: LocalizedStringResource = "What’s Due"; static var description = IntentDescription("Says what is late and what is due today and tomorrow."); static var authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication
    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<[String]> {
        let m = try open(), s = Glance.make(m.data, now: Date(), calendar: m.calendar).moment(Date()), tomorrow = s.today.adding(days: 1), today = s.due.filter { $0.day == s.today }, next = s.due.filter { $0.day == tomorrow }
        func list(_ d: [Glance.Due]) -> String { d.prefix(5).map(\.title).joined(separator: ", ") + (d.count > 5 ? " and \(d.count - 5) more" : "") }
        let said = [s.late.isEmpty ? nil : "Late: \(list(s.late)).", today.isEmpty ? nil : "Today: \(list(today)).", next.isEmpty ? nil : "Tomorrow: \(list(next))."].compactMap { $0 }
        return .result(value: (s.late + today + next).map(\.title), dialog: "\(said.isEmpty ? "Nothing is due today or tomorrow." : said.joined(separator: " "))")
    }
}
struct NextClassIntent: AppIntent {
    static var title: LocalizedStringResource = "Next Class"; static var description = IntentDescription("Says which class you are in, and what comes next and where."); static var authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication
    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let m = try open(), g = Glance.make(m.data, now: Date(), calendar: m.calendar), s = g.moment(Date())
        func at(_ x: Glance.Stop) -> String { m.clock.time(x.start) + (x.room.isEmpty ? "" : " in \(x.room)") }
        if let c = s.current { return .result(dialog: "\(c.title) until \(m.clock.time(c.end)).\(s.nextIsToday ? s.next.map { " Then \($0.title) at \(at($0))." } ?? "" : "")") }
        guard let n = s.next else { return .result(dialog: "No classes ahead.") }
        let day = s.nextIsToday ? "" : " " + (s.aheadDay == s.today.adding(days: 1) ? "tomorrow" : "on " + m.clock.text(s.aheadDay, .dateTime.weekday(.wide).month().day()))
        return .result(dialog: "\(n.title)\(day) at \(at(n)).")
    }
}
struct StartFocusIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Start Focusing"; static var description = IntentDescription("Starts the focus timer.")
    @Parameter(title: "Minutes", default: 25, inclusiveRange: (5, 180)) var minutes: Int
    static var parameterSummary: some ParameterSummary { Summary("Focus for \(\.$minutes) minutes") }
    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog { _ = try open(); await Commands.run?(.start(minutes: minutes)); return .result(dialog: "\(minutes) minutes. Go.") }
}
struct StopFocusIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Stop Focusing"; static var description = IntentDescription("Stops the focus timer and keeps what you worked.")
    @MainActor func perform() async throws -> some IntentResult { _ = try open(); await Commands.run?(.stop); return .result() }
}
/// For an automation in the morning: iOS lets this one begin a Live Activity while the app is closed.
struct ShowClassesIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Show Classes on the Lock Screen"; static var description = IntentDescription("Counts down each class on the Lock Screen during the school day.")
    @Parameter(title: "Show", default: true) var on: Bool
    static var parameterSummary: some ParameterSummary { Summary("Show classes on the Lock Screen: \(\.$on)") }
    @MainActor func perform() async throws -> some IntentResult { _ = try open(); await Commands.run?(.classes(on)); return .result() }
}
enum AppPlace: String, AppEnum {
    case today, tasks, calendar, courses, focus, appearance
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "AppPlace"
    static var caseDisplayRepresentations: [AppPlace: DisplayRepresentation] = [.today: "Today", .tasks: "Tasks", .calendar: "Calendar", .courses: "Courses", .focus: "Focus", .appearance: "Appearance"]
    var link: DeepLink { switch self { case .today: .today; case .tasks: .tasks; case .calendar: .calendar(nil); case .courses: .courses; case .focus: .focus(nil, minutes: nil); case .appearance: .appearance } }
}
struct OpenPlaceIntent: AppIntent {
    static var title: LocalizedStringResource = "Open Nexus"; static var openAppWhenRun = true
    @Parameter(title: "AppPlace", default: .today) var place: AppPlace
    static var parameterSummary: some ParameterSummary { Summary("Open \(\.$place)") }
    @MainActor func perform() async throws -> some IntentResult { try open().open(place.link); return .result() }
}
struct NexusShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: WhatsDueIntent(), phrases: ["What’s due in \(.applicationName)", "What’s due with \(.applicationName)"], shortTitle: "What’s Due", systemImageName: "checklist")
        AppShortcut(intent: NextClassIntent(), phrases: ["What’s my next class in \(.applicationName)", "Next class in \(.applicationName)"], shortTitle: "Next Class", systemImageName: "clock")
        AppShortcut(intent: AddTaskIntent(), phrases: ["Add a task to \(.applicationName)", "New \(.applicationName) task"], shortTitle: "Add a Task", systemImageName: "plus")
        AppShortcut(intent: StartFocusIntent(), phrases: ["Start focusing with \(.applicationName)", "Start a \(.applicationName) timer"], shortTitle: "Focus", systemImageName: "timer")
    }
}
