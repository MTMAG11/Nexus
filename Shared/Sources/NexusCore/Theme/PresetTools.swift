import Foundation

/// Saving, renaming, duplicating, exporting and importing named looks. A preset is the shared theme data, so the same file
/// opens in Nexus Extension (`format: nexus-theme`). A file carries colours, type and shape only: no scripts, no remote fonts,
/// no pictures, and nothing about the student (no grades, courses, work, notes or accounts).
public enum PresetTools {
    public static let maxBytes = 200_000
    public static let maxPresets = ThemeTokens.presetLimit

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
    static func sanitised(_ spec: ThemeSpec) -> ThemeSpec { spec.clamped() }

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
