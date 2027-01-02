import SwiftUI
import NexusCore

/// One line for something on the calendar: a filled chip for what happens, a hollow one for what is due.
struct ItemChip: View {
    @Environment(\.desk) private var desk
    @Environment(AppModel.self) private var model
    var item: AgendaItem
    var showTime = true
    /// The day it is drawn on, when it may cover several.
    var day: LocalDate?

    var body: some View {
        let color = item.ink(desk), span = model.days(of: item)
        let before = day.map { span.lowerBound < $0 } ?? false, after = day.map { span.upperBound > $0 } ?? false
        let shape = UnevenRoundedRectangle(topLeadingRadius: before ? 0 : 4, bottomLeadingRadius: before ? 0 : 4, bottomTrailingRadius: after ? 0 : 4, topTrailingRadius: after ? 0 : 4)
        HStack(spacing: 4) {
            if let icon = item.icon { Image(systemName: item.completed ? "checkmark.circle.fill" : icon).deskFont(size: 9).foregroundStyle(color) }
            Text(item.title).strikethrough(item.completed).lineLimit(1)
            Spacer(minLength: 0)
            if showTime && !item.allDay && !before { Text(model.calendarTime(item.start)).deskFont(.caption2).foregroundStyle(.secondary).lineLimit(1).fixedSize() }
        }
        .deskFont(.caption)
        .padding(.horizontal, 5).padding(.vertical, 2)
        .background(color.opacity(item.isDeadline ? 0.05 : 0.24), in: shape)
        .overlay { if item.isDeadline { shape.strokeBorder(color.opacity(0.75), style: StrokeStyle(lineWidth: 1, dash: [3, 2])) } }
        .opacity(item.completed ? 0.55 : 1)
        .contentShape(Rectangle())
        .calendarItem(item)
    }
}

/// A click that closes a popover does nothing else, so the calendar remembers when one last closed.
@MainActor
enum CalendarPopover {
    static var closed = ContinuousClock.Instant.now
    static var justClosed: Bool { closed.duration(to: .now) < .milliseconds(400) }
}

/// How anything on the calendar answers to a click, the keyboard, the context menu and VoiceOver.
private struct CalendarItemActions: ViewModifier {
    @Environment(AppModel.self) private var model
    var item: AgendaItem
    @State private var details = false

    func body(content: Content) -> some View {
        content
            .rowAction { activate() }
            .onKeyPress(keys: [.upArrow, .downArrow, .leftArrow, .rightArrow]) { press in
                guard press.modifiers.contains(.option), model.isMovable(item) else { return .ignored }
                switch press.key {
                case .upArrow: model.shift(item, minutes: -15)
                case .downArrow: model.shift(item, minutes: 15)
                case .leftArrow: model.shift(item, days: -1)
                default: model.shift(item, days: 1)
                }
                return .handled
            }
            .onKeyPress(.escape) { guard details else { return .ignored }; details = false; return .handled }
            .contextMenu { CalendarItemMenu(item: item) }
            .onChange(of: details) { if !details { CalendarPopover.closed = .now } }
            .popover(isPresented: $details, arrowEdge: .trailing) { DeadlineDetails(item: item) { details = false } }
            .help(help)
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { activate() }
            .accessibilityLabel(help)
            .accessibilityHint(model.isMovable(item) ? "Option and the arrow keys move it" : "")
    }

    /// Work shows what it is with its tick and link beside it; anything else opens.
    private func activate() {
        switch item.kind {
        case .assignment, .task: details = true
        default: model.open(item)
        }
    }
    private var help: String {
        let time = item.allDay ? nil : item.isDeadline ? "due \(model.calendarTime(item.start))" : "\(model.calendarTime(item.start))–\(model.calendarTime(item.end))"
        return [item.title, time, item.subtitle.isEmpty ? nil : item.subtitle, item.completed ? "done" : nil].compactMap { $0 }.joined(separator: ", ")
    }
}

extension View {
    func calendarItem(_ item: AgendaItem) -> some View { modifier(CalendarItemActions(item: item)) }
}

struct CalendarItemMenu: View {
    @Environment(AppModel.self) private var model
    var item: AgendaItem

