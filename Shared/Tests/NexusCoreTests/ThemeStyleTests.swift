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
