import Foundation

/// How a theme is drawn natively, worked out once from its values so every screen reads the same answers and tests can check
/// them without a window. A skin is a set of treatments (how a panel, a title and the selected sidebar row look), translated for
/// the Mac rather than copied from the web: hard shadows, rules, brackets and inverse selection become native shapes.
public struct ThemeStyle: Equatable, Sendable {
    /// How a panel is drawn.
    public enum Panel: String, Sendable { case card, rule, window, bracket }
    /// How a group title is drawn.
    public enum Title: String, Sendable { case plain, uppercase, smallCaps, command, titlebar }
    /// How the selected row in the sidebar is drawn.
    public enum Selection: String, Sendable { case pill, bar, inverse }

    public var panel: Panel = .card
    public var title: Title = .plain
    public var selection: Selection = .pill
    /// Corner of a panel and of a control, after the skin's own rule (a window or a bracket is square).
    public var panelCorner: Double
    public var controlCorner: Double
    /// Line around a panel.
    public var line: Double
    /// A hard offset shadow (retro, brutalist), in points; 0 for a soft one.
    public var hardShadow: Double = 0
    /// Soft shadow strength 0...3.
    public var softShadow: Double
    /// Panel fill opacity, and whether the fill is the system material (blur) instead of a flat colour.
    public var fillOpacity: Double
    public var blurred: Bool
    /// Whether panels are filled at all (a rule or a bracket shows the page through).
    public var filled: Bool = true
    /// One monospaced typeface for everything (terminal, blueprint headings).
    public var monoEverywhere = false
    public var texture: String
    public var navWidth: Double, contentWidth: Double, cardMin: Double, control: Double
    public var bodyWeight: Double, headingWeight: Double

    public init(_ spec: ThemeSpec) {
        let s = spec.clamped()
        panelCorner = s.cardRadius; controlCorner = s.radius; line = s.borderWidth
        softShadow = s.shadow; fillOpacity = s.surfaceAlpha; blurred = s.blur > 0 || s.skin == "glass"
        texture = s.texture
        navWidth = s.navWidth; contentWidth = s.contentWidth; cardMin = s.cardMin; control = s.control
        bodyWeight = s.bodyWeight; headingWeight = s.headingWeight
        switch s.skin {
        case "minimal":
            panel = .rule; title = .plain; selection = .bar; filled = false; panelCorner = 0; line = max(1, s.borderWidth)
        case "retro":
            panel = .window; title = .titlebar; selection = .inverse; panelCorner = 0; controlCorner = 0; line = max(2, s.borderWidth); hardShadow = 3
        case "terminal":
            panel = .bracket; title = .command; selection = .inverse; filled = false; panelCorner = 0; controlCorner = 0; line = 1; monoEverywhere = true; softShadow = 0
        case "paper":
            panel = .card; title = .smallCaps; selection = .bar; line = 0
        case "midnight":
            panel = .rule; title = .plain; selection = .pill; filled = false; panelCorner = 0; line = max(1, s.borderWidth)
        case "pastel":
            panel = .card; title = .plain; selection = .pill; line = 0
        case "y2k":
            panel = .card; title = .plain; selection = .pill; hardShadow = 2
        case "neon":
            panel = .card; title = .plain; selection = .bar; line = max(1, s.borderWidth)
        case "glass":
            panel = .card; title = .plain; selection = .pill; blurred = true
        case "blueprint":
            panel = .bracket; title = .uppercase; selection = .bar; filled = false; panelCorner = 0; controlCorner = 0; line = max(1, s.borderWidth)
        case "brutalist":
            panel = .window; title = .uppercase; selection = .inverse; panelCorner = 0; controlCorner = 0; line = max(3, s.borderWidth); hardShadow = 4
        default:
            break
        }
    }
}

extension ThemeStyle {
    /// Quiet text in the sidebar (section labels, footer): the sidebar's own text, softened but never below what stays legible
    /// on the sidebar colour. Used by Desk and checked for every built-in theme.
    public static func sidebarQuiet(_ text: (Double, Double, Double), _ side: (Double, Double, Double)) -> (Double, Double, Double) {
        for t in stride(from: 0.7, through: 1.0, by: 0.05) {
            let c = (text.0 * t + side.0 * (1 - t), text.1 * t + side.1 * (1 - t), text.2 * t + side.2 * (1 - t))
            func f(_ x: Double) -> Double { x <= 0.03928 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
            func l(_ c: (Double, Double, Double)) -> Double { 0.2126 * f(c.0) + 0.7152 * f(c.1) + 0.0722 * f(c.2) }
            let a = l(c), b = l(side)
            if (max(a, b) + 0.05) / (min(a, b) + 0.05) >= 3.6 { return c }
        }
        return text
    }
}
