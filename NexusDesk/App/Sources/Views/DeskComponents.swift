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
            if let action, let perform { Button(action, action: perform).buttonStyle(MainPill()).padding(.top, 4) }
        }
        .frame(maxWidth: .infinity).padding(.vertical, 44)
    }
}

// MARK: One page, one set of controls

// Every page begins the same way and its controls are the same few shapes, in the theme's own colours: DESIGN.md, "The Nexus system".

private struct PageInsetKey: EnvironmentKey { static let defaultValue: CGFloat = 36 }
extension EnvironmentValues {
    /// How far a page's contents stand from its edges: 36, and 24 in a narrow window. The head and everything under it use the same.
    var pageInset: CGFloat { get { self[PageInsetKey.self] } set { self[PageInsetKey.self] = newValue } }
}
extension View { func pageInset() -> some View { modifier(PageInset()) } }
private struct PageInset: ViewModifier { @Environment(\.pageInset) private var inset; func body(content: Content) -> some View { content.padding(.horizontal, inset) } }

/// An ordinary button: the theme's second surface, as round as its other controls. The one that matters most on a page is a `MainPill`.
struct QuietPill: ButtonStyle {
    @Environment(\.desk) private var desk
    @Environment(\.isEnabled) private var enabled
    @State private var hover = false
    func makeBody(configuration c: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: desk.style.controlCorner == 0 ? 0 : 99, style: .continuous)
        c.label.font(desk.font(12.5, .medium)).lineLimit(1).foregroundStyle(c.role == .destructive ? desk.danger : desk.text).padding(.horizontal, 12).frame(minWidth: 30).frame(height: 30)
            .background(shape.fill(desk.surface2)).overlay(shape.fill(desk.text.opacity(hover && enabled ? 0.07 : 0))).overlay { if desk.style.line > 1 || desk.style.controlCorner == 0 { shape.strokeBorder(desk.border, lineWidth: max(1, desk.style.line)) } }
            .contentShape(shape).opacity(enabled ? 1 : 0.45).scaleEffect(c.isPressed ? 0.96 : 1).animation(.snappy(duration: 0.15), value: c.isPressed).onHover { hover = $0 }
    }
}

/// One of a few: the choice stands on the page's own surface, in a trough of the second one.
struct DeskTabs<T: Hashable>: View {
    @Environment(\.desk) private var desk
    @Binding var selection: T
    var options: [(value: T, title: String, count: Int?)]
    @Namespace private var space
    init(_ selection: Binding<T>, _ options: [(T, String)]) { _selection = selection; self.options = options.map { ($0.0, $0.1, nil) } }
    init(_ selection: Binding<T>, counted: [(T, String, Int)]) { _selection = selection; options = counted.map { ($0.0, $0.1, $0.2) } }
    var body: some View {
        let round = desk.style.controlCorner == 0 ? 0.0 : 99.0
        HStack(spacing: 2) {
            ForEach(options, id: \.value) { o in
                let on = selection == o.value
                Button { withAnimation(.snappy(duration: 0.22)) { selection = o.value } } label: {
                    HStack(spacing: 5) {
                        Text(o.title)
                        if let n = o.count, n > 0 { Text("\(n)").monospacedDigit().foregroundStyle(desk.muted) }
                    }
                    .font(desk.font(12.5, on ? .semibold : .medium)).lineLimit(1).fixedSize().foregroundStyle(on ? desk.text : desk.muted).padding(.horizontal, 12).frame(height: 26)
                    .background { if on { RoundedRectangle(cornerRadius: round, style: .continuous).fill(desk.isDark ? desk.border : desk.surface).shadow(color: .black.opacity(desk.isDark ? 0 : 0.10), radius: 2, y: 1).matchedGeometryEffect(id: "on", in: space) } }
                    .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(2).background(desk.surface2, in: RoundedRectangle(cornerRadius: round, style: .continuous))
    }
}

/// Typing that narrows what a page shows.
struct DeskSearch: View {
    @Environment(\.desk) private var desk
    @Binding var text: String
    var prompt = "Filter"
    var width: CGFloat = 170
    @FocusState private var on: Bool
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: desk.style.controlCorner == 0 ? 0 : 99, style: .continuous)
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").font(.system(size: 11.5, weight: .medium)).foregroundStyle(desk.muted)
            TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(desk.muted)).textFieldStyle(.plain).font(desk.font(12.5)).focused($on).onExitCommand { text = ""; on = false }
            if !text.isEmpty { Button { text = "" } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 11)).foregroundStyle(desk.muted) }.buttonStyle(.plain).accessibilityLabel("Clear") }
        }
        .padding(.horizontal, 11).frame(height: 30).frame(minWidth: 90, idealWidth: width, maxWidth: width)
        .background(desk.surface2, in: shape).overlay(shape.strokeBorder(on ? desk.accent : .clear, lineWidth: 1.5)).animation(.easeOut(duration: 0.12), value: on)
    }
}

/// Back, today, on.
struct DeskStepper: View {
    @Environment(\.desk) private var desk
    var middle = "Today"
    var back: () -> Void, now: () -> Void, on: () -> Void
    var body: some View {
        HStack(spacing: 0) {
            Button(action: back) { Image(systemName: "chevron.left").frame(width: 28, height: 30).contentShape(Rectangle()) }.keyboardShortcut("[", modifiers: .command).help("Previous (⌘[)").accessibilityLabel("Previous")
            Button(action: now) { Text(middle).fixedSize().frame(height: 30).contentShape(Rectangle()) }.keyboardShortcut("t", modifiers: .command).help("Go to today (⌘T)")
            Button(action: on) { Image(systemName: "chevron.right").frame(width: 28, height: 30).contentShape(Rectangle()) }.keyboardShortcut("]", modifiers: .command).help("Next (⌘])").accessibilityLabel("Next")
        }
        .buttonStyle(.plain).font(desk.font(12.5, .medium)).foregroundStyle(desk.text).background(desk.surface2, in: RoundedRectangle(cornerRadius: desk.style.controlCorner == 0 ? 0 : 99, style: .continuous))
    }
}

/// Another day, chosen on a small month.
struct DayPick: View {
    @Binding var date: Date
    @State private var open = false
    var body: some View {
        Button { open = true } label: { Image(systemName: "calendar") }.buttonStyle(QuietPill()).help("Go to a date").accessibilityLabel("Go to a date")
            .popover(isPresented: $open, arrowEdge: .bottom) { DatePicker("Go to", selection: $date, displayedComponents: .date).datePickerStyle(.graphical).labelsHidden().padding(12) }
    }
}
