import SwiftUI
import NexusCore

enum Theme {
    /// A deep teal that brightens in dark mode. The one colour the app owns; the rest are plain system colours.
    static let accent = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.30, green: 0.74, blue: 0.62, alpha: 1)
            : NSColor(srgbRed: 0.09, green: 0.51, blue: 0.43, alpha: 1)
    })
    static let warm = Color(hex: "#E8912D")
    static let sky = Color(hex: "#3E8EDE")
    static let rose = Color(hex: "#D9547A")
    static let violet = Color(hex: "#8A6BD1")
    static let moss = Color(hex: "#5FA05A")

    /// Deadlines get warmer as they get closer.
    static func dueColor(_ date: Date, overdue: Bool, now: Date) -> Color {
        if overdue { return .red }
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: now), to: Calendar.current.startOfDay(for: date)).day ?? 9
        if days <= 0 { return warm }
        if days == 1 { return Color(hex: "#C9A227") }
        return .secondary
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
    static func due(_ date: Date, hasTime: Bool) -> String { hasTime ? "\(day(date)), \(time(date))" : day(date) }
    static func stamp(_ date: Date?) -> String { date.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "Never" }
}

/// A short label. Plain text with a faint backing, so a row doesn't turn into a row of buttons.
struct Chip: View {
    var text: String
    var color: Color
    init(_ text: String, color: Color) { self.text = text; self.color = color }
    var body: some View {
        Text(text)
            .lineLimit(1)
            .font(.caption)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 4))
            .foregroundStyle(color)
    }
}

/// A section of a page: a small caps title with its count over a hairline, then its rows. No box and no decorative
/// colour: colour in this app means a course, so a section header is neutral (`tint` is kept so callers still compile).
struct Card<Content: View>: View {
    var title: String
    var count: Int?
    var tint: Color = Theme.accent
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(title.uppercased()).font(.caption.weight(.semibold)).tracking(0.9).foregroundStyle(.secondary)
                if let count, count > 0 { Text("\(count)").font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(.tertiary) }
                Spacer()
            }
            .padding(.horizontal, 8)
            Divider().padding(.horizontal, 8).padding(.bottom, 2)
            content
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}

struct Hint: View {
    var text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.callout).foregroundStyle(.secondary).padding(.vertical, 4) }
}

private struct HoverHighlight: ViewModifier {
    @State private var hovering = false
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color.primary.opacity(hovering ? 0.06 : 0), in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.12), value: hovering)
    }
}
extension View {
    func hoverRow() -> some View { modifier(HoverHighlight()) }
}

struct CheckButton: View {
    var done: Bool
    var color: Color
    var label: String
    var action: () -> Void
    var body: some View {
        Button { withAnimation(.spring(duration: 0.25)) { action() } } label: {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(done ? Theme.accent : color)
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(done ? "Mark \(label) not done" : "Complete \(label)")
    }
}

/// A screen title with its primary actions.
struct PageHeader<Actions: View>: View {
    var title: String
    var subtitle: String = ""
    @ViewBuilder var actions: Actions
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                // The title never wraps or shrinks: a wide control beside it must give way, not squeeze it into a tall,
                // empty column (which once covered the top of Settings).
                Text(title).font(.system(size: 26, weight: .bold, design: .rounded)).lineLimit(1).fixedSize(horizontal: true, vertical: false)
                if !subtitle.isEmpty { Text(subtitle).foregroundStyle(.secondary).lineLimit(2) }
            }
            .layoutPriority(1)
            Spacer(minLength: 12)
            actions
        }
        .padding(.horizontal, 24)
        .padding(.top, 18)
        .padding(.bottom, 12)
    }
}

/// A course's name without the section code Schoology adds, unless two courses would then look the same.
extension AppModel {
    func courseLabel(_ course: Course) -> String {
        let base = course.name.components(separatedBy: " : ").first ?? course.name
        let twins = data.courses.filter { !$0.archived && $0.id != course.id && ($0.name.components(separatedBy: " : ").first ?? $0.name) == base }
        return twins.isEmpty ? base : course.name
    }
}
