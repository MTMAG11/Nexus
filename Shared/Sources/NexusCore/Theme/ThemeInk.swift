import Foundation

/// Status colours are chosen by a theme and used as small text on its page and panels. This moves one just far enough toward
/// black or white to be read there, keeping its hue. A colour that already reads is returned unchanged.
public enum ThemeInk {
    public static func contrast(_ a: String, _ b: String) -> Double {
        let x = luminance(rgb(a)), y = luminance(rgb(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    public static func readable(_ ink: String, on grounds: [String], ratio: Double) -> String {
        func worst(_ c: String) -> Double { grounds.map { contrast(c, $0) }.min() ?? 21 }
        if worst(ink) >= ratio { return ink }
        let from = rgb(ink)
        var best = ink
        for step in 1...20 {
            let t = Double(step) / 20
            for target in [0.0, 1.0] {
                let c = hex((from.0 + (target - from.0) * t, from.1 + (target - from.1) * t, from.2 + (target - from.2) * t))
                if worst(c) >= ratio { return c }
                if worst(c) > worst(best) { best = c }
            }
        }
        return best
    }

    private static func rgb(_ hex: String) -> (Double, Double, Double) {
        let v = UInt64(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")).prefix(6), radix: 16) ?? 0x808080
        return (Double((v >> 16) & 255) / 255, Double((v >> 8) & 255) / 255, Double(v & 255) / 255)
    }
    private static func luminance(_ c: (Double, Double, Double)) -> Double {
        func f(_ x: Double) -> Double { x <= 0.03928 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
        return 0.2126 * f(c.0) + 0.7152 * f(c.1) + 0.0722 * f(c.2)
    }
    private static func hex(_ c: (Double, Double, Double)) -> String {
        String(format: "#%02x%02x%02x", Int((c.0 * 255).rounded()), Int((c.1 * 255).rounded()), Int((c.2 * 255).rounded()))
    }
}
