import Foundation

/// A theme in the format both products share (`nexus-theme`, version 2): colours, a few numbers and fixed choices. Never code.
/// The extension draws it as CSS variables; Nexus Desk draws it natively. Unknown fields are ignored and missing ones take
/// the defaults, so a file from a later version still reads.
public struct ThemeSpec: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var base: Base
    public var builtin: Bool
    public var skin: String
    public var colors: [String: String]
    public var density: String
    public var radius: Double, cardRadius: Double, borderWidth: Double, shadow: Double, surfaceAlpha: Double, blur: Double
    public var fontScale: Double, headingWeight: Double, bodyWeight: Double, tracking: Double
    public var contentWidth: Double, navWidth: Double, cardMin: Double, control: Double
    public var font: String, headingFont: String, texture: String
    /// The family of pictures its courses wear (`Worlds`), or empty for the one that belongs to the theme.
    public var covers: String
    public var background: Background

    /// The picture, gradient or colour behind the pages. `media` names a library scene, which Desk draws from the picture the
    /// extension shares for it (`LookState.backgroundArt`); `animate` is honoured unless the Mac is set to reduce motion.
    public struct Background: Codable, Equatable, Sendable {
        public var enabled = false
        public var kind = "picture"
        public var opacity = 0.25, blur = 0.0, angle = 160.0
        public var fit = "cover", position = "center"
        public var color = "#335577", color2 = "#112233"
        public var media = ""
        public var animate = false
        public init() {}
        public init(from d: Decoder) throws {
            let c = try d.container(keyedBy: CodingKeys.self)
            let base = Background()
            enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? base.enabled
            kind = try c.decodeIfPresent(String.self, forKey: .kind) ?? base.kind
            opacity = try c.decodeIfPresent(Double.self, forKey: .opacity) ?? base.opacity
            blur = try c.decodeIfPresent(Double.self, forKey: .blur) ?? base.blur
            angle = try c.decodeIfPresent(Double.self, forKey: .angle) ?? base.angle
            fit = try c.decodeIfPresent(String.self, forKey: .fit) ?? base.fit
            position = try c.decodeIfPresent(String.self, forKey: .position) ?? base.position
            color = try c.decodeIfPresent(String.self, forKey: .color) ?? base.color
            color2 = try c.decodeIfPresent(String.self, forKey: .color2) ?? base.color2
            media = try c.decodeIfPresent(String.self, forKey: .media) ?? base.media
            animate = try c.decodeIfPresent(Bool.self, forKey: .animate) ?? base.animate
        }
    }

    public enum Base: String, Codable, Sendable { case light, dark }

    enum CodingKeys: String, CodingKey {
        case id, name, base, builtin, skin, colors, density, radius, cardRadius, borderWidth, shadow, surfaceAlpha, blur, fontScale
        case headingWeight, bodyWeight, tracking, contentWidth, navWidth, cardMin, control, font, headingFont, texture, covers, background
    }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? ""
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Theme"
        base = try c.decodeIfPresent(Base.self, forKey: .base) ?? .light
        builtin = try c.decodeIfPresent(Bool.self, forKey: .builtin) ?? false
        skin = try c.decodeIfPresent(String.self, forKey: .skin) ?? "classic"
        colors = try c.decodeIfPresent([String: String].self, forKey: .colors) ?? [:]
        density = try c.decodeIfPresent(String.self, forKey: .density) ?? "comfortable"
        func n(_ k: CodingKeys, _ v: Double) throws -> Double { try c.decodeIfPresent(Double.self, forKey: k) ?? v }
        radius = try n(.radius, 6); cardRadius = try n(.cardRadius, 8); borderWidth = try n(.borderWidth, 1); shadow = try n(.shadow, 0)
        surfaceAlpha = try n(.surfaceAlpha, 1); blur = try n(.blur, 0); fontScale = try n(.fontScale, 1)
        headingWeight = try n(.headingWeight, 700); bodyWeight = try n(.bodyWeight, 400); tracking = try n(.tracking, 0)
        contentWidth = try n(.contentWidth, 1180); navWidth = try n(.navWidth, 192); cardMin = try n(.cardMin, 250); control = try n(.control, 1)
        font = try c.decodeIfPresent(String.self, forKey: .font) ?? "system"
        headingFont = try c.decodeIfPresent(String.self, forKey: .headingFont) ?? font
        texture = try c.decodeIfPresent(String.self, forKey: .texture) ?? "none"
        covers = try c.decodeIfPresent(String.self, forKey: .covers) ?? ""
        background = try c.decodeIfPresent(Background.self, forKey: .background) ?? Background()
    }

    /// Space multiplier for the density.
    public var space: Double { ["compact": 0.82, "comfortable": 1, "spacious": 1.2][density] ?? 1 }
    public func color(_ key: String) -> String {
        if let v = colors[key], v.range(of: "^#[0-9a-fA-F]{6}$", options: .regularExpression) != nil { return v.lowercased() }
        let fallback: [String: String] = base == .dark
            ? ["accent": "#9b97ff", "bg": "#161719", "surface": "#202226", "surface2": "#2a2c32", "text": "#eef0f3", "textMuted": "#a4a8b2", "border": "#32353c", "sidebar": "#111214", "sidebarText": "#b9bdc7", "positive": "#4cc38a", "warning": "#e0a43c", "danger": "#ff7f75"]
            : ["accent": "#5550d6", "bg": "#f2f2ef", "surface": "#ffffff", "surface2": "#ecebe7", "text": "#191a1d", "textMuted": "#5c5f66", "border": "#e0dfda", "sidebar": "#eae9e5", "sidebarText": "#474a52", "positive": "#146c47", "warning": "#8f5300", "danger": "#b42f26"]
        return fallback[key] ?? "#808080"
    }
}

