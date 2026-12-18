import SwiftUI
import NexusCore

// The vocabulary every screen is built from. They read the active theme from the environment, so a theme changes all of
// them at once. Course colour means a course and nothing else; the accent marks where you are and what you can do.

/// A surface: the theme's panel, drawn the way its skin draws one. A card is a filled, rounded panel; a rule is a hairline above
/// content with no box; a window is square with a heavy line and a hard offset shadow; a bracket is a thin outline that lets
/// the page show through. Fill opacity and blur (glass) come from the theme's own values.
struct DeskSurface: ViewModifier {
    @Environment(\.desk) private var desk
    var padding: CGFloat = 20
    var selected = false
    func body(content: Content) -> some View {
        let st = desk.style
        let line = selected ? desk.accent : desk.border.opacity(desk.native ? 0.9 : 1)
        switch st.panel {
        case .rule:
            content
                .padding(.vertical, padding).padding(.horizontal, padding / 2)
                .overlay(alignment: .top) { Rectangle().fill(selected ? desk.accent : desk.border).frame(height: max(1, st.line)) }
        case .bracket:
            let shape = Rectangle()
            content.padding(padding)
                .overlay(shape.strokeBorder(line, lineWidth: selected ? 2 : max(1, st.line)))
        case .window:
            let shape = Rectangle()
            content.padding(padding)
                .background(desk.surface, in: shape)
                .overlay(shape.strokeBorder(selected ? desk.accent : desk.text.opacity(0.85), lineWidth: max(2, st.line)))
                .background(alignment: .topLeading) { shape.fill(Color.black.opacity(desk.isDark ? 0.5 : 0.28)).offset(x: st.hardShadow, y: st.hardShadow) }
        case .card:
            let shape = RoundedRectangle(cornerRadius: st.panelCorner, style: .continuous)
            content.padding(padding)
                .background { fill(shape, st) }
                .overlay(shape.strokeBorder(line, lineWidth: selected ? 1.5 : (st.line > 0 ? st.line : (desk.native ? 0.5 : 0))))
                .background(alignment: .topLeading) {
                    if st.hardShadow > 0 { shape.fill(Color.black.opacity(desk.isDark ? 0.45 : 0.22)).offset(x: st.hardShadow, y: st.hardShadow) }
                }
                .shadow(color: .black.opacity(st.softShadow == 0 ? (desk.isDark ? 0 : 0.035) : 0.08 * st.softShadow), radius: st.softShadow == 0 ? 2 : 4 * st.softShadow, y: st.softShadow == 0 ? 1 : 2 * st.softShadow)
        }
    }
    @ViewBuilder private func fill(_ shape: RoundedRectangle, _ st: ThemeStyle) -> some View {
        if st.blurred { shape.fill(.ultraThinMaterial).overlay(shape.fill(desk.surface.opacity(st.fillOpacity * 0.55))) }
        else { shape.fill(desk.surface.opacity(st.fillOpacity)) }
    }
}
extension View { func deskSurface(padding: CGFloat = 20, selected: Bool = false) -> some View { modifier(DeskSurface(padding: padding, selected: selected)) } }

/// The little title above a group of rows.
struct SectionTitle: View {
    @Environment(\.desk) private var desk
    var title: String
    var count: Int?
    var trailing: String?
    var action: (() -> Void)?
    init(_ title: String, count: Int? = nil, trailing: String? = nil, action: (() -> Void)? = nil) { self.title = title; self.count = count; self.trailing = trailing; self.action = action }
    var body: some View {
        let t = desk.style.title
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Group {
                switch t {
                case .command: Text("## ").foregroundStyle(desk.muted) + Text(title).foregroundStyle(desk.text)
                case .uppercase: Text(title.uppercased()).tracking(1.4).foregroundStyle(desk.text)
                case .smallCaps: Text(title).font(desk.font(14, .regular, heading: true).smallCaps()).foregroundStyle(desk.text)
                default: Text(title).foregroundStyle(desk.text)
                }
            }
            .font(t == .smallCaps ? nil : desk.font(t == .uppercase ? 12 : 13, .semibold, heading: true))
            if let count, count > 0 { Text("\(count)").font(desk.font(12, .medium)).monospacedDigit().foregroundStyle(desk.muted) }
            Spacer(minLength: 8)
            if let trailing, let action { Button(trailing, action: action).buttonStyle(.link).font(desk.font(12)) }
        }
        .padding(.horizontal, t == .titlebar ? 8 : 0).padding(.vertical, t == .titlebar ? 3 : 0)
        .background {
            if t == .titlebar { TitleStripes(ink: desk.text).background(desk.surface2) }
        }
        .overlay(alignment: .bottom) {
            if t == .smallCaps { VStack(spacing: 1) { Rectangle().frame(height: 1); Rectangle().frame(height: 1) }.foregroundStyle(desk.border).offset(y: 5) }
        }
    }
}

/// The ruled bar across the top of a window panel.
private struct TitleStripes: View {
    var ink: Color
    var body: some View {
        Canvas { ctx, size in
            var y: CGFloat = 0
            while y < size.height { ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(ink.opacity(0.22))); y += 3 }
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
            Image(systemName: icon).deskFont(size: 34, weight: .light).foregroundStyle(desk.muted)
            Text(title).font(desk.font(18, .semibold, heading: true))
            Text(detail).font(desk.font(14)).foregroundStyle(desk.muted).multilineTextAlignment(.center).frame(maxWidth: 380)
            if let action, let perform { Button(action, action: perform).buttonStyle(.borderedProminent).controlSize(.regular).padding(.top, 4) }
        }
        .frame(maxWidth: .infinity).padding(.vertical, 44)
    }
}
