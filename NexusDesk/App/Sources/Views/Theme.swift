import SwiftUI
import NexusCore
import NexusArt

enum Theme {
    /// A deep teal that brightens in dark mode. The one colour the app owns; the rest are plain system colours.
    static let nativeAccent = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.30, green: 0.74, blue: 0.62, alpha: 1)
            : NSColor(srgbRed: 0.09, green: 0.51, blue: 0.43, alpha: 1)
    })
    /// The theme's accent as the view hierarchy's tint (set once by `deskThemed`).
    static let accent = Color.accentColor
    static let warm = Color(hex: "#E8912D")
    static let sky = Color(hex: "#3E8EDE")
    static let rose = Color(hex: "#D9547A")
    static let violet = Color(hex: "#8A6BD1")
    static let moss = Color(hex: "#5FA05A")

    /// Deadlines get warmer as they get closer, counted in school days.
    static func dueColor(_ date: Date, hasTime: Bool, overdue: Bool, now: Date, desk: DeskTheme? = nil) -> Color {
        if overdue { return desk?.danger ?? .red }
        let days = LocalDate(now, zone: Format.school).days(until: Format.dueDate(date, hasTime: hasTime))
        if days <= 0 { return desk?.warning ?? warm }
        // The theme's warning colour marks today; tomorrow is the same, quieter.
        if days == 1 { return desk.map { $0.warning.opacity(0.85) } ?? Color(hex: "#C9A227") }
        return desk?.muted ?? .secondary
    }
    static let cardRadius: CGFloat = 10
    static func priority(_ p: Priority) -> Color {
        switch p {
        case .none: return .secondary
        case .low: return Color(hex: "#0090FF")
        case .medium: return warm
        case .high: return Color(hex: "#E5484D")
        }
    }
}

extension Color {
    init(hex: String) {
        let value = UInt32(hex.dropFirst(hex.hasPrefix("#") ? 1 : 0), radix: 16) ?? 0x808080
        self.init(.sRGB, red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
    }
}

enum Format {
    static func day(_ date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "Today" }
        if cal.isDateInTomorrow(date) { return "Tomorrow" }
        if cal.isDateInYesterday(date) { return "Yesterday" }
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: Date()), to: cal.startOfDay(for: date)).day ?? 0
        if days > 1 && days < 7 { return date.formatted(.dateTime.weekday(.wide)) }
        if cal.isDate(date, equalTo: Date(), toGranularity: .year) { return date.formatted(.dateTime.weekday(.abbreviated).month().day()) }
        return date.formatted(.dateTime.month().day().year())
    }
    static func time(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }
    /// The school's time zone (the Mac's when none is set). Kept current by AppModel; used only for deadlines.
    nonisolated(unsafe) static var school: TimeZone = .current

    static var schoolCalendar: Calendar {
        var calendar = Calendar.current; calendar.timeZone = school
        return calendar
    }

    static func dueDate(_ date: Date, hasTime: Bool) -> LocalDate {
        DueDate.day(date, hasTime: hasTime, calendar: schoolCalendar)
    }
    /// The day a deadline falls on, in words, counted from the school's today.
    static func dueDay(_ date: Date, hasTime: Bool) -> String {
        let cal = Calendar.current, day = dueDate(date, hasTime: hasTime), today = LocalDate(Date(), zone: school)
        let days = today.days(until: day)
        if days == 0 { return "Today" }
        if days == 1 { return "Tomorrow" }
        if days == -1 { return "Yesterday" }
        let noon = cal.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 12)) ?? date
        if days > 1 && days < 7 { return noon.formatted(.dateTime.weekday(.wide)) }
        if day.year == today.year { return noon.formatted(.dateTime.weekday(.abbreviated).month().day()) }
        return noon.formatted(.dateTime.month().day().year())
    }
    /// A time is the school's clock time; its zone is named when the Mac is on a different one, so it cannot be misread.
    static func due(_ date: Date, hasTime: Bool) -> String {
        guard hasTime else { return dueDay(date, hasTime: false) }
        var style = Date.FormatStyle(date: .omitted, time: .shortened)
        style.timeZone = school
        var clock = date.formatted(style)
        if school.secondsFromGMT(for: date) != TimeZone.current.secondsFromGMT(for: date), let zone = school.abbreviation(for: date) { clock += " " + zone }
        return "\(dueDay(date, hasTime: true)), \(clock)"
    }
    static func stamp(_ date: Date?) -> String { date.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "Never" }
}

/// A short label. Plain text with a faint backing, so a row doesn't turn into a row of buttons.
struct Chip: View {
    @Environment(\.desk) private var desk
    var text: String
    var color: Color
    init(_ text: String, color: Color) { self.text = text; self.color = color }
    var body: some View {
        Text(text)
            .lineLimit(1)
            .font(desk.font(11.5, .medium))
            .padding(.horizontal, 6)
            .padding(.vertical, 1.5)
            .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: max(3, desk.radius * 0.6), style: .continuous))
            .foregroundStyle(color)
    }
}