public enum Themes {
    public static let builtin: [ThemeSpec] = {
        (try? JSONDecoder().decode([ThemeSpec].self, from: Data(BuiltinThemeData.json.utf8))) ?? []
    }()
    public static let fallback = "nexus-light"

    /// The theme to draw: the saved preset or built-in, then what was chosen everywhere (accent, density, text size), then the
    /// changes made on this theme. A theme this version does not have is not swapped for a light one at night. Same order as the extension's `NexusThemes.resolve`. `systemIsDark` resolves "system".
    public static func resolve(look: LookState?, presets: [ThemePreset], systemIsDark: Bool) -> ThemeSpec {
        let wanted = look?.theme ?? "system"
        let custom = presets.filter { $0.deletedAt == nil }.compactMap { p -> ThemeSpec? in
            guard case .object(var o) = p.theme else { return nil }
            o["id"] = .string(p.presetID); o["name"] = .string(p.name)
            guard let data = try? JSONEncoder().encode(JSONValue.object(o)) else { return nil }
            return (try? JSONDecoder().decode(ThemeSpec.self, from: data))?.clamped()
        }
        let all = builtin + custom
        let id = wanted == "system" || !all.contains { $0.id == wanted } ? (systemIsDark ? "nexus-dark" : "nexus-light") : wanted
        var t = all.first { $0.id == id } ?? builtin.first ?? all[0]
        if let a = look?.accent, a.range(of: "^#[0-9a-fA-F]{6}$", options: .regularExpression) != nil { t.colors["accent"] = a.lowercased() }
        if let d = look?.density, ["compact", "comfortable", "spacious"].contains(d) { t.density = d }
        if let f = look?.fontScale, (0.8...1.5).contains(f) { t.fontScale = f }
        if case .object(let tw)? = look?.tweaks[t.id] { t = applyTweaks(tw, to: t) }
        return t.clamped()
    }

    /// The changes made on one theme, applied the way the extension's `tweaks()` does: every number inside its range, density, the
    /// two typefaces, texture, any valid colour, and the background field by field. A value outside what is allowed is ignored,
    /// never half-applied. (The skin is never a tweak.) The contract table is `Contracts/theme-tokens.json`.
    static func applyTweaks(_ tw: [String: JSONValue], to theme: ThemeSpec) -> ThemeSpec {
        guard let data = try? JSONEncoder().encode(theme), case .object(var o)? = try? JSONDecoder().decode(JSONValue.self, from: data) else { return theme }
        if case .object(let cs)? = tw["colors"] {
            var merged: [String: JSONValue] = [:]
            if case .object(let have)? = o["colors"] { merged = have }
            for (k, v) in cs { if ThemeTokens.colors.contains(k), case .string(let h) = v, ThemeTokens.isHex(h) { merged[k] = .string(h.lowercased()) } }
            o["colors"] = .object(merged)
        }
        for (k, range) in ThemeTokens.numbers { if case .number(let n)? = tw[k], n.isFinite, n >= range[0], n <= range[1] { o[k] = .number(n) } }
        for (k, allowed) in [("density", ThemeTokens.density), ("font", ThemeTokens.fonts), ("headingFont", ThemeTokens.fonts), ("texture", ThemeTokens.textures), ("covers", Worlds.families.map(\.id))] {
            if case .string(let v)? = tw[k], allowed.contains(v) { o[k] = .string(v) }
        }
        if case .object(let b)? = tw["background"] {
            var merged: [String: JSONValue] = [:]
            if case .object(let have)? = o["background"] { merged = have }
            for k in ["enabled", "animate"] { if case .bool? = b[k] { merged[k] = b[k] } }
            if case .string(let v)? = b["kind"], ThemeTokens.backgroundKinds.contains(v) { merged["kind"] = .string(v) }
            if case .string(let v)? = b["fit"], ["cover", "contain"].contains(v) { merged["fit"] = .string(v) }
            if case .string(let v)? = b["position"], ["center", "top", "bottom", "left", "right"].contains(v) { merged["position"] = .string(v) }
            for (k, lo, hi) in [("opacity", 0.0, 1.0), ("blur", 0.0, 24.0), ("angle", 0.0, 360.0)] { if case .number(let n)? = b[k], n.isFinite, n >= lo, n <= hi { merged[k] = .number(n) } }
            for k in ["color", "color2"] { if case .string(let v)? = b[k], ThemeTokens.isHex(v) { merged[k] = .string(v.lowercased()) } }
            if case .string(let v)? = b["media"], v.isEmpty || v.range(of: "^[a-z0-9-]{1,60}$", options: .regularExpression) != nil { merged["media"] = .string(v) }
            o["background"] = .object(merged)
        }
        guard let out = try? JSONEncoder().encode(JSONValue.object(o)), let spec = try? JSONDecoder().decode(ThemeSpec.self, from: out) else { return theme }
        return spec
    }
}
