import SwiftUI
import NexusCore

enum Theme {
    static let accent = Color(hex: "#5B5BD6")
    static let warm = Color(hex: "#E8912D")
    static let cardRadius: CGFloat = 14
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

struct Chip: View {
    var text: String
    var color: Color
    var icon: String?
    init(_ text: String, color: Color, icon: String? = nil) { self.text = text; self.color = color; self.icon = icon }
    var body: some View {
        HStack(spacing: 3) {
            if let icon { Image(systemName: icon) }
            Text(text).lineLimit(1)
        }
        .font(.caption.weight(.medium))
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .background(color.opacity(0.14), in: Capsule())
        .foregroundStyle(color)
    }
}

struct Card<Content: View>: View {
    var title: String
    var icon: String
    var count: Int?
    var tint: Color = Theme.accent
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: icon).foregroundStyle(tint)
                Text(title).font(.headline)
                if let count, count > 0 { Text("\(count)").font(.callout).foregroundStyle(.secondary).monospacedDigit() }
                Spacer()
            }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: Theme.cardRadius))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius).strokeBorder(Color.primary.opacity(0.08)))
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
                Text(title).font(.system(size: 26, weight: .bold, design: .rounded))
                if !subtitle.isEmpty { Text(subtitle).foregroundStyle(.secondary) }
            }
            Spacer()
            actions
        }
        .padding(.horizontal, 24)
        .padding(.top, 18)
        .padding(.bottom, 10)
    }
}