    var body: some View {
        Button("Open") { model.open(item) }
        switch item.kind {
        case .assignment(let id): Button(item.completed ? "Mark Not Done" : "Mark Done") { model.toggleAssignment(id) }
        case .task(let id): Button(item.completed ? "Mark Not Done" : "Mark Done") { model.toggleTask(id) }
        default: EmptyView()
        }
        if model.isMovable(item) {
            Menu("Move") {
                Button("A Day Earlier") { model.shift(item, days: -1) }
                Button("A Day Later") { model.shift(item, days: 1) }
                Button("A Week Later") { model.shift(item, days: 7) }
                if !item.allDay {
                    Divider()
                    Button("15 Minutes Earlier") { model.shift(item, minutes: -15) }
                    Button("15 Minutes Later") { model.shift(item, minutes: 15) }
                }
            }
            if model.isResizable(item) {
                Menu("Length") {
                    Button("15 Minutes Shorter") { stretch(-15) }.disabled(item.end.timeIntervalSince(item.start) <= 15 * 60)
                    Button("15 Minutes Longer") { stretch(15) }
                }
            }
            if case .event(let id) = item.kind {
                Divider()
                Button("Delete…", role: .destructive) { model.deleteEvent(id, at: item.occurrence, title: item.title) }
            }
        }
    }
    private func stretch(_ minutes: Int) { let w = model.walls(item); model.place(item, start: w.start, end: w.end.adding(minutes: minutes)) }
}

/// An assignment or to-do, looked at from the calendar.
private struct DeadlineDetails: View {
    @Environment(\.desk) private var desk
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    var item: AgendaItem
    var close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 2).fill(item.ink(desk)).frame(width: 8, height: 8)
                    Text(item.subtitle).deskFont(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Text(item.title).deskFont(.headline).strikethrough(item.completed).fixedSize(horizontal: false, vertical: true)
                Text(when).deskFont(.callout).foregroundStyle(.secondary)
            }
            HStack {
                Button(item.completed ? "Mark Not Done" : "Mark Done") { toggle(); close() }.buttonStyle(.borderedProminent)
                if let link { Button("Open in Schoology") { openURL(link); close() } }
                Button("Details") { close(); DispatchQueue.main.async { model.open(item) } }
            }
        }
        .onExitCommand(perform: close)
        .padding(16).frame(minWidth: 260, maxWidth: 340, alignment: .leading)
    }

    private var when: String {
        let day = model.date(model.days(of: item).lowerBound).formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
        if item.isTimedTask { return "\(day), \(model.calendarTime(item.start))–\(model.calendarTime(item.end))" }
        return item.allDay ? "Due \(day)" : "Due \(day), \(model.calendarTime(item.start))"
    }
    private var link: URL? {
        guard case .assignment(let id) = item.kind else { return nil }
        return model.data.assignments.first { $0.id == id }?.url.flatMap(URL.init(string:))
    }
    private func toggle() {
        switch item.kind {
        case .assignment(let id): model.toggleAssignment(id)
        case .task(let id): model.toggleTask(id)
        default: break
        }
    }
}

/// What appears in Calendar and Schedule: kinds of things, and courses.
struct CategoryFilter: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let courses = model.data.courses.filter { !$0.archived }
        let filtered = model.data.preferences.hiddenCalendarCategories != nil || model.data.preferences.hiddenCalendarCourses != nil
        Menu {
            ForEach(CalendarCategory.allCases, id: \.self) { c in
                Toggle(c.label, isOn: Binding(get: { !model.isHidden(c) }, set: { model.setHidden(c, !$0) }))
            }
            if !courses.isEmpty {
                Menu("Courses") {
                    ForEach(courses) { c in
                        Toggle(model.courseLabel(c), isOn: Binding(get: { !model.isHidden(course: c.id) }, set: { model.setHidden(course: c.id, !$0) }))
                    }
                }
            }
            if filtered {
                Divider()
                Button("Show Everything") { model.edit { $0.preferences.hiddenCalendarCategories = nil; $0.preferences.hiddenCalendarCourses = nil } }
            }
        } label: {
            Label("Show", systemImage: filtered ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
        }
        .fixedSize()
        .help("Choose what appears")
    }
}
