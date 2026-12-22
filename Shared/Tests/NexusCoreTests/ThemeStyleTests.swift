import XCTest
@testable import NexusCore

final class ThemeStyleTests: XCTestCase {
    private func style(_ id: String, tweak: (inout ThemeSpec) -> Void = { _ in }) -> ThemeStyle {
        var s = Themes.builtin.first { $0.id == id }!; tweak(&s); return ThemeStyle(s)
    }

    /// Every built-in skin draws panels, titles and the selected row its own way; none is only a recolour.
    func testEverySkinHasItsOwnTreatment() {
        XCTAssertEqual(style("nexus-light").panel, .card)
        XCTAssertEqual(style("minimal").panel, .rule); XCTAssertFalse(style("minimal").filled)
        XCTAssertEqual(style("retro").panel, .window); XCTAssertEqual(style("retro").title, .titlebar); XCTAssertEqual(style("retro").hardShadow, 3)
        XCTAssertEqual(style("terminal").panel, .bracket); XCTAssertEqual(style("terminal").title, .command); XCTAssertTrue(style("terminal").monoEverywhere)
        XCTAssertEqual(style("paper").title, .smallCaps); XCTAssertEqual(style("lights-out").panel, .rule)
        XCTAssertTrue(style("glass").blurred); XCTAssertEqual(style("blueprint").title, .uppercase)
        XCTAssertEqual(style("brutalist").hardShadow, 4); XCTAssertEqual(style("brutalist").selection, .inverse)
        let treatments = Set(Themes.builtin.map { t -> String in let s = ThemeStyle(t); return "\(s.panel)\(s.title)\(s.selection)\(s.hardShadow)\(s.filled)\(s.monoEverywhere)\(s.blurred)" })
        XCTAssertGreaterThanOrEqual(treatments.count, 9, "the skins are visibly different from one another")
    }
    func testSquareSkinsStaySquareWhateverTheRadiusSays() {
        XCTAssertEqual(style("terminal") { $0.cardRadius = 28; $0.radius = 20 }.panelCorner, 0)
        XCTAssertEqual(style("retro") { $0.radius = 20 }.controlCorner, 0)
        XCTAssertEqual(style("nexus-light") { $0.cardRadius = 28 }.panelCorner, 28)
    }
    func testSizesAndWeightsComeFromTheClampedValues() {
        let s = style("nexus-light") { $0.navWidth = 9000; $0.contentWidth = 1; $0.cardMin = 10; $0.control = 9; $0.bodyWeight = 100 }
        XCTAssertEqual([s.navWidth, s.contentWidth, s.cardMin, s.control, s.bodyWeight], [320, 880, 200, 1.3, 400])
        XCTAssertEqual(style("glass") { $0.surfaceAlpha = 0 }.fillOpacity, 0.55)
    }
    func testBackgroundSurvivesDecodingAndIsClamped() throws {
        let json = #"{"id":"x","name":"X","base":"dark","background":{"enabled":true,"kind":"library","media":"px-tide","opacity":9,"blur":99,"animate":true,"color":"nope"}}"#
        let spec = try JSONDecoder().decode(ThemeSpec.self, from: Data(json.utf8)).clamped()
        XCTAssertTrue(spec.background.enabled); XCTAssertEqual(spec.background.kind, "library"); XCTAssertEqual(spec.background.media, "px-tide")
        XCTAssertEqual(spec.background.opacity, 1); XCTAssertEqual(spec.background.blur, 24); XCTAssertEqual(spec.background.color, "#335577"); XCTAssertTrue(spec.background.animate)
        let bad = try JSONDecoder().decode(ThemeSpec.self, from: Data(#"{"background":{"kind":"remote-html","media":"<script>"}}"#.utf8)).clamped()
        XCTAssertEqual(bad.background.kind, "picture"); XCTAssertEqual(bad.background.media, "")
    }
}

/// Legibility of every built-in theme: text on its page, quiet text on its page and panels, and the sidebar's own text.
final class ThemeContrastTests: XCTestCase {
    static func rgb(_ hex: String) -> (Double, Double, Double) {
        let h = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")); let v = UInt64(h, radix: 16) ?? 0
        return (Double((v >> 16) & 255) / 255, Double((v >> 8) & 255) / 255, Double(v & 255) / 255)
    }
    static func lum(_ c: (Double, Double, Double)) -> Double {
        func f(_ x: Double) -> Double { x <= 0.03928 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
        return 0.2126 * f(c.0) + 0.7152 * f(c.1) + 0.0722 * f(c.2)
    }
    static func mix(_ a: (Double, Double, Double), _ b: (Double, Double, Double), _ t: Double) -> (Double, Double, Double) {
        (a.0 * t + b.0 * (1 - t), a.1 * t + b.1 * (1 - t), a.2 * t + b.2 * (1 - t))
    }
    static func ratio(_ a: (Double, Double, Double), _ b: (Double, Double, Double)) -> Double {
        let x = lum(a), y = lum(b); return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }
    func testEveryThemeIsLegible() {
        for t in Themes.builtin {
            let bg = Self.rgb(t.color("bg")), surface = Self.rgb(t.color("surface")), text = Self.rgb(t.color("text")), muted = Self.rgb(t.color("textMuted"))
            let side = Self.rgb(t.color("sidebar")), sideText = Self.rgb(t.color("sidebarText"))
            XCTAssertGreaterThanOrEqual(Self.ratio(text, bg), 4.5, "\(t.id): text on the page")
            XCTAssertGreaterThanOrEqual(Self.ratio(text, surface), 4.5, "\(t.id): text on a panel")
            XCTAssertGreaterThanOrEqual(Self.ratio(muted, bg), 3.0, "\(t.id): quiet text on the page")
            XCTAssertGreaterThanOrEqual(Self.ratio(muted, surface), 3.0, "\(t.id): quiet text on a panel")
            XCTAssertGreaterThanOrEqual(Self.ratio(sideText, side), 4.5, "\(t.id): sidebar text")
            XCTAssertGreaterThanOrEqual(Self.ratio(ThemeStyle.sidebarQuiet(sideText, side), side), 3.0, "\(t.id): quiet sidebar text")
        }
    }
}

/// Overdue, due-soon and finished colours are small text: readable on the page and on panels in every theme.
final class ThemeInkTests: XCTestCase {
    func testStatusColoursReadOnEveryTheme() {
        for t in Themes.builtin {
            let grounds = [t.color("bg"), t.color("surface")]
            for key in ["danger", "warning", "positive"] {
                let ink = ThemeInk.readable(t.color(key), on: grounds, ratio: 3)
                for g in grounds { XCTAssertGreaterThanOrEqual(ThemeInk.contrast(ink, g), 3, "\(t.id): \(key) on \(g)") }
            }
        }
    }
    func testAColourThatReadsIsLeftAlone() {
        XCTAssertEqual(ThemeInk.readable("#8b0000", on: ["#ffffff"], ratio: 3), "#8b0000")
        XCTAssertNotEqual(ThemeInk.readable("#ffee88", on: ["#ffffff"], ratio: 3), "#ffee88")
    }
}

/// Every appearance property a person can customise on one theme reaches the theme that is drawn.
final class ThemeTweakTests: XCTestCase {
    private func resolved(_ tweak: [String: JSONValue], theme: String = "paper") -> ThemeSpec {
        var look = LookState(); look.theme = theme; look.tweaks[theme] = .object(tweak)
        return Themes.resolve(look: look, presets: [], systemIsDark: false)
    }
    private func base(_ theme: String = "paper") -> ThemeSpec { var l = LookState(); l.theme = theme; return Themes.resolve(look: l, presets: [], systemIsDark: false) }

    func testEveryNumberInTheContractCanBeCustomised() {
        let b = base()
        for (key, range) in ThemeTokens.numbers {
            let now = (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(b)) as? [String: Any])?[key] as? Double ?? range[2]
            let target = abs(now - range[1]) > 0.0001 ? range[1] : range[0]
            let out = resolved([key: .number(target)])
            let got = (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(out)) as? [String: Any])?[key] as? Double
            XCTAssertEqual(got ?? -1, target, accuracy: 0.0001, key)
        }
    }
    func testOutOfRangeNumbersAreIgnoredNotHalfApplied() {
        let b = base()
        XCTAssertEqual(resolved(["radius": .number(500), "navWidth": .number(1), "bodyWeight": .number(.nan)]), b)
    }
    func testEveryColourListAndBackgroundFieldCanBeCustomised() {
        for k in ThemeTokens.colors { XCTAssertEqual(resolved(["colors": .object([k: .string("#123456")])]).colors[k], "#123456", k) }
        XCTAssertEqual(base().colors, resolved(["colors": .object(["accent": .string("red"), "bg": .string("#12")])]).colors, "invalid colours change nothing")
        XCTAssertEqual(resolved(["font": .string("typewriter"), "headingFont": .string("geometric"), "texture": .string("dots"), "density": .string("compact")]).texture, "dots")
        let t = resolved(["font": .string("typewriter"), "headingFont": .string("geometric"), "density": .string("compact")])
        XCTAssertEqual([t.font, t.headingFont, t.density], ["typewriter", "geometric", "compact"])
        XCTAssertEqual(resolved(["skin": .string("terminal")]).skin, base().skin, "the skin is never a tweak, as in the extension")
        let bg = resolved(["background": .object(["enabled": .bool(true), "kind": .string("gradient"), "color": .string("#abcdef"), "color2": .string("#010203"),
                                                     "angle": .number(45), "opacity": .number(0.8), "blur": .number(6), "fit": .string("contain"), "position": .string("top"),
                                                     "media": .string("px-ramen"), "animate": .bool(true)])]).background
        XCTAssertEqual([bg.kind, bg.color, bg.color2, bg.fit, bg.position, bg.media], ["gradient", "#abcdef", "#010203", "contain", "top", "px-ramen"])
        XCTAssertEqual([bg.angle, bg.opacity, bg.blur], [45, 0.8, 6]); XCTAssertTrue(bg.enabled && bg.animate)
        XCTAssertEqual(resolved(["background": .object(["opacity": .number(3), "kind": .string("remote"), "media": .string("<x>")])]).background, base().background)
    }
    /// What the renderer reads (`ThemeStyle`) follows the customised value.
    func testCustomisedValuesReachTheRenderer() {
        let s = ThemeStyle(resolved(["navWidth": .number(300), "contentWidth": .number(1700), "cardMin": .number(340), "control": .number(1.25), "bodyWeight": .number(600), "surfaceAlpha": .number(0.6), "borderWidth": .number(3), "shadow": .number(3), "cardRadius": .number(24)], theme: "nexus-light"))
        XCTAssertEqual([s.navWidth, s.contentWidth, s.cardMin, s.control, s.bodyWeight], [300, 1700, 340, 1.25, 600])
        XCTAssertEqual(s.fillOpacity, 0.6, accuracy: 0.0001); XCTAssertEqual(s.panelCorner, 24); XCTAssertGreaterThanOrEqual(s.line, 3)
        XCTAssertEqual(s.softShadow, 3)
    }
}
