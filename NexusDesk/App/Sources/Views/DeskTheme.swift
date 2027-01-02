import SwiftUI
import NexusCore
import NexusArt

/// What the active theme means for Nexus Desk. The theme itself is the shared `nexus-theme` data (the extension draws the
/// same data as CSS); this turns it into native colours, shapes and type. Nexus Light and Dark are the Mac's own look
/// (system materials, system accent behaviour); the others draw their own surfaces so a theme has a personality, not just a tint.
struct DeskTheme: Equatable {
    var spec: ThemeSpec
    var bg: Color, surface: Color, surface2: Color, text: Color, muted: Color, border: Color
    var sidebar: Color, sidebarText: Color, accent: Color, positive: Color, warning: Color, danger: Color
    var isDark: Bool
    /// Nexus Light and Dark (or following the Mac): native materials in the sidebar and toolbar.
    var native: Bool
    var radius: CGFloat, cardRadius: CGFloat, borderWidth: CGFloat
    var shadow: Int
    var design: Font.Design, headingDesign: Font.Design
    var headingWeight: Font.Weight
    var tracking: CGFloat
    var scale: CGFloat, space: CGFloat

    init(_ spec: ThemeSpec, following system: Bool) {
        self.spec = spec
        func c(_ k: String) -> Color { Color(hex: spec.color(k)) }
        bg = c("bg"); surface = c("surface"); surface2 = c("surface2"); text = c("text"); muted = c("textMuted"); border = c("border")
        sidebar = c("sidebar"); sidebarText = c("sidebarText"); accent = c("accent")
        func ink(_ k: String) -> Color { Color(hex: ThemeInk.readable(spec.color(k), on: [spec.color("bg"), spec.color("surface")], ratio: 3)) }
        positive = ink("positive"); warning = ink("warning"); danger = ink("danger")
        isDark = spec.base == .dark
        native = system || ["nexus-light", "nexus-dark"].contains(spec.id)
        radius = spec.radius; cardRadius = spec.cardRadius; borderWidth = spec.borderWidth
        shadow = Int(spec.shadow)
        func design(_ f: String) -> Font.Design {
            switch f {
            case "rounded", "geometric", "soft": return .rounded
            case "serif", "editorial", "story": return .serif
            case "mono", "typewriter", "pixel": return .monospaced
            default: return .default
            }
        }
        self.design = design(spec.font); headingDesign = design(spec.headingFont)
        headingWeight = [400: .regular, 500: .medium, 600: .semibold, 700: .bold, 800: .heavy][Int(spec.headingWeight)] ?? .bold
        tracking = spec.tracking * 14
        scale = spec.fontScale; space = spec.space
    }

    /// The accent where it is small text, and what reads on it where it is a fill.
    var accentInk: Color { ink(spec.color("accent")) }
    var onAccent: Color { ThemeInk.contrast(spec.color("accent"), "#ffffff") >= 3.6 ? .white : Color(hex: "#15161a") }
    /// A course's own colour, as near to itself as still reads on this theme.
    func ink(_ hex: String) -> Color { Color(hex: ThemeInk.readable(hex, on: [spec.color("surface"), spec.color("bg")], ratio: 4.5)) }

    static let standard = DeskTheme(Themes.builtin.first { $0.id == "nexus-light" } ?? Themes.builtin[0], following: true)

    func font(_ size: CGFloat, _ weight: Font.Weight = .regular, heading: Bool = false) -> Font { make(size, weight, heading: heading) }
    /// Navigation type: the sidebar keeps the Mac's own compact sizes (not Desk's reading boost) in the theme's typeface.
    func nav(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font { make(size, weight, heading: false, boosted: false) }
    /// A number that matters (time left, a grade): large, light, tabular.
    func figure(_ size: CGFloat) -> Font { .system(size: size * scale * DeskFonts.boost, weight: .light, design: design == .monospaced ? .monospaced : .rounded).monospacedDigit() }
    func gap(_ n: CGFloat) -> CGFloat { (n * space).rounded() }
}

private struct DeskThemeKey: EnvironmentKey { static let defaultValue = DeskTheme.standard }
extension EnvironmentValues {
    var desk: DeskTheme { get { self[DeskThemeKey.self] } set { self[DeskThemeKey.self] = newValue } }
}

extension AppModel {
    /// The theme to draw. Nothing chosen (or "system") follows the Mac's light or dark setting.
    func deskTheme(systemIsDark: Bool) -> DeskTheme {
        var look = wornLook
        if let t = tryingTheme { look = look ?? LookState(); look?.theme = t; look?.accent = nil }
        let spec = Themes.resolve(look: look, presets: data.presets, systemIsDark: systemIsDark)
        return DeskTheme(spec, following: look?.theme == nil || look?.theme == "system")
    }
    /// The scheme of every window. Never nil: after a light theme SwiftUI keeps the content light when it is told nil, also on a dark Mac.
    func forcedScheme(_ theme: DeskTheme) -> ColorScheme {
        let t = tryingTheme ?? wornLook?.theme
        return t == nil || t == "system" ? (MacLook.shared.isDark ? .dark : .light) : (theme.isDark ? .dark : .light)
    }
}

/// Whether the Mac itself is dark now, whatever theme a window wears.
@MainActor @Observable final class MacLook {
    static let shared = MacLook()
    private(set) var isDark = false
    @ObservationIgnored private var watch: NSKeyValueObservation?
    private init() {
        look()
        watch = NSApplication.shared.observe(\.effectiveAppearance) { _, _ in Task { @MainActor in MacLook.shared.look() } }
    }
    private func look() { let d = NSApplication.shared.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua; if d != isDark { isDark = d } }
}

/// Puts the theme on a whole window: scheme, tint, type design, the environment the components read, and the window ground.
struct DeskThemed: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        let desk = model.deskTheme(systemIsDark: MacLook.shared.isDark)
        content
            .environment(\.desk, desk)
            .tint(desk.accent).accentColor(desk.accent)
            .fontDesign(desk.style.monoEverywhere ? .monospaced : TypeFaces.has(desk.spec.font) || TypeFaces.has(desk.spec.headingFont) ? nil : desk.design)
            .controlSize(desk.style.control < 0.95 ? .small : desk.style.control > 1.1 ? .large : .regular)
            .buttonBorderShape(.roundedRectangle(radius: CGFloat(min(12, desk.style.controlCorner))))
            .preferredColorScheme(model.forcedScheme(desk))
            // Reduce Motion: nothing slides, springs or fades anywhere in the window.
            .transaction { if reduceMotion { $0.animation = nil } }
    }
}
extension View { func deskThemed() -> some View { modifier(DeskThemed()) } }
