import Foundation

/// Saving, renaming, duplicating, exporting and importing named looks. A preset is the shared theme data, so the same file
/// opens in Nexus Extension (`format: nexus-theme`). A file carries colours, type and shape only: no scripts, no remote fonts,
/// no pictures, and nothing about the student (no grades, courses, work, notes or accounts).
public enum PresetTools {
    public static let maxBytes = 200_000
    public static let maxPresets = 60

    public static func newID() -> String { "t_" + String((0..<6).map { _ in "0123456789abcdef".randomElement()! }) }

    static func cleanName(_ s: String) -> String {
        let t = String(s.unicodeScalars.filter { $0.value >= 32 && $0.value != 127 && $0 != "<" && $0 != ">" }.map(Character.init))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return String(t.prefix(40))
    }
    /// A name nothing else is using ("Exam week", "Exam week 2"…).
    public static func uniqueName(_ wanted: String, among names: [String]) -> String {
        let base = cleanName(wanted).isEmpty ? "My theme" : cleanName(wanted)
        if !names.contains(base) { return base }
        var n = 2
        while names.contains("\(String(base.prefix(36))) \(n)") { n += 1 }
        return "\(String(base.prefix(36))) \(n)"
    }

    /// The theme's own values as preset data (never its id, name or built-in mark).
    public static func themeValue(_ spec: ThemeSpec) -> JSONValue? {
        guard let data = try? JSONEncoder().encode(sanitised(spec)), case .object(var o)? = try? JSONDecoder().decode(JSONValue.self, from: data) else { return nil }
        for k in ["id", "name", "builtin"] { o[k] = nil }
        o["format"] = .string("nexus-theme"); o["version"] = .number(2)
        return .object(o)
    }

    /// Colours must be plain hex; type and numbers are bounded. Anything else is dropped.
    static func sanitised(_ spec: ThemeSpec) -> ThemeSpec {
        var s = spec
        s.colors = s.colors.filter { $0.key.range(of: "^[a-zA-Z0-9]{1,24}$", options: .regularExpression) != nil
            && $0.value.range(of: "^#[0-9a-fA-F]{6}$", options: .regularExpression) != nil }
        let font = "^[A-Za-z0-9 ,'._-]{1,120}$"
        if s.font.range(of: font, options: .regularExpression) == nil { s.font = "system" }
        if s.headingFont.range(of: font, options: .regularExpression) == nil { s.headingFont = s.font }
        s.skin = ["classic", "minimal", "retro", "terminal", "paper", "midnight", "pastel", "y2k", "glass", "blueprint", "brutalist"].contains(s.skin) ? s.skin : "classic"
        if !["none", "grain", "ruled", "grid", "dots", "stripes"].contains(s.texture) { s.texture = "none" }
        if !["compact", "comfortable", "spacious"].contains(s.density) { s.density = "comfortable" }
        func c(_ v: Double, _ lo: Double, _ hi: Double) -> Double { v.isFinite ? min(hi, max(lo, v)) : lo }
        s.radius = c(s.radius, 0, 40); s.cardRadius = c(s.cardRadius, 0, 40); s.borderWidth = c(s.borderWidth, 0, 6); s.shadow = c(s.shadow, 0, 1)
        s.surfaceAlpha = c(s.surfaceAlpha, 0.3, 1); s.blur = c(s.blur, 0, 60); s.fontScale = c(s.fontScale, 0.8, 1.5)
        s.headingWeight = c(s.headingWeight, 300, 900); s.bodyWeight = c(s.bodyWeight, 300, 900); s.tracking = c(s.tracking, -2, 4)
        s.contentWidth = c(s.contentWidth, 600, 2000); s.navWidth = c(s.navWidth, 120, 400); s.cardMin = c(s.cardMin, 150, 600); s.control = c(s.control, 0.8, 1.6)
        return s
    }

    /// The file for one preset.
    public static func export(_ p: ThemePreset) -> Data? {
        guard case .object(var o) = p.theme else { return nil }
        o["name"] = .string(p.name); o["format"] = .string("nexus-theme"); o["version"] = .number(2)
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try? enc.encode(JSONValue.object(o))
    }

    /// What a theme file holds, checked; throws in plain words when it is not one.
    public static func parse(_ data: Data) throws -> (name: String, theme: JSONValue) {
        guard data.count <= maxBytes, (try? JSONGuard.checkDepth(data, limit: 8)) != nil,
              case .object(let o)? = try? JSONDecoder().decode(JSONValue.self, from: data),
              case .string("nexus-theme")? = o["format"] else { throw StoreError("That is not a Nexus theme file.") }
        guard let spec = try? JSONDecoder().decode(ThemeSpec.self, from: data), let value = themeValue(spec) else { throw StoreError("That theme could not be read.") }
        var name = "Imported theme"
        if case .string(let n)? = o["name"] { name = cleanName(n).isEmpty ? name : cleanName(n) }
        return (name, value)
    }
}