/// A group of rows on a panel of the theme's surface, under a small title. (`tint` is kept so callers still compile:
/// colour in this app means a course, so a panel is neutral.)
struct Card<Content: View>: View {
    @Environment(\.desk) private var desk
    var title: String
    var count: Int?
    var tint: Color = .clear
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: desk.gap(6)) {
            SectionTitle(title, count: count).padding(.horizontal, 8).padding(.bottom, 2)
            content
        }
        .deskSurface(padding: desk.gap(12))
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}

struct Hint: View {
    @Environment(\.desk) private var desk
    var text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(desk.font(13)).foregroundStyle(desk.muted).padding(.horizontal, 8).padding(.vertical, 6) }
}

private struct HoverHighlight: ViewModifier {
    @Environment(\.desk) private var desk
    @State private var hovering = false
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 10)
            .padding(.vertical, desk.gap(8))
            .background((desk.isDark ? Color.white : Color.black).opacity(hovering ? 0.055 : 0), in: RoundedRectangle(cornerRadius: max(4, desk.radius + 2), style: .continuous))
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.12), value: hovering)
    }
}
extension View {
    func hoverRow() -> some View { modifier(HoverHighlight()) }
}

struct CheckButton: View {
    @Environment(\.desk) private var desk
    var done: Bool
    var color: Color
    var label: String
    var action: () -> Void
    @State private var hover = false
    @State private var place = CGPoint.zero
    var body: some View {
        Button {
            if !done { NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now); if NSApp.keyWindow?.identifier?.rawValue.contains("main") == true { Celebration.shared.finished(at: place, color: color) } }
            withAnimation(.spring(duration: 0.28, bounce: 0.3)) { action() }
        } label: {
            ZStack {
                Circle().fill(color.opacity(done ? 1 : hover ? 0.22 : 0.10)).overlay(Circle().strokeBorder(color, lineWidth: 1.6)).frame(width: 19, height: 19)
                if done || hover { Image(systemName: "checkmark").font(.system(size: 9.5, weight: .bold)).foregroundStyle(done ? .white : color).symbolEffect(.bounce, value: done) }
            }
            .frame(width: 24, height: 24).contentShape(Circle())
            .background { GeometryReader { g in Color.clear.onChange(of: hover) { let f = g.frame(in: .global); place = CGPoint(x: f.midX, y: f.midY) } } }
        }
        .buttonStyle(.plain).onHover { hover = $0 }
        .accessibilityLabel(done ? "Mark \(label) not done" : "Complete \(label)")
    }
}

/// How every page begins: a small line in the accent that says when or how much, the title, and at the right what the page can do.
struct PageHeader<Actions: View>: View {
    @Environment(\.desk) private var desk
    var title: String
    var subtitle: String = ""
    @ViewBuilder var actions: Actions
    var body: some View {
        // Beside the name where there is room for all of them, under it where there is not: nothing is pushed off the window.
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .bottom, spacing: 16) { names.layoutPriority(1); Spacer(minLength: 12); HStack(spacing: 8) { actions }.fixedSize(horizontal: true, vertical: false).padding(.bottom, 2) }
            VStack(alignment: .leading, spacing: 12) { names; HStack(spacing: 8) { actions } }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .pageInset().padding(.top, 20).padding(.bottom, 18)
    }
    private var names: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(subtitle.isEmpty ? " " : subtitle).font(desk.font(13, .medium)).foregroundStyle(desk.accentInk).lineLimit(1).accessibilityHidden(subtitle.isEmpty)
            // The title never wraps or shrinks: a wide control beside it must give way, not squeeze it into a tall,
            // empty column (which once covered the top of Settings).
            Text(title).font(desk.font(27, heading: true)).tracking(desk.tracking * 0.4).lineLimit(1).fixedSize(horizontal: true, vertical: false).accessibilityAddTraits(.isHeader)
        }
    }
}

/// A course's name without the section code Schoology adds, unless two courses would then look the same.
extension AppModel {
    func courseLabel(_ course: Course) -> String {
        if let nick = course.nickname?.trimmingCharacters(in: .whitespaces), !nick.isEmpty { return nick }
        let base = course.name.components(separatedBy: " : ").first ?? course.name
        let twins = data.courses.filter { !$0.archived && $0.id != course.id && ($0.name.components(separatedBy: " : ").first ?? $0.name) == base }
        return twins.isEmpty ? base : course.name
    }
}

extension View {
    /// A row that opens something: a click, and for keyboard and VoiceOver users a focusable button that Return or Space presses.
    /// A row with buttons of its own gives its `name`: it is then a group, or its action would take the place of theirs, and "Complete" would open the editor.
    @ViewBuilder func rowAction(_ name: String? = nil, _ action: @escaping () -> Void) -> some View {
        let row = onTapGesture(perform: action)
            .focusable(interactions: .activate)
            .onKeyPress(keys: [.return, .space]) { _ in action(); return .handled }
        if let name {
            row.accessibilityElement(children: .contain).accessibilityLabel(name).accessibilityAddTraits(.isButton).accessibilityAction(.default, action)
        } else {
            row.accessibilityAddTraits(.isButton).accessibilityAction(.default, action)
        }
    }
}
