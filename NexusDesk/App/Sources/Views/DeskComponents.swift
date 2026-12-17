import SwiftUI
import NexusCore

// The vocabulary every screen is built from. They read the active theme from the environment, so a theme changes all of
// them at once. Course colour means a course and nothing else; the accent marks where you are and what you can do.

/// A surface: the theme's panel colour, corner, line and shadow.
struct DeskSurface: ViewModifier {
    @Environment(\.desk) private var desk
    var padding: CGFloat = 16
    var selected = false
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: desk.cardRadius, style: .continuous)
        content
            .padding(padding)
            .background(desk.surface, in: shape)
            .overlay(shape.strokeBorder(selected ? desk.accent : desk.border.opacity(desk.native ? 0.9 : 1), lineWidth: selected ? 1.5 : max(desk.borderWidth, desk.native ? 0.5 : 0)))
            .shadow(color: .black.opacity(desk.shadow == 0 ? (desk.isDark ? 0 : 0.035) : 0.08 * Double(desk.shadow)), radius: desk.shadow == 0 ? 2 : 4 * CGFloat(desk.shadow), y: desk.shadow == 0 ? 1 : CGFloat(desk.shadow))
    }
}
extension View { func deskSurface(padding: CGFloat = 16, selected: Bool = false) -> some View { modifier(DeskSurface(padding: padding, selected: selected)) } }

/// The little title above a group of rows.
struct SectionTitle: View {
    @Environment(\.desk) private var desk
    var title: String
    var count: Int?
    var trailing: String?
    var action: (() -> Void)?
    init(_ title: String, count: Int? = nil, trailing: String? = nil, action: (() -> Void)? = nil) { self.title = title; self.count = count; self.trailing = trailing; self.action = action }
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(title).font(desk.font(13, .semibold, heading: true)).foregroundStyle(desk.text)
            if let count, count > 0 { Text("\(count)").font(desk.font(12, .medium)).monospacedDigit().foregroundStyle(desk.muted) }
            Spacer(minLength: 8)
            if let trailing, let action { Button(trailing, action: action).buttonStyle(.link).font(desk.font(12)) }
        }
    }
}

/// A named course as a small dot and its name: the only place a course colour is spelled out in a row.
struct CourseTag: View {
    @Environment(\.desk) private var desk
    var name: String
    var colorHex: String
    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(Color(hex: colorHex)).frame(width: 7, height: 7)
            Text(name).lineLimit(1)
        }
        .font(desk.font(12)).foregroundStyle(desk.muted)
    }
}

/// An empty or disconnected state that is designed, not apologetic: a line of type, a plain sentence, one action.
struct DeskEmpty: View {
    @Environment(\.desk) private var desk
    var icon: String
    var title: String
    var detail: String
    var action: String?
    var perform: (() -> Void)?
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 26, weight: .light)).foregroundStyle(desk.muted)
            Text(title).font(desk.font(15, .semibold, heading: true))
            Text(detail).font(desk.font(13)).foregroundStyle(desk.muted).multilineTextAlignment(.center).frame(maxWidth: 340)
            if let action, let perform { Button(action, action: perform).buttonStyle(.borderedProminent).controlSize(.regular).padding(.top, 4) }
        }
        .frame(maxWidth: .infinity).padding(.vertical, 28)
    }
}
