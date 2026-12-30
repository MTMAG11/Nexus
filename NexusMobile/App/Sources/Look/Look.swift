import SwiftUI
import NexusCore
import NexusArt

extension UIColor {
    var hex: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0; getRed(&r, green: &g, blue: &b, alpha: &a)
        func n(_ v: CGFloat) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }
        return String(format: "#%02x%02x%02x", n(r), n(g), n(b))
    }
}

/// The shared theme, as an iPhone draws it: its colours, type, corners and panel treatment on native controls. What a theme says about widths,
/// sidebars and density belongs to bigger screens and is left alone.
struct Look: Equatable {
    var id: String, name: String, dark: Bool
    var ground, panel, raised, ink, quiet, line, accent, onAccent, danger, warning, positive: Color
    var accentHex: String, groundHex: String
    var corner: CGFloat, border: CGFloat, hardShadow: CGFloat
    var design: Font.Design?
    /// The theme's own typeface for titles, and its weight, when it is one Nexus brings.
    var face: String, faceWeight: Double, spec: ThemeSpec
    var heading: Font.Weight
    /// What the theme puts behind the pages, and the student's own picture for it.
    var back: ThemeSpec.Background?, backPicture: String?

    init(_ t: ThemeSpec, art: String? = nil) {
        let s = ThemeStyle(t), bg = t.color("bg"), top = t.color("surface")
        func ink(_ k: String, _ ratio: Double) -> Color { Color(hex: ThemeInk.readable(t.color(k), on: [bg, top], ratio: ratio)) }
        id = t.id; name = t.name; dark = t.base == .dark
        back = t.background.enabled ? t.background : nil; backPicture = art.flatMap { $0.hasPrefix("asset:") ? String($0.dropFirst(6)) : nil }
        ground = Color(hex: bg); panel = Color(hex: top); raised = Color(hex: t.color("surface2")); line = Color(hex: t.color("border"))
        self.ink = ink("text", 7); quiet = ink("textMuted", 4.5)
        // The accent is also small text ("Undo", "Today"), so it must read as text does.
        accentHex = ThemeInk.readable(t.color("accent"), on: [bg, top], ratio: 4.5); accent = Color(hex: accentHex); groundHex = bg
        onAccent = ThemeInk.contrast(accentHex, "#ffffff") >= ThemeInk.contrast(accentHex, "#111111") ? .white : Color(hex: "#111111")
        danger = ink("danger", 4.5); warning = ink("warning", 4.5); positive = ink("positive", 4.5)
        // A phone's panels are larger than their corners on a Mac suggest; square themes stay square.
        corner = s.panelCorner == 0 ? 0 : min(22, s.panelCorner + 8); border = min(3, s.line); hardShadow = s.hardShadow
        switch t.font { case "rounded", "soft": design = .rounded; case "serif", "editorial", "story": design = .serif; case "mono", "typewriter", "pixel": design = .monospaced; default: design = nil }
        face = t.headingFont; faceWeight = t.headingWeight; spec = t
        heading = t.headingWeight >= 700 ? .bold : t.headingWeight >= 550 ? .semibold : .medium
    }
    static func make(_ data: AppData, systemIsDark: Bool) -> Look { Look(Themes.resolve(look: data.preferences.look, presets: data.presets, systemIsDark: systemIsDark), art: data.preferences.look?.backgroundArt) }
    /// A title in the theme's typeface, as large as the text size setting asks. Without one of its own, the system's.
    func title(_ style: UIFont.TextStyle, weight: Double? = nil) -> Font { ui(style, weight: weight).map { Font($0) } ?? .system(Self.styles[style] ?? .body, design: design).weight(weight == 300 ? .light : heading) }
    private static let styles: [UIFont.TextStyle: Font.TextStyle] = [.largeTitle: .largeTitle, .title1: .title, .title2: .title2, .title3: .title3, .headline: .headline]
    private func ui(_ style: UIFont.TextStyle, weight: Double?) -> UIFont? {
        let base = UIFont.preferredFont(forTextStyle: style, compatibleWith: UITraitCollection(preferredContentSizeCategory: .large)).pointSize
        return TypeFaces.ct(face, size: base, weight: weight ?? faceWeight).map { UIFontMetrics(forTextStyle: style).scaledFont(for: $0 as UIFont) }
    }
    /// The titles in the bars, which SwiftUI leaves to UIKit.
    @MainActor func dressBars() {
        let bar = UINavigationBar.appearance(), was = (bar.largeTitleTextAttributes?[.font] as? UIFont)?.fontName
        let large = ui(.largeTitle, weight: nil), small = ui(.headline, weight: 600)
        guard was != large?.fontName || was != nil else { return }
        bar.largeTitleTextAttributes = large.map { [.font: $0] }; bar.titleTextAttributes = small.map { [.font: $0] }
        // Bars already on screen take what is set on them, not on the proxy.
        func walk(_ v: UIView) { if let b = v as? UINavigationBar { b.largeTitleTextAttributes = bar.largeTitleTextAttributes; b.titleTextAttributes = bar.titleTextAttributes; b.setNeedsLayout() }; v.subviews.forEach(walk) }
        for s in UIApplication.shared.connectedScenes { (s as? UIWindowScene)?.windows.forEach(walk) }
    }
    func pick(_ hex: String) -> Color { Color(hex: hex) }
    /// A course's colour, moved only as far as small text or a thin line needs to be seen on this theme.
    func course(_ hex: String) -> Color { Color(hex: ThemeInk.readable(hex, on: [groundHex], ratio: 2.2)) }
}

