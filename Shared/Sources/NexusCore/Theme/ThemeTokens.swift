import Foundation

/// The appearance values both products accept. `Contracts/theme-tokens.json` is the shared statement; both products run it, so a
/// range here that drifts from the extension's fails a test. Anything outside a range is clamped on read, whatever its source
/// (a file, the other product, stored data), so a bad value never reaches a view.
public enum ThemeTokens {
    public static let presetLimit = 60
    /// [min, max, default].
    public static let numbers: [String: [Double]] = [
        "radius": [0, 20, 6], "cardRadius": [0, 28, 8], "borderWidth": [0, 3, 1], "shadow": [0, 3, 0], "surfaceAlpha": [0.55, 1, 1],
        "blur": [0, 20, 0], "fontScale": [0.8, 1.5, 1], "headingWeight": [400, 800, 700], "bodyWeight": [400, 600, 400],
        "tracking": [-0.02, 0.08, 0], "contentWidth": [880, 1800, 1180], "navWidth": [180, 320, 192], "cardMin": [200, 380, 250], "control": [0.85, 1.3, 1],
    ]
    public static let density = ["comfortable", "compact", "spacious"]
    public static let skins = ["classic", "minimal", "retro", "terminal", "paper", "midnight", "pastel", "y2k", "glass", "blueprint", "brutalist", "neon"]
    public static let textures = ["none", "grain", "ruled", "grid", "dots", "stripes"]
    public static let fonts = ["system", "humanist", "rounded", "serif", "mono", "grotesk", "geneva", "editorial", "geometric", "pixel", "display", "tech", "soft", "story", "typewriter"]
    public static let backgroundKinds = ["picture", "gradient", "color", "library"]
    public static let colors = ["accent", "bg", "surface", "surface2", "text", "textMuted", "border", "sidebar", "sidebarText", "positive", "warning", "danger", "link", "navActive", "topBar"]

    /// Not a number, or past its range: the nearest value inside it. A value that is not a number is the default.
    public static func clamp(_ key: String, _ v: Double) -> Double {
        guard let r = numbers[key] else { return v }
        guard v.isFinite else { return r[2] }
        return min(r[1], max(r[0], v))
    }
    public static func isHex(_ s: String) -> Bool { s.range(of: "^#[0-9a-fA-F]{6}$", options: .regularExpression) != nil }
}

extension ThemeSpec {
    /// This theme with every value inside what both products accept. Used wherever a theme comes from outside the code: a file,
    /// the other product, stored presets, per-theme changes.
    public func clamped() -> ThemeSpec {
        var s = self
        s.colors = colors.filter { ThemeTokens.colors.contains($0.key) && ThemeTokens.isHex($0.value) }
        if !ThemeTokens.fonts.contains(s.font) { s.font = "system" }
        if !ThemeTokens.fonts.contains(s.headingFont) { s.headingFont = s.font }
        if !ThemeTokens.skins.contains(s.skin) { s.skin = "classic" }
        if !ThemeTokens.textures.contains(s.texture) { s.texture = "none" }
        if !ThemeTokens.density.contains(s.density) { s.density = "comfortable" }
        if Worlds.family(s.covers) == nil { s.covers = "" }
        s.radius = ThemeTokens.clamp("radius", s.radius); s.cardRadius = ThemeTokens.clamp("cardRadius", s.cardRadius)
        s.borderWidth = ThemeTokens.clamp("borderWidth", s.borderWidth); s.shadow = ThemeTokens.clamp("shadow", s.shadow)
        s.surfaceAlpha = ThemeTokens.clamp("surfaceAlpha", s.surfaceAlpha); s.blur = ThemeTokens.clamp("blur", s.blur)
        s.fontScale = ThemeTokens.clamp("fontScale", s.fontScale); s.headingWeight = ThemeTokens.clamp("headingWeight", s.headingWeight)
        s.bodyWeight = ThemeTokens.clamp("bodyWeight", s.bodyWeight); s.tracking = ThemeTokens.clamp("tracking", s.tracking)
        s.contentWidth = ThemeTokens.clamp("contentWidth", s.contentWidth); s.navWidth = ThemeTokens.clamp("navWidth", s.navWidth)
        s.cardMin = ThemeTokens.clamp("cardMin", s.cardMin); s.control = ThemeTokens.clamp("control", s.control)
        var b = s.background
        if !ThemeTokens.backgroundKinds.contains(b.kind) { b.kind = "picture" }
        if !["cover", "contain"].contains(b.fit) { b.fit = "cover" }
        if !["center", "top", "bottom", "left", "right"].contains(b.position) { b.position = "center" }
        b.opacity = b.opacity.isFinite ? min(1, max(0, b.opacity)) : 0.25
        b.blur = b.blur.isFinite ? min(24, max(0, b.blur)) : 0
        b.angle = b.angle.isFinite ? min(360, max(0, b.angle)) : 160
        if !ThemeTokens.isHex(b.color) { b.color = "#335577" }
        if !ThemeTokens.isHex(b.color2) { b.color2 = "#112233" }
        if b.media.range(of: "^[a-z0-9-]{1,60}$", options: .regularExpression) == nil { b.media = "" }
        s.background = b
        return s
    }
}
