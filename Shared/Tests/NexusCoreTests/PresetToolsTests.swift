import XCTest
@testable import NexusCore

final class PresetToolsTests: XCTestCase {
    func testRoundTripAndSanitising() throws {
        var spec = Themes.builtin.first { $0.id == "terminal" }!
        spec.colors["accent"] = "javascript:alert(1)"; spec.font = "x\"; src: url(http://evil)"; spec.radius = 9999
        let value = try XCTUnwrap(PresetTools.themeValue(spec))
        let p = ThemePreset(presetID: "t_abc123", name: "Exam <b>week</b>", theme: value)
        let file = try XCTUnwrap(PresetTools.export(p))
        let back = try PresetTools.parse(file)
        XCTAssertEqual(back.name, "Exam bweek/b")
        let again = try JSONDecoder().decode(ThemeSpec.self, from: JSONEncoder().encode(back.theme))
        XCTAssertNil(again.colors["accent"], "a colour that is not plain hex is dropped")
        XCTAssertEqual(again.font, "system")
        XCTAssertEqual(again.radius, 20, "past the shared range, so the nearest value inside it")
        XCTAssertEqual(again.base, spec.base)
    }
    func testRefusesOtherFiles() {
        XCTAssertThrowsError(try PresetTools.parse(Data("{\"format\":\"something\"}".utf8)))
        XCTAssertThrowsError(try PresetTools.parse(Data("nonsense".utf8)))
        XCTAssertThrowsError(try PresetTools.parse(Data(count: PresetTools.maxBytes + 1)))
    }
    func testNamesStayUnique() {
        XCTAssertEqual(PresetTools.uniqueName("Exam week", among: ["Exam week", "Exam week 2"]), "Exam week 3")
        XCTAssertEqual(PresetTools.uniqueName("  ", among: []), "My theme")
    }

    private func contract() throws -> [String: Any] {
        let url = URL(fileURLWithPath: here(#filePath)).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Contracts/theme-tokens.json")
        return try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
    }
    /// The extension runs the same file, so the two products cannot drift apart.
    func testTokensMatchTheSharedContract() throws {
        let c = try contract()
        XCTAssertEqual(ThemeTokens.presetLimit, c["presetLimit"] as? Int)
        let nums = c["numbers"] as! [String: [Double]]
        XCTAssertEqual(Set(nums.keys), Set(ThemeTokens.numbers.keys))
        for (k, v) in nums { XCTAssertEqual(ThemeTokens.numbers[k], v, k) }
        XCTAssertEqual(ThemeTokens.skins, c["skins"] as? [String]); XCTAssertEqual(ThemeTokens.textures, c["textures"] as? [String])
        XCTAssertEqual(ThemeTokens.fonts, c["fonts"] as? [String]); XCTAssertEqual(Set(ThemeTokens.density), Set(c["density"] as! [String]))
        XCTAssertEqual(ThemeTokens.colors, (c["colors"] as! [String]) + (c["extraColors"] as! [String]))
    }
    func testEveryBuiltInThemeIsInsideTheRanges() {
        for t in Themes.builtin { XCTAssertEqual(t.clamped(), t, "\(t.id) must already be inside the shared ranges") }
    }
    /// A preset that arrives by sync or is stored is drawn only after clamping, and changes made to a theme are clamped too.
    func testResolveClampsPresetsAndTweaks() throws {
        var spec = Themes.builtin.first { $0.id == "nexus-dark" }!
        spec.radius = 500; spec.shadow = 2; spec.navWidth = 10; spec.tracking = 3; spec.texture = "javascript"
        let enc = try JSONEncoder().encode(spec)
        var obj = try XCTUnwrap(JSONSerialization.jsonObject(with: enc) as? [String: Any]); obj["blur"] = 999
        let value = try JSONDecoder().decode(JSONValue.self, from: JSONSerialization.data(withJSONObject: obj))
        var look = LookState(); look.theme = "t_zzz"; look.tweaks = ["t_zzz": .object(["cardRadius": .number(9000)])]
        let got = Themes.resolve(look: look, presets: [ThemePreset(presetID: "t_zzz", name: "Wild", theme: value)], systemIsDark: false)
        XCTAssertEqual(got.radius, 20); XCTAssertEqual(got.shadow, 2, "shadow 2 is valid and survives (it was clamped to 1)")
        XCTAssertEqual(got.navWidth, 180); XCTAssertEqual(got.tracking, 0.08); XCTAssertEqual(got.texture, "none")
        XCTAssertEqual(got.blur, 20)
        XCTAssertEqual(got.cardRadius, Themes.builtin.first { $0.id == "nexus-dark" }!.cardRadius, "an out-of-range change is ignored, as in the extension, not clamped to the edge")
    }
}