/// The theme's ground, and what it puts behind the pages. Always a still: the pages are for reading.
struct Ground: View {
    var look: Look
    var body: some View {
        // The picture is laid over the ground instead of beside it, so that its size never reaches the page.
        look.ground.overlay { if let b = look.back { art(b).opacity(b.opacity).blur(radius: b.blur) } }.clipped().ignoresSafeArea().accessibilityHidden(true)
    }
    @ViewBuilder private func art(_ b: ThemeSpec.Background) -> some View {
        switch b.kind {
        case "color": Color(hex: b.color)
        case "gradient": LinearGradient(colors: [Color(hex: b.color), Color(hex: b.color2)], startPoint: .top, endPoint: .bottom)
        default:
            if b.kind == "library", let a = ArtLibrary.find(b.media) { ArtPicture(a, wide: true) }
            else if b.kind == "library", b.media.hasPrefix("px-"), let a = ArtCache.scene(String(b.media.dropFirst(3)), moving: false) { Image(decorative: a.frames[0], scale: 1).resizable().interpolation(.none).scaledToFill() }
            else if let id = look.backPicture, let a = ArtCache.asset(id, moving: false) { Image(decorative: a.frames[0], scale: 1).resizable().scaledToFill() }
        }
    }
}

private struct LookKey: EnvironmentKey { static let defaultValue = Look(Themes.builtin[0]) }
private struct SystemDarkKey: EnvironmentKey { static let defaultValue = false }
/// The phone's own setting. `colorScheme` is what the theme that is on makes of it, so it cannot say what "Automatic" would look like.
extension EnvironmentValues { var systemIsDark: Bool { get { self[SystemDarkKey.self] } set { self[SystemDarkKey.self] = newValue } } }
extension EnvironmentValues { var look: Look { get { self[LookKey.self] } set { self[LookKey.self] = newValue } } }

/// A button that is one small sign or word. With Button Shapes on, iOS puts a filled lozenge around the whole touch area of a plain one, which in a
/// corner is a blob half as wide as the title; this draws a thin outline there instead, and nothing without the setting.
struct SmallButton: ButtonStyle {
    @Environment(\.accessibilityShowButtonShapes) private var shapes
    @Environment(\.look) private var look
    var inset: CGFloat = 4
    func makeBody(configuration c: Configuration) -> some View {
        c.label.foregroundStyle(look.accent).contentShape(Rectangle()).background { if shapes { Capsule().strokeBorder(look.quiet, lineWidth: 1).padding(inset) } }.opacity(c.isPressed ? 0.5 : 1)
    }
}

/// The one box on a screen. Never one inside another.
struct Panel<Content: View>: View {
    @Environment(\.look) private var look
    var padding: CGFloat = 14
    @ViewBuilder var content: Content
    var body: some View {
        content.padding(padding).frame(maxWidth: .infinity, alignment: .leading)
            .background(look.panel, in: RoundedRectangle(cornerRadius: look.corner, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: look.corner, style: .continuous).strokeBorder(look.line, lineWidth: look.border) }
            .clipShape(RoundedRectangle(cornerRadius: look.corner, style: .continuous))
            .background { if look.hardShadow > 0 { Rectangle().fill(look.ink).offset(x: look.hardShadow, y: look.hardShadow) } }
    }
}
struct SectionTitle: View {
    @Environment(\.look) private var look
    var text: String, count: Int? = nil, color: Color? = nil
    var body: some View {
        HStack(spacing: 6) {
            Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(color ?? look.ink)
            if let count { Text("\(count)").font(.subheadline).monospacedDigit().foregroundStyle(look.quiet) }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }
}
/// Nothing here, and what that means.
struct EmptyNote: View {
    @Environment(\.look) private var look
    var symbol: String, title: String, text: String, action: (String, () -> Void)? = nil
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: symbol).font(.title2).foregroundStyle(look.quiet).accessibilityHidden(true)
            Text(title).font(.headline).foregroundStyle(look.ink)
            if !text.isEmpty { Text(text).font(.subheadline).foregroundStyle(look.quiet).multilineTextAlignment(.center) }
            if let action { Button(action.0, action: action.1).buttonStyle(.bordered).padding(.top, 4) }
        }
        .frame(maxWidth: .infinity).padding(.vertical, 28).padding(.horizontal, 20)
    }
}
/// A button in a form: words in the accent, red when it removes something. Rows that lead somewhere keep their own look.
struct FormAction: ButtonStyle {
    @Environment(\.look) private var look
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration c: Configuration) -> some View {
        c.label.foregroundStyle(!enabled ? look.quiet : c.role == .destructive ? look.danger : look.accent).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()).opacity(c.isPressed ? 0.5 : 1)
    }
}
extension View {
    func formScreen(_ look: Look) -> some View { buttonStyle(FormAction()).screen(look) }
    /// A screen on the theme's ground, with bars that match.
    func screen(_ look: Look) -> some View {
        scrollContentBackground(.hidden).background(Ground(look: look)).foregroundStyle(look.ink).toolbarBackground(look.ground, for: .navigationBar).environment(\.onAccent, look.onAccent)
    }
}

/// A large title beside the buttons, in the theme's typeface: that kind takes no typeface from the bar. Before iOS 26 it stays the system's.
struct WorldTitle: ViewModifier {
    @Environment(\.look) private var look
    var text: String
    func body(content: Content) -> some View {
        if #available(iOS 26, *) { content.toolbar { ToolbarItem(placement: .largeTitle) { Text(text).font(look.title(.largeTitle)).fontDesign(nil).foregroundStyle(look.ink).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader) } } } else { content }
    }
}
